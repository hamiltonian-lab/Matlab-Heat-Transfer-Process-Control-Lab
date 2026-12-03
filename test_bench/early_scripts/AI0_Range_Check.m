
clc;
clear;

% Connect to ADAM
adam = modbus('tcpip','10.0.0.1',502);

% Read AI0 configuration
rangeCode = read(adam,'holdingregs',201,1,'uint16');

fprintf('AI0 Range Code: %d\n', rangeCode);

if rangeCode == 7
    disp('AI0 is configured for 4-20 mA');
else
    disp('AI0 is NOT configured for 4-20 mA');
end

% Close connection
clear adam;
