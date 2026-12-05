"""Exercise the dedicated XP control script with Lua 5.4, no game objects."""
import sys
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"validation/python_deps"))
from lupa.lua54 import LuaRuntime
source=(ROOT/"native/ES2RewardsXPTest/Scripts/main.lua").read_text()
fixture=r'''
logs,keys={},{}
ready,remove,multiply,factor=true,false,false,1
function print(s) logs[#logs+1]=s end
Key={F8=8,F9=9}; ModifierKey={CONTROL=1,ALT=2}
function RegisterKeyBind(key,modifiers,callback)
 assert(#modifiers==2 and modifiers[1]==1 and modifiers[2]==2)
 assert(keys[key]==nil)
 keys[key]=callback
end
function ES2RewardsExperiment_XPGet() return ready,remove,multiply,factor end
function ES2RewardsExperiment_XPConfigure(a,b,x)
 if x~=x or x<0 or x>100 or x==math.huge then return false,"INVALID" end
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
assert lua.eval("contains('READY options OFF')")
assert lua.eval("not remove and not multiply and factor==1")
lua.execute("keys[8]()")
assert lua.eval("remove and multiply and factor==2")
lua.execute("keys[9]()")
assert lua.eval("not remove and not multiply and factor==1")
for pre,reason in [
 ("ES2RewardsExperiment_XPGet=nil","API unavailable"),
 ("ready=false","native XP adapter unavailable"),
 ("remove=true","unexpected initial state"),
 ("function ES2RewardsExperiment_XPConfigure(a,b,x) remove,multiply,factor=a,b,x; return true,'OK' end","invalid input accepted")
]:
 lua=run(pre)
 assert lua.eval("contains('ABORT')") and lua.eval("next(keys)==nil"),reason
print("PASS: Lua 5.4 default OFF, invalid-input refusal, independent callbacks, enable/disable, missing API/adapter/unexpected defaults fail closed")

