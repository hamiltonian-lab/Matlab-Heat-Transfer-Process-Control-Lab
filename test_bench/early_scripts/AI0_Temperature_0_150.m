
clc;
clear;

adam = modbus('tcpip','10.0.0.1',502);

% Temperature transmitter calibration
Tmin = 0;
Tmax = 150;

% Verify input configuration
rangeCode = read(adam,'holdingregs',201,1,'uint16');
assert(rangeCode == 7, 'AI0 must be set to 4-20 mA');

for k = 1:20

    raw = double(read(adam,'holdingregs',1,1,'uint16'));
    status = double(read(adam,'holdingregs',21,1,'uint16'));

    if status == 0
        % Provisional linear conversion
        current_mA = 4 + raw/65535*16;
        temperature_C = Tmin + raw/65535*(Tmax-Tmin);

        fprintf('Current: %.3f mA | Temperature: %.2f C\n', ...
            current_mA,temperature_C);
    else
        fprintf('Invalid input: status %d\n',status);
    end

    pause(1);
end

clear adam;
