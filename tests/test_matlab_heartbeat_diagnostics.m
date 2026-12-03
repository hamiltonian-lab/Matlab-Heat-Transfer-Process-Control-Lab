function test_matlab_heartbeat_diagnostics()
% Test the file check and diagnostics directly, with no controller or Modbus.
oldSetting=getenv('UNITOPS_HEARTBEAT_DIAGNOSTICS');
settingsCleanup=onCleanup(@()setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS',oldSetting));
directory=tempname;
mkdir(directory);
fileCleanup=onCleanup(@()removeFixture(directory));
path=fullfile(directory,'heartbeat1.txt');

[yes,sample]=readUnitOpsHeartbeat(path);
assert(~yes && strcmp(sample.reason,'read_error') && ~isempty(sample.exception_message));
writeText(path,'');
[yes,sample]=readUnitOpsHeartbeat(path);
assert(~yes && strcmp(sample.reason,'empty'));
writeText(path,'invalid');
[yes,sample]=readUnitOpsHeartbeat(path);
assert(~yes && strcmp(sample.reason,'invalid_timestamp'));
assert(~readUnitOpsHeartbeat(path));

nowEpoch=posixtime(datetime('now','TimeZone','UTC'));
writeText(path,sprintf('%.6f',nowEpoch-11));
[yes,sample]=readUnitOpsHeartbeat(path);
assert(~yes && sample.age_s>=10 && strcmp(sample.reason,'outside_10s_window'));
writeText(path,sprintf('%.6f',nowEpoch+30));
[yes,sample]=readUnitOpsHeartbeat(path);
assert(~yes && sample.age_s<=-10 && strcmp(sample.reason,'outside_10s_window'));
writeText(path,sprintf('%.6f',posixtime(datetime('now','TimeZone','UTC'))));
[yes,sample]=readUnitOpsHeartbeat(path);
assert(yes && abs(sample.age_s)<10 && strcmp(sample.reason,'fresh'));

setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS','0');
inactive=UnitOpsHeartbeatDiagnostics(directory);
assert(~inactive.Enabled);
inactive.record('disabled',struct());
folder=fullfile(directory,'heartbeat_diagnostics');
assert(~isfolder(folder));

setenv('UNITOPS_HEARTBEAT_DIAGNOSTICS','1');
active=UnitOpsHeartbeatDiagnostics(directory);
armed=[true true false false];
running=[true true true false];
active.beginTick(armed,running);
active.phase('analog_read');
pause(0.03);
active.phase('station_control');
sample.station=1;
sample.accepted=yes;
active.record('heartbeat_check',sample);
active.record('live_trip',struct('station',2,'reason','Student browser heartbeat lost'));
active.finishTick(armed,[true false true false]);

log=fullfile(folder,'matlab-heartbeat.jsonl');
row=jsondecode(fileread(log));
assert(strcmp(row.kind,'tick') && ~isempty(row.wall_local));
assert(row.phases(1).duration_ms>=20 && row.duration_ms>=row.phases(1).duration_ms);
assert(row.armed_at_start(2) && row.running_at_start(2) && ~row.running_at_end(2));
assert(strcmp(row.events(1).detail.reason,'fresh'));
assert(strcmp(row.events(2).detail.reason,'Student browser heartbeat lost'));

fid=fopen(log,'ab');
assert(fid>=0);
fwrite(fid,zeros(1,4*1024*1024,'uint8'),'uint8');
fclose(fid);
active.record('after_rotation',struct());
assert(isfile([log '.1']));
assert(strcmp(jsondecode(fileread(log)).kind,'after_rotation'));
fprintf('PASS MATLAB heartbeat file read checks, tick diagnostics and rotation\n');
end

function writeText(path,text)
fid=fopen(path,'w');
assert(fid>=0);
cleanup=onCleanup(@()fclose(fid));
fprintf(fid,'%s',text);
end

function removeFixture(directory)
folder=fullfile(directory,'heartbeat_diagnostics');
log=fullfile(folder,'matlab-heartbeat.jsonl');
paths={fullfile(directory,'heartbeat1.txt'),log,[log '.1']};
for index=1:numel(paths)
    if isfile(paths{index}),delete(paths{index});end
end
if isfolder(folder),rmdir(folder);end
rmdir(directory);
end
