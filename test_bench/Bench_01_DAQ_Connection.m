%% 01 - Read the ADAM-6024 analog inputs (no output commands).
clear; clc;
ip = '192.168.0.20';  % Change to the actual module IP.
a = modbus('tcpip',ip,502);
% MATLAB addresses 1..6 correspond to AI0..AI5; 21..26 are status.
raw = double(read(a,'holdingregs',1,6,'uint16'));
status = double(read(a,'holdingregs',21,6,'uint16'));
range = double(read(a,'holdingregs',201,6,'uint16'));
disp(table((0:5)',raw(:),status(:),range(:), ...
    'VariableNames',{'AI','Raw','Status','RangeCode'}));
clear a;
