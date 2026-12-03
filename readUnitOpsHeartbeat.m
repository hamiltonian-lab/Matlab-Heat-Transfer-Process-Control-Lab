function [yes, observation] = readUnitOpsHeartbeat(path)
% Read one heartbeat using the controller's existing fail-closed predicate.
yes=false;
observe=nargout>1;
if observe
    observation=struct('reason','invalid_timestamp','observed_epoch_s',NaN, ...
        'heartbeat_epoch_s',NaN,'heartbeat_imag_s',0,'age_s',NaN, ...
        'exception_id','','exception_message','');
end
try
    text=strtrim(fileread(path));
    v=str2double(text);
    if isfinite(v)
        epoch=posixtime(datetime('now','TimeZone','UTC'));
        age=epoch-v;
        yes=abs(age)<10;
        if observe
            observation.observed_epoch_s=epoch;
            observation.heartbeat_epoch_s=real(v);
            observation.heartbeat_imag_s=imag(v);
            observation.age_s=real(age);
            if yes
                observation.reason='fresh';
            else
                observation.reason='outside_10s_window';
            end
        end
    elseif observe && isempty(text)
        observation.reason='empty';
    end
catch ME
    if observe
        observation.reason='read_error';
        observation.exception_id=ME.identifier;
        observation.exception_message=ME.message;
    end
end
end
