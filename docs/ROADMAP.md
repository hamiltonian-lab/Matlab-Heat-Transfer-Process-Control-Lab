# Known limitations and future improvements

The current software is an educational prototype, not a validated multi-loop industrial controller.

## Software and measurement

- **PWM resolution:** the ~1 s MATLAB timer can skip short ON intervals, especially at low duties (e.g., 8% of 20 s = 1.6 s). Evaluate real-time output scheduling and independent measurements.
- **Separate settings:** simulation and live PID setpoint/gains are shared per station. Introduce independent profiles and explicit transfer/approval before live use.
- **Data capture:** persistent per-run CSVs, UTC timestamps and state flags are implemented; add explicit experiment metadata, calibration provenance, structured run IDs and stronger storage-failure handling. The 400-row buffer remains for recent charts and legacy exports.
- **Network configuration:** move hardcoded IP addresses into a user-supplied, noncommitted local configuration file.
- **Security:** replace six-digit HTTP-only logins with institution-approved authentication and transport if broader network deployment is ever desired.
- **Control improvements:** test actuator saturation, anti-windup, derivative filtering, disturbances, model mismatch and communication faults under structured software tests.
- **Identification:** fit gain, time constant, and dead time from measured step responses rather than relying on nominal defaults.
- **Documentation:** add a verified electrical schematic and commissioning test report only after qualified review.

## Interface limitations

- The two instructor STOP buttons currently call the same `stopAll()` implementation.
- Simulation/Tuning plots show duty, P and I but not D; D is present in the persistent simulation CSV. The plot x-axis is recent sample order rather than real elapsed time.
- Add a real instructor-console screenshot and measured experiment examples only after obtaining and reviewing them from the running lab.

## Validation status

The included regression tests cover Python heartbeat behavior and mocked browser diagnostics; seven Python cases passed and one Windows-only case was skipped on Linux. The Node regression and short synthetic fixture smoke test passed. MATLAB regression execution remains outstanding. See [tests](../tests/README.md). Hardware timing, output wiring, thermal behavior and synchronized four-station operation require tests on the actual isolated rig. Browser screenshots and the offline demo use the latest frontend with synthetic data. The supplied diagnostic notes report November 24 isolated bench tests; their raw reports are not included; the regression test sources are included. No actual MATLAB instructor screenshot or hardware test is included.
