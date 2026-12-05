"""Exercise the observer's hook contract with Lua 5.4 and immutable engine doubles."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "validation" / "python_deps"))
from lupa.lua54 import LuaRuntime

SOURCE = (ROOT / "native/ES2RewardsTrace/Scripts/main.lua").read_text(encoding="utf-8")
FIXTURE = r'''
logs, hooks, registrations = {}, {}, 0
tid = 1
function print(s) logs[#logs + 1] = s end
-- Each call returns a NEW wrapper, like LuaType::ThreadId::construct.
-- Compare the serialized underlying ID, never the wrapper's table identity.
function GetCurrentThreadId()
    local current = tid
    return frozen({ToString=function() return tostring(current) end})
end
function frozen(data)
    return setmetatable({}, {__index=data, __newindex=function() error("ENGINE WRITE") end})
end
function param(value) return frozen({get=function() return value end}) end
function engine(name, fields)
    fields = fields or {}
    fields.IsValid = function() return true end
    fields.GetFullName = function() return name end
    return frozen(fields)
end
function StaticFindObject(path)
    if path == missing then return nil end
    return engine(path)
end
function RegisterHook(path, pre, post)
    registrations = registrations + 1
    hooks[path] = {pre, post}
    return registrations * 2, registrations * 2 + 1
end
actor = engine("Actor enemy_1", {NPCLevel=17})
array = frozen({GetArrayNum=function() return 2 end})
component = engine("LootDrop enemy_1", {
    GetOwner=function() return actor end,
    RandomLootFromTable=2, LootID="fighter", LootQuantityFactor=1,
    LootRarityBonus=0, bEnableLootDrop=true,
    LootToDrop=array, LastSpawnedPickups=array,
    XP=100, GainCondition=0, NeededPlayerDamageRatio=0.2,
})
function contains(fragment)
    for _, line in ipairs(logs) do if line:find(fragment, 1, true) then return true end end
    return false
end
'''


def runtime():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(FIXTURE)
    return lua


results = []
lua = runtime()
lua.execute(SOURCE)
lua.execute(r'''
assert(registrations == 5)
assert(contains("READY hooks=5/5"))
local xp = hooks["/Script/ES2.XPComponent:OwnerHealthDepleted"]
local add = hooks["/Script/ES2.GameplayLib:AddXP"]
assert(select("#", xp[1](param(component), param(actor), param(nil), param(nil))) == 0)
assert(select("#", add[1](param(nil), param(75), param(false), param(false), param(0))) == 0)
assert(select("#", add[2](param(nil), param(true), param(75), param(false), param(false), param(0))) == 0)
assert(contains("XP=75 xp_death_scope={owner=Actor enemy_1 baseXP=100} result=true"))
assert(contains("thread=1"))
assert(not contains("thread=nil"))
tid = 2
add[1](param(nil), param(33))
assert(contains("XP=33 xp_death_scope={unassociated}"))
tid = 1
assert(select("#", xp[2](param(component), param(actor))) == 0)
add[1](param(nil), param(21))
assert(contains("XP=21 xp_death_scope={unassociated}"))
local drop = hooks["/Script/ES2.LootDropComponent:DropLoot"]
assert(select("#", drop[1](param(component), param(false))) == 0)
assert(select("#", drop[2](param(component), param(false))) == 0)
assert(contains("LootToDrop=2 LastSpawnedPickups=2"))
-- A failed reflection read must not override the game return or escape the callback.
assert(select("#", drop[1](param(nil), param(false))) == 0)
for i=1,100 do drop[1](param(component),param(false)); drop[2](param(component),param(false)) end
local n=0
for _, line in ipairs(logs) do if line:find(" loot.drop.pre ",1,true) then n=n+1 end end
assert(n == 12)
assert(contains("LIMIT loot.drop.pre"))
assert(not contains("ENGINE WRITE"))
assert(not contains("ERROR"))
''')
results.append("PASS native pre/post callback arguments, nil returns, thread-local XP association, scope cleanup, immutable reads, bounded logs")
lua.execute(SOURCE)
assert lua.globals().registrations == 5
results.append("PASS duplicate script execution does not register duplicate hooks")
lua = runtime()
lua.globals().missing = "/Script/ES2.GameplayLib:AddXP"
lua.execute(SOURCE)
assert lua.globals().registrations == 0
results.append("PASS missing UFunction aborts before any hook registration")
lua = runtime()
lua.execute("RegisterHook = nil")
lua.execute(SOURCE)
assert lua.globals().registrations == 0
results.append("PASS missing UE4SS API aborts safely")
lua = runtime()
lua.execute("function GetCurrentThreadId() return frozen({}) end")
lua.execute(SOURCE)
lua.execute(r'''
local add = hooks["/Script/ES2.GameplayLib:AddXP"]
assert(select("#", add[1](param(nil), param(15))) == 0)
assert(contains("thread=nil"))
assert(contains("xp_death_scope={unassociated}"))
assert(not contains("ERROR"))
''')
results.append("PASS unreadable thread wrapper preserves callbacks and labels XP unassociated")
report = {"runtime": "Lua 5.4 through Lupa 2.8", "results": results,
          "limits": "Engine doubles only; no game runtime compatibility or reward call graph established."}
out = ROOT / "validation/phase_b/trace_0_1_1_isolated_tests.json"
out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
print(json.dumps(report, indent=2))
