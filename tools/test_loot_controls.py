"""Exercise the loot control script under Lua 5.4 without a game."""
import sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"validation/python_deps"))
from lupa.lua54 import LuaRuntime
source=(ROOT/"native/ES2RewardsLootTest/Scripts/main.lua").read_text()
fixture=r'''
logs,keys={},{}
ready,remove,multiply,factor=true,false,false,1
xp={remove=true,multiply=true,factor=3}
function print(s) logs[#logs+1]=s end
Key={F6=6,F7=7}; ModifierKey={CONTROL=1,ALT=2}
function RegisterKeyBind(key,modifiers,callback)
 assert(#modifiers==2 and modifiers[1]==1 and modifiers[2]==2)
 assert(keys[key]==nil)
 keys[key]=callback
end
function ES2RewardsExperiment_LootGet() return ready,remove,multiply,factor end
function ES2RewardsExperiment_LootConfigure(a,b,x)
 if x~=x or x<0 or x>10 or x==math.huge then return false,"INVALID" end
 if (a or b) and not ready then return false,"UNAVAILABLE" end
 remove,multiply,factor=a,b,x
 return true,"OK"
end
function contains(s) for _,line in ipairs(logs) do if line:find(s,1,true) then return true end end return false end
'''
def run(pre=""):
 lua=LuaRuntime(unpack_returned_tuples=True)
 lua.execute(fixture+pre)
 lua.execute(source)
 return lua
lua=run()
assert lua.eval("contains('READY options OFF') and not remove and not multiply and factor==1")
lua.execute("keys[6]()")
assert lua.eval("remove and multiply and factor==2 and contains('Enter a fresh area')")
lua.execute("keys[7]()")
assert lua.eval("not remove and not multiply and factor==1")
assert lua.eval("xp.remove and xp.multiply and xp.factor==3")
for pre in [
 "ES2RewardsExperiment_LootGet=nil",
 "ready=false",
 "remove=true",
 "function ES2RewardsExperiment_LootConfigure(a,b,x) remove,multiply,factor=a,b,x; return true,'OK' end"
]:
 lua=run(pre)
 assert lua.eval("contains('ABORT') and next(keys)==nil")
print("PASS: Lua 5.4 loot default OFF, invalid-factor refusal, control combinations, fresh-generation notice, independent XP and failure paths")

