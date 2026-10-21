"""Build a separate UI/layout revision; never edit the installed mod."""
from pathlib import Path
import hashlib
ROOT=Path(__file__).resolve().parents[1]
source=(ROOT.parent/'EquipmentLevelCandidate/CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
assert hashlib.sha256(source.encode()).hexdigest().upper()=='C1E6EE9303413E9D5E8FB9DECF4D64D77FD5220E9E8BE99E5DCF59C83C990BC5'
fragment=(ROOT/'tools/item_layout.fragment.lua').read_text(encoding='utf-8')
anchor='    function ItemMgr.Select(view)'
assert source.count(anchor)==1
source=source.replace(anchor,fragment+'\n'+anchor)
start=source.index('                    local n=0\n                    for _,e in ipairs(rows) do',source.index('    function ItemMgr.Tick(force)'))
end=source.index('\n                end\n                items[#items+1] = {type="label",id="im_summary"',start)
source=source[:start]+'                    ItemLayout.Append(items,rows)'+source[end:]
source=source.replace('e.arrName .. ":" .. e.idx .. ":" .. Addr(e.item) .. ":" .. e.name',
    'e.arrName .. ":" .. e.idx .. ":" .. Addr(e.item) .. ":" .. e.name .. ":" .. ItemNum(e.item,"ItemLevel") .. ":" .. ItemNum(e.item,"Amount")')
source=source.replace('if force or fp ~= ItemMgr.fp then','if force or fp ~= ItemMgr.fp then')
anchor='ModMenu.Register({id=SID.items,title="ITEM MANAGER",tab="Items",items=items,hideHeader=true})'
assert source.count(anchor)==1
source=source.replace(anchor,'ModMenu.Register({id=SID.items,title="ITEM MANAGER",tab="Items",items=items,hideHeader=true,preserveScroll=ItemMgr.renderedView==current})\n            ItemMgr.renderedView=current')
source=source.replace('Isolated equipment level candidate','Compact item overview + cargo sorting + level editor',1)
(ROOT/'CheatMenu/Scripts/main.lua').write_text(source,encoding='utf-8',newline='\n')

ui=(ROOT.parents[1]/'ControlDeck/shared/ES2TrainerUI/ES2TrainerUI.lua').read_text(encoding='utf-8')
assert hashlib.sha256(ui.encode()).hexdigest().upper()=='601397287D17E9248B69BBC0D3EDFAD077D4C37CE6712F64BB71064F749A0E4C'
anchor='    local iid = tostring(item.id or "")'
assert ui.count(anchor)==1
ui=ui.replace(anchor,(ROOT/'tools/sort_icon.fragment.lua').read_text(encoding='utf-8')+'\n'+(ROOT/'tools/tile_build.fragment.lua').read_text(encoding='utf-8')+'\n'+anchor)
anchor='    local parentLayout = ctx.layout\n    ctx.layout = nil\n    umg.AddToContent(ctx, rowBox, { fillVertical = false })'
assert ui.count(anchor)==1
ui=ui.replace(anchor,anchor+'\n'+(ROOT/'tools/grid_leading.fragment.lua').read_text(encoding='utf-8'))
anchor='    umg.AddToContent(ctx, headerBtn, { fillVertical = true })'
assert ui.count(anchor)==1
ui=ui.replace(anchor,(ROOT/'tools/fold_header.fragment.lua').read_text(encoding='utf-8'))
start=ui.index('    local headerBtn =',ui.index('function Fold.build('))
end=ui.index('\n    local body =',start)
old_header=ui[start:end].replace('    local headerBtn =','    headerBtn =',1).replace('    local mark =','    mark =',1)
ui=ui[:start]+'    local headerBtn,mark\n    if item.dividerHeader==true then\n'+(ROOT/'tools/divider_header.fragment.lua').read_text(encoding='utf-8')+'\n    else\n'+old_header+'\n    end\n'+ui[end:]
anchor='    local reg = Registry()\n    for i, child in ipairs(item.items) do'
start=ui.index('function Fold.validate(');end=ui.index('function Fold.seed(',start)
chunk=ui[start:end];assert chunk.count(anchor)==1
chunk=chunk.replace(anchor,'    local reg = Registry()\n    for i, control in ipairs(item.headerItems or {}) do\n        if control.type~="button" then error(prefix.." headerItems supports buttons only") end\n        reg.get("button").validate(control,sectionId,i)\n    end\n    for i, child in ipairs(item.items) do')
ui=ui[:start]+chunk+ui[end:]
anchor='        onToggle = section.onToggle,\n        tab = Tabs.ResolveSectionTab(S, section),'
assert ui.count(anchor)==1
ui=ui.replace(anchor,'        onToggle = section.onToggle,\n        preserveScroll = section.preserveScroll==true,\n        tab = Tabs.ResolveSectionTab(S, section),')
anchor='function M.BuildContent(S)\n    if not IsValid(S.contentBox) then return end'
assert ui.count(anchor)==1
ui=ui.replace(anchor,anchor+'\n'+(ROOT/'tools/scroll_capture.fragment.lua').read_text(encoding='utf-8'))
anchor='    local rightScroll = Construct("/Script/UMG.ScrollBox", bodyOutline, "ES2UI_ContentScroll_" .. suffix)'
assert ui.count(anchor)==1
ui=ui.replace(anchor,anchor+'\n    S.contentScroll=rightScroll\n    S.contentScrollTab=S.activeTab')
anchor='    root:AddChildToVerticalBox(footer)\nend\n\nfunction M.Teardown(S)'
assert ui.count(anchor)==1
ui=ui.replace(anchor,'    root:AddChildToVerticalBox(footer)\n'+(ROOT/'tools/scroll_restore.fragment.lua').read_text(encoding='utf-8')+'\nend\n\nfunction M.Teardown(S)')
anchor='    S.contentBox = nil\n    S.menuCanvas = nil'
assert ui.count(anchor)==1
ui=ui.replace(anchor,'    S.contentBox = nil\n    S.contentScroll=nil\n    S.contentScrollTab=nil\n    S.pendingScrollRestore=nil\n    S.menuCanvas = nil')
(ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').write_text(ui,encoding='utf-8',newline='\n')
print('Generated separate compact item UI candidate. Installed Lua/UI untouched.')
