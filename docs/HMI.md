# Current HMI and instructor console

**Source baseline:** latest supplied MATLAB master and R.O.M.E. browser source (received December 3, 2026). The browser header is **URI Unit Operations Lab — R.O.M.E. — Real-Time Operations and Modeling Environment**; the desktop title is **UnitOps | MATLAB Master | ADAM-6024 + ADAM-6050**.

## 1. Student login and navigation

![Station sign-in](../assets/student-login.png)



Select Station 1–4, enter the instructor-issued six-digit station code, then select **Open station**. MATLAB and Python run on the central Windows PC; the student needs only a browser on the wired lab LAN. The System status panel shows `MATLAB online`, `MATLAB offline / stale`, `Waiting for MATLAB` or `Disconnected` as applicable. The station bar has a mode indicator and **Sign out**. Displayed values must not be treated as current when communication is stale.

The left workspace shows the vessel mimic, probe PV, heater request, signal-flow strip, applied setpoint, calculated duty and SSR state. The right column has Control and System status panels. Below are Temperature trend, PID response, Acquisition & messages and (in Digital Twin and Tuning) model settings. The water level and valves are illustrative, not measured or actuated. On narrower browser windows the layout reflows. The tabs do not create independent parameter sets or stop the other mode automatically.

## 2. Digital Twin

![Digital Twin](../assets/student-simulation.png)



| Panel | Actual controls |
|---|---|
| PID settings | Temperature setpoint (35 °C initially), Kp (2), Ki (0.015), Kd (0); **Apply PID settings** |
| Digital twin model | Heater gain (70 °C/full power), thermal time constant (100 s), dead time (5 s), SSR PWM window (20 s); **Apply model** |
| Digital twin | **Start simulation**, **Pause**, **Reset**, **Toggle cooling disturbance** |
| Export | **Export digital twin CSV** |

The model's initial temperature is 21 °C. Cooling toggles the target equilibrium by −12 °C. Start opens a new simulation file when none is active; Pause keeps the file open and Resume continues the same run. Reset clears the simulation history and closes the active simulation record after a final sample. The PWM window is a shared physical-output setting, not the simulation dead time. Simulation does not use the instructor's physical trip as a setpoint limit.

## 3. Live Experiment

![Live Experiment](../assets/student-live.png)



The PID panel remains; the model panel is hidden. The Control panel provides **Start PID** and **Stop PID / DO OFF**, and shows the hardware arm status plus the station's instructor-configured software trip. Live Start is disabled when MATLAB is not online, the input is invalid, the setpoint is outside the permitted span, or live PID is already running. MATLAB additionally checks measured temperature against the trip before accepting the command.

Live PID can calculate demand while disarmed; the student cannot arm the physical output. Only instructor arming permits the station's SSR logic requests. A new accepted Live Start opens a new persistent CSV. The student STOP requests the assigned output OFF and closes that run after a final sample. A fault or lost heartbeat may stop heating while cooldown recording continues. The link reads **Export live experiment CSV**.

## 4. ZN / IMC Tuning

![Tuning](../assets/student-tuning.png)



The PID settings and digital twin model panels stay visible. The **Tuning method** menu offers Ziegler–Nichols PI, Ziegler–Nichols PID, Conservative IMC PI, Manual PID (keep gains), and Fuzzy PID supervisor (3x3 Sugeno rules). **Calculate & apply gains** writes the recommendation to the shared base gains, or selects the fuzzy mode. Tuning uses the last applied model parameters and is not automatic plant identification. The tuning tab displays the Digital Twin process/PID data and exports the simulation CSV; there is no separate tuning export. See [Tuning methods](TUNING.md).

## 5. Results, chart semantics and exports

| Display | Interpretation |
|---|---|
| Probe PV | Digital twin in Simulation/Tuning; WIKA measurement in Live |
| Applied setpoint | Shared station target |
| PID output | Calculated simulation or live demand (%) |
| ADAM-6050 output logic | ON/OFF or unavailable, readback only; not measured heater power |
| Temperature and setpoint chart | Simulated temperature, measured temperature and setpoint together in all tabs |
| PID response chart | Duty, P and I in Simulation/Tuning; duty, P, I and D in Live |
| Real-time acquisition | AI channel, input validity, transmitter current, controller mode, live/twin running state, diagnostics/calibration note |

The browser polls approximately every 1.2 seconds, and draws the last **250 samples** of the MATLAB 400-row rolling history; the horizontal axis is sample order, not exact elapsed time. The D legend and derivative trace are visible only in Live Experiment; the persistent simulation CSV still records it. Use the CSV for elapsed time, complete runs and detailed event analysis. The newest run of the selected mode is downloadable; older runs remain on the master. See [Data exports](DATA_EXPORTS.md).

Current numeric readings and status indicators are withheld when the controller is not online; previous trend samples may remain visible and are labeled **Last available samples**. The simulation heater graphic denotes model demand, while Live denotes the software DO request; SSR readback is separate. Neither proves physical power. All four screenshots use synthetic data from the offline demo.

## 6. MATLAB instructor console

The current `makeUI()` creates a 1100 × 800 `uifigure` using a six-row grid. This is a source-derived layout description, **not a screenshot**.

| Row | Content |
|---|---|
| 1 | Unit Operations \| Four-Station MATLAB Controller |
| 2 | ADAM-6024 diagnostic status, ADAM-6050 online state and four physical arm flags |
| 3 | Student URL, analog module IP, digital module IP |
| 4 | Four-row station status table |
| 5 | Four station columns, each with hardware arming and trip edit; four global buttons below |
| 6 | AI/DO/coil mapping for stations 1–4 |

The status table columns are `Station`, `Input`, `Output`, `Temp (C)`, `Setpoint`, `Simulation`, `Live PID`, `SSR demand`, and `Status`. The SSR demand column is requested digital ON/OFF state (not duty percentage or independently measured heater power); Status shows the station fault text.

The station controls are **Arm Station 1 hardware** through **Arm Station 4 hardware** (all unchecked on startup), and **S1 trip (C)** through **S4 trip (C)** (initially 60 °C). Arming changes stop the corresponding live PID first. Changing a trip also stops that station's live PID and requests OFF. The editable trip is limited by the channel's configured temperature span; the default 0–150 °C span is provisional.

| Bottom command | Implemented action |
|---|---|
| STOP ALL / DO0-DO3 OFF | Stops simulation and live PID across all stations, disarms hardware, requests all four outputs OFF and closes active experiment records |
| Open station access codes | Opens the local instructor text file, or displays an alert if unavailable |
| STOP + Disarm all stations | Calls the same `stopAll()` method as the first button |
| Reconnect digital module | Stops all live PID runs, resets the digital connection and attempts reconnect with DO0–DO3 OFF; does not itself clear every arm checkbox |

The bottom grid has explicit row heights of 46, 46 and 64 pixels with reduced padding/spacing, within a 194-pixel parent row, to avoid the earlier clipped buttons. This is the current layout, not a new rendering of an older UI.

**Safety boundary:** These controls request software actions only. They do not disconnect mains or prove that a heater is de-energized. Use independent protective hardware and complete [commissioning](COMMISSIONING.md) before physical operation.
