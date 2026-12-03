classdef OffRecoveryFakeClient < handle
    properties
        Failed=false
    end
    properties (Access=private)
        Fixture
    end
    methods
        function obj=OffRecoveryFakeClient(fixture)
            obj.Fixture=fixture;
        end
        function write(obj,kind,address,values)
            assert(strcmp(kind,'coils'));
            if obj.Failed,error('Fixture:Stale','Simulated stale connection');end
            obj.Fixture.Coils(address-16:address-17+numel(values))=values;
        end
        function values=read(obj,kind,address,count)
            assert(strcmp(kind,'coils'));
            values=obj.Fixture.Coils(address-16:address-17+count);
            if obj.Fixture.BadReadback,values(:)=1;end
        end
    end
end
