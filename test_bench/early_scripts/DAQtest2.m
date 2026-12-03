

clear; clc;

ipAddress     = '10.0.0.1';
tcpPort       = 502;
inputChannel  = 0;        % 0..5; change to the channel wired to transmitter
samplePeriod  = 1.0;      % seconds between reads
duration      = 120;      % seconds to log

convertToCelsius = false;
transmitterLowC  = 0;      % Example: 4 mA corresponds to 0 C
transmitterHighC = 100;    % Example: 20 mA corresponds to 100 C
rawAtLowSignal   = NaN;    % MEASURE/VERIFY raw code at transmitter low output
rawAtHighSignal  = NaN;    % MEASURE/VERIFY raw code at transmitter high output


assert(inputChannel >= 0 && inputChannel <= 5 && inputChannel == fix(inputChannel), ...
    'inputChannel must be an integer from 0 through 5');
assert(samplePeriod > 0 && duration > 0, ...
    'samplePeriod and duration must be positive');
if convertToCelsius
    assert(isfinite(rawAtLowSignal) && isfinite(rawAtHighSignal) && ...
           rawAtHighSignal ~= rawAtLowSignal, ...
           'Temperature conversion needs verified, different raw endpoint codes.');
end

aiRegister = inputChannel + 1;      % AI0=40001 -> MATLAB address 1
statusRegister = inputChannel + 21; % AI0=40021 -> MATLAB address 21
nMax = ceil(duration / samplePeriod) + 1;


fprintf('Connecting to ADAM-6024 at %s:%d ...\n', ipAddress, tcpPort);
adam = modbus('tcpip', ipAddress, tcpPort);
fprintf('Connected. Monitoring AI%d (raw + status).\n', inputChannel);


elapsed_s = nan(nMax,1);
raw16 = nan(nMax,1);
statusCode = nan(nMax,1);
timestamps = NaT(nMax,1);
tempC = nan(nMax,1);

fig = figure('Name', sprintf('ADAM-6024 AI%d - Input Check', inputChannel));
h = animatedline('LineWidth',1.5);
if convertToCelsius
    ylabel('Estimated Temperature (deg C)');
else
    ylabel('Raw Modbus register value (0..65535)');
end
xlabel('Elapsed time (s)');
title(sprintf('ADAM-6024 AI%d: live signal monitor', inputChannel));
grid on;

fprintf('\nStatus code legend: 0=normal, 1=over-high, 2=over-low, 3=calibration error.\n');
fprintf('A normal code does NOT identify or prove the presence of a sensor.\n');
fprintf('Gently warm/cool the sensor within its specified safe range,\n');
fprintf('and watch for a repeatable signal change.\n\n');

startClock = tic;
k = 0;
try
    while toc(startClock) <= duration && isgraphics(fig) && k < nMax
        k = k + 1;
        timestamps(k) = datetime('now');
        elapsed_s(k) = toc(startClock);

        % Read ONLY: never writes outputs or other settings.
        raw16(k) = double(read(adam,'holdingregs',aiRegister,1,'uint16'));
        statusCode(k) = double(read(adam,'holdingregs',statusRegister,1,'uint16'));

        if convertToCelsius && statusCode(k) == 0
            fraction = (raw16(k) - rawAtLowSignal) / ...
                       (rawAtHighSignal - rawAtLowSignal);
            tempC(k) = transmitterLowC + ...
                      fraction * (transmitterHighC - transmitterLowC);
            plotValue = tempC(k);
            fprintf('t=%6.1fs  AI%d raw=%5.0f  status=%d  T=%8.3f C\n', ...
                    elapsed_s(k),inputChannel,raw16(k),statusCode(k),tempC(k));
        else
            plotValue = raw16(k);
            fprintf('t=%6.1fs  AI%d raw=%5.0f  status=%d\n', ...
                    elapsed_s(k),inputChannel,raw16(k),statusCode(k));
        end
        % A failed status does not represent a trustworthy measurement.
        if statusCode(k) ~= 0 && convertToCelsius
            plotValue = NaN;
        end
        addpoints(h,elapsed_s(k),plotValue);
        drawnow limitrate;
        pause(max(0, samplePeriod - 0.01));
    end
catch ME
    warning('Acquisition stopped: %s', ME.message);
end

clear adam;
if k > 0
    dataTable = table(timestamps(1:k), elapsed_s(1:k), raw16(1:k), ...
        statusCode(1:k), tempC(1:k), ...
        'VariableNames', {'Timestamp','ElapsedSeconds','RawAI','StatusCode','TemperatureC'});
    filename = ['ADAM6024_AI' num2str(inputChannel) '_' ...
                datestr(now,'yyyymmdd_HHMMSS') '.csv'];
    writetable(dataTable,filename);
    fprintf('\nSaved %d samples to %s\n', k, filename);
else
    fprintf('No readings collected.\n');
end

