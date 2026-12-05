"""Run actual composed panel/callbacks and native mocks, with no game actions."""
from pathlib import Path
import ast,sys
ROOT=Path(__file__).resolve().parents[1];ROADMAP=ROOT.parent
sys.path.insert(0,str(ROADMAP.parent/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
ui=(ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_text(encoding='utf-8')
lua=LuaRuntime(unpack_returned_tuples=True)
lua.eval('function(s) local f,e=load(s);assert(f,e) end')(source)
lua.eval('function(s) local f,e=load(s);assert(f,e) end')(ui)
def block(begin,end):return source.split('-- '+begin,1)[1].split('\n',1)[1].split('-- '+end,1)[0]
tree=ast.parse((ROADMAP/'EquipmentLevelCandidate/tools/test_level_editor.py').read_text(encoding='utf-8'))
fixture=next(ast.literal_eval(n.value) for n in tree.body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='fixture' for t in n.targets))
augmentation=r'''
local function Addr(o) return tostring(o:GetAddress()) end
local function ItemName(o) return o.Name or 'Weapon' end
local function ItemNum(o,k) return type(o[k])=='number' and math.floor(o[k]) or 0 end
item.Rarity=2;item.Grade=0;item.Catalysts={};item.InstalledChipIDs={};item.AffixID='None'
local attr=object(60);attr.ItemAttributeID='damage';attr.MinValue=10;attr.MaxValue=50
attr.ValuePositionInRange=.25;attr.Value={BaseValue=20,Modifiers={}};item.Attributes={attr}
local attrCalls,queries=0,0
function item:SetAttribute(id,wanted)
 assert(inGame and id=='damage');attrCalls=attrCalls+1
 attr.Value.BaseValue=wanted;attr.ValuePositionInRange=(wanted-10)/40
end
function host:GetAttributeTemplate() return {Name='Damage'} end
function host:GetCompatibleCatalystsForItem(target,rarity,unlocked,owned)
 assert(inGame and target==item and rarity==2 and unlocked==false and owned==false)
 queries=queries+1;local result=object(80);local entry=object(81)
 entry.ItemTemplateID='cat_test';entry.Name='Test catalyst';result.Cargo={entry};return result
end
local fields={}
local ViewRows={};local MaxRows=250;local registered=nil
local function CargoText(o) return 'Lv '..ItemNum(o,'ItemLevel') end
local function ScanCargo() return {{item=item,arrName='Cargo',idx=1,inventory=tostring(inv.address),name='Weapon'}},'fp:'..item.ItemLevel,nil,1 end
local function ScanMaterials() return {},'materials',nil,0 end
local function RefreshQuantityLabels() end
ModMenu.Register=function(spec) registered=spec end
ModMenu.Get=function(_,id) return fields[id] end
ModMenu.Set=function(_,id,v) fields[id]=v end
local function controls(items,id)
 for _,c in ipairs(items or {}) do
  if c.id==id then return c end
  local result=controls(c.items,id) or controls(c.headerItems,id);if result then return result end
 end
end
'''
blocks='\n'.join([block('LEVEL_EDITOR_CANDIDATE_BEGIN','LEVEL_EDITOR_CANDIDATE_END'),block('ATTRIBUTE_ROLL_CANDIDATE_BEGIN','ATTRIBUTE_ROLL_CANDIDATE_END'),block('CATALYST_INSPECTOR_BEGIN','CATALYST_INSPECTOR_END'),block('UNIFIED_ITEM_PANEL_BEGIN','UNIFIED_ITEM_PANEL_END'),block('ITEM_LAYOUT_BEGIN','ITEM_LAYOUT_END')])
blocks+='\n'+source[source.index('    function ItemMgr.Tick(force)'):source.index('    -- Seed a hidden-tab placeholder;')]
expose=r'''
local function row() return {arrName='Cargo',idx=1,item=item,inventory=tostring(inv.address)} end
return {panel=ItemPanel,state=ItemMgr,item=item,inv=inv,attr=attr,fields=fields,
 open=function() ItemPanel.SelectCallback(row())() end,
 render=function() local out={};ItemPanel.Render(out);return out end,
 find=controls,queries=function() return queries end,attrCalls=function() return attrCalls end,
 levelCalls=function() return nativeCalls end,registered=function() return registered end,
 list=function() local out={};ItemLayout.Append(out,ScanCargo());return out end,
 drain=function() while #queue>0 do inGame=true;table.remove(queue,1)();inGame=false end end,
 describe=function() return AttributeEditor.Describe(item,1) end,
 audit=function() AttributeEditor.Audit(item) end,
 nativeMode=function(v) mode=v end,master=function(v) TrainerMasterEnabled=v end,
 menu=function(v) open=v end,scheduler=function(v) scheduleError=v end}
'''
def fresh():return lua.execute(fixture+augmentation+blocks+expose)
lua.globals().f=fresh()
lua.execute(r'''
f.open();assert(f.state.editorSelection and f.state.levelSelection and f.state.attributeSelection)
assert(f.registered() and f.find(f.registered().items,'im_editor_back'))
assert(f.fields.im_edit_level==10 and f.fields.im_attr_value1==20)
local view=f.render()
assert(f.find(view,'im_editor_back') and f.find(view,'im_edit_level') and f.find(view,'im_attr_value1'))
assert(not f.find(view,'im_edit_open0') and not f.find(view,'im_attr_open0'))
f.drain();assert(f.queries()==1 and f.state.catalystResult.compatible[1].name=='Test catalyst')
local field=f.find(f.render(),'im_attr_value1');assert(field.min==10 and field.max==50 and field.default==20)
f.fields.im_attr_value1=30;f.find(f.render(),'im_attr_apply1').onClick();f.drain()
assert(f.attrCalls()==1 and f.attr.Value.BaseValue==30 and f.attr.ValuePositionInRange==.5)
f.find(f.render(),'im_editor_refresh').onClick();f.drain()
f.fields.im_edit_level=12;f.find(f.render(),'im_edit_apply').onClick();f.drain()
assert(f.levelCalls()==1 and f.item.ItemLevel==12)
f.find(f.render(),'im_editor_back').onClick();assert(f.state.editorSelection==nil and f.state.attributeSelection==nil and f.state.catalystResult==nil)
''')
lua.globals().f=fresh()
lua.execute(r'''
f.item.equipped=true;f.open();assert(f.state.editorSelection and not f.state.levelSelection)
local out=f.render();assert(not f.find(out,'im_edit_apply') and not f.find(out,'im_attr_apply1'))
f.drain();assert(f.queries()==0 and f.attrCalls()==0 and f.levelCalls()==0)
''')
for mutation in ['f.item.Seed=999','f.inv.address=999','f.item.equipped=true','f.master(false)','f.menu(false)']:
    lua.globals().f=fresh()
    lua.execute('f.open();f.drain();f.find(f.render(),"im_attr_apply1").onClick();'+mutation+';f.drain();assert(f.attrCalls()==0)')
lua.globals().f=fresh()
lua.execute('f.open();f.panel.Close();f.drain();assert(f.state.editorSelection==nil and f.state.catalystResult==nil and f.queries()==0)')
lua.globals().f=fresh()
lua.execute('f.nativeMode("classification_error");f.open();assert(f.state.editorSelection==nil)')
lua.globals().f=fresh()
lua.execute('f.open();f.drain();f.fields.im_attr_value1=500;f.find(f.render(),"im_attr_apply1").onClick();f.drain();assert(f.attrCalls()==0)')
lua.globals().f=fresh()
lua.execute('f.open();f.drain();local out=f.render();f.find(out,"im_attr_apply1").onClick();f.find(out,"im_edit_apply").onClick();f.drain();assert(f.attrCalls()==1 and f.levelCalls()==0 and f.state.catalystResult==nil)')
lua.globals().f=fresh()
lua.execute('local out=f.list();assert(not f.find(out,"im_edit_open1"));f.find(out,"im_item_open1").onClick();assert(f.find(f.registered().items,"im_editor_back"));f.panel.Close();f.state.Tick(true);assert(f.find(f.registered().items,"im_item_open1"))')
for mutation,reason in [('f.attr.MaxValue=10','Fixed native range'),('f.attr.Value.Modifiers={1}','Active modifiers'),('f.attr.ValuePositionInRange=-1','Roll outside native limits'),('f.attr.Value.BaseValue=22','Base differs from native roll')]:
    lua.globals().f=fresh()
    lua.execute(mutation+';local editable,reason=f.describe();assert(editable==false and reason=='+repr(reason)+');f.audit();assert(f.attrCalls()==0 and f.levelCalls()==0)')
assert 'LevelEditor.Append(cargoBody' not in source
assert 'onClick=ItemPanel.SelectCallback(row)' in source
assert source.count('ItemMgr.CloseEditor()')>=4
print('PASS full Lua compilation; dedicated current-cargo item panel, absolute-value native attribute setter/readback, level setter, catalyst query, name/slot click wiring, equipped read-only, back/refresh, reset of input defaults, stale/disabled/equipped/scheduled cancellation and classifier failure. Engine persistence and real query remain runtime tests; no catalyst mutation enabled.')
