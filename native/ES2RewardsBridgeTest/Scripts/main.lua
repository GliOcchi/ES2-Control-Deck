-- Isolated UE4SS Lua <-> C++ communication check.
-- No gameplay writes, no key binds, no hooks, no Control Deck changes.
local prefix = "[ES2RewardsBridgeTest] "
local checks = 0
local failures = 0
local function say(s)
    print(prefix .. s)
end
local function check(name, fn)
    checks = checks + 1
    local ok, detail = pcall(fn)
    if ok and detail == true then
        say("PASS " .. name)
    else
        failures = failures + 1
        say("FAIL " .. name .. " " .. tostring(ok and detail or detail))
    end
end
check("Ping", function()
    assert(type(ES2RewardsBridge_Ping) == "function", "Lua global missing")
    local protocol = ES2RewardsBridge_Ping()
    assert(protocol == "es2-rewards-bridge/1", "unexpected protocol " .. tostring(protocol))
    return true
end)
check("Status", function()
    assert(type(ES2RewardsBridge_Status) == "function", "Lua global missing")
    local status = ES2RewardsBridge_Status()
    assert(status == "BRIDGE_ONLY:NO_LOOT_OR_XP_HOOKS", "unexpected status")
    return true
end)
check("Loot capability OFF", function()
    assert(type(ES2RewardsBridge_Capability) == "function")
    assert(ES2RewardsBridge_Capability("loot") == false)
    return true
end)
check("XP capability OFF", function()
    assert(type(ES2RewardsBridge_Capability) == "function")
    assert(ES2RewardsBridge_Capability("xp") == false)
    return true
end)
check("Get disabled", function()
    assert(type(ES2RewardsBridge_Get) == "function")
    assert(ES2RewardsBridge_Get("loot") == false)
    assert(ES2RewardsBridge_Get("xp") == false)
    return true
end)
check("Set safely rejected", function()
    assert(type(ES2RewardsBridge_Set) == "function")
    local ok, why = ES2RewardsBridge_Set("loot", true)
    assert(ok == false and why == "HOOK_NOT_IMPLEMENTED")
    return true
end)
say(string.format("SUMMARY %d/%d passed; failures=%d", checks - failures, checks, failures))
