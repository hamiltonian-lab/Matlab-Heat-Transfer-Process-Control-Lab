function test_matlab_off_recovery()
% Exercise the actual controller OFF paths with a fake Modbus client.
oldSetting=getenv('UNITOPS_HEARTBEAT_DIAGNOSTICS');
settingsCleanup=onCleanup(@()setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS',oldSetting));
setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS','0');
folder=tempname;
mkdir(folder);
controller=OffRecoveryFixture(folder);
cleanup=onCleanup(@()disposeFixture(controller,folder));

prepareOn(controller);
count=controller.Connections;
controller.stopLive(2);
assert(isequal(controller.Coils,[1 0 1 1]));
assert(isequal([controller.S.live_running],[true false true true]));
assert(all(controller.OutputArmed) && controller.Connections==count);

prepareOn(controller);
controller.Digital.Failed=true;
controller.LastDigitalAttempt=posixtime(datetime('now','TimeZone','UTC'));
count=controller.Connections;
controller.stopLive(1);
assert(controller.Connections==count+1 && controller.DigitalReady);
assert(isequal(controller.Coils,[0 0 0 0]));
assert(all([controller.S.do_readback]==0));
assertDisarmed(controller);

prepareOn(controller);
controller.Digital.Failed=true;
try
    controller.commandDO(1,false);
    error('Fixture:ExpectedFailure','The fake command must fail');
catch ME
    assert(~strcmp(ME.identifier,'Fixture:ExpectedFailure'));
end
assert(isempty(controller.Digital));
count=controller.Connections;
assert(controller.stopAll());
assert(controller.Connections==count+1 && all(controller.Coils==0));
assertDisarmed(controller);

prepareOn(controller);
controller.Digital.Failed=true;
controller.FailConnect=true;
count=controller.Connections;
assert(~controller.stopAll());
assert(controller.Connections==count+1);
assert(controller.Coils(1)==1); % The fixture simulates an unreachable module.
assertUnverified(controller);

controller.FailConnect=false;
controller.BadReadback=true;
count=controller.Connections;
assert(~controller.sendOff());
assert(controller.Connections==count+1);
assertUnverified(controller);

controller.BadReadback=false;
assert(controller.stopAll() && all(controller.Coils==0));
fprintf('PASS normal per-station OFF, stale and discarded clients, failed reconnect, and wrong readback\n');
end

function prepareOn(controller)
controller.Coils=[1 1 1 1];
controller.OutputArmed(:)=true;
for i=1:4
    controller.S(i).live_running=true;
    controller.S(i).live_duty=100;
    controller.S(i).do_request=true;
    controller.S(i).do_readback=1;
end
end

function assertDisarmed(controller)
assert(~any(controller.OutputArmed));
assert(~any([controller.S.live_running]));
assert(~any([controller.S.live_duty]));
assert(~any([controller.S.do_request]));
end

function assertUnverified(controller)
assertDisarmed(controller);
assert(~controller.DigitalReady && isempty(controller.Digital));
assert(all(isnan([controller.S.do_readback])));
assert(contains(controller.DAQMessage,'OFF unverified'));
end

function disposeFixture(controller,folder)
controller.FailConnect=false;
controller.BadReadback=false;
controller.close();
controller.Digital=[];
rmdir(fullfile(folder,'runtime','inbox'));
rmdir(fullfile(folder,'runtime'));
rmdir(folder);
end
