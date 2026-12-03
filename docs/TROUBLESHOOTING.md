# Troubleshooting

| Symptom | First check | Common cause |
|---|---|---|
| Student web page unavailable | `http://MASTER_IP:8088/api/health` on master | Wrong/busy server bind IP, bridge not running, firewall TCP/8088, wrong Ethernet LAN |
| `MATLAB offline / stale` | Is `runtime/stationN.json` updating? Compare UTC epoch to current time | Old Python bridge using another folder, paused MATLAB timer, timestamp mismatch, callback error |
| Live Start disabled | `engine_online`, `live_ok`, `live_setpoint_ok` | Stale state, invalid analog status, live setpoint at/above instructor trip, already running |
| ADAM-6050 connected, no SSR activation | Physical arming; live PID running; DO logic and independent low-voltage test | Small PWM ON window missed by 1 s loop, miswired sink return, input current mismatch, output unarmed |
| Incorrect temperatures | ADAM AI range code, channel status, transmitter span | Software assumed 0–150 °C when transmitter has another configuration |
| Browser is reachable but commands not applied | Same runtime folder; command inbox; UTC clock | Bridge and MATLAB versions differ, too-old queued command, callback error |
| Wi-Fi internet fails with lab Ethernet plugged in | Windows routes and Ethernet default gateway | Isolated router advertising an unnecessary internet gateway |
| Station passcodes changed | Local `runtime/access_codes.json` persistence | Extracted new copy in another folder; copied app without local runtime |
| CSV contains idle data | [Data/exports notes](DATA_EXPORTS.md) | A persistent run can include pause/cooldown samples; absent or invalid latest-run pointers fall back to legacy rolling exports |
| Startup constructor error or `nosplash` warning | Confirm November 16 hotfix files and close old instances | Older constructor missing `live_file` value or obsolete launcher flag |

## Interface and logging checks

- If the bottom instructor commands are clipped, confirm the current `makeUI()` grid (194-pixel controls row, explicit 46/46/64-pixel child rows) and close old MATLAB instances before launching.
- If a plot shows only recent samples, this is expected: the browser draws 250 recent samples from the 400-row history. Use the mode-specific CSV for full run records.
- The `ZN / IMC Tuning` tab exports simulation data; use `Live Experiment` to export live data.
- The offline preview is not a live server and cannot diagnose actual DAQ connections.

## Low-risk diagnostic sequence

First, isolate heater mains. Run `Verify_Dual_ADAM` for read-only checks. Then verify Python server reachability, MATLAB timer/station JSON freshness, session state, station isolation and low-voltage DO behavior. Only a separately commissioned hardware system should proceed to powered heating.

## Intermittent heartbeat and OFF verification

The latest backend addresses the reported heartbeat overwrite race and Windows status publication sharing conflict. If a stop persists, compare the bridge and MATLAB traces rather than increasing the heartbeat threshold. An OFF failure stops and disarms the four stations and attempts an immediate digital reconnect; if OFF remains unverified, use independent physical isolation. See [Heartbeat diagnostics](HEARTBEAT_DIAGNOSTICS.md).
