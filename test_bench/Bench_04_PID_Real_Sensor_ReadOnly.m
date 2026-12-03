%% 04 - Calculate PID demand from one actual transmitter, without switching a heater.
% Read-only commissioning: no ADAM-6050 connection, no SSR output commands.
clear; clc;
ip = '192.168.0.20'; channel = 0;
Tmin = 0; Tmax = 150; % Provisional: verify actual sensor span before use.
raw4mA = 0; raw20mA = 65535; % Verify both raw endpoints before relying on T.
SP = 35; Kp = 2; Ki = 0.015; Kd = 0; trip = 60;
assert(SP >= Tmin && SP < trip && trip <= Tmax,'Check setpoint and trip.');
a = modbus('tcpip',ip,502);
assert(read(a,'holdingregs',201+channel,1,'uint16') == 7,'Expected 4-20 mA.');
integral = 0; previousT = NaN; clock = tic;
for k = 1:60
    raw = double(read(a,'holdingregs',1+channel,1,'uint16'));
    status = double(read(a,'holdingregs',21+channel,1,'uint16'));
    fraction = (raw-raw4mA)/(raw20mA-raw4mA);
    T = Tmin + (Tmax-Tmin)*fraction;
    if status ~= 0 || fraction < 0 || fraction > 1 || T >= trip
        fprintf('Invalid input or temperature trip. Demand = 0%%; ending test.\n');
        break;
    end
    dt = max(0.01,toc(clock)); clock = tic;
    if k == 1, dt = 1; end
    e = SP-T; P = Kp*e; D = 0;
    if isfinite(previousT), D = -Kd*(T-previousT)/dt; end
    candidate = integral+e*dt;
    u = P+Ki*candidate+D;
    if ~((u>100 && e>0) || (u<0 && e<0)), integral = candidate; end
    I = Ki*integral; duty = min(100,max(0,P+I+D));
    fprintf('%2d | %.2f C | P %.2f | I %.2f | D %.2f | demand %.2f%% (not applied)\n',k,T,P,I,D,duty);
    previousT = T;
    pause(1);
end
clear a;
