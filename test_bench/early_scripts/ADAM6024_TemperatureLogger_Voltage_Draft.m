function ADAM6024_TemperatureLogger_Voltage_Draft()
% ADAM6024_TemperatureLogger_Voltage_Draft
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
transmitterOutput = '0-10V';      % CHANGE if needed: '4-20mA' or '0-10V'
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