# Heartbeat diagnostics

The three traces let you follow a poll from the browser through Python to the timestamp MATLAB read. Enable tracing for an investigation run. The same heartbeat file, state endpoint, and 10-second check are used when tracing is on.

## Heartbeat file replacement

The isolated Windows bench reproduced an unexpected stop while Station 1 was actively polling. MATLAB read an empty heartbeat during a Python overwrite. The preceding successful heartbeat was about 1.21 seconds old and the overlapping poll returned HTTP 200. The supplied notes identify the original bench trace location as `runtime/heartbeat_diagnostics/bench-20261124-124951/`.

Python now writes the timestamp to a temporary file in the same directory, closes it, then publishes it with `os.replace`. A lock serializes writes for each station. If a Windows sharing error prevents replacement, the previous timestamp remains readable and continues to age. MATLAB still stops an armed, running station when its heartbeat fails the existing check. Status read and parse errors can still skip a renewal and are recorded separately.

## Station status replacement on Windows

The first post-fix soak ended when Windows blocked MATLAB from replacing Station 4's status JSON. Station 1 had a fresh heartbeat at the stop. The bench report (report not included) records the separate failure and the all-station stop.

The bridge now opens station state snapshots with Windows delete sharing. A poll can finish reading its existing snapshot while MATLAB publishes the new one. In a temporary-file test with MATLAB's `movefile(...,'f')`, the ordinary reader reproduced the sharing error, and the bridge reader allowed the replacement while keeping the older snapshot readable. MATLAB still handles persistent publication failures through the existing shutdown path.

The updated bridge completed the 30-minute isolated soak (report not included) with zero heartbeat rejections and zero status publication failures. That run also found a stale digital Modbus client during close. An independent connection found Station 1's output logic ON, then verified all four outputs OFF after sending an OFF command.

## Digital output recovery

The controller now makes one immediate recovery attempt if an OFF command cannot be verified. The shared module's four stations remain stopped and disarmed during recovery. A fresh connection must return four zero readbacks for the request to be confirmed. The controller reports OFF unverified if the module cannot be reached or the readback is incorrect.

The isolated hardware recovery test (report not included) deliberately invalidated the Modbus client while Station 1's output logic was ON. Controller close recovered and an independent client verified all four outputs OFF. Keep heater mains isolated until the required physical checks and supervised commissioning are complete.

## Validation materials

All seven supplied regression/fixture files are now included in `tests/`. The original November 24 bench reports and raw traces have not been supplied; the historical results above are reported observations, not independently reproduced hardware results. The short fixture smoke test and regression results for this packaging revision are recorded in [tests/README.md](../tests/README.md).

## Run the hardware-free checks

From PowerShell in this project folder:

```powershell
python -B -m unittest discover -s tests -p 'test_heartbeat_diagnostics.py' -v
node tests/test_browser_heartbeat_diagnostics.js
matlab -wait -sd . -batch "addpath('tests'); test_matlab_heartbeat_diagnostics"
matlab -wait -sd . -batch "addpath('tests'); test_matlab_off_recovery"
```

The Python tests use temporary files, synthetic credentials, and loopback HTTP. The JavaScript test uses a mocked browser. The MATLAB heartbeat test exercises the production reader and diagnostic logger with temporary files; the OFF-recovery test exercises the actual controller methods through a fake Modbus client. Neither test uses physical I/O. See the [test README](../tests/README.md) for results and limitations.

## Run a browser and bridge soak with synthetic telemetry

Use a separate 30-minute run for each of these cases.

| Run | Setup |
| --- | --- |
| Master PC browser | Run `python -B tests/run_heartbeat_fixture.py` and open the displayed URL on the same PC. |
| Wired remote browser | Bind the fixture to the master PC's lab Ethernet IP with `--host 192.168.0.200`. Open the displayed port 8089 URL from a wired lab PC. |
| Four sessions | Use four independent browser profiles or devices with one fixture station per profile. Windows in the same profile share the station cookie. |

The fixture prints its temporary runtime path and generates four temporary codes in that folder. It publishes synthetic state once a second and retains its diagnostic logs when it exits or you press Ctrl+C. It requires Python alone. The HMI can display the synthetic state and poll all four stations. No controller consumes the fixture's command files.

Record a healthy foreground interval first, then record which station and time you used for each intervention.

| Intervention | What to check |
| --- | --- |
| Hide or minimize one browser for longer than five minutes, then restore it | Compare client visibility events, request-start gaps, and bridge write gaps. |
| Write `stale`, `malformed`, or `missing` to `fixture-mode1.txt` in the printed fixture runtime | Stale state still renews the heartbeat. Malformed and missing state produce waiting responses and leave the heartbeat timestamp unchanged. Write `fresh` to resume normal publication. Hold each fault for at least 12 seconds and check that the other stations keep renewing. |
| Close one station tab, stop its requests in browser developer tools, or disconnect only its wired client | Check that arrivals and heartbeat writes for the affected station stop. Check the other stations independently. |
| Stop the fixture and start it again on the same address and port | The old session receives a 401 from the new process until the student signs in with the new fixture code. The expiry and restart tests also verify this with the same runtime directory. |
| Re-run the automated I/O tests | The tests inject Windows sharing errors and pause a partially written temporary heartbeat. They also hold a bridge status reader open during a replacement and compare the complete snapshots from consecutive polls. |

The fixture cannot measure the production tick schedule or physical output behavior. The MATLAB unit test covers fresh, stale, future, empty, invalid, and missing heartbeats and a delayed diagnostic tick.

## Capture a controller trace during an authorized bench run

Get explicit approval and confirmation of electrical heater isolation before starting the production controller or connecting to the ADAM modules. Check that the previous MATLAB controller and bridge are stopped. From MATLAB in the project folder run:

```matlab
setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS','1')
master = Start_UnitOps_Lab;
```

The bridge inherits the setting. Open `http://192.168.0.200:8088/?heartbeatDiagnostics=1` in each test browser. Use the instructor controls to arm the intended test station only, then start its live PID from its student HMI. At the end select **STOP + Disarm all stations**, check the isolated output state, close the MATLAB controller window, then close the Python bridge console for that run.

For a genuine browser-loss check, remove one client's connection while leaving the MATLAB and ADAM connections intact. Record the time of the last renewal, the first eligible heartbeat check after 10 seconds, and the station-specific OFF request. Verify physical output with the authorized isolated bench method. ADAM coil readback is output logic only. Use the foreground, background, and four-station soak runs to capture the natural fault. Inject malformed files or file locks only in the hardware-free fixture.

## Collect and read the evidence

- **Browser** retains the last 300 events in the tab, with best-effort session storage across reload. After a fault, keep the tab open and export promptly. In the browser console, `copy(JSON.stringify(window.unitOpsHeartbeatDiagnostics(), null, 2))` copies the trace in Chrome or Edge. Save it as a local JSON file. A closed tab or failed storage write can make browser-side events unavailable.
- **Python** writes `runtime/heartbeat_diagnostics/bridge-heartbeat.jsonl`. It records the poll ID, bridge process, visibility, authentication outcome, station, phases, status age, heartbeat write result, recent successful write age, and response attempts. `completed` means the bridge finished its response write. The browser trace shows whether the client received and parsed it.
- **MATLAB** writes `runtime/heartbeat_diagnostics/matlab-heartbeat.jsonl`. One row per completed tick includes start time, duration, phase durations, station armed/running state, heartbeat observations, publication results, and trips and logical OFF results. An abruptly terminated or indefinitely blocked tick can leave no completed row. Each process retains the current log and three rotated logs of approximately 4 MiB each.

Match browser and Python rows by `request_id`. When a heartbeat write succeeds, match Python's `heartbeat_epoch_s` with the timestamp sampled by MATLAB for the same station. When the read fails, look at the closest bridge writes and any overlapping `heartbeat_write` stage. Compare wall-clock and monotonic deltas when checking for a system clock step. MATLAB's elapsed time is relative to its own trace initialization.

| Evidence around the fault | Interpretation |
| --- | --- |
| Browser request starts and Python receives it, but the status read, parse, or heartbeat-write stage fails | The bridge did not renew the heartbeat. The stage and error distinguish the causes. |
| Python successfully writes around the fault and MATLAB reports `empty` or `read_error` | Investigate a transient read/write collision. Preserve the timestamps and Windows error details. |
| Browser starts no requests and Python records no arrivals | Check visibility, page lifecycle, and browser scheduling. |
| Browser starts requests that never arrive, or Python rejects polls with 401 | Compare the browser result with the bridge process and authentication status to distinguish transport failure, expiry, and restart. |
| MATLAB tick gaps rise during acquisition, publication, or UI work | Measure the corresponding phase and compare it with Python write gaps and actual heartbeat age at the check. |

For each soak, report the number of requests and HTTP failures, the count of HTTP 200 waiting responses, the maximum gap between successful heartbeat writes, the maximum MATLAB heartbeat age, and maximum tick duration and tick-start gap. A result with zero failures is meaningful only for the configuration and duration tested. Copy the diagnostic files to a local run folder before rotation removes the relevant interval.

To turn tracing off, close the instrumented browser tab or reopen the HMI without the query parameter. For a subsequent authorized controller run, clear the MATLAB flag with `setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS','')` and use the normal restart procedure for both MATLAB and Python. Previously recorded traces remain on disk.

If the original startup-corrected archive is available separately, to roll back, stop and disarm the current run as above. Keep the current folder and its runtime logs for evidence. Extract `UnitOps_4Stations_PersistentLogging_STARTUP_FIX_Master200 (1).zip` to a separate folder and verify that MATLAB's current folder is the extracted package before using its launcher. That archive contains the original heartbeat writer and can reproduce the overwrite race.
