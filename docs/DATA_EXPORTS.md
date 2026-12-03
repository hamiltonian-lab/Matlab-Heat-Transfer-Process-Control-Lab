# Student CSV exports

The November 12 persistent logging release records a new CSV for each new simulation record or accepted live start in `runtime/experiment_logs/`. MATLAB appends and closes the file on each sample; Python serves the authenticated station’s latest file. Earlier runs remain on the master PC. The November 16 hotfix retains this behavior.

## Export selection

| Browser view | Endpoint | Persistent file pattern |
|---|---|---|
| Simulation / tuning | `/api/export.csv?mode=simulation` | `stationN_sim_YYYYMMDD_HHMMSS_FFF.csv` |
| Live | `/api/export.csv?mode=live` | `stationN_live_YYYYMMDD_HHMMSS_FFF.csv` |

The `runtime/stationN_sim_latest.txt` and `runtime/stationN_live_latest.txt` pointers select the most recent corresponding run. A missing or invalid pointer falls back to the legacy `stationN_simulation.csv` or `stationN_live.csv` rolling export; a valid pointer whose target cannot be read returns an HTTP 404. The combined endpoint uses `stationN_history.csv`. The tuning tab has no dedicated export.

## Columns common to both persistent formats

| Column(s) | Meaning |
|---|---|
| `Sample` | Sequential row number beginning at 1 |
| `Elapsed_s`, `ElapsedExact_s` | Rounded elapsed time (minimum 1 s), and fractional elapsed time since log start |
| `TimestampLocal`, `EpochUTC_s` | Local wall-clock timestamp and UTC Unix epoch in seconds |
| `Setpoint_C`, `Kp`, `Ki`, `Kd` | Station setpoint and base PID gains |
| `Event` | Semicolon-separated events recorded during the sample |

## Simulation-specific columns

| Column(s) | Meaning |
|---|---|
| `DigitalTwin_C` | Simulated vessel temperature |
| `SimPID_Duty_pct`, `SimP_pct`, `SimI_pct`, `SimD_pct` | Simulated output demand and PID contributions |
| `HeaterGain_C`, `TimeConstant_s`, `DeadTime_s`, `CoolingDisturbance_C` | Thermal model parameters and disturbance |
| `SimulationRunning` | Simulation running flag |

## Live-specific columns

| Column(s) | Meaning |
|---|---|
| `Measured_C`, `TransmitterCurrent_mA`, `InputValid` | Measured temperature, current and validity flag |
| `LivePID_Duty_pct`, `LiveP_pct`, `LiveI_pct`, `LiveD_pct` | Live output demand and PID contributions |
| `SSR_Requested`, `SSR_Readback` | Requested digital output and logic readback; not proof of heater power |
| `InstructorArmed`, `LivePIDRunning` | Instructor arming and live PID running flags |

## Recording behavior and limitations

- MATLAB retains 400 recent history rows; the browser draws the last 250 samples. The persistent run file is not capped at 400 rows.
- The sample index counts records; elapsed time may repeat or skip seconds because the MATLAB timer is not real-time.
- Events include setting changes, start/stop, tuning, disturbance, SSR commands, input validity changes, sampling gaps and the setpoint milestone (within 0.5 °C for five valid running updates).
- A browser disconnect can stop physical control through the heartbeat interlock; the live log stays open for cooldown acquisition until an explicit stop, restart or controller shutdown. Interpret pause/cooldown samples with running and validity flags.
- Invalid input is represented by `NaN` and `InputValid=0`. A master PC outage, stopped MATLAB process or disk failure can prevent recording. This is not a power-failure-proof historian.
- Simulation and live share base PID gains and setpoint. An accepted live start creates a new file; a simulation start after reset or record closure creates a new file, while resuming a paused active simulation continues the same file. Prior logs are not overwritten. Keep generated logs and credentials out of Git.

The offline browser preview exports abbreviated synthetic data, not these persistent production schemas.

See [logging verification](../VERIFY_NEW_LOGGING.txt) for the staged checks. For publication-quality records, document calibration, run conditions, equipment IDs and data-quality review separately.
