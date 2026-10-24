"""Run all component regressions plus real composed UI selection/cancellation."""
from pathlib import Path
import ast,re,sys
ROOT=Path(__file__).resolve().parents[1]
ROADMAP=ROOT.parent
sys.path.insert(0,str(ROADMAP.parent/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')

tests=[('EquipmentLevelCandidate','test_level_editor.py'),('AttributeRollCandidate','test_attribute_editor.py'),('CatalystInspectorCandidate','test_catalyst_inspector.py')]
for folder,name in tests:
    path=ROADMAP/folder/'tools'/name
    code=path.read_text(encoding='utf-8')
    anchor="source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')"
    assert code.count(anchor)==1
    code=code.replace(anchor,'source=COMPOSED_SOURCE')
    # The composite clears all selections in one statement; retain behavioral
    # regressions, not the component's exact whitespace/count assertion.
    code=re.sub(r"^assert source\.count\([^\n]+\)==2$",'',code,flags=re.MULTILINE)
    exec(compile(code,str(path),'exec'),{'__file__':str(path),'COMPOSED_SOURCE':source})

original=(ROADMAP/'EquipmentLevelCandidate/tools/test_level_editor.py').read_text(encoding='utf-8')
fixture=next(ast.literal_eval(node.value) for node in ast.parse(original).body if isinstance(node,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='fixture' for t in node.targets))
augmentation=r'''
item.Rarity=2;item.Grade=0;item.Catalysts={};item.InstalledChipIDs={};item.AffixID='None'
local attr=object(60);attr.ItemAttributeID='damage';attr.MinValue=10;attr.MaxValue=50
attr.ValuePositionInRange=0.25;attr.Value={BaseValue=20,Modifiers={}}
item.Attributes={attr}
local attrCalls,queryCalls=0,0
function item:SetAttribute(id,wanted)
 assert(inGame and id=='damage');attrCalls=attrCalls+1
 attr.Value.BaseValue=wanted;attr.ValuePositionInRange=(wanted-10)/40
 return true
end
function host:GetAttributeTemplate() return {Name='Damage'} end
function host:GetCompatibleCatalystsForItem(target,rarity,unlocked,owned)
 assert(inGame and target==item and rarity==2 and not unlocked and not owned)
 queryCalls=queryCalls+1
 local catalog=object(70);local result=object(80)
 result.ItemTemplateID='cat_native';result.Name='Native catalyst';catalog.Cargo={result}
 return catalog
end
'''
def fragment(begin,end):
    text=source.split('-- '+begin+':',1)[1].split('\n',1)[1]
    return text.split('-- '+end,1)[0]
blocks='\n'.join([fragment('LEVEL_EDITOR_CANDIDATE_BEGIN','LEVEL_EDITOR_CANDIDATE_END'),fragment('ATTRIBUTE_ROLL_CANDIDATE_BEGIN','ATTRIBUTE_ROLL_CANDIDATE_END'),fragment('CATALYST_INSPECTOR_BEGIN','CATALYST_INSPECTOR_END'),fragment('EQUIPMENT_COORDINATION_BEGIN','EQUIPMENT_COORDINATION_END')])
render_calls=re.search(r'local editorControls=items\[#items\]\.items\n\s+LevelEditor.Append[^\n]+\n\s+AttributeEditor.Append[^\n]+\n\s+CatalystInspector.Append[^\n]+',source)[0]
expose=r'''
local function render()
 local items={{type='row',items={{type='label',label='Weapon'}}}}
 local e={arrName='PrimaryWeapons',idx=1,item=item,inventory=tostring(inv.address)}
 local n=1
RENDER_CALLS
 return items
end
local function click(items,id)
 for _,row in ipairs(items) do
  for _,control in ipairs(row.items or {}) do
   if control.id==id then assert(control.type=='button');control.onClick();return end
  end
 end
 error('Missing button '..id)
end
return {render=render,click=click,state=ItemMgr,item=item,inv=inv,attr=attr,
 input=function(v) value=v end,
 counts=function() return {level=nativeCalls,attr=attrCalls,query=queryCalls,pending=#queue} end,
 drain=function() local q=queue;queue={}; for _,fn in ipairs(q) do inGame=true;fn();inGame=false end end,
 pins=function() return next(PinnedFns) end}
'''.replace('RENDER_CALLS',render_calls)
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().f=lua.execute(fixture+augmentation+blocks+expose)
lua.execute(r'''
local rows=f.render()
assert(#rows==1 and #rows[1].items==4)
local ids={};for _,c in ipairs(rows[1].items) do if c.id then assert(not ids[c.id]);ids[c.id]=true end end
f.click(rows,'im_edit_open1')
rows=f.render();assert(#rows==3 and #rows[1].items==4)
f.click(rows,'im_edit_apply');assert(f.counts().pending==1)
-- Switching tools consumes the old form and prevents a queued level mutation.
f.click(rows,'im_attr_open1');f.drain()
assert(f.counts().level==0 and f.state.levelSelection==nil and f.state.attributeSelection)
rows=f.render();assert(#rows==3 and #rows[1].items==4)
f.input(50);f.click(rows,'im_attr_apply1')
f.click(rows,'im_catalyst_open1');f.click(rows,'im_catalyst_open1')
assert(f.counts().pending==2 and f.state.attributeSelection==nil)
f.drain();assert(f.counts().attr==0 and f.counts().query==1)
rows=f.render();assert(#rows==4 and #rows[1].items==4)
assert(rows[4].label=='Native catalyst [cat_native]')
-- Opening a level form must remove catalyst results without losing row buttons.
f.click(rows,'im_edit_open1');rows=f.render();assert(#rows==3 and #rows[1].items==4)
assert(f.state.catalystResult==nil)
f.input(12);f.click(rows,'im_edit_apply');f.drain();assert(f.item.ItemLevel==12 and f.counts().level==1)
rows=f.render();f.click(rows,'im_attr_open1');rows=f.render()
f.input(75);f.click(rows,'im_attr_apply1');f.drain()
assert(f.counts().attr==1 and f.attr.Value.BaseValue==40)
-- A pending catalog query is invalidated before another tool can use its data.
rows=f.render();f.click(rows,'im_catalyst_open1');f.click(rows,'im_edit_open1');f.drain()
assert(f.counts().query==1 and f.state.catalystResult==nil and f.state.levelSelection)
-- Old callbacks cannot retarget a newly selected ship/inventory.
rows=f.render();f.inv.address=1234;f.click(rows,'im_attr_open1')
assert(f.state.levelSelection==nil and f.state.attributeSelection==nil)
assert(f.pins()==nil)
''')
print('PASS integrated editor: three buttons retain original cargo row; one form at a time, cross-tool pending operations cancelled, no catalog polling, correct successful native level/attribute/query callbacks. Not runtime validated.')
