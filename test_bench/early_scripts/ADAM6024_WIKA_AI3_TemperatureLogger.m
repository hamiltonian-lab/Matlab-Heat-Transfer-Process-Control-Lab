function ADAM6024_WIKA_AI3_TemperatureLogger()
% ADAM6024_WIKA_AI3_TemperatureLogger
% Read and log a WIKA TR21 *transmitter-equipped* 4-20 mA thermometer on AI3.
% ADAM-6024-D on 10.0.0.1, Modbus TCP port 502, MATLAB R2026b.
%
% IMPORTANT:
% 1) WIKA TR21 must be the 4-20 mA version and wired in a powered SERIES
%    current loop. Passive Pt100/Pt1000 versions cannot connect directly.
% 2) AI3 hardware jumper must be in CURRENT mode and Advantech I/O Module
%    Utility must configure AI3 to 4-20 mA (range code 7).
% 3) Configured transmitter span for this experiment is -50 to +150 deg C.
%    Confirm that these are the programmed limits shown on the WIKA label.
% 4) Raw-count scaling below assumes 0..65535 represents the configured
%    4..20 mA input span. VERIFY against the Advantech utility's engineering
%    units or a known loop-calibrator point before using data for control.
% 5) This is READ-ONLY. No outputs or PID commands are written.

%% USER SETTINGS
ipAddress = '192.168.0.20';
port = 502;
channel = 3;                 % AI3, fourth physical analog-input channel
Tmin_C = -50;                % WIKA transmitter lower configured limit (deg C)
Tmax_C = 150;                % WIKA transmitter upper configured limit (deg C)
samplePeriod_s = 1;         % Nominal sample interval
duration_s = 120;            % Two-minute initial data-logging run

%% VALIDATE AND CONNECT
assert(Tmax_C > Tmin_C, 'Temperature upper limit must exceed lower limit.');
assert(samplePeriod_s > 0 && duration_s > 0, 'Timing settings must be positive.');

fprintf('Connecting to ADAM-6024 at %s:%d (AI%d)...\n', ipAddress, port, channel);
adam = modbus('tcpip', ipAddress, port);

try
    % ADAM register mapping:
    % 40004 = AI3 raw reading       -> MATLAB holding register 4
    % 40024 = AI3 diagnostic status -> MATLAB holding register 24
    % 40204 = AI3 range code        -> MATLAB holding register 204
    rangeCode = double(read(adam, 'holdingregs', 201+channel, 1, 'uint16'));
    fprintf('AI%d input range code = %d\n', channel, rangeCode);
    if rangeCode ~= 7
        error(['AI%d is not set for 4-20 mA (expected code 7). ' ...
               'Set the matching software range AND hardware jumper.'], channel);
    end

    % Reserve room for samples (results use actual timestamps, not assumed timing).
    maxSamples = floor(duration_s/samplePeriod_s) + 2;
    timestamps = NaT(maxSamples,1);
    elapsed_s = nan(maxSamples,1);
    rawCounts = nan(maxSamples,1);
    statusCodes = nan(maxSamples,1);
    currents_mA = nan(maxSamples,1);
    temperatures_C = nan(maxSamples,1);

    % Live plot; invalid samples are NaN, leaving a gap instead of a false reading.
    f = figure('Name','ADAM-6024 WIKA TR21 — AI3 Temperature','NumberTitle','off');
    plotHandle = plot(nan,nan,'-o','MarkerSize',3);
    grid on;
    xlabel('Elapsed time (s)');
    ylabel('Measured temperature (deg C)');
    title('WIKA TR21, AI3, 4-20 mA (read only)');
    xlim([0 duration_s]);

    startClock = tic;
    n = 0;
    while n < maxSamples && toc(startClock) <= duration_s
        if ~isgraphics(f)
            fprintf('Figure closed by user; stopping acquisition.\n');
            break;
        end

        n = n + 1;
        timestamps(n) = datetime('now');
        elapsed_s(n) = toc(startClock);
        rawCounts(n) = double(read(adam, 'holdingregs', 1+channel, 1, 'uint16'));
        statusCodes(n) = double(read(adam, 'holdingregs', 21+channel, 1, 'uint16'));

        if statusCodes(n) == 0
            % Assumed normal encoding: 4 mA = 0 counts, 20 mA = 65535 counts.
            currents_mA(n) = 4 + 16 * rawCounts(n) / 65535;
            temperatures_C(n) = Tmin_C + ...
                (currents_mA(n) - 4)/16 * (Tmax_C - Tmin_C);
            fprintf('%6.1f s | raw %5.0f | %6.3f mA | %7.2f C | status %d\n', ...
                elapsed_s(n), rawCounts(n), currents_mA(n), ...
                temperatures_C(n), statusCodes(n));
        else
            % Don't convert fault values to plausible-looking temperatures.
            fprintf('%6.1f s | raw %5.0f | INVALID | status %d\n', ...
                elapsed_s(n), rawCounts(n), statusCodes(n));
        end

        if isgraphics(plotHandle)
            set(plotHandle, 'XData', elapsed_s(1:n), ...
                            'YData', temperatures_C(1:n));
            drawnow limitrate;
        end

        % Approximate 1 Hz on a non-real-time Windows/MATLAB environment.
        nextTime = n * samplePeriod_s;
        pause(max(0, nextTime - toc(startClock)));
    end

    %% EXPORT
    measurements = table(timestamps(1:n), elapsed_s(1:n), ...
        rawCounts(1:n), statusCodes(1:n), currents_mA(1:n), ...
        temperatures_C(1:n), ...
        'VariableNames', {'Timestamp','Elapsed_s','Raw','Status', ...
                          'Current_mA','Temperature_C'});
    fileBase = ['WIKA_AI3_' datestr(now,'yyyymmdd_HHMMSS')];
    writetable(measurements, [fileBase '.csv']);
    save([fileBase '.mat'], 'measurements', 'Tmin_C', 'Tmax_C', ...
         'samplePeriod_s', 'ipAddress', 'channel');
    fprintf('\nSaved %d samples to %s.csv and %s.mat\n', ...
        n, fileBase, fileBase);
    if any(statusCodes(1:n) ~= 0)
        warning('One or more samples had nonzero ADAM diagnostic status.');
    end

catch ME
    clear adam;
    rethrow(ME);
end

clear adam;
end
