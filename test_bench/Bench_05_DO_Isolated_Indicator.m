%% 05 - Optional low-voltage indicator test, NOT a heater test.
% Keep heater mains physically disconnected and the full controller closed.
% Use a suitable isolated low-voltage test indicator, not a heating load.
clear; clc;
ip = '192.168.0.21'; coil = 17; % Station 1 / DO0.
% Default is read-only. Explicit confirmation is needed for an ON pulse.
d = modbus('tcpip',ip,502);
fprintf('DO0 logic readback: %d\n',read(d,'coils',coil,1));
answer = input('Heater mains isolated, watchdog verified, indicator only? Type TEST: ','s');
if strcmp(answer,'TEST')
    try
        write(d,'coils',coil,0);
        write(d,'coils',coil,1);
        fprintf('ON logic: %d\n',read(d,'coils',coil,1));
        pause(1);
        write(d,'coils',coil,0);
        fprintf('OFF logic: %d\n',read(d,'coils',coil,1));
    catch ME
        try
            write(d,'coils',coil,0);
        catch
            warning('OFF request failed. Isolate the indicator supply.');
        end
        rethrow(ME);
    end
end
% Ctrl+C, PC or network loss may prevent an OFF command. Hardware watchdog
% and independent isolation are essential. Readback is not proof of isolation.
clear d;
