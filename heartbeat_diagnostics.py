"""Bounded local tracing for the authenticated state poll."""

import json
import logging
import os
import queue
import re
import sys
import threading
import time
import uuid
from datetime import datetime
from logging.handlers import RotatingFileHandler


class HeartbeatDiagnostics:
    def __init__(self, folder, *, max_bytes=4 * 1024 * 1024, backups=3):
        self._events = queue.Queue(maxsize=256)
        self._closed = threading.Event()
        self._lock = threading.Lock()
        self._last_write = {}
        self._dropped = 0
        self._pid = os.getpid()
        self._worker = threading.Thread(
            target=self._write, args=(folder, max_bytes, backups),
            name='heartbeat-diagnostics', daemon=True,
        )
        self._worker.start()

    def poll(self, headers):
        return StatePoll(self, headers)

    def heartbeat_written(self, station, completed):
        with self._lock:
            self._last_write[station] = max(completed, self._last_write.get(station, completed))

    # Queue bounded diagnostic events without blocking on disk writes.
    def record(self, entry):
        with self._lock:
            entry['bridge_pid'] = self._pid
            last_write = self._last_write.get(entry.get('station'))
            if last_write is not None:
                entry['last_successful_write_age_ms'] = round(
                    max(0, time.monotonic() - last_write) * 1000, 3
                )
            entry['dropped_since_last_record'] = self._dropped
            try:
                self._events.put_nowait(entry)
            except queue.Full:
                self._dropped += 1
            else:
                self._dropped = 0

    def close(self):
        self._closed.set()
        self._worker.join(timeout=1)

    # Drain diagnostic records to rotating local files.
    def _write(self, folder, max_bytes, backups):
        try:
            folder.mkdir(parents=True, exist_ok=True)
            handler = DiagnosticFile(
                folder / 'bridge-heartbeat.jsonl', maxBytes=max_bytes,
                backupCount=backups, encoding='utf-8',
            )
        except OSError as exc:
            print(f'Heartbeat diagnostics unavailable ({type(exc).__name__}).', file=sys.stderr)
            return
        try:
            while not self._closed.is_set() or not self._events.empty():
                try:
                    entry = self._events.get(timeout=0.1)
                except queue.Empty:
                    continue
                line = json.dumps(entry, separators=(',', ':'), allow_nan=False)
                handler.emit(logging.makeLogRecord({'msg': line, 'args': ()}))
        finally:
            handler.close()


class DiagnosticFile(RotatingFileHandler):
    reported_error = False

    def handleError(self, record):
        if not self.reported_error:
            self.reported_error = True
            print('Heartbeat diagnostics could not write or rotate its log.', file=sys.stderr)


class StatePoll:
    def __init__(self, diagnostics, headers):
        self._diagnostics = diagnostics
        self._start = self._phase_start = time.monotonic()
        self._phase = 'auth'
        epoch = time.time()
        client_id = headers.get('X-UnitOps-Poll-Id', '')
        if not re.fullmatch(r'[a-z0-9]{1,20}-[a-z0-9]{1,20}-[0-9]{1,10}', client_id):
            client_id = None
        visibility = headers.get('X-UnitOps-Page-Visibility')
        self.fields = {
            'kind': 'state_poll',
            'request_id': client_id or uuid.uuid4().hex,
            'wall_local': datetime.fromtimestamp(epoch).astimezone().isoformat(timespec='milliseconds'),
            'epoch_s': epoch,
            'monotonic_s': self._start,
            'visibility': visibility if visibility in ('visible', 'hidden') else None,
            'heartbeat_written': False,
            'phases': [],
            'errors': [],
            'responses': [],
        }

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, traceback):
        if exc is not None:
            self.error(exc)
        self.step('done')
        self.fields['duration_ms'] = round((time.monotonic() - self._start) * 1000, 3)
        self._diagnostics.record(self.fields)

    # Record duration of the preceding request phase.
    def step(self, phase):
        now = time.monotonic()
        self.fields['phases'].append({
            'name': self._phase, 'duration_ms': round((now - self._phase_start) * 1000, 3)
        })
        self._phase, self._phase_start = phase, now

    def error(self, exc):
        self.fields['errors'].append({
            'phase': self._phase,
            'type': type(exc).__name__,
            'errno': getattr(exc, 'errno', None),
            'winerror': getattr(exc, 'winerror', None),
            'json_position': getattr(exc, 'pos', None),
        })

    def heartbeat_written(self, epoch):
        self._diagnostics.heartbeat_written(self.fields['station'], time.monotonic())
        self.fields['heartbeat_written'] = True
        self.fields['heartbeat_epoch_s'] = epoch
