"""Exercise generated inspector callbacks and bounded native-query behavior."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua=LuaRuntime(unpack_returned_tuples=True)
lua.eval('function(s) local f,e=load(s); assert(f,e) end')(source)
block=source.split('-- CATALYST_INSPECTOR_BEGIN:',1)[1].split('\n',1)[1].split('-- CATALYST_INSPECTOR_END',1)[0]
fixture=r'''
local TrainerMasterEnabled=true
local CATS={{arrays={'PrimaryWeapons'}}}
local ItemMgr={view='cargo',Tick=function() end}
local SID={items='items'}
local queue,PinnedFns={},{}
local calls,inGame,menu,tab,failSchedule=0,false,true,'Items',false
local mode='ok'
local function obj(n) return {address=n,valid=true,GetAddress=function(self) return self.address end} end
local fields=obj(40)
fields.ItemTemplateID='weapon'; fields.Seed=1; fields.ItemLevel=5; fields.Rarity=2; fields.Grade=0
fields.Catalysts={'cat_installed'}
fields.IsEquipped=function() return fields.equipped==true end
local item=setmetatable({},{__index=fields,__newindex=function() error('Source item mutation forbidden') end})
local inv=obj(30); inv.PrimaryWeapons={item}
local pd=obj(20); local gi=obj(10); gi.PlayerData=pd
local entries={}
local function entry(n,id,name) local o=obj(n); o.ItemTemplateID=id; o.Name=name; return o end
entries[1]=entry(90,'cat_real','Localized catalyst')
local returned=obj(80); returned.Cargo=entries
local host=obj(70)
function host:GetCompatibleCatalystsForItem(target,rarity,unlocked,owned)
 assert(inGame,'Query must use game thread')
 assert(target==item and rarity==fields.Rarity and unlocked==false and owned==false)
 calls=calls+1
 if mode=='throw' then error('native query error') end
 if mode=='replace' then inv.address=99 end
 if mode=='cancel' then ItemMgr.catalystRequest=nil; ItemMgr.catalystResult=nil end
 if mode=='nil' then return nil end
 return returned
end
local function Valid(o) return o and o.valid==true end
local function ReadProp(o,k) return o and o[k] end
local function FTextStr(v) return type(v)=='string' and v or nil end
local function ArrayAt(a,i) return a and a[i] end
local function RefreshRefs() end
local function GetGI() return gi end
local function GetShipInventory() return inv end
local function StaticFindObject() return host end
local function Status(text) ItemMgr.message=text end
local ModMenu={IsOpen=function() return menu end,GetTab=function() return tab end}
local function PinOnce(fn)
 local wrapper; wrapper=function() PinnedFns[wrapper]=nil; fn() end
 PinnedFns[wrapper]=true; return wrapper
end
local function ExecuteInGameThread(fn)
 if failSchedule then error('scheduler failed') end
 queue[#queue+1]=fn
end
'''
expose=r'''
local function render()
 local items={{type='row',items={{type='label',label='weapon'}}}}
 CatalystInspector.Append(items,{arrName='PrimaryWeapons',idx=1,item=item,inventory=tostring(inv.address)},1)
 return items
end
return {editor=CatalystInspector,state=ItemMgr,fields=fields,inv=inv,entries=entries,host=host,
 render=render,click=function() render()[1].items[2].onClick() end,
 drain=function() local q=queue; queue={}; for _,fn in ipairs(q) do inGame=true;fn();inGame=false end end,
 calls=function() return calls end,queued=function() return #queue end,
 mode=function(v) mode=v end,master=function(v) TrainerMasterEnabled=v end,
 menu=function(v) menu=v end,tab=function(v) tab=v end,
 scheduleError=function() failSchedule=true end,pins=function() return next(PinnedFns) end}
'''
def fresh(): return lua.execute(fixture+block+expose)

f=fresh(); f.click(); f.click(); assert f.queued()==1
f.drain(); assert f.calls()==1 and f.state.catalystResult.compatible[1].id=='cat_real'
assert f.state.catalystResult.installed[1]=='cat_installed'
for _ in range(10): f.render()
assert f.calls()==1, 'Rendering must not allocate native inventories'
f.click(); f.drain(); assert f.calls()==2, 'Explicit clicks must not reuse first-item cache'
assert f.pins() is None

for change in ["f.inv.address=300", "f.fields.Seed=2", "f.fields.ItemTemplateID='other'", "f.inv.PrimaryWeapons={}"]:
    lua.globals().f=fresh()
    lua.execute("local row=f.render(); "+change+"; row[1].items[2].onClick(); assert(f.queued()==0 and f.state.catalystResult==nil)")

for change in ["f.inv.address=300", "f.fields.Rarity=3", "f.fields.Catalysts={'changed'}", "f.fields.equipped=true", "f.fields.Grade=2"]:
    lua.globals().f=fresh()
    lua.execute("f.click(); "+change+"; f.drain(); assert(f.calls()==0 and f.state.catalystResult==nil)")

for cancel in [lambda f:f.editor.Cancel(), lambda f:f.master(False), lambda f:f.menu(False), lambda f:f.tab('Other')]:
    f=fresh(); f.click(); cancel(f); f.drain(); assert f.calls()==0 and f.state.catalystResult is None

for mode in ['replace','cancel','throw','nil']:
    f=fresh(); f.mode(mode); f.click(); f.drain()
    assert f.calls()==1 and f.state.catalystResult is None and f.state.catalystRequest is None
    f.drain(); assert f.calls()==1

for bad in ['0','7','0/0','math.huge','2.5']:
    lua.globals().f=fresh()
    lua.execute('f.fields.Rarity='+bad+'; f.click(); f.drain(); assert(f.calls()==0)')
for change in ["f.fields.Catalysts=nil", "f.fields.Catalysts={'dup','DUP'}", "f.fields.Catalysts={'None'}"]:
    lua.globals().f=fresh()
    lua.execute(change+'; f.click(); assert(f.queued()==0)')
for change in ["f.entries[2]=f.entries[1]", "f.entries[1].ItemTemplateID='None'", "f.entries[257]=f.entries[1]; for i=2,256 do f.entries[i]=f.entries[1] end"]:
    lua.globals().f=fresh()
    lua.execute(change+'; f.click(); f.drain(); assert(f.state.catalystResult==nil)')
f=fresh(); f.scheduleError(); f.click(); assert f.queued()==0 and f.pins() is None and f.state.catalystRequest is None
f=fresh(); f.click(); f.drain(); f.fields.Seed=99; f.render(); assert f.state.catalystResult is None
print('PASS: full monolith; actual rendered callbacks, stale identity/lifecycle refusal, bounded native query, no render polling, explicit refresh, scalar results, readonly source item and scheduler cleanup. Gameplay pending.')
