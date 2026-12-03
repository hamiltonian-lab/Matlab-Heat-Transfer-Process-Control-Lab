
clc;
clear;

adam = modbus('tcpip','192.168.0.20',502);

rangeCode = read(adam,'holdingregs',201,1,'uint16');
raw = read(adam,'holdingregs',1,1,'uint16');
status = read(adam,'holdingregs',21,1,'uint16');

fprintf('AI0 Range Code: %d\n',rangeCode);
fprintf('AI0 Raw: %d\n',raw);
fprintf('AI0 Status: %d\n',status);

clear adam;
