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
say("SUITE v0.5.0-loot-candidate; expect matching native startup and context registration lines")
if type(ES2RewardsBridge_Ping) ~= "function" then
    say("DIAG missing globals: verify the installed DLL version/hash; v0.1 only accepts CheatMenu")
end
check("Ping", function()
    assert(type(ES2RewardsBridge_Ping) == "function", "Lua global missing")
    local result = table.pack(ES2RewardsBridge_Ping())
    assert(result.n == 1, "unexpected Ping return count")
    local protocol = result[1]
    assert(protocol == "es2-rewards-bridge/1", "unexpected protocol " .. tostring(protocol))
    return true
end)
check("Status", function()
    assert(type(ES2RewardsBridge_Status) == "function", "Lua global missing")
    local result = table.pack(ES2RewardsBridge_Status())
    assert(result.n == 1, "unexpected Status return count")
    local status = result[1]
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
    for _, feature in ipairs({"loot", "xp"}) do
        local result = table.pack(ES2RewardsBridge_Set(feature, true))
        assert(result.n == 2, "unexpected Set return count")
        assert(result[1] == false and result[2] == "HOOK_NOT_IMPLEMENTED")
    end
    return true
end)
say(string.format("SUMMARY %d/%d passed; failures=%d", checks - failures, checks, failures))
