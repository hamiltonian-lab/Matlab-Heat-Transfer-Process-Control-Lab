%% 03 - Basic PID for one simulated water-heating vessel. No hardware or GUI.
clear; clc;
SP = 35; Kp = 2; Ki = 0.015; Kd = 0;
dt = 1; T = 21; ambient = 21; K = 70; tau = 100;
integral = 0; previousT = T;
fprintf('Sample   Temp(C)   P       I       D       Duty(%%)\n');
for k = 1:300
    e = SP-T;
    P = Kp*e;
    D = -Kd*(T-previousT)/dt; % Derivative on measurement.
    candidate = integral+e*dt;
    u = P+Ki*candidate+D;
    % Conditional integration avoids winding up against the output limits.
    if ~((u>100 && e>0) || (u<0 && e<0))
        integral = candidate;
    end
    I = Ki*integral;
    duty = min(100,max(0,P+I+D));
    fprintf('%4d     %6.2f  %6.2f  %6.2f  %6.2f  %6.2f\n',k,T,P,I,D,duty);
    previousT = T;
    % Simple first-order model (no dead time for this introductory example).
    T = T + (1-exp(-dt/tau))*(ambient+K*duty/100-T);
end
