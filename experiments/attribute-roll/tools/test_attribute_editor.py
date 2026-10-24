"""Exercise actual generated UI callbacks with read-only reflected-object proxies."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().source=source
lua.execute('local fn,err=load(source); assert(fn,err)')
block=source.split('-- ATTRIBUTE_ROLL_CANDIDATE_BEGIN:',1)[1]
block=block[block.index('\n'):].split('-- ATTRIBUTE_ROLL_CANDIDATE_END',1)[0]
fixture=r'''
local TrainerMasterEnabled=true
local CATS={{arrays={'PrimaryWeapons','Shields'}}}
local SID={items='items'}
local ItemMgr={view='cargo',Tick=function() end}
local PinnedFns,queue={},{}
local input=75
local menu,tab=true,'Items'
local inGame,scheduleError=false,false
local calls=0
local mode='success'
local function object(id)
 local o={valid=true,address=id}
 function o:GetAddress() return self.address end
 return o
end
local backing={valid=true,address=41,ItemAttributeID='damage',MinValue=10,MaxValue=50,ValuePositionInRange=0.25}
local valueBacking={BaseValue=20,Modifiers={}}
backing.Value=setmetatable({},{__index=valueBacking,__newindex=function() error('Direct buffable write forbidden') end})
function backing:GetAddress() return self.address end
local attribute=setmetatable({},{__index=backing,__newindex=function() error('Direct attribute write forbidden') end})
local item=object(40)
item.ItemTemplateID='weapon_01'; item.Seed=123; item.ItemLevel=10
item.Rarity=2; item.Grade=0; item.Catalysts={}; item.InstalledChipIDs={}; item.AffixID='None'
item.Attributes={attribute}; item.equipped=false
function item:IsEquipped() return self.equipped end
function item:SetAttribute(id,wanted)
 assert(inGame,'mutation must execute in the game thread')
 assert(id=='damage','wrong native attribute identifier')
 calls=calls+1
 if mode=='ignored' then return false end
 valueBacking.BaseValue=wanted
 backing.ValuePositionInRange=(wanted-backing.MinValue)/(backing.MaxValue-backing.MinValue)
 if mode=='throw_after' then error('exception after side effect') end
 if mode=='bounds_changed' then backing.MaxValue=100 end
 return mode~='false_mutated'
end
local inv=object(30); inv.PrimaryWeapons={item}; inv.Cargo={item}
local pd=object(20)
local gi=object(10); gi.PlayerData=pd
local function Valid(o) return o and o.valid==true end
local function ReadProp(o,k) return o and o[k] end
local function FTextStr(s) return type(s)=='string' and s or nil end
local function RefreshRefs() end
local function GetGI() return gi end
local function GetShipInventory() return inv end
local function ArrayAt(a,i) return a and a[i] end
local function Status(s) ItemMgr.message=s end
local function StaticFindObject() return {GetAttributeTemplate=function() return {Name='Damage'} end} end
local ModMenu={Get=function() return input end,IsOpen=function() return menu end,GetTab=function() return tab end}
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
 editor=AttributeEditor,state=ItemMgr,item=item,inv=inv,gi=gi,
 attribute=backing,value=valueBacking,
 row=function() return {arrName='PrimaryWeapons',idx=1,item=item,inventory=tostring(inv.address)} end,
 form=function()
  local items={{type='row',items={{type='label',label='Weapon'}}}}
  local row={arrName='PrimaryWeapons',idx=1,item=item,inventory=tostring(inv.address)}
  AttributeEditor.Append(items,row,1)
  items[1].items[2].onClick()
  items={{type='row',items={{type='label',label='Weapon'}}}}
  AttributeEditor.Append(items,row,1)
  return items
 end,
 apply=function(items)
  for _,row in ipairs(items) do
   for _,control in ipairs(row.items or {}) do
    if control.id=='im_attr_apply1' then control.onClick(); return end
   end
  end
  error('No eligible Apply control')
 end,
 input=function(v) input=v end,
 master=function(v) TrainerMasterEnabled=v end,
 menu=function(v) menu=v end,
 tab=function(v) tab=v end,
 mode=function(v) mode=v end,
 scheduler=function(v) scheduleError=v end,
 switchInventory=function() inv=object(999); inv.PrimaryWeapons={item} end,
 calls=function() return calls end,
 queued=function() return #queue end,
 pinned=function() local n=0; for _ in pairs(PinnedFns) do n=n+1 end; return n end,
 next=function() local fn=table.remove(queue,1); assert(fn); inGame=true; fn(); inGame=false end,
 object=object
}
'''
def run(case):
    rt=LuaRuntime(unpack_returned_tuples=True)
    rt.globals().f=rt.execute(fixture+block+expose)
    rt.execute(case)

run('''
local form=f.form()
assert(#form==3 and #form[1].items==2)
assert(form[3].items[1].label=='Damage' and form[3].items[2].default==25)
for _,v in pairs(f.state.attributeSelection.item) do assert(type(v)~='table' and type(v)~='userdata') end
f.apply(form); f.apply(form); assert(f.queued()==1 and f.calls()==0)
f.next(); assert(f.calls()==1 and f.value.BaseValue==40 and f.attribute.ValuePositionInRange==0.75)
assert(f.attribute.MinValue==10 and f.attribute.MaxValue==50 and f.pinned()==0 and not f.state.attributeBusy)
f.apply(form); assert(f.queued()==0)
''')
for mutation in [
    'f.switchInventory()', 'f.gi.PlayerData=f.object(333)',
    'f.item.Seed=124', 'f.item.ItemLevel=11', 'f.item.Rarity=3', 'f.item.Grade=1',
    'f.item.ItemTemplateID="other"', 'f.item.equipped=true',
    'f.item.Catalysts={"catalyst_test"}', 'f.item.InstalledChipIDs={"chip_test"}', 'f.item.AffixID="prefix_test"',
    'f.value.Modifiers={1}', 'f.value.Modifiers=nil', 'f.value.BaseValue=21',
    'f.attribute.address=42', 'f.attribute.ItemAttributeID="other"',
    'f.attribute.MinValue=11', 'f.attribute.MaxValue=60', 'f.attribute.ValuePositionInRange=0.5',
    'f.item.Attributes[2]=f.item.Attributes[1]',
    'f.state.attributeSelection=nil', 'f.state.view="materials"',
    'f.master(false)', 'f.menu(false)', 'f.tab("Stats")',
]:
    run('local form=f.form(); f.apply(form); '+mutation+'; f.next(); '
        'assert(f.calls()==0 and not f.state.attributeBusy and f.pinned()==0)')
for mutation in [
    'f.item.equipped=true', 'f.item.equipped=nil', 'f.item.Catalysts=nil',
    'f.item.AffixID=nil', 'f.item.InstalledChipIDs=nil',
]:
    run(mutation+'; f.form(); assert(f.state.attributeSelection==nil and f.calls()==0)')
for mutation in [
    'f.attribute.MinValue=f.attribute.MaxValue', 'f.attribute.ValuePositionInRange=-0.1',
    'f.attribute.ValuePositionInRange=1.1', 'f.attribute.ValuePositionInRange=0/0',
    'f.value.BaseValue=math.huge', 'f.value.Modifiers={1}',
    'f.attribute.MinValue=-3e38; f.attribute.MaxValue=3e38; f.value.BaseValue=-1.5e38',
    'f.attribute.MinValue=0; f.attribute.MaxValue=1e-40; f.value.BaseValue=2.5e-41',
    'f.item.Attributes[2]={ItemAttributeID="DAMAGE"}',
]:
    run(mutation+'; local form=f.form(); assert(#form==3 and form[3].type=="label" and f.calls()==0)')
for number in ['-1','101','0/0','math.huge','"invalid"']:
    run('local form=f.form(); f.input('+number+'); f.apply(form); assert(f.queued()==0 and f.calls()==0)')
for number in ['0','100','37.5']:
    run('local form=f.form(); f.input('+number+'); f.apply(form); f.next(); assert(f.calls()==1 and f.state.message:find("[OK]",1,true))')
for mode in ['ignored','throw_after','bounds_changed']:
    run('local form=f.form(); f.mode("'+mode+'"); f.apply(form); f.next(); f.apply(form); '
        'assert(f.calls()==1 and f.queued()==0 and f.state.message:find("[WARN]",1,true))')
run('''
local form=f.form(); f.mode('false_mutated'); f.apply(form); f.next()
assert(f.calls()==1 and f.state.message:find('[OK]',1,true))
''')
run('''
local form=f.form(); f.scheduler(true); f.apply(form)
assert(f.calls()==0 and f.pinned()==0 and not f.state.attributeBusy and f.state.attributeSelection==nil)
''')
run('''
local form=f.form(); assert(f.state.attributeSelection)
f.editor.Open('Cargo',1); f.apply(form)
assert(f.state.attributeSelection==nil and f.calls()==0 and f.queued()==0)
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
assert(f.state.attributeSelection==nil and f.calls()==0 and f.queued()==0,'STALE_RENDER_ROW_ACCEPTED')
''')
assert source.count('            ItemMgr.attributeSelection = nil\n            AB.seen')==2
print('PASS: full Lua 5.4 monolith; actual UI callbacks, scalar current-ship identity, '
      'modifier/affix/chip/catalyst exclusion, duplicate IDs, stale range/state rejection, '
      'game-thread native setter, one-shot effects and verified readback. Engine persistence remains pending.')
