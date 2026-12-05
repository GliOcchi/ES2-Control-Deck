from pathlib import Path
import sys

root = Path(__file__).resolve().parent
sys.path.insert(0, str(root.parents[1] / 'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime

source = (root/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua = LuaRuntime()
lua.eval('function(s) assert(load(s)) end')(source)
block = source.split('-- SHOP_TRANSFER_OBSERVER_BEGIN', 1)[1].split('-- SHOP_TRANSFER_OBSERVER_END', 1)[0]
lua.execute('''
local log, calls, callback, creditCallback = {}, 0, nil, nil
local gameplayCreditCallback
local docked, now, registerOK = false, 10, false
local function obj(id) return {GetAddress=function()return id end} end
local station, ship, data, shop = obj(1), obj(2), obj(3), obj(4)
local item = {Amount=2, ItemTemplateID={ToString=function()return "fixture_item" end}}
ship.Cargo={false,item,false}
data.credits=100
os.time=function()return now end
print=function(v)log[#log+1]=v end
local SID={actions="actions"}
local PinnedFns={}
local ModMenu={SetLabel=function()end}
local function Valid(v)return type(v)=="table"end
local function ReadProp(v,k)return v and v[k]end
local function GetGI()return {PlayerData=data}end
local function PinOnce(fn)return fn end
local function ExecuteInGameThread(fn)fn()end
local function RegisterHook(path,fn,post)
 if path:find("GameplayLib:ChangeCredits",1,true) then gameplayCreditCallback=post;return 5,6 end
 if path:find("OnCreditsChanged",1,true) then creditCallback=post;return 3,4 end
 calls=calls+1
 if not registerOK then error("unloaded") end
 callback=fn
 return 1,2
end
local function StaticFindObject(path)
 if path:find("GameplayLib",1,true) then return {
  IsPlayerDockedToAnyStation=function(_,regardAnimation) assert(regardAnimation==false);return docked end,
  GetCurrentlyDockedToStation=function()return station end,
 } end
 return {GetInventoryOfCurrentShip=function()return ship end}
end
''' + block + '''
local function param(v)return {get=function()return v end}end
local function emit(source, preview, accepted)
 local slot=param({InventoryObject=source,ParentInventory={IsRebuyInventory=false}})
 local dest=param({InventoryRef=shop,IsRebuyInventory=false})
 assert(callback(nil,slot,param(nil),dest,param(1),param(false),param(false),
  param(preview),nil,param(accepted),param(2),param(0))==nil)
end
ShopObserver.Arm()
assert(calls==1 and not callback and log[#log]:find("HOOK_UNAVAILABLE"))
registerOK=true
ShopObserver.Arm()
assert(calls==2 and callback and log[#log]:find("BASELINE_UNAVAILABLE"))
docked=true
ShopObserver.Arm()
assert(calls==2 and log[#log]:find("ARMED"))
emit(ship,true,true)
assert(log[#log]:find("feasibility=true"))
item.Amount=1
data.credits=125
emit(ship,false,true)
assert(log[#log]:find("matched=true") and log[#log]:find("credits_delta=25"))
local n=#log
emit(ship,false,true)
assert(#log==n)
ShopObserver.Arm()
item.Amount=2
data.credits=100
emit(shop,false,true)
assert(log[#log]:find("matched=false"))
ShopObserver.Arm()
station=obj(8)
n=#log
emit(ship,false,true)
assert(#log==n+1 and log[#log]:find("CALLBACK"))
ShopObserver.Arm()
now=130
n=#log
emit(ship,false,true)
assert(#log==n)
now=140
ShopObserver.Arm()
item.Amount=1
data.credits=130
local before=#log
creditCallback(param(data),param(30),param(4),param(false))
creditCallback(param(obj(99)),param(30),param(3),param(false))
assert(#log==before)
creditCallback(param(data),param(30),param(3),param(false))
assert(#log==before+1 and log[#log]:find("SHOP_ITEM_CREDIT_OBSERVED"))
gameplayCreditCallback(nil,param(-30),param(3),param(false))
assert(#log==before+1)
gameplayCreditCallback(nil,param(30),param(3),param(false))
assert(#log==before+2 and log[#log]:find("SHOP_GAMEPLAY_CREDIT_OBSERVED"))
ShopObserver.Check()
creditCallback(param(data),param(30),param(3),param(false))
assert(log[#log]:find("MANUAL_DELTA") and log[#log]:find("removed=1") and log[#log]:find("credits_delta=30"))
n=#log
ShopObserver.Check()
assert(#log==n)
''')
print('PASS: Lua compilation; observer registration, docked baseline, feasibility, sale deltas, unrelated transfer, station change and expiry')
