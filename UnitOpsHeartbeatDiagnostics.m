classdef UnitOpsHeartbeatDiagnostics < handle
    % Optional trace. Buffer one controller tick and write it after the control work.
    properties (SetAccess=private)
        Enabled=false
    end
    properties (Access=private)
        Folder
        Clock
        TickNumber=0
        Tick=[]
        TickStart
        Phase=''
        PhaseStart
    end
    methods
        function obj=UnitOpsHeartbeatDiagnostics(runtime)
            obj.Enabled=strcmp(getenv('UNITOPS_HEARTBEAT_DIAGNOSTICS'),'1');
            if obj.Enabled
                obj.Folder=fullfile(runtime,'heartbeat_diagnostics');
                obj.Clock=tic;
            end
        end

        % Capture the initial state of one controller tick.
        function beginTick(obj,armed,running)
            obj.TickNumber=obj.TickNumber+1;
            obj.TickStart=tic;
            obj.Tick=obj.envelope('tick');
            obj.Tick.number=obj.TickNumber;
            obj.Tick.armed_at_start=armed;
            obj.Tick.running_at_start=running;
            obj.Tick.phases=struct('name',{},'duration_ms',{});
            obj.Tick.events={};
        end

        % Measure elapsed time in the preceding controller phase.
        function phase(obj,name)
            if isempty(obj.Tick),return;end
            if ~isempty(obj.Phase)
                obj.Tick.phases(end+1)=struct('name',obj.Phase, ...
                    'duration_ms',toc(obj.PhaseStart)*1000);
            end
            obj.Phase=name;
            obj.PhaseStart=tic;
        end

        % Flush the buffered tick after control work completes.
        function finishTick(obj,armed,running)
            if isempty(obj.Tick),return;end
            obj.phase('');
            obj.Tick.armed_at_end=armed;
            obj.Tick.running_at_end=running;
            obj.Tick.duration_ms=toc(obj.TickStart)*1000;
            event=obj.Tick;
            obj.Tick=[];
            obj.write(event);
        end

        % Record standalone or tick-scoped diagnostic events.
        function record(obj,kind,fields)
            if ~obj.Enabled,return;end
            if isempty(obj.Tick)
                event=obj.envelope(kind);
                event.detail=fields;
                obj.write(event);
            else
                obj.Tick.events{end+1}=struct('kind',kind, ...
                    'monotonic_s',toc(obj.Clock),'phase',obj.Phase,'detail',fields);
            end
        end

        function failure(obj,kind,exception,fields)
            if ~obj.Enabled,return;end
            fields.exception_id=exception.identifier;
            message=exception.message;
            fields.exception_message=message(1:min(end,512));
            obj.record(kind,fields);
        end
    end
    methods (Access=private)
        function event=envelope(obj,kind)
            nowLocal=datetime('now','TimeZone','local','Format','yyyy-MM-dd''T''HH:mm:ss.SSSXXX');
            event=struct('kind',kind,'wall_local',char(nowLocal), ...
                'epoch_s',posixtime(nowLocal),'monotonic_s',toc(obj.Clock));
        end

        function write(obj,event)
            % Diagnostic storage failure must leave controller behavior intact.
            try
                if ~isfolder(obj.Folder)
                    [ok,~]=mkdir(obj.Folder);
                    if ~ok,return;end
                end
                path=fullfile(obj.Folder,'matlab-heartbeat.jsonl');
                bytes=unicode2native([jsonencode(event) newline],'UTF-8');
                limit=4*1024*1024;
                if numel(bytes)>limit,return;end
                file=dir(path);
                if ~isempty(file) && file.bytes+numel(bytes)>limit && ~obj.rotate(path)
                    return;
                end
                fid=fopen(path,'ab');
                if fid<0,return;end
                cleanup=onCleanup(@()fclose(fid));
                fwrite(fid,bytes,'uint8');
            catch
            end
        end

        % Retain a bounded set of diagnostic log files.
        function ok=rotate(~,path)
            ok=true;
            for index=3:-1:1
                source=path;
                if index>1, source=sprintf('%s.%d',path,index-1);end
                if isfile(source)
                    [ok,~]=movefile(source,sprintf('%s.%d',path,index),'f');
                    if ~ok,return;end
                end
            end
        end
    end
end
