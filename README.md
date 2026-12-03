# Four-Station Heat Transfer Process Control Laboratory

**MATLAB PID control · digital twin · Modbus TCP · industrial DAQ · engineering education**

An experimental teaching platform that connects **four separately authenticated student browser stations** to a central MATLAB controller. Students explore a first-order thermal digital twin, compare PI/PID tuning strategies, monitor temperature measurements from analog transmitters, and after qualified commissioning run closed-loop heating experiments using industrial I/O.

> [!IMPORTANT]
> **Prototype / educational software - not a safety-rated industrial controller.** Independent hardware overtemperature protection, appropriate electrical disconnects, and a qualified review are essential. See [Safety and security](SECURITY.md) and [Commissioning](docs/COMMISSIONING.md).

## R.O.M.E. — Real-Time Operations and Modeling Environment

The current student HMI uses a process mimic with a water vessel, temperature probe, immersion heater and inlet/outlet paths. The schematic water level and valve symbols are illustrative, not live instruments. The browser separates process temperature, applied setpoint, calculated duty, heater request, and digital logic readback. A separate MATLAB console retains physical arming and instructor supervision.

### Student browser HMI

| Digital Twin | Live Experiment |
|:--:|:--:|
| ![Digital Twin](assets/student-simulation.png) | ![Live Experiment](assets/student-live.png) |
| **ZN / IMC Tuning** | **Station sign-in** |
| ![Tuning](assets/student-tuning.png) | ![Sign-in](assets/student-login.png) |

Screenshots are rendered using the actual current browser files with synthetic data. [Offline browser preview](demo/offline-browser-preview.html) — download and open locally; demo code `123456`. No physical equipment or MATLAB is connected. See the [HMI guide](docs/HMI.md) for status, chart and control semantics.

### MATLAB instructor console

The `Unit Operations | Four-Station MATLAB Controller` window is a separate 1100 × 800 MATLAB figure. It presents module status and the student URL, a nine-column four-station status table, four hardware-arm checkboxes, four editable software temperature trips, and a bottom row of four commands:

| STOP ALL / DO0-DO3 OFF | Open station access codes | STOP + Disarm all stations | Reconnect digital module |
|:--|:--|:--|:--|
| Stop all runs and request outputs OFF | Open locally generated six-digit codes | Same stop/disarm action as the first button | Stop live PID and reconnect digital I/O |

See [HMI and instructor console](docs/HMI.md) for the exact controls, data fields, and behavior. No MATLAB screenshot is supplied because the desktop GUI was not run for this documentation revision.

## Experimental process and benchtop setup

| Simplified process schematic | Current laboratory apparatus |
|:--:|:--:|
| <img src="assets/process-schematic.png" alt="Simplified water-heating vessel schematic showing inlet and outlet, immersion heater, and temperature probe" width="430"> | <img src="assets/benchtop-experimental-setup.jpg" alt="Actual benchtop water-heating apparatus with heating rod, temperature probe, inlet/outlet tubing, mixing, and overflow tray" width="315"> |

**Process description.** The teaching experiment heats a measured volume of water in a mixed vessel using an immersion heating rod. A temperature probe monitors the water temperature while the controller adjusts heater ON/OFF time (SSR duty cycle) to approach a selected temperature setpoint. Water inlet/outlet connections and a secondary container are included in the physical setup. The diagram is a simplified process illustration, not an as-built piping or electrical drawing.

## Architecture

```mermaid
flowchart LR
    subgraph STUDENTS[Four student browsers]
      B1[Station 1]
      B2[Station 2]
      B3[Station 3]
      B4[Station 4]
    end
    subgraph MASTER[Windows master PC]
      WEB[Python standard-library HTTP bridge]
      MAT[MATLAB master + PID + FOPDT]
      WEB <-->|Local JSON state / command queue| MAT
    end
    B1 & B2 & B3 & B4 <-->|Lab LAN / HTTP :8088| WEB
    MAT --> LOG[Persistent experiment CSVs]
    MAT <-->|Modbus TCP| AI[ADAM-6024\nAI0–AI3]
    MAT <-->|Modbus TCP| DO[ADAM-6050\nDO0–DO3]
    TX[Four 4–20 mA temperature transmitters] --> AI
    DO --> LV[Four SSR control inputs\nlow voltage]
    LV -.-> HEAT[Heater circuits\nseparate protective design required]
```

**Separation of responsibilities:** The Python bridge serves the web GUI, authenticates station sessions, and queues commands; MATLAB alone performs Modbus reads/writes, simulation, PID calculations, and instructor control. Students need only a browser. The master PC and both ADAM modules connect to the lab router; its remaining LAN port connects to the Ethernet switch serving the four student PCs. All student connections are wired Ethernet.

## Features

- **4 stations:** AI0/DO0 through AI3/DO3, individually authenticated and instructor-armed.
- **FOPDT digital twin:** heater gain, thermal time constant, dead time, and a configurable cooling disturbance.
- **P / PI / PID:** proportional, integral and derivative actions, 0–100% duty, time-proportioned SSR commands.
- **Tuning comparison:** Ziegler–Nichols PI/PID, conservative IMC PI, manual PID, rule-based fuzzy gain scheduling.
- **Live measurements:** four 4–20 mA analog channels (temperature span must be verified).
- **Persistent experiment logging:** separate simulation/live CSVs on the master PC, with sample indices, actual timestamps, PID contributions, settings and event annotations. Browser downloads select the latest run of the corresponding mode (tuning uses the simulation export).
- **Heartbeat reliability:** per-station atomic heartbeat writes, Windows delete-sharing status reads, and optional local diagnostics. Failed OFF verification triggers an immediate reconnection attempt; this is logical readback, not electrical isolation.
- **Instructor console:** arming, software temperature trips, digital reconnection, output OFF commands, station code viewing.

## Quick start (software)

**Master PC:** Windows + MATLAB with Modbus support (project developed against MATLAB R2026b and Industrial Communication Toolbox) + Python 3. No third-party Python packages are required. **Student PCs:** Chrome/Edge or another modern browser on the isolated lab network.

1. Configure the **master Ethernet address to `192.168.0.200`** on the dedicated lab LAN, or update all hardcoded master addresses before starting. This value is a **lab-specific example**, not an automatically detected address. Ensure there is no IP conflict.
2. Verify the intended ADAM module addresses: **ADAM-6024 `192.168.0.20`**, **ADAM-6050 `192.168.0.21`**. The actual addresses and transmitter ranges must match the code.
3. With heater mains power **isolated**, start MATLAB in the repository root and run:

   ```matlab
   Verify_Dual_ADAM           % read-only connectivity and channel test
   master = Start_UnitOps_Lab; % starts the Python bridge and instructor GUI
   ```

4. On the master PC, view station codes using **Open station access codes**. Each generated six-digit code is saved locally under `runtime/` (not tracked by Git).
5. On each student PC, visit **`http://192.168.0.200:8088`**, choose Station 1–4, and sign in using the assigned code.
6. First evaluate the **simulation** without energizing physical outputs. Live use requires separate commissioning of sensors, I/O, protections, and wiring.

Read the full [Installation & launch guide](docs/GETTING_STARTED.md) and [hardware commissioning checklist](docs/COMMISSIONING.md).

## Standalone test bench

The [test bench](test_bench/README.md) contains five small MATLAB examples covering DAQ communication, transmitter scaling, single-vessel PID simulation, PID demand from a real sensor (read-only), and an optional isolated low-voltage DO indicator test. The [early commissioning scripts](test_bench/early_scripts/README.md) preserve the eleven original supplied MATLAB examples and their historical settings. No browser or main application is required.

## Automated regression tests

The [test suite](tests/README.md) exercises heartbeat renewal, station isolation, file-replacement failures, diagnostic logging, browser polling, and logical OFF recovery using temporary files and fake clients. The [synthetic telemetry fixture](tests/run_heartbeat_fixture.py) serves the real browser and bridge without MATLAB or ADAM hardware; it is distinct from the standalone offline demo and does not simulate dynamic PID response or execute commands.

```text
python -B -m unittest discover -s tests -p test_heartbeat_diagnostics.py -v
node tests/test_browser_heartbeat_diagnostics.js
```

The December 3 packaging check passed seven Python tests (one Windows-only test skipped), the Node browser regression, and a short four-station synthetic fixture smoke test. MATLAB regression tests are included but were not executed in this environment. See [Heartbeat diagnostics](docs/HEARTBEAT_DIAGNOSTICS.md) for tracing and [Tests](tests/README.md) for the MATLAB commands.

## Station mapping

| Station | Analog input (ADAM-6024) | Digital output (ADAM-6050) | Modbus coil |
|---|---|---|---|
| 1 | AI0 | DO0 | 17 |
| 2 | AI1 | DO1 | 18 |
| 3 | AI2 | DO2 | 19 |
| 4 | AI3 | DO3 | 20 |

The mapping describes the **current source configuration**, not a verified wiring diagram.

## Model and tuning

The virtual thermal plant uses a first-order-plus-dead-time approximation:

$$
\tau \frac{dT(t)}{dt} = T_{amb} + K\frac{u(t-L)}{100} + D - T(t)
$$

- `K` is the heater gain in °C per 100% power (default **70 °C**).
- `τ` is the thermal time constant (default **100 s**); `L` is dead time (default **5 s**).
- `D` is an optional equilibrium-shifting cooling disturbance (**-12 °C** in the current implementation).
- `u` is calculated heater demand in **percent**; the *SSR PWM window* (default **20 s**) is a separate output scheduling parameter.

The controller computes PI/PID terms from **setpoint minus temperature**, with saturation and simple integral anti-windup. See [Thermal model](docs/CONTROL_MODEL.md) and [Tuning methods](docs/TUNING.md).

## Repository layout

```text
Matlab-Heat-Transfer-Process-Control-Lab/
├── README.md                    # Overview, screenshots, architecture
├── UnitOpsMaster.m              # MATLAB acquisition, control, twin, instructor GUI
├── Start_UnitOps_Lab.m          # Launch master and Python bridge
├── Verify_Dual_ADAM.m          # Read-only Modbus/I-O check
├── Launch_Lab.bat               # Optional Windows launcher
├── bridge.py                    # Python HTTP bridge and session handling
├── heartbeat_diagnostics.py     # Optional Python poll tracing
├── UnitOpsHeartbeatDiagnostics.m # Optional MATLAB tick tracing
├── readUnitOpsHeartbeat.m       # Shared heartbeat freshness check
├── www/                         # Student HTML, JavaScript, CSS
├── runtime/                     # Local generated state (ignored by Git)
├── assets/                      # Apparatus, schematic and current HMI screenshots
├── demo/                        # Standalone synthetic browser preview
├── docs/                        # Technical and teaching documentation
├── tests/                       # Hardware-free regression tests and synthetic telemetry fixture
├── test_bench/                  # Standalone and historical MATLAB examples
├── SECURITY.md                  # Access controls and safe-use scope
├── CHANGELOG.txt                # Consolidated dated version notes
└── .gitignore                   # Excludes credentials and live data
```

The original launch, wiring and verification guides are retained. The six historical revision notes are consolidated in [CHANGELOG.txt](CHANGELOG.txt).

## Documentation

| Topic | Link |
|---|---|
| Installation and operation | [Getting started](docs/GETTING_STARTED.md) |
| Student dashboard and instructor controls | [HMI guide](docs/HMI.md) |
| Control/data flow | [Architecture](docs/ARCHITECTURE.md) |
| FOPDT and discrete PID | [Control model](docs/CONTROL_MODEL.md) |
| ZN, IMC, manual and fuzzy control | [Tuning methods](docs/TUNING.md) |
| I/O, networking and ranges | [Hardware interfaces](docs/HARDWARE.md) |
| Safety checks before live testing | [Commissioning](docs/COMMISSIONING.md) |
| CSV schemas and limitations | [Data and exports](docs/DATA_EXPORTS.md) |
| Known issues, improvements | [Limitations and roadmap](docs/ROADMAP.md) |
| Troubleshooting | [Troubleshooting](docs/TROUBLESHOOTING.md) |
| Heartbeat and OFF recovery | [Heartbeat diagnostics](docs/HEARTBEAT_DIAGNOSTICS.md) |
| Regression tests and fixture | [Testing](tests/README.md) |

## Project status and scope

**Current source baseline:** latest individually supplied backend and redesigned R.O.M.E. frontend (received December 3, 2026), including the November 16 startup fix and November 24 documented heartbeat and digital OFF recovery work. Production application source is preserved apart from explanatory comments. The original regression tests are included; see [test instructions and verification results](tests/README.md). Runtime files and original private bench traces are excluded.

Some known limitations: one-second timer can miss very short PWM commands; simulation and live currently **share PID gains/setpoint**; each station retains a bounded 400-row history (browser draws the latest 250 samples) independently of persistent run files. The latest-run export may include intentional cooldown or paused measurements; use state flags and events to interpret these. No new MATLAB or hardware validation is claimed. See [Roadmap](docs/ROADMAP.md).

