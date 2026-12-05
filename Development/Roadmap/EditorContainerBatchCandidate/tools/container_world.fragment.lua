-- CONTAINER_WORLD_BEGIN: read-only membership, inlined at build time.
local ContainerWorld = {}
do
    local function address(object)
        if not Valid(object) then return nil end
        local ok,value=pcall(function() return object:GetAddress() end)
        if not ok or value==nil or value==0 then return nil end
        return tostring(value)
    end
    local function world(actor)
        if not Valid(actor) then return nil end
        local ok,level=pcall(function() return actor:GetLevel() end)
        if not ok or not Valid(level) then return nil end
        local ok,owner=pcall(function() return level.OwningWorld end)
        return ok and address(owner) or nil
    end
    function ContainerWorld.Current()
        return world(GetPlayerPawn())
    end
    function ContainerWorld.Matches(actor,expectedWorld)
        if not expectedWorld then return false end
        local actorWorld=world(actor)
        return actorWorld~=nil and actorWorld==expectedWorld
    end
    function ContainerWorld.CanAct(actor)
        -- No persistent world cache: travel can invalidate both list and pawn.
        return ContainerWorld.Matches(actor,ContainerWorld.Current())
    end
end
-- CONTAINER_WORLD_END
