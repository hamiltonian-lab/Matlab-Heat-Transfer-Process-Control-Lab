"""Hardware-free HTTP tests of the real bridge with temporary station files."""

from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from http.client import HTTPConnection, RemoteDisconnected
from http.server import ThreadingHTTPServer
import importlib.util
import json
import os
import pathlib
import shutil
import sys
import tempfile
import threading
import time
import unittest
from unittest.mock import patch


ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from heartbeat_diagnostics import HeartbeatDiagnostics


class FixtureServer(ThreadingHTTPServer):
    def handle_error(self, request, client_address):
        self.handler_failure = type(sys.exc_info()[1])


class HeartbeatBridgeTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = pathlib.Path(temp.name)
        self.runtime = self.root / 'runtime'
        self.logs = self.runtime / 'heartbeat_diagnostics'
        shutil.copyfile(ROOT / 'bridge.py', self.root / 'bridge.py')
        self.start_bridge()
        self.addCleanup(self.stop_bridge)

    def start_bridge(self, *, trace=True):
        spec = importlib.util.spec_from_file_location('fixture_bridge', self.root / 'bridge.py')
        self.bridge = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.bridge)
        self.server = FixtureServer(('127.0.0.1', 0), self.bridge.Handler)
        if trace:
            self.server.heartbeat_diagnostics = HeartbeatDiagnostics(self.logs)
        self.thread = threading.Thread(target=self.server.serve_forever,
                                       kwargs={'poll_interval': 0.01}, daemon=True)
        self.thread.start()

    def stop_bridge(self):
        if self.server is None:
            return
        self.server.shutdown()
        self.thread.join(timeout=3)
        self.server.server_close()
        if hasattr(self.server, 'heartbeat_diagnostics'):
            self.server.heartbeat_diagnostics.close()
        self.server = None

    def request(self, path, *, cookie=None, body=None, trace_id=None, visibility='visible'):
        headers = {}
        if cookie is not None:
            headers['Cookie'] = cookie
        if trace_id is not None:
            headers['X-UnitOps-Poll-Id'] = trace_id
            headers['X-UnitOps-Page-Visibility'] = visibility
        data = None
        if body is not None:
            data = json.dumps(body)
            headers['Content-Type'] = 'application/json'
        conn = HTTPConnection('127.0.0.1', self.server.server_port, timeout=4)
        try:
            conn.request('GET' if body is None else 'POST', path, data, headers)
            response = conn.getresponse()
            return response.status, response.getheader('Set-Cookie'), json.loads(response.read())
        finally:
            conn.close()

    def login(self, station):
        code = self.bridge.CREDENTIALS[f'station{station}']
        status, cookie, body = self.request('/api/login', body={'station': station, 'code': code})
        self.assertEqual((status, body['station']), (200, station))
        return cookie.split(';', 1)[0]

    def poll(self, cookie, index, visibility='visible'):
        return self.request('/api/state', cookie=cookie, trace_id=f'fixture-page-{index}',
                            visibility=visibility)

    def status_path(self, station):
        return self.runtime / f'station{station}.json'

    def heartbeat_path(self, station):
        return self.runtime / f'heartbeat{station}.txt'

    def publish(self, station, age=0):
        self.status_path(station).write_text(json.dumps({
            'number': station, 'timestamp_epoch': time.time() - age,
        }), encoding='utf-8')

    def events(self):
        self.stop_bridge()
        return {
            entry['request_id']: entry
            for entry in read_json_lines(self.logs / 'bridge-heartbeat.jsonl')
        }

    def test_status_failures_and_renewal_order(self):
        cookie = self.login(1)
        self.assertIsNone(self.poll(cookie, 1)[2]['data'])
        self.assertFalse(self.heartbeat_path(1).exists())
        self.publish(1, age=60)
        self.assertFalse(self.poll(cookie, 2, visibility='hidden')[2]['data']['engine_online'])
        prior = self.heartbeat_path(1).read_text(encoding='utf-8')
        self.status_path(1).write_text('{"timestamp_epoch":', encoding='utf-8')
        self.assertIsNone(self.poll(cookie, 3)[2]['data'])
        self.assertEqual(self.heartbeat_path(1).read_text(encoding='utf-8'), prior)
        self.status_path(1).write_text('[]', encoding='utf-8')
        with self.assertRaises(RemoteDisconnected):
            self.poll(cookie, 4)
        self.assertIs(self.server.handler_failure, AttributeError)
        self.status_path(1).write_text('{"bad_value":NaN}', encoding='utf-8')
        self.assertIsNone(self.poll(cookie, 5)[2]['data'])
        self.assertNotEqual(self.heartbeat_path(1).read_text(encoding='utf-8'), prior)

        logs = self.events()
        missing, stale, malformed, wrong_shape, response_error = [
            logs[f'fixture-page-{n}'] for n in range(1, 6)
        ]
        self.assertEqual(missing['errors'][0]['phase'], 'status_read')
        self.assertEqual(missing['errors'][0]['type'], 'FileNotFoundError')
        self.assertEqual(missing['responses'], [{'kind': 'waiting', 'status': 200, 'completed': True}])
        self.assertTrue(stale['heartbeat_written'])
        self.assertFalse(stale['engine_online'])
        self.assertGreaterEqual(stale['status_age_s'], 59)
        self.assertEqual(stale['visibility'], 'hidden')
        self.assertEqual(malformed['errors'][0]['type'], 'JSONDecodeError')
        self.assertEqual(malformed['errors'][0]['phase'], 'status_parse')
        self.assertFalse(malformed['heartbeat_written'])
        self.assertGreaterEqual(malformed['last_successful_write_age_ms'], 0)
        self.assertEqual(wrong_shape['errors'][0]['type'], 'AttributeError')
        self.assertEqual(wrong_shape['responses'], [])
        self.assertTrue(response_error['heartbeat_written'])
        self.assertEqual(response_error['errors'][0]['phase'], 'response')

    def test_transient_file_errors(self):
        cookie = self.login(1)
        self.publish(1)
        self.poll(cookie, 1)
        prior = self.heartbeat_path(1).read_text()
        replace = self.bridge.os.replace

        def sharing_error(path):
            # Explicitly retain the simulated Windows code on non-Windows hosts.
            error = PermissionError(13, 'injected sharing error', str(path), 32)
            error.winerror = 32
            return error

        def fail_read(path):
            raise sharing_error(path)

        def fail_replace(source, target):
            if target == self.heartbeat_path(1):
                self.assertGreater(float(source.read_text()), 0)
                raise sharing_error(target)
            return replace(source, target)

        with patch.object(self.bridge, 'open_station_status', fail_read):
            self.assertIsNone(self.poll(cookie, 2)[2]['data'])
        with patch.object(self.bridge.os, 'replace', fail_replace):
            self.assertIsNone(self.poll(cookie, 3)[2]['data'])
        self.assertEqual(self.heartbeat_path(1).read_text(), prior)
        self.assertEqual(list(self.runtime.glob('heartbeat1.txt.*.part')), [])
        self.assertIsNotNone(self.poll(cookie, 4)[2]['data'])
        logs = self.events()
        for index, phase in [(2, 'status_read'), (3, 'heartbeat_write')]:
            row = logs[f'fixture-page-{index}']
            self.assertEqual(row['errors'][0]['phase'], phase)
            self.assertEqual(row['errors'][0]['winerror'], 32)
            self.assertFalse(row['heartbeat_written'])
        self.assertTrue(logs['fixture-page-4']['heartbeat_written'])

    def test_status_poll_reads_complete_old_snapshot_during_replacement(self):
        cookie = self.login(4)
        status = self.status_path(4)
        timestamp = time.time()
        old = {'timestamp_epoch': timestamp, 'snapshot': 'Before – réchauffeur'}
        new = {'timestamp_epoch': timestamp, 'snapshot': 'After – réchauffeur'}
        status.write_text(json.dumps(old, ensure_ascii=False), encoding='utf-8')
        replacement = status.with_suffix('.json.part')
        replacement.write_text(json.dumps(new, ensure_ascii=False), encoding='utf-8')
        open_status = self.bridge.open_station_status
        opened, release = threading.Event(), threading.Event()

        @contextmanager
        def pause_after_open(path):
            with open_status(path) as stream:
                opened.set()
                if not release.wait(timeout=3):
                    raise AssertionError('test did not release the status reader')
                yield stream

        with patch.object(self.bridge, 'open_station_status', pause_after_open):
            with ThreadPoolExecutor(max_workers=1) as worker:
                pending = worker.submit(self.poll, cookie, 1)
                try:
                    self.assertTrue(opened.wait(timeout=3))
                    # Windows os.replace cannot replace an open destination, even
                    # when that handle permits renaming the open file itself.
                    os.replace(status, status.with_suffix('.previous'))
                    os.replace(replacement, status)
                finally:
                    release.set()
                self.assertEqual(pending.result()[2]['data']['snapshot'], old['snapshot'])
        self.assertEqual(self.poll(cookie, 2)[2]['data']['snapshot'], new['snapshot'])
        self.assertTrue(all(row['heartbeat_written'] for row in self.events().values()))

    def test_concurrent_station_isolation_and_replacement(self):
        cookies = [self.login(n) for n in range(1, 5)]
        for n in range(1, 5):
            self.publish(n)
        with ThreadPoolExecutor(max_workers=4) as workers:
            first = list(workers.map(lambda n: self.poll(cookies[n - 1], n)[2], range(1, 5)))
        self.assertEqual([row['station'] for row in first], [1, 2, 3, 4])
        prior = [self.heartbeat_path(n).read_text() for n in range(1, 5)]
        write_text = pathlib.Path.write_text
        opened, release = threading.Event(), threading.Event()
        timestamps = []

        def pause_during_write(path, data, *, encoding):
            if not path.name.startswith('heartbeat1.txt.'):
                return write_text(path, data, encoding=encoding)
            timestamps.append(float(data))
            if len(timestamps) != 1:
                return write_text(path, data, encoding=encoding)
            with path.open('w', encoding=encoding) as stream:
                stream.write(data[:5])
                stream.flush()
                opened.set()
                if not release.wait(timeout=3):
                    raise AssertionError('test did not release the write')
                stream.write(data[5:])
                return len(data)

        with patch.object(pathlib.Path, 'write_text', pause_during_write):
            with ThreadPoolExecutor(max_workers=2) as workers:
                first = workers.submit(self.poll, cookies[0], 5)
                try:
                    self.assertTrue(opened.wait(timeout=3))
                    self.assertEqual(self.heartbeat_path(1).read_text(), prior[0])
                    second = workers.submit(self.poll, cookies[0], 6)
                    self.assertEqual(self.poll(cookies[1], 7)[0], 200)
                    self.assertEqual(self.heartbeat_path(1).read_text(), prior[0])
                    self.assertEqual(len(timestamps), 1)
                finally:
                    release.set()
                self.assertEqual(first.result()[0], 200)
                self.assertEqual(second.result()[0], 200)
        self.assertEqual(len(timestamps), 2)
        self.assertLessEqual(timestamps[0], timestamps[1])
        self.assertEqual(float(self.heartbeat_path(1).read_text()), timestamps[1])
        self.assertGreater(float(self.heartbeat_path(2).read_text()), float(prior[1]))
        self.assertEqual([self.heartbeat_path(n).read_text() for n in (3, 4)], prior[2:])
        self.assertEqual(list(self.runtime.glob('heartbeat*.part')), [])
        self.assertEqual(self.events()['fixture-page-5']['station'], 1)

    @unittest.skipUnless(os.name == 'nt', 'exercises Windows file sharing')
    def test_windows_open_reader_preserves_previous_timestamp(self):
        cookie = self.login(1)
        self.publish(1)
        self.poll(cookie, 1)
        heartbeat = self.heartbeat_path(1)
        prior = heartbeat.read_text()
        with heartbeat.open(encoding='utf-8') as reader:
            self.assertIsNone(self.poll(cookie, 2)[2]['data'])
            self.assertEqual(reader.read(), prior)
        self.assertEqual(heartbeat.read_text(), prior)
        self.assertIsNotNone(self.poll(cookie, 3)[2]['data'])
        logs = self.events()
        rejected = logs['fixture-page-2']
        self.assertFalse(rejected['heartbeat_written'])
        self.assertEqual(rejected['errors'][0]['phase'], 'heartbeat_write')
        self.assertIn(rejected['errors'][0]['winerror'], (5, 32))
        self.assertTrue(logs['fixture-page-3']['heartbeat_written'])

    def test_expiry_and_restart_leave_heartbeat_intact(self):
        cookie = self.login(1)
        self.publish(1)
        self.poll(cookie, 1)
        prior = self.heartbeat_path(1).read_text()
        session = next(iter(self.bridge.SESSIONS.values()))
        session['until'] = time.time() - 1
        self.assertEqual(self.poll(cookie, 2)[0], 401)
        self.stop_bridge()
        self.start_bridge()
        self.assertEqual(self.poll(cookie, 3)[0], 401)
        self.assertEqual(self.heartbeat_path(1).read_text(), prior)
        self.assertEqual(self.poll(self.login(1), 4)[0], 200)
        logs = self.events()
        self.assertEqual(logs['fixture-page-2']['auth_result'], 'expired')
        self.assertEqual(logs['fixture-page-3']['auth_result'], 'unknown_session')
        self.assertFalse(logs['fixture-page-3']['heartbeat_written'])
        self.assertTrue(logs['fixture-page-4']['heartbeat_written'])

    def test_baseline_response_when_diagnostics_disabled(self):
        self.stop_bridge()
        self.start_bridge(trace=False)
        cookie = self.login(3)
        self.assertEqual(self.poll(cookie, 1)[2], {
            'station': 3, 'data': None, 'error': 'Waiting for MATLAB master',
        })
        self.assertFalse(self.heartbeat_path(3).exists())
        self.publish(3)
        self.assertTrue(self.poll(cookie, 2)[2]['data']['engine_online'])
        self.assertTrue(self.heartbeat_path(3).exists())
        self.assertEqual(read_json_lines(self.logs / 'bridge-heartbeat.jsonl'), [])

    def test_logs_are_bounded_and_omit_credentials(self):
        cookie = self.login(4)
        self.publish(4)
        self.request('/api/state', cookie=cookie, trace_id=cookie, visibility='arbitrary')
        self.stop_bridge()
        path = self.logs / 'bridge-heartbeat.jsonl'
        blob = path.read_text()
        self.assertNotIn(cookie, blob)
        self.assertNotIn(cookie.split('=', 1)[1], blob)
        row = json.loads(blob)
        self.assertIsNone(row['visibility'])
        self.assertEqual(row['auth_result'], 'accepted')
        log = HeartbeatDiagnostics(self.logs, max_bytes=512, backups=2)
        for index in range(60):
            log.record({'request_id': f'test-{index}', 'message': 'x' * 80})
        log.close()
        files = list(self.logs.glob('bridge-heartbeat.jsonl*'))
        self.assertEqual(len(files), 3)
        self.assertTrue(all(p.stat().st_size <= 512 for p in files))
        self.assertEqual(read_json_lines(path)[-1]['request_id'], 'test-59')


def read_json_lines(path):
    return [json.loads(line) for line in path.read_text(encoding='utf-8').splitlines()]


if __name__ == '__main__':
    unittest.main()
