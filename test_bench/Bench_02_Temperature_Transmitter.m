%% 02 - Read one 4-20 mA transmitter; command window only.
clear; clc;
ip = '192.168.0.20';
channel = 0;                  % AI0; use 3 for the WIKA AI3 connection.
Tmin = 0; Tmax = 150;         % EXAMPLE ONLY: verify the programmed span.
% Provisional raw endpoints: verify using a known loop current/calibrator.
raw4mA = 0; raw20mA = 65535;
a = modbus('tcpip',ip,502);
assert(read(a,'holdingregs',201+channel,1,'uint16') == 7, ...
    'Configure this AI for 4-20 mA and verify its physical jumper.');
for k = 1:20
    raw = double(read(a,'holdingregs',1+channel,1,'uint16'));
    status = double(read(a,'holdingregs',21+channel,1,'uint16'));
    fraction = (raw-raw4mA)/(raw20mA-raw4mA);
    if status == 0 && fraction >= 0 && fraction <= 1
        mA = 4 + 16*fraction;
        T = Tmin + (Tmax-Tmin)*fraction;
        fprintf('%2d | raw %5.0f | %.3f mA | %.2f C\n',k,raw,mA,T);
    else
        fprintf('%2d | invalid reading (status %d)\n',k,status);
    end
    pause(1);
end
clear a;
