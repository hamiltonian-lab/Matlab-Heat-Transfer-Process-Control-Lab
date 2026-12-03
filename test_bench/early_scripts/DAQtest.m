
clc;
clear;

% ADAM-6024 Ethernet connection
adam = modbus('tcpip','10.0.0.1',502);

disp('Connected to ADAM-6024 successfully!');

% Read six analog input registers
data = read(adam,'holdingregs',1,6,'uint16');

disp('Analog input register values:');
disp(data);

% Disconnect
clear adam;
