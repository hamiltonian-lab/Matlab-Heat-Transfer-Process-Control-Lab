"""Serve the real browser and bridge against synthetic four-station telemetry."""

import argparse
import importlib.util
import pathlib
import shutil
import sys
import tempfile
import threading
import time


ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from heartbeat_diagnostics import HeartbeatDiagnostics


def publish(bridge):
    now = time.time()
    for station in range(1, 5):
        status = bridge.RUNTIME / f'station{station}.json'
        mode_file = bridge.RUNTIME / f'fixture-mode{station}.txt'
        mode = mode_file.read_text(encoding='utf-8-sig').strip() if mode_file.is_file() else ''
        if mode == 'missing':
            status.unlink(missing_ok=True)
        elif mode == 'malformed':
            status.write_text('{"timestamp_epoch":', encoding='utf-8')
        else:
            bridge.atomic_json(status, {
                'number': station, 'timestamp_epoch': now - (60 if mode == 'stale' else 0),
                'ai_channel': station - 1, 'output_channel': station - 1,
                'measured_c': 22, 'current_ma': 7, 'setpoint': 35, 'sim_temp': 21,
                'kp': 2, 'ki': .015, 'kd': 0, 'gain': 70, 'tau': 100, 'deadtime': 5,
                'window': 20, 'sim_duty': 0, 'live_duty': 0, 'control_mode': 'PID',
                'live_ok': True, 'live_setpoint_ok': True, 'sim_running': False,
                'live_running': False, 'output_armed': False, 'do_readback': False,
                'software_trip_c': 60, 'history': [], 'fault': '',
                'daq_message': 'Synthetic telemetry', 'calibration_note': 'Hardware-free fixture',
            })


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--host', default='127.0.0.1')
    parser.add_argument('--port', type=int, default=8089)
    parser.add_argument('--seconds', type=float, default=1800)
    args = parser.parse_args()
    if args.seconds <= 0:
        parser.error('--seconds must be positive')

    sandbox = pathlib.Path(tempfile.mkdtemp(prefix='unitops-heartbeat-'))
    shutil.copyfile(ROOT / 'bridge.py', sandbox / 'bridge.py')
    shutil.copytree(ROOT / 'www', sandbox / 'www')
    spec = importlib.util.spec_from_file_location('fixture_bridge', sandbox / 'bridge.py')
    bridge = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(bridge)
    publish(bridge)

    with bridge.ThreadingHTTPServer((args.host, args.port), bridge.Handler) as server:
        diagnostics = HeartbeatDiagnostics(bridge.RUNTIME / 'heartbeat_diagnostics')
        server.heartbeat_diagnostics = diagnostics
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        print(f'Fixture runtime: {bridge.RUNTIME}', flush=True)
        print(f'Browser: http://{args.host}:{server.server_port}/?heartbeatDiagnostics=1', flush=True)
        print('Use the temporary access-code file in the fixture runtime.', flush=True)
        end = time.monotonic() + args.seconds
        try:
            while time.monotonic() < end:
                try:
                    publish(bridge)
                except OSError as exc:
                    print(f'Fixture publication error: {type(exc).__name__} '
                          f'(errno={exc.errno}, winerror={getattr(exc, "winerror", None)})', flush=True)
                time.sleep(max(0, min(1, end - time.monotonic())))
        except KeyboardInterrupt:
            pass
        finally:
            server.shutdown()
            worker.join()
            diagnostics.close()
    print('Fixture runtime and trace retained.')


if __name__ == '__main__':
    main()
