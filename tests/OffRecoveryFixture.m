classdef OffRecoveryFixture < UnitOpsMaster
    properties
        Coils=[0 0 0 0]
        Connections=0
        FailConnect=false
        BadReadback=false
    end
    methods
        function obj=OffRecoveryFixture(folder)
            obj@UnitOpsMaster(folder);
            stop(obj.LoopTimer);
        end
        function makeUI(~)
        end
        function updateUI(~)
        end
        function publishAll(~)
        end
        function readADAM(~)
            error('Fixture:UnexpectedAcquisition','The fixture timer must stay stopped');
        end
    end
    methods (Access=protected)
        function client=openDigitalConnection(obj)
            obj.Connections=obj.Connections+1;
            if obj.FailConnect
                error('Fixture:Unavailable','Simulated connection failure');
            end
            client=OffRecoveryFakeClient(obj);
        end
    end
end
