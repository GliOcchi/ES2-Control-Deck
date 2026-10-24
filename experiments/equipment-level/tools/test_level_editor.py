"""Verify actual inline editor policy and queued writes without engine mutation."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime

source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
rt=LuaRuntime(unpack_returned_tuples=True)
rt.globals().source=source
rt.execute('local fn,err=load(source); assert(fn,err)')
block=source.split('-- LEVEL_EDITOR_CANDIDATE_BEGIN:',1)[1]
block=block[block.index('\n'):].split('-- LEVEL_EDITOR_CANDIDATE_END',1)[0]
fixture=r'''
local TrainerMasterEnabled=true
local CATS={{name='EQUIPMENT',arrays={'PrimaryWeapons','Shields'}},{name='CARGO',arrays={'Cargo'}}}
local SID={items='items'}
local ItemMgr={view='cargo',Tick=function() end}
local PinnedFns,queue={},{}
local value=20
local open,tab=true,'Items'
local inGame,scheduleError=false,false
local nativeCalls=0
local mode='success'
local function object(address)
 local o={valid=true,address=address}
 function o:GetAddress() return self.address end
 return o
end
local item=object(40)
item.ItemTemplateID='weapon_01'; item.Seed=123; item.ItemLevel=10
item.equipmentCategory=0
item.equipped=false
function item:IsEquipped() return self.equipped end
local inv=object(30); inv.PrimaryWeapons={item}; inv.Cargo={item}
local pd=object(20)
local gi=object(10); gi.PlayerData=pd
local host=object(50)
local inventoryHost=object(51)
function inventoryHost:IsItemValidForInventoryCategory(target,category)
 if mode=='classification_error' then error('native classifier unavailable') end
 return target.equipmentCategory==category
end
function host:CheatSetItemLevel(target,wanted)
 assert(inGame,'native mutation outside game thread')
 nativeCalls=nativeCalls+1
 if mode=='ignored' then return end
 target.ItemLevel=wanted
 if mode=='throw' then error('error after native mutation') end
end
local function Valid(o) return o and o.valid==true end
local function ReadProp(o,k) return o and o[k] end
local function FTextStr(s) return type(s)=='string' and s or nil end
local function RefreshRefs() end
local function GetGI() return gi end
local function GetShipInventory() return inv end
local function ArrayLen(a) return a and #a or 0 end
local function ArrayAt(a,i) return a and a[i] end
local function Status(s) ItemMgr.message=s end
local function StaticFindObject(path)
 if path=='/Script/ES2.Default__InventoryLib' then return inventoryHost end
 assert(path=='/Script/ES2.Default__ItemLib'); return host
end
local ModMenu={Get=function() return value end,IsOpen=function() return open end,GetTab=function() return tab end}
local function PinOnce(fn)
 local wrapped
 wrapped=function(...) PinnedFns[wrapped]=nil; return fn(...) end
 PinnedFns[wrapped]=true; return wrapped
end
local function ExecuteInGameThread(fn)
 if scheduleError then error('scheduler unavailable') end
 queue[#queue+1]=fn
end
local function print() end
'''
expose=r'''
return {
 editor=LevelEditor,state=ItemMgr,item=item,inv=inv,gi=gi,pd=pd,
 row=function() return {arrName='PrimaryWeapons',idx=1,item=item,inventory=tostring(inv.address)} end,
 select=function()
  local items={{type='row',items={{type='label',label='Weapon'}}}}
  LevelEditor.Append(items,{arrName='PrimaryWeapons',idx=1,item=item,inventory=tostring(inv.address)},1)
  items[1].items[2].onClick()
  return ItemMgr.levelSelection
 end,
 input=function(v) value=v end,
 calls=function() return nativeCalls end,
 mode=function(m) mode=m end,
 scheduler=function(fail) scheduleError=fail end,
 master=function(v) TrainerMasterEnabled=v end,
 menu=function(v) open=v end,
 tab=function(v) tab=v end,
 switchInventory=function() inv=object(99); inv.PrimaryWeapons={item} end,
 next=function() local fn=table.remove(queue,1); assert(fn); inGame=true; fn(); inGame=false end,
 queued=function() return #queue end,
 pinned=function() local n=0; for _ in pairs(PinnedFns) do n=n+1 end; return n end,
 object=object
}
'''
def run(case):
    lua=LuaRuntime(unpack_returned_tuples=True)
    lua.globals().f=lua.execute(fixture+block+expose)
    lua.execute(case)

run('''
local s=f.select(); assert(s and type(s.item)=='string')
for _,v in pairs(s) do assert(type(v)~='userdata' and type(v)~='table') end
f.editor.Apply(s); f.editor.Apply(s)
assert(f.calls()==0 and f.queued()==1 and f.pinned()==1)
f.next(); assert(f.calls()==1 and f.item.ItemLevel==20 and not f.state.levelBusy)
assert(f.state.levelSelection==nil and f.pinned()==0)
f.editor.Apply(s); assert(f.queued()==0)
''')
for change in [
    'f.switchInventory()', 'f.gi.PlayerData=f.object(999)',
    'f.inv.PrimaryWeapons[1]=f.object(888)',
    'f.item.ItemTemplateID="different"', 'f.item.Seed=124',
    'f.item.ItemLevel=11', 'f.item.equipped=true', 'f.item.valid=false',
    'f.state.view="materials"', 'f.master(false)', 'f.menu(false)',
    'f.tab("Stats")', 'f.state.levelSelection=nil',
]:
    run('local s=f.select(); f.editor.Apply(s); '+change+
        '; f.next(); assert(f.calls()==0 and not f.state.levelBusy and f.pinned()==0)')
for value in ['0','101','10.5','0/0','math.huge','-math.huge','"invalid"']:
    run('local s=f.select(); f.input('+value+'); f.editor.Apply(s); assert(f.queued()==0 and f.calls()==0)')
run('''
f.editor.Open('Cargo',1); assert(f.state.levelSelection==nil)
f.item.equipped=true; assert(f.select()==nil)
f.item.equipped=nil; assert(f.select()==nil)
''')
run('''
local items={{type='row',items={{type='label',label='Weapon'}}}}
f.editor.Append(items,f.row(),1)
assert(#items==1 and #items[1].items==2)
assert(items[1].items[2].id=='im_edit_open1')
items[1].items[2].onClick(); assert(f.state.levelSelection)
items={{type='row',items={{type='label',label='Weapon'}}}}
f.editor.Append(items,f.row(),1)
assert(#items==3 and items[3].id=='im_edit_level_row')
assert(items[3].items[1].default==10)
assert(f.calls()==0 and f.queued()==0)
''')
run('''
local s=f.select(); f.mode('ignored'); f.editor.Apply(s); f.next()
assert(f.calls()==1 and f.state.message:find('not confirmed',1,true))
assert(f.state.levelSelection==nil)
''')
run('''
local s=f.select(); f.mode('throw'); f.editor.Apply(s); f.next()
assert(f.calls()==1 and f.item.ItemLevel==20 and f.state.message:find('raised an error',1,true))
f.editor.Apply(s); assert(f.queued()==0 and f.pinned()==0)
''')
run('''
local s=f.select(); f.scheduler(true); f.editor.Apply(s)
assert(f.calls()==0 and f.queued()==0 and f.pinned()==0 and not f.state.levelBusy)
''')
run('''
local s=f.select(); assert(s)
f.editor.Open('Cargo',1); f.editor.Apply(s)
assert(f.state.levelSelection==nil and f.calls()==0 and f.queued()==0)
''')
for mutation in [
    'f.switchInventory()', 'f.inv.PrimaryWeapons[1]=setmetatable({address=888},{__index=f.item})',
    'f.item.Seed=124', 'f.item.ItemTemplateID="reused_address"',
]:
    run('''
local items={{type='row',items={{type='label',label='Weapon'}}}}
f.editor.Append(items,f.row(),1)
''' + mutation + '''
items[1].items[2].onClick()
assert(f.state.levelSelection==nil and f.calls()==0 and f.queued()==0,'STALE_RENDER_ROW_ACCEPTED')
''')
assert source.count('            ItemMgr.levelSelection = nil\n            AB.seen')==2
scan_start=source.find('    local LevelCargoDiagnostics=')
if scan_start<0: scan_start=source.index('    local function ScanCargo()')
scan=source[scan_start:source.index('    local function ScanMaterials()')]
scan_deps=r'''
local MaxRows=250
local function Addr(o) return tostring(o:GetAddress()) end
local function ItemName(o) return o.ItemTemplateID end
'''
scan_expose=r'''
return {item=item,inv=inv,state=ItemMgr,editor=LevelEditor,scan=ScanCargo,
 render=function(row)
  local items={{type='row',items={{type='label',label='Weapon'}}}}
  LevelEditor.Append(items,row,1);return items
 end,
 drain=function() local q=queue;queue={};for _,fn in ipairs(q) do inGame=true;fn();inGame=false end end,
 mode=function(v) mode=v end,calls=function() return nativeCalls end}
'''
rt=LuaRuntime(unpack_returned_tuples=True)
rt.globals().f=rt.execute(fixture+scan_deps+block+scan+scan_expose)
rt.execute(r'''
-- Reproduce the actual equipped -> cargo transition; a general Cargo entry
-- must retain an edit button after native category validation.
f.item.equipped=true;f.inv.Cargo={}
local rows=f.scan();assert(rows[2].arrName=='PrimaryWeapons')
local controls=f.render(rows[2]);controls[1].items[2].onClick()
assert(f.state.levelSelection==nil)
f.item.equipped=false;f.inv.PrimaryWeapons={};f.inv.Cargo={f.item}
rows=f.scan();assert(#rows==2 and rows[2].arrName=='Cargo' and rows[2].item==f.item)
controls=f.render(rows[2]);assert(#controls[1].items==2,'CARGO_EQUIPMENT_EDIT_MISSING')
controls[1].items[2].onClick();assert(f.state.levelSelection.arrayName=='Cargo')
f.editor.Apply(f.state.levelSelection);f.drain()
assert(f.calls()==1 and f.item.ItemLevel==20)
-- Consumables, commodities, missing/unknown classification are never accepted.
for _,category in ipairs({8,9,10,11}) do
 f.item.equipmentCategory=category
 rows=f.scan();assert(#f.render(rows[2])[1].items==1)
end
f.item.equipmentCategory=nil;rows=f.scan();assert(#f.render(rows[2])[1].items==1)
f.item.equipmentCategory=0;f.mode('classification_error')
assert(#f.render(rows[2])[1].items==1)
f.mode('success')
for category=0,7 do
 f.item.equipmentCategory=category;assert(#f.render(rows[2])[1].items==2)
end
-- Classification is checked again at Apply, not trusted from the old row.
f.item.equipmentCategory=0;controls=f.render(rows[2]);controls[1].items[2].onClick()
f.item.equipmentCategory=9;f.editor.Apply(f.state.levelSelection);f.drain()
assert(f.calls()==1)
''')
print('PASS: actual cargo scan/equipped-to-cargo relocation, native equipment-category validation, non-equipment refusal and changed-category cancellation.')
print('PASS: full monolith compiles; game-thread-only writes, current ship/item '
      'identity, optimistic level checks, equipped exclusion, invalid numbers, '
      'lifecycle cancellation, deduplication, native readback and scheduler cleanup.')
