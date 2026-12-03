function ADAM6024_TemperatureLogger()
% ADAM6024_TemperatureLogger
% Read a temperature transmitter connected to AI0 of an ADAM-6024-D.
% For MATLAB R2026b with Industrial Communication Toolbox (modbus).
%
% Read-only example: does not write to any analog/digital outputs.
%
% PREREQUISITES:
%  1) ADAM-6024-D Ethernet IP is 10.0.0.1 and Modbus TCP port 502 works.
%  2) Temperature sensor is connected via a compatible transmitter.
%     Bare RTDs/thermocouples cannot connect directly to ADAM-6024 AI.
%  3) Transmitter is scaled for -50 to +150 deg C.
%  4) Confirm transmitter OUTPUT TYPE from its datasheet/nameplate.
%  5) In Advantech I/O Module Utility, configure AI0 for the actual
%     analog range AND verify the matching physical input jumper setting.
%
% Run by entering: ADAM6024_TemperatureLogger

%% USER SETTINGS
ipAddress = '10.0.0.1';
port = 502;
channel = 0;                       % AI0 = 0, AI1 = 1, etc.
transmitterOutput = '4-20mA';      % CHANGE if needed: '4-20mA' or '0-10V'
temperatureMin_C = -50;
temperatureMax_C = 150;
samplePeriod_s = 1;
measurementDuration_s = 120;

%% CONNECT, READ CHANNEL RANGE
fprintf('Connecting to ADAM-6024 at %s:%d ...\n', ipAddress, port);
adam = modbus('tcpip', ipAddress, port);

% Manufacturer Modbus map: 40001+ch = AI raw measurement,
% 40021+ch = AI status, 40201+ch = configured AI range code.
% MATLAB's 'holdingregs' addresses below are 1-based addresses.
try
    rangeCode = double(read(adam, 'holdingregs', 201+channel, 1, 'uint16'));
catch ME
    clear adam
    error('Cannot read AI configuration register 40201: %s', ME.message);
end

switch rangeCode
    case 7      % 4-20 mA
        daqMinimum = 4;
        daqMaximum = 20;
        daqUnit = 'mA';
        rangeName = '4-20 mA';
    case 13     % 0-20 mA
        daqMinimum = 0;
        daqMaximum = 20;
        daqUnit = 'mA';
        rangeName = '0-20 mA';
    case 8      % +/-10 V
        daqMinimum = -10;
        daqMaximum = 10;
        daqUnit = 'V';
        rangeName = '+/-10 V';
    otherwise
        clear adam
        error(['Unknown AI%d input range code %d (register 40201). ' ...
               'Verify AI configuration in Advantech utility.'], channel, rangeCode);
end

switch transmitterOutput
    case '4-20mA'
        transmitterMinimum = 4;
        transmitterMaximum = 20;
        transmitterUnit = 'mA';
    case '0-10V'
        transmitterMinimum = 0;
        transmitterMaximum = 10;
        transmitterUnit = 'V';
    otherwise
        clear adam
        error('Select transmitterOutput = ''4-20mA'' or ''0-10V''.');
end

if ~strcmp(daqUnit, transmitterUnit)
    clear adam
    error(['Mismatch: ADAM AI%d is configured for %s, but you selected ' ...
           'transmitter output %s. Check the transmitter and DAQ jumper.'], ...
           channel, rangeName, transmitterOutput);
end

fprintf('Connected. AI%d configured for %s (range code %d).\n', ...
        channel, rangeName, rangeCode);
fprintf('ASSUMED transmitter: %s = %.1f to %.1f deg C.\n', ...
        transmitterOutput, temperatureMin_C, temperatureMax_C);
fprintf('Confirm these settings against the transmitter label.\n');
if rangeCode == 13 && strcmp(transmitterOutput, '4-20mA')
    warning('AI is set to 0-20 mA. 4-20 mA will work, but 4-20 mA range is preferable.');
end

%% DISPLAY AND STORAGE
sampleCount = floor(measurementDuration_s/samplePeriod_s) + 1;
DateTime = NaT(sampleCount, 1);
Elapsed_s = NaN(sampleCount, 1);
RawCount = NaN(sampleCount, 1);
InputSignal = NaN(sampleCount, 1);
Temperature_C = NaN(sampleCount, 1);
StatusCode = NaN(sampleCount, 1);
ValidReading = false(sampleCount, 1);

figure('Name', 'ADAM-6024 | AI0 Temperature', 'NumberTitle','off');
ax = axes;
trace = animatedline('LineWidth', 1.5);
grid(ax, 'on');
xlabel(ax, 'Time (s)');
ylabel(ax, 'Temperature (deg C)');
title(ax, sprintf('ADAM-6024 AI%d | temperature',channel));
ylim(ax, [temperatureMin_C-10, temperatureMax_C+10]);

clockStart = tic;
lastSample = 0;
for k = 1:sampleCount
    % Try to maintain approximately samplePeriod_s between reads.
    pause(max(0, (k-1)*samplePeriod_s - toc(clockStart)));

    if ~ishandle(ax)
        fprintf('Plot closed by user. Saving collected data.\n');
        break
    end

    try
        raw = double(read(adam, 'holdingregs', 1+channel, 1, 'uint16'));
        status = double(read(adam, 'holdingregs', 21+channel, 1, 'uint16'));
    catch ME
        warning('Acquisition stopped on sample %d: %s', k, ME.message);
        break
    end

    time_s = toc(clockStart);
    % Advantech analog raw values map from 0 to 65535 across AI range.
    physicalInput = daqMinimum + raw/65535*(daqMaximum-daqMinimum);
    temperature = temperatureMin_C + ...
        (physicalInput-transmitterMinimum)/(transmitterMaximum-transmitterMinimum) ...
        * (temperatureMax_C-temperatureMin_C);

    % Fail closed for readings outside the expected output range or if the
    % ADAM reports a nonzero status (over/under-range, etc.).
    inExpectedSpan = physicalInput >= transmitterMinimum && ...
                     physicalInput <= transmitterMaximum;
    healthy = (status == 0) && inExpectedSpan;
    if ~healthy
        temperature = NaN;
    end

    DateTime(k) = datetime('now');
    Elapsed_s(k) = time_s;
    RawCount(k) = raw;
    InputSignal(k) = physicalInput;
    Temperature_C(k) = temperature;
    StatusCode(k) = status;
    ValidReading(k) = healthy;
    lastSample = k;

    if healthy
        addpoints(trace, time_s, temperature);
        fprintf('t=%6.1fs | raw=%5.0f | %7.3f %s | %8.2f deg C | status=0\n', ...
            time_s, raw, physicalInput, daqUnit, temperature);
    else
        addpoints(trace, time_s, NaN);
        fprintf('t=%6.1fs | raw=%5.0f | %7.3f %s | INVALID | status=%d\n', ...
            time_s, raw, physicalInput, daqUnit, status);
    end
    drawnow limitrate
end

%% EXPORT
if lastSample == 0
    fprintf('No samples acquired.\n');
else
    if strcmp(daqUnit, 'mA')
        Input_mA = InputSignal(1:lastSample);
        results = table(DateTime(1:lastSample), Elapsed_s(1:lastSample), ...
            RawCount(1:lastSample), Input_mA, Temperature_C(1:lastSample), ...
            StatusCode(1:lastSample), ValidReading(1:lastSample), ...
            'VariableNames', {'Timestamp','Elapsed_s','RawCount', ...
            'Input_mA','Temperature_C','AI_Status','ValidReading'});
    else
        Input_V = InputSignal(1:lastSample);
        results = table(DateTime(1:lastSample), Elapsed_s(1:lastSample), ...
            RawCount(1:lastSample), Input_V, Temperature_C(1:lastSample), ...
            StatusCode(1:lastSample), ValidReading(1:lastSample), ...
            'VariableNames', {'Timestamp','Elapsed_s','RawCount', ...
            'Input_V','Temperature_C','AI_Status','ValidReading'});
    end

    basename = ['ADAM6024_AI' num2str(channel) '_' datestr(now,'yyyymmdd_HHMMSS')];
    writetable(results, [basename '.csv']);
    save([basename '.mat'], 'results', 'rangeCode', 'transmitterOutput', ...
        'temperatureMin_C', 'temperatureMax_C');
    fprintf('\nSaved %d samples to %s.csv and %s.mat\n', ...
        lastSample, basename, basename);
end
clear adam
end
