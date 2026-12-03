
clc;
clear;

adam = modbus('tcpip','192.168.0.20',502);

% Check AI0 configuration
rangeCode = read(adam,'holdingregs',201,1,'uint16');
assert(rangeCode == 7, 'AI0 must be 4-20 mA');

for k = 1:20

    raw = double(read(adam,'holdingregs',1,1,'uint16'));
    status = double(read(adam,'holdingregs',21,1,'uint16'));

    if status == 0

        % Provisional ADAM raw scaling
        current_mA = 4 + (raw/65535)*16;

        % Candidate A: transmitter range -50 to 150 C
        T_A = -50 + ((current_mA-4)/16)*200;

        % Candidate B: transmitter range 0 to 150 C
        T_B = 0 + ((current_mA-4)/16)*150;

        fprintf(['Current: %.3f mA | ' ...
            '-50 to 150: %.2f C | ' ...
            '0 to 150: %.2f C\n'], ...
            current_mA,T_A,T_B);
    else
        fprintf('Invalid input, status = %d\n',status);
    end

    pause(1);
end

clear adam;
