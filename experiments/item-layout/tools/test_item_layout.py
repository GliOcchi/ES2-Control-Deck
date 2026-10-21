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
local function walk(items)
 local result={}
 local function visit(nodes) for _,node in ipairs(nodes or {}) do result[#result+1]=node;visit(node.headerItems);visit(node.items) end end
 visit(items);return result
end
local function cargoNames(items)
 local names={};for _,row in ipairs(walk(items)) do
  if row.id and row.id:match('^im_crow') then names[#names+1]=row.items[1].label end
 end;return table.concat(names,',')
end
local function controls(items,id)
 for _,c in ipairs(walk(items)) do if c.id==id then return c end end
end
local items=f.render()
assert(cargoNames(items)=='Alpha,Alpha,Beta,Medkit,Zebra')
local tiles=0
for _,row in ipairs(walk(items)) do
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
for _,line in ipairs(walk(f.renderRows(gear))) do if line.id and line.id:match('im_grid_EQUIPMENT') then lines[#lines+1]=line end end
assert(#lines==2 and #lines[1].items==4 and #lines[2].items==6)
assert(lines[1].gridLeading==62 and lines[2].gridLeading==0)
local widget,image,texture=f.makeObject(500),f.makeObject(501),f.makeObject(502)
texture.GetClass=function() return {GetFullName=function() return 'Class /Script/Engine.Texture2D' end} end
image.Brush={ResourceObject=texture};widget.ItemRef=gear[1].item;widget.Image_Icon=image
f.nativeWidgets[1]=widget
lines=f.renderRows(gear)
local found=false
for _,line in ipairs(walk(lines)) do for _,c in ipairs(line.items or {}) do
 if c.tile then assert(c.tooltip=='Gun' or c.tooltip=='Module');if c.tileTexture==texture then found=true end end
end end
assert(found,'Read current item icon hard texture from matching native widget')
widget.ItemRef=f.makeObject(9999)
for _,line in ipairs(walk(f.renderRows(gear))) do for _,c in ipairs(line.items or {}) do assert(c.tileTexture==nil) end end
local groups=0
for _,group in ipairs(f.render()) do if group.type=='fold' then groups=groups+1;assert(group.id and group.collapsed==false and #group.items>0) end end
assert(groups==4)
local moduleArrays={'CargoUnits','Sensors','Platings','Shields','EnergyCores','thrusters'}
local moduleRows={}
for i,name in ipairs(moduleArrays) do moduleRows[#moduleRows+1]=f.entry(600+i,name,'Armor',20,name,1,true) end
local ids={}
for _,node in ipairs(walk(f.renderRows(moduleRows))) do if node.tile then ids[#ids+1]=node.id end end
assert(table.concat(ids,',')=='im_slot_EnergyCores_1,im_slot_Shields_1,im_slot_Platings_1,im_slot_Sensors_1,im_slot_thrusters_1,im_slot_CargoUnits_1')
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
  if k=='SetBrushColor' then return function(_,v) self.color=v end end
  if k=='SetBackgroundColor' then return function(_,v) self.background=v end end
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
local overlay=ctrl.sizer.content.content.content
assert(overlay.kind=='/Script/UMG.Overlay' and ctrl.widget.parent==overlay)
assert(ctrl.widget.background.A==0,'Native pale button outline must not cover rarity colors')
assert(ctrl.labelWidget.parent.parent==overlay,'Level badge must be outside Button padding')
assert(ctrl.labelWidget.parent.slot.halign==1 and ctrl.labelWidget.parent.slot.valign==1)
t.build()
local fallback=false;for _,w in ipairs(t.created) do if w.text=='GUN' then fallback=true end end
assert(fallback and #t.ctx.liveControls==2 and t.softCalls()==0)
for _,w in ipairs(t.created) do assert(w.kind~='/Script/UMG.Image') end
for rarity=1,6 do
 t.ctx.item.rarity=rarity;t.build();local badge=t.ctx.liveControls[#t.ctx.liveControls].labelWidget.parent
 local c=badge.color;local lum=.2126*c.R+.7152*c.G+.0722*c.B
 assert(c.A==1 and 1.05/(lum+.05)>6.5,'White-number contrast too low')
end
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
  if k=='SetContent' then return function(_,child) self.content=child;child.parent=self end end
  if k=='SetBrushFromTexture' then return function(_,value,match) assert(value==texture and match==false);self.texture=value end end
  if k=='SetDesiredSizeOverride' then return function(_,v) self.desired=v end end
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
local art=nil;for _,w in ipairs(icons.created) do if rawget(w,'texture') then art=w end end
assert(art and art.parent.parent.parent==c.widget.parent and art.parent.kind=='/Script/UMG.Overlay')
assert(c.sizer.SetWidthOverride==24 and c.sizer.SetHeightOverride==24 and art.desired.X==18 and art.desired.Y==18)
local edges=0;for _,w in ipairs(icons.created) do
 local x,y=rawget(w,'SetWidthOverride'),rawget(w,'SetHeightOverride')
 if (x==18 and y==1) or (x==1 and y==18) then edges=edges+1 end
end;assert(edges==4)
assert(icons.lookups[1]=='/Game/UI/Images/Icons/Sort/icon_sorting_type_28x28_2x.icon_sorting_type_28x28_2x')
icons.setMode('missing');icons.ctx.item.sortIcon='level';icons.ctx.item.label='*';icons.build()
assert(icons.ctx.liveControls[2].labelWidget.text=='*' and icons.ctx.liveControls[2].labelWidget.parent==icons.ctx.liveControls[2].widget.parent)
icons.setMode('wrongclass');icons.build();assert(icons.ctx.liveControls[3].labelWidget.text=='*')
''')
assert 'SoftTexture' not in sort_icon and 'LoadAsset' not in sort_icon
fold_start=ui.index('package.preload["ES2TrainerUI.widgets.fold"] = function(...)\n')
fold_source=ui[fold_start:].split('\n',1)[1].split('\nreturn Fold\nend',1)[0]+'\nreturn Fold\n'
fold_fixture=r'''
local hovered=nil
local function widget(kind)
 local o={kind=kind}
 return setmetatable(o,{__index=function(self,k)
  if k=='AddChildToHorizontalBox' or k=='AddChildToOverlay' then return function(_,child) child.parent=self;return widget('slot') end end
  if k=='SetContent' then return function(_,child) child.parent=self;self.content=child end end
  if k=='SetVisibility' then return function(_,v) self.visibility=v end end
  return function() end
 end})
end
local umg={Construct=function(kind) return widget(kind) end,StyleText=function() end,
 SetLabelText=function(w,v) w.text=v end,AddItemPad=function() end,
 AddToContent=function(ctx,w) w.parent=ctx.contentBox end}
local reg={get=function(kind) return {
 validate=function(item) assert(item.label and (kind~='button' or item.id)) end,
 build=function(ctx)
  local w=widget(kind);w.parent=ctx.contentBox
  if kind=='button' then table.insert(ctx.liveControls,{kind='button',item=ctx.item,widget=w}) end
 end} end}
local input={SuppressPressEdge=function() end,IgnoreClicks=function() end,
 WidgetHovered=function(w) return hovered==w end}
local function require(name)
 if name=='ES2TrainerUI.core.umg' then return umg end
 if name=='ES2TrainerUI.core.input' then return input end
 if name=='ES2TrainerUI.shell.session' then return {VIS_VISIBLE=0,VIS_COLLAPSED=1} end
 if name=='ES2TrainerUI.core.theme' then return {Of=function() return {} end} end
 if name=='ES2TrainerUI.widgets.init' then return reg end
 error(name)
end
local fold=(function()
MODULE
end)()
local item={type='fold',id='cargo',label='CARGO',dividerHeader=true,collapsed=false,
 items={{type='label',label='Body'}},headerItems={{type='button',id='sort',label='#'}}}
local ctx={umg=umg,item=item,contentBox=widget('root'),namePrefix='fold',config={},liveControls={},
 section={id='items'},foldCollapsedByKey={},ValueKey=function(s,i) return s..'.'..i end,Input=input,ReclaimMenuInput=function() end}
return {fold=fold,ctx=ctx,hover=function(w) hovered=w end}
'''.replace('MODULE',fold_source)
rt.globals().foldtest=rt.execute(fold_fixture)
rt.execute(r'''
local f,c=foldtest.fold,foldtest.ctx
f.validate(c.item,'items',1);f.build(c)
local sort,ctrl=c.liveControls[1],c.liveControls[#c.liveControls]
assert(ctrl.kind=='fold' and ctrl.body.visibility==0 and ctrl.mark.text=='-')
assert(sort.widget.parent==ctrl.widget.parent.parent.parent and ctrl.body.parent~=sort.widget.parent)
foldtest.hover(sort.widget);assert(f.pollClick(ctrl,c)==false and ctrl.body.visibility==0)
foldtest.hover(ctrl.widget);assert(f.pollClick(ctrl,c)==true)
assert(ctrl.body.visibility==1 and ctrl.mark.text=='+' and c.foldCollapsedByKey['items.cargo']==true)
c.liveControls={};f.build(c);ctrl=c.liveControls[#c.liveControls]
assert(ctrl.collapsed==true and ctrl.body.visibility==1,'Rebuild must preserve fold state')
foldtest.hover(ctrl.widget);f.pollClick(ctrl,c);assert(ctrl.body.visibility==0 and ctrl.mark.text=='-')
c.item.headerItems[1].type='label';assert(not pcall(function() f.validate(c.item,'items',1) end))
c.item.headerItems[1].type='button';c.item.dividerHeader=false;c.liveControls={};f.build(c)
assert(c.liveControls[#c.liveControls].kind=='fold','Legacy fold header still builds')
''')
print('PASS r6: divider headers with leading-only toggle, state retention and independent cargo sort; legacy fold compatibility; 24px/18px geometry and art edge cover; approved palette/order/icon/scroll tests and both monolith compilations retained. Runtime visual verification pending.')
