-- Isolated, OFF-by-default common NPC loot experiment. No Control Deck edits.
local function log(s) print("[ES2RewardsLootTest] " .. s .. "\n") end
if type(ES2RewardsExperiment_LootGet) ~= "function" or type(ES2RewardsExperiment_LootConfigure) ~= "function" then
    log("ABORT experiment API unavailable")
    return
end
local ready, remove, multiply, factor = ES2RewardsExperiment_LootGet()
if not ready then log("ABORT native loot adapter unavailable; no controls registered"); return end
if remove or multiply or factor ~= 1 then
    ES2RewardsExperiment_LootConfigure(false, false, 1)
    log("ABORT unexpected initial state; requested OFF")
    return
end
log("PASS initial options OFF, multiplier=1")
local accepted = ES2RewardsExperiment_LootConfigure(true, true, 0/0)
if accepted then
    ES2RewardsExperiment_LootConfigure(false, false, 1)
    log("ABORT invalid factor accepted; requested OFF")
    return
end
ready, remove, multiply, factor = ES2RewardsExperiment_LootGet()
if not ready or remove or multiply or factor ~= 1 then
    ES2RewardsExperiment_LootConfigure(false, false, 1)
    log("ABORT rejected input changed state; requested OFF")
    return
end
log("PASS invalid factor rejected without state change")
local function set(both)
    local ok, reason = ES2RewardsExperiment_LootConfigure(both, both, both and 2 or 1)
    if not ok then log("CONFIG rejected: " .. tostring(reason)); return end
    local active, penalty, mult, x = ES2RewardsExperiment_LootGet()
    log(string.format("STATE ready=%s remove_penalty=%s multiply=%s multiplier=%s",
        tostring(active), tostring(penalty), tostring(mult), tostring(x)))
    if both then log("Applies only to newly generated common NPC loot. Enter a fresh area; existing lists stay intact.") end
end
RegisterKeyBind(Key.F6, {ModifierKey.CONTROL, ModifierKey.ALT}, function() set(true) end)
RegisterKeyBind(Key.F7, {ModifierKey.CONTROL, ModifierKey.ALT}, function() set(false) end)
log("READY options OFF. Ctrl+Alt+F6: loot options ON at 2x; Ctrl+Alt+F7: OFF. XP is independent.")

