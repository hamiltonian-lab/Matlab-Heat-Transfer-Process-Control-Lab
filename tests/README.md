# Hardware-free regression tests

These seven original test and fixture files complement the [standalone engineering test bench](../test_bench/README.md). They exercise the actual application code without connecting to physical equipment. They are not a substitute for electrical commissioning or qualified validation.

| File | Purpose |
|---|---|
| `test_heartbeat_diagnostics.py` | Eight unittest cases for authenticated polling, status failures, atomic replacement, four-station isolation, session expiry/restart, bounded logs and injected sharing errors. One case requires Windows. |
| `test_browser_heartbeat_diagnostics.js` | Node.js VM mock of browser APIs; checks tracing off/on, poll IDs, concurrent requests, HTTP/fetch/JSON outcomes, session storage and bounded event history. |
| `test_matlab_heartbeat_diagnostics.m` | Missing/empty/invalid/fresh/stale/future timestamps, diagnostic tick phases and log rotation. |
| `test_matlab_off_recovery.m` | Normal per-station OFF and shared-module recovery after stale/discarded clients, failed reconnect and incorrect readback. |
| `OffRecoveryFixture.m` | Controller subclass that disables GUI/publication, stops the timer and substitutes a fake digital connection. |
| `OffRecoveryFakeClient.m` | In-memory coil model and failure injection for the OFF-recovery test. |
| `run_heartbeat_fixture.py` | Runs the real HTTP bridge and HMI against synthetic four-station status files in a temporary directory. No MATLAB or hardware required. |

## Run from the repository root

Python 3 (standard library) and Node.js are needed for their respective suites. Run the MATLAB checks in MATLAB with the repository root as the current directory. Do not start the production launcher for these checks.

```sh
python -B -m unittest discover -s tests -p test_heartbeat_diagnostics.py -v
node tests/test_browser_heartbeat_diagnostics.js
```

```matlab
addpath('tests');
test_matlab_heartbeat_diagnostics;
test_matlab_off_recovery;
```

For a manual hardware-free browser/bridge soak:

```sh
python -B tests/run_heartbeat_fixture.py
```

Open the printed loopback URL, use the generated temporary station codes, and follow the [diagnostics guide](../docs/HEARTBEAT_DIAGNOSTICS.md) for visibility, connection, and missing/malformed/stale status tests. The default run lasts 30 minutes. Use `--seconds 60` for a short run. The fixture generates static synthetic telemetry, not a dynamic plant; queued commands have no controller consuming them. Some live display fields are deliberately absent and appear unavailable. It uses a separate temporary runtime directory and retains traces after exit; keep those local. Bind to the dedicated lab LAN only for an authorized remote-client test.

## Packaging verification — 2026-12-03

| Check | Result |
|---|---|
| Python 3.13.5 / Linux | 7 passed, 1 Windows-only test skipped |
| Node.js 22.16.0 | Browser regression passed |
| Short synthetic telemetry fixture | Startup, four authenticated station sessions, fresh state, heartbeat files and HTTP serving of HTML/JS/CSS passed |
| MATLAB heartbeat and OFF recovery | Not run; MATLAB unavailable in packaging environment |
| Actual Windows sharing behavior / 30-minute soak / physical hardware | Not re-tested here |

The initial Python run exposed a test-only portability issue: on Linux, the four-argument `PermissionError` constructor drops the Windows error number. The fixture now explicitly assigns `winerror = 32` to the injected exception. The same assertions remain in place and all production code is unchanged. The other six supplied test files are preserved byte-for-byte.

The supplied historical diagnostics guide reports November 24 Windows bench observations. Raw bench reports and production runtime data have not been included. These software checks establish neither physical heater isolation nor safety certification.
