-- Dedicated experimental controls. Does not touch Control Deck or its settings.
local function log(s) print("[ES2RewardsXPTest] " .. s .. "\n") end
if type(ES2RewardsExperiment_XPGet) ~= "function" or type(ES2RewardsExperiment_XPConfigure) ~= "function" then
    log("ABORT experiment API unavailable")
    return
end
local ready, remove, multiply, factor = ES2RewardsExperiment_XPGet()
if not ready then log("ABORT native XP adapter unavailable; no controls registered"); return end
if remove or multiply or factor ~= 1 then
    ES2RewardsExperiment_XPConfigure(false, false, 1)
    log("ABORT unexpected initial state; requested OFF")
    return
end
log("PASS initial options OFF, multiplier=1")
local ok, reason = ES2RewardsExperiment_XPConfigure(true, true, 0/0)
if ok then
    ES2RewardsExperiment_XPConfigure(false, false, 1)
    log("ABORT invalid input accepted; requested OFF")
    return
end
ready, remove, multiply, factor = ES2RewardsExperiment_XPGet()
if not ready or remove or multiply or factor ~= 1 then
    ES2RewardsExperiment_XPConfigure(false, false, 1)
    log("ABORT rejected input changed state; requested OFF")
    return
end
log("PASS invalid multiplier rejected without state change")
local function set(both)
    local success, message = ES2RewardsExperiment_XPConfigure(both, both, both and 2 or 1)
    if not success then log("CONFIG rejected: " .. tostring(message)); return end
    local active, penalty, mult, x = ES2RewardsExperiment_XPGet()
    log(string.format("STATE ready=%s remove_penalty=%s multiply=%s multiplier=%s",
        tostring(active), tostring(penalty), tostring(mult), tostring(x)))
end
-- Dedicated combinations; no existing bindings/configuration are replaced.
RegisterKeyBind(Key.F8, {ModifierKey.CONTROL, ModifierKey.ALT}, function() set(true) end)
RegisterKeyBind(Key.F9, {ModifierKey.CONTROL, ModifierKey.ALT}, function() set(false) end)
log("READY options OFF. Ctrl+Alt+F8: both XP options ON at 2x; Ctrl+Alt+F9: OFF.")

