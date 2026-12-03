
clc;
clear;

adam = modbus('tcpip','10.0.0.1',502);

% Check AI0 configuration
rangeCode = read(adam,'holdingregs',201,1,'uint16');
fprintf('AI0 Range Code: %d\n',rangeCode);

% Read AI0 for 10 seconds
for k = 1:10
    raw = read(adam,'holdingregs',1,1,'uint16');
    status = read(adam,'holdingregs',21,1,'uint16');

    fprintf('Sample %d | Raw: %d | Status: %d\n', ...
        k,raw,status);

    pause(1);
end

clear adam;
