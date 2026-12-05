"""Reproduce the focused monolithic candidate from the frozen local baseline."""
from pathlib import Path
import argparse

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline', type=Path,
                    default=ROOT.parents[1] / 'ControlDeck/CheatMenu/Scripts/main.lua')
BASE = parser.parse_args().baseline
text = BASE.read_text(encoding='utf-8')
start = text.index('local function AutoPickOnNew(obj)')
end = text.index('\nlocal AB = _G.__ES2AutoBlast', start)
replacement = r'''-- AUTOCOLLECT_CANDIDATE_BEGIN: kept inline; no module loader changes.
local AutoPickOnNew, SetAutoPick, ResetAutoPickPending
do
    local epoch = {}

    ResetAutoPickPending = function(clearSeen)
        epoch = {} -- Old callbacks cannot act after toggles, master OFF or travel.
        if clearSeen then
            AP.seen = {}
        else
            for key, record in pairs(AP.seen) do
                if type(record) == "table" and record.attempted ~= true then
                    AP.seen[key] = nil
                end
            end
        end
    end

    local function Address(obj)
        local ok, value = pcall(function() return obj:GetAddress() end)
        if not ok or value == nil or value == 0 then return nil end
        return tostring(value)
    end

    local function Name(obj)
        local ok, value = pcall(function() return obj:GetFullName() end)
        return ok and type(value) == "string" and value or nil
    end

    AutoPickOnNew = function(obj)
        if AP.on ~= true or TrainerMasterEnabled ~= true then return end
        local key = Address(obj)
        if key == nil or AP.seen[key] ~= nil then return end
        local record = { epoch = epoch, name = Name(obj), attempted = false }
        AP.seen[key] = record -- Deduplicate overlapping base/derived notifications.

        local function release()
            if AP.seen[key] == record then AP.seen[key] = nil end
        end

        local schedule, attempt
        attempt = function(number)
            if record.epoch ~= epoch or AP.seen[key] ~= record then return end
            if AP.on ~= true or TrainerMasterEnabled ~= true or not Valid(obj) then
                release()
                return
            end
            if Address(obj) ~= key or (record.name and Name(obj) ~= record.name) then
                release()
                return
            end

            -- Resolve both references anew on every readiness attempt.
            local ic, pawn = nil, nil
            pcall(function() ic = obj.InteractPull end)
            pcall(function() pawn = GetPlayerPawn() end)
            if not (Valid(ic) and Valid(pawn)) then
                if number < 4 then
                    schedule(number + 1, 600)
                else
                    AP.miss = (AP.miss or 0) + 1
                    release() -- A later natural notification may try again.
                end
                return
            end

            -- Mark before invoking native code: even a thrown call might have
            -- side effects. Never replay it on timeout, error or notification.
            record.attempted = true
            AP.n = (AP.n or 0) + 1
            local ok = pcall(function() obj:InteractPullItem(ic, pawn) end)
            if not ok then AP.errors = (AP.errors or 0) + 1 end
        end
        schedule = function(number, delay)
            local fn = PinOnce(function() attempt(number) end)
            local ok = pcall(ExecuteInGameThreadWithDelay, delay, fn)
            if not ok then
                PinnedFns[fn] = nil
                release()
                AP.errors = (AP.errors or 0) + 1
            end
        end
        schedule(1, 800)
    end

    SetAutoPick = function(on)
        on = on and true or false
        if AP.on ~= on then ResetAutoPickPending(false) end
        AP.on = on
    end

    local n = 0
    for _, path in ipairs({
        "/Game/Blueprints/Pickups/BP_PickupBase.BP_PickupBase_C",
        "/Game/Blueprints/Pickups/BP_Pickup_Resource.BP_Pickup_Resource_C",
        "/Game/Blueprints/Pickups/BP_Pickup_Consumable.BP_Pickup_Consumable_C",
        "/Game/Blueprints/Pickups/BP_Pickup_Credits.BP_Pickup_Credits_C",
    }) do
        if pcall(function() NotifyOnNewObject(path, AutoPickOnNew) end) then n = n + 1 end
    end
    Compat.autoPickNotifyCount = n
end
-- AUTOCOLLECT_CANDIDATE_END
'''
text = text[:start] + replacement + text[end:]
old = '            AB.seen, AP.seen, CT.fp = {}, {}, nil'
assert text.count(old) == 2
text = text.replace(old, '            ResetAutoPickPending(true)\n            AB.seen, CT.fp = {}, nil')
text = text.replace('-- ES2 Control Deck v0.6.3.1 BETA | Item Manager scroll retention + vendor refresh + HugRail',
                    '-- ES2 Control Deck v0.6.3.1 BETA | Isolated Auto-Collect readiness candidate')
with (ROOT / 'CheatMenu/Scripts/main.lua').open('w', encoding='utf-8', newline='\n') as output:
    output.write(text)
print('Generated isolated inline Auto-Collect candidate; stable source unchanged.')
