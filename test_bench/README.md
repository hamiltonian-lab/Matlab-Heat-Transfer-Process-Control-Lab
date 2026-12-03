# Single-station test bench

These small standalone MATLAB scripts show the progression from Modbus connectivity to temperature measurement and PID. No web server, GUI, classes, timer callbacks or multi-station framework is required. Run each separately from the MATLAB Current Folder using its filename without `.m`. MATLAB with Industrial Communication Toolbox is needed for Modbus; the simulated PID uses only base MATLAB.

| Order | Script | Purpose |
|---|---|---|
| 1 | `Bench_01_DAQ_Connection.m` | Read all six AI raw values, range codes and statuses. |
| 2 | `Bench_02_Temperature_Transmitter.m` | Read one AI and convert current to temperature. |
| 3 | `Bench_03_PID_Simulation.m` | Calculate P, I, D and duty for one virtual water-heating vessel. |
| 4 | `Bench_04_PID_Real_Sensor_ReadOnly.m` | Compute PID demand from a real temperature signal without driving any output. |
| 5 | `Bench_05_DO_Isolated_Indicator.m` | Optional DO0 readback / one-second pulse to a low-voltage indicator only. |

The first four examples never write to hardware. The fifth reads by default and requires typing `TEST` before it sends any coil writes. Do not run it with a heater connected or with the main controller running. Test the hardware watchdog and keep independent electrical isolation available. Software STOP and readback do not prove power is disconnected. The real-sensor example deliberately calculates demand without actuating the heater; an actual closed-loop heater test belongs in the commissioned main controller, not these minimal examples.

The current IP examples are `192.168.0.20` (ADAM-6024) and `192.168.0.21` (ADAM-6050), TCP 502. AI0 uses addresses 1 (raw), 21 (status), 201 (range). Station 1 uses coil 17. Verify the transmitter type, current-mode jumper, range code 7, actual temperature endpoints and raw calibration before interpreting readings. The 0–150 °C span is illustrative; early scripts include the alternative −50 to 150 °C span. A zero diagnostic status alone is not proof of correct calibration.

See [`early_scripts/`](early_scripts/) for the supplied original commissioning scripts, including the more elaborate historical loggers and plots. The scripts in this directory are newly written examples, not recovered historical files. No MATLAB or hardware execution was performed for this packaging revision.
