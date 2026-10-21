"""Actual renderer/sorting/scroll fixtures; r2 forbids native texture access."""
from pathlib import Path
import ast,sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
main=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
ui=(ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_text(encoding='utf-8')
rt=LuaRuntime(unpack_returned_tuples=True)
compile_lua=rt.eval('function(s) local f,e=load(s);assert(f,e) end')
compile_lua(main);compile_lua(ui)
def block(source,begin,end):return source.split('-- '+begin,1)[1].split('\n',1)[1].split('-- '+end,1)[0]
oldtest=(ROOT.parent/'EquipmentLevelCandidate/tools/test_level_editor.py').read_text(encoding='utf-8')
fixture=next(ast.literal_eval(n.value) for n in ast.parse(oldtest).body if isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id=='fixture' for t in n.targets))
setup=r'''
local ViewRows={}
local MaxRows=250
local function Addr(o) return tostring(o:GetAddress()) end
local function ItemName(o) return o.Name or o.ItemTemplateID end
local function ItemNum(o,k) return type(o[k])=='number' and math.floor(o[k]) or 0 end
local function CargoText(o) return 'Lv '..ItemNum(o,'ItemLevel') end
local templateReads=0
function host:GetItemTemplate(id) templateReads=templateReads+1;error('unsafe native template icon access') end
local nativeWidgets={}
local function FindAllOf(class) assert(class=='WG_Item_Icon_C');return nativeWidgets end
local function entry(id,name,kind,level,arr,idx,equipped)
 local o=object(id);o.Name=name;o.ItemTemplateID='item_'..id;o.Seed=id;o.ItemLevel=level;o.Rarity=3;o.Amount=2
 o.equipmentCategory=kind=='Weapon' and 0 or kind=='Armor' and 6 or 9
 o.IsEquipped=function() return equipped==true end
 o.GetCategoryName=function() return kind end;o.GetSubCategoryName=function() return '' end
 return {item=o,name=name,arrName=arr,idx=idx,inventory='30'}
end
local rows={entry(40,'Zebra','Weapon',20,'Cargo',1,false),entry(41,'Alpha','Weapon',20,'Cargo',2,false),
 entry(42,'Beta','Armor',10,'Cargo',3,false),entry(43,'Alpha','Armor',5,'Cargo',4,false),
 entry(44,'Medkit','Consumable',0,'Cargo',5,false),entry(45,'Equipped gun','Weapon',20,'PrimaryWeapons',1,true),
 entry(46,'Shield','Armor',20,'Shields',1,true),entry(47,'Boost','Consumable',0,'Consumables',1,true),
 entry(48,'EMP','Device',0,'Devices',1,true)}
inv.Cargo={};for i=1,5 do inv.Cargo[i]=rows[i].item end
local lastRegistered=nil
ModMenu.Register=function(spec) lastRegistered=spec end
local function RefreshQuantityLabels() end
'''
level=block(main,'LEVEL_EDITOR_CANDIDATE_BEGIN','LEVEL_EDITOR_CANDIDATE_END')
layout=block(main,'ITEM_LAYOUT_BEGIN','ITEM_LAYOUT_END')
scan=main[main.index('    local LevelCargoDiagnostics='):main.index('    local function ScanMaterials()')]
tick=main[main.index('    function ItemMgr.Tick(force)'):main.index('    -- Seed a hidden-tab placeholder;')]
expose=r'''
local function render() local items={};ViewRows={};ItemLayout.Append(items,rows);return items end
return {render=render,layout=ItemLayout,state=ItemMgr,rows=rows,tick=ItemMgr.Tick,registered=function() return lastRegistered end,templateReads=function() return templateReads end,
 entry=entry,nativeWidgets=nativeWidgets,makeObject=object,renderRows=function(rows) local items={};ItemLayout.Append(items,rows);return items end}
'''
rt.globals().f=rt.execute(fixture+setup+level+layout+scan+tick+expose)
rt.execute(r'''
local function cargoNames(items)
 local names={};for _,row in ipairs(items) do
  if row.id and row.id:match('^im_crow') then names[#names+1]=row.items[1].label end
 end;return table.concat(names,',')
end
local function controls(items,id)
 for _,row in ipairs(items) do for _,c in ipairs(row.items or {}) do if c.id==id then return c end end end
end
local items=f.render()
assert(cargoNames(items)=='Alpha,Alpha,Beta,Medkit,Zebra')
local tiles=0
for _,row in ipairs(items) do
 if row.id and row.id:match('^im_grid_') then
  for _,c in ipairs(row.items) do
   tiles=tiles+1;assert(c.tile and c.tooltip and c.id:match('^im_slot_'))
   assert(not c.id:match('edit'));c.onClick()
  end
 end
end
assert(tiles==4 and controls(items,'im_sort_type') and controls(items,'im_sort_level'))
f.layout.sort='type';items=f.render()
assert(cargoNames(items)=='Alpha,Beta,Medkit,Alpha,Zebra')
f.layout.sort='level';items=f.render()
assert(cargoNames(items)=='Alpha,Zebra,Beta,Alpha,Medkit')
assert(controls(items,'im_sort_level').active and not controls(items,'im_sort_type').active)
-- Rendering/sorting must never replace the original Cargo index with display rank.
local nativeSlot=controls(items,'im_edit_open1')
nativeSlot.onClick();assert(f.state.levelSelection.index==2 and f.state.levelSelection.arrayName=='Cargo')
-- Actual Tick requests scroll retention only for rebuilds within the same view.
f.state.renderedView=nil;f.state.fp=nil;f.tick(true);assert(f.registered().preserveScroll==false)
f.tick(true);assert(f.registered().preserveScroll==true)
controls(f.render(),'im_sort_level').onClick();assert(f.layout.sort=='name')
assert(f.templateReads()==0,'Native template access must be absent, not protected with pcall')
assert(controls(items,'im_sort_type').label=='#' and controls(items,'im_sort_type').sortIcon=='type')
assert(controls(items,'im_sort_level').label=='*' and controls(items,'im_sort_level').tooltip)
local gear={}
for i=1,4 do gear[#gear+1]=f.entry(100+i,'Gun','Weapon',20,'PrimaryWeapons',i,true) end
for i=1,6 do gear[#gear+1]=f.entry(110+i,'Module','Armor',20,'Shields',i,true) end
local lines={}
for _,line in ipairs(f.renderRows(gear)) do if line.id and line.id:match('im_grid_EQUIPMENT') then lines[#lines+1]=line end end
assert(#lines==2 and #lines[1].items==4 and #lines[2].items==6)
assert(lines[1].gridLeading==62 and lines[2].gridLeading==0)
local widget,image,texture=f.makeObject(500),f.makeObject(501),f.makeObject(502)
texture.GetClass=function() return {GetFullName=function() return 'Class /Script/Engine.Texture2D' end} end
image.Brush={ResourceObject=texture};widget.ItemRef=gear[1].item;widget.Image_Icon=image
f.nativeWidgets[1]=widget
lines=f.renderRows(gear)
local found=false
for _,line in ipairs(lines) do for _,c in ipairs(line.items or {}) do
 if c.tile then assert(c.tooltip=='Gun' or c.tooltip=='Module');if c.tileTexture==texture then found=true end end
end end
assert(found,'Read current item icon hard texture from matching native widget')
widget.ItemRef=f.makeObject(9999)
for _,line in ipairs(f.renderRows(gear)) do for _,c in ipairs(line.items or {}) do assert(c.tileTexture==nil) end end
''')

capture=block(ui,'ITEM_SCROLL_CAPTURE_BEGIN','ITEM_SCROLL_CAPTURE_END')
restore=block(ui,'ITEM_SCROLL_RESTORE_BEGIN','ITEM_SCROLL_RESTORE_END')
scroll_fixture=r'''
local queue={}
local Util={PinFn=function(f) return f end}
local function ExecuteInGameThreadWithDelay(ms,f) assert(ms==32);queue[#queue+1]=f end
local function IsValid(o) return o and o.valid==true end
local Tabs={SectionVisible=function(s,section) return s.activeTab==section.tab end}
local function scroll(offset,ready)
 return {valid=true,offset=offset,ready=ready,GetScrollOffset=function(self) return self.offset end,
 SetScrollOffset=function(self,v) self.offset=self.ready and v or 0 end}
end
local S={activeTab='Items',menuOpen=true,contentGen=1,sections={{tab='Items',preserveScroll=true}}}
S.contentScroll=scroll(875,true);S.contentScrollTab='Items'
local function rebuild()
CAPTURE
 local rightScroll=scroll(0,false)
 S.contentGen=S.contentGen+1;S.contentScroll=rightScroll;S.contentScrollTab=S.activeTab
RESTORE
 return rightScroll
end
return {s=S,rebuild=rebuild,drain=function() local q=queue;queue={};for _,fn in ipairs(q) do fn() end end}
'''.replace('CAPTURE',capture).replace('RESTORE',restore)
rt.globals().g=rt.execute(scroll_fixture)
rt.execute(r'''
local a=g.rebuild();assert(a.offset==0)
local b=g.rebuild();b.ready=true
g.drain();assert(b.offset==875 and a.offset==0 and g.s.pendingScrollRestore==nil)
local c=g.rebuild();c.ready=true;g.s.activeTab='Other';g.drain();assert(c.offset==0)
g.s.activeTab='Items';g.s.contentScroll.offset=600;g.s.contentScroll.ready=true
g.s.sections[1].preserveScroll=false;local d=g.rebuild();d.ready=true;g.drain();assert(d.offset==0)
g.s.sections[1].preserveScroll=true;g.s.contentScroll.offset=333
local e=g.rebuild();e.ready=true;g.s.contentScroll=nil;g.s.menuOpen=false;g.drain();assert(e.offset==0)
''')

tile=block(ui,'ITEM_TILE_BEGIN','ITEM_TILE_END')
tile_fixture=r'''
local created,tooltip={},nil
local softCalls=0
local function widget(kind,name)
 local o={kind=kind,name=name}
 return setmetatable(o,{__index=function(self,k)
  if k=='SetBrushFromSoftTexture' then return function() softCalls=softCalls+1;error('unsafe soft texture setter') end end
  if k=='SetPadding' and kind=='Button' then return nil end
  if k=='SetWidthOverride' then return function(_,v) self.width=v end end
  if k=='SetHeightOverride' then return function(_,v) self.height=v end end
  if k=='AddChildToOverlay' then return function(_,child) child.parent=self;local slot=widget('slot',name..'_slot');child.slot=slot;return slot end end
  if k=='SetHorizontalAlignment' then return function(_,v) self.halign=v end end
  if k=='SetVerticalAlignment' then return function(_,v) self.valign=v end end
  if k=='SetContent' then return function(_,child) self.content=child;child.parent=self end end
  return function() end
 end})
end
local umg={Construct=function(kind,outer,name) local o=widget(kind,name);created[#created+1]=o;return o end,
 SetLabelText=function(o,text) o.text=text end,StyleText=function() end,
 CreateTextButton=function(outer,name,text) local b=widget('Button',name);local t=widget('Text',name..'_level');t.text=text;return b,t end,
 ApplyNativeTooltip=function(_,text) tooltip=text end,AddToContent=function() end}
local ctx={umg=umg,item={tile=true,label='20',tileFallback='GUN',tileQuantity='2',rarity=3,tooltip='Weapon',icon='native-soft'},
 config={colors={}},contentBox={},namePrefix='test',liveControls={},section={id='items'}}
local function build()
 local item=ctx.item
TILE
end
return {build=build,created=created,ctx=ctx,softCalls=function() return softCalls end,tooltip=function() return tooltip end}
'''.replace('TILE',tile)
rt.globals().t=rt.execute(tile_fixture)
rt.execute(r'''
t.build();assert(#t.ctx.liveControls==1 and t.tooltip()=='Weapon')
assert(t.ctx.liveControls[1].labelWidget.text=='20')
assert(t.ctx.liveControls[1].sizer.width==56 and t.ctx.liveControls[1].sizer.height==56)
local ctrl=t.ctx.liveControls[1]
local overlay=ctrl.sizer.content.content
assert(overlay.kind=='/Script/UMG.Overlay' and ctrl.widget.parent==overlay)
assert(ctrl.labelWidget.parent.parent==overlay,'Level badge must be outside Button padding')
assert(ctrl.labelWidget.parent.slot.halign==1 and ctrl.labelWidget.parent.slot.valign==1)
t.build()
local fallback=false;for _,w in ipairs(t.created) do if w.text=='GUN' then fallback=true end end
assert(fallback and #t.ctx.liveControls==2 and t.softCalls()==0)
for _,w in ipairs(t.created) do assert(w.kind~='/Script/UMG.Image') end
''')
assert 'GetItemTemplate' not in layout and '.Icon' not in layout
assert 'SetBrushFromSoftTexture' not in tile
sort_icon=block(ui,'ITEM_SORT_ICON_BEGIN','ITEM_SORT_ICON_END')
icon_fixture=r'''
local mode='valid'
local lookups,created={},{}
local class={GetFullName=function() return mode=='wrongclass' and 'Class /Script/Engine.Material' or 'Class /Script/Engine.Texture2D' end}
local texture={IsValid=function() return true end,GetClass=function() return class end}
local function StaticFindObject(path) lookups[#lookups+1]=path;if mode~='missing' then return texture end end
local function widget(kind)
 local o={kind=kind}
 return setmetatable(o,{__index=function(self,k)
  if k=='SetPadding' and kind=='Button' then return nil end
  if k=='AddChildToOverlay' then return function(_,child) child.parent=self;return widget('slot') end end
  if k=='SetContent' then return function(_,child) self.content=child end end
  if k=='SetBrushFromTexture' then return function(_,value,match) assert(value==texture and match==false);self.texture=value end end
  if k=='SetWidthOverride' or k=='SetHeightOverride' then return function(_,v) self[k]=v end end
  return function() end
 end})
end
local umg={Construct=function(kind) local o=widget(kind);created[#created+1]=o;return o end,
 CreateTextButton=function(_,_,text) local b,l=widget('Button'),widget('Text');l.text=text;b.content=l;return b,l end,
 SetLabelText=function(w,text) w.text=text end,StyleText=function() end,
 ApplyNativeTooltip=function(b,text) b.tooltip=text end,AddToContent=function() end}
local Button={applyChrome=function() end}
local ctx={item={sortIcon='type',label='#',tooltip='Sort by type'},config={colors={}},contentBox={},namePrefix='sort',liveControls={},section={id='items'}}
local function build()
 local item=ctx.item
SORT
end
ctx.umg=umg
return {build=build,ctx=ctx,created=created,lookups=lookups,setMode=function(m) mode=m end}
'''.replace('SORT',sort_icon)
rt.globals().icons=rt.execute(icon_fixture)
rt.execute(r'''
icons.build();local c=icons.ctx.liveControls[1]
assert(c.widget.tooltip=='Sort by type')
local art=nil;for _,w in ipairs(icons.created) do if w.texture then art=w end end
assert(art and art.parent==c.widget.parent and art.parent.kind=='/Script/UMG.Overlay')
assert(icons.lookups[1]=='/Game/UI/Images/Icons/Sort/icon_sorting_type_28x28_2x.icon_sorting_type_28x28_2x')
icons.setMode('missing');icons.ctx.item.sortIcon='level';icons.ctx.item.label='*';icons.build()
assert(icons.ctx.liveControls[2].labelWidget.text=='*' and icons.ctx.liveControls[2].labelWidget.parent==icons.ctx.liveControls[2].widget.parent)
icons.setMode('wrongclass');icons.build();assert(icons.ctx.liveControls[3].labelWidget.text=='*')
''')
assert 'SoftTexture' not in sort_icon and 'LoadAsset' not in sort_icon
print('PASS r4: full compilation; name-only hover, native widget item/texture matching, no stale/foreign-item icon reuse; fixed outer overlays with level top-left and sort art outside Button padding; 56px/4-over-6 and sort/slot/scroll fixtures retained. No template or soft-texture calls. Runtime visual verification pending.')
