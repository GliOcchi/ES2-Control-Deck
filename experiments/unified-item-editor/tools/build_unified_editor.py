"""Derive a dedicated item screen from the approved r6 UI, preserving native guards."""
from pathlib import Path
import hashlib,re
ROOT=Path(__file__).resolve().parents[1];ROADMAP=ROOT.parent
source=(ROADMAP/'ItemLayoutCandidate/CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
assert hashlib.sha256(source.encode()).hexdigest()=='7fbc7758ade8294844a8f6b169ca4b6b90c6bef7e508ae9e351b064520fc4866'
level=source[source.index('        local function cargoEquipment('):source.index('        local function identity(',source.index('-- LEVEL_EDITOR_CANDIDATE_BEGIN'))]
components=[]
for directory,name in [('AttributeRollCandidate','attribute_editor.fragment.lua'),('CatalystInspectorCandidate','catalyst_inspector.fragment.lua')]:
    fragment=(ROADMAP/directory/'tools'/name).read_text(encoding='utf-8')
    anchor='        for _,name in ipairs(CATS[1].arrays) do allowed[name]=true end'
    assert fragment.count(anchor)==1
    fragment=fragment.replace(anchor,anchor+'\n        allowed.Cargo=true\n'+level)
    anchor='            if not Valid(pd) or not Valid(item) then return nil end'
    assert fragment.count(anchor)==1
    fragment=fragment.replace(anchor,anchor+'\n            if arrayName=="Cargo" and not cargoEquipment(item) then return nil end')
    if directory=='AttributeRollCandidate':
        start=fragment.index('        local function inspect(');end=fragment.index('        local function report(',start)
        inspect=fragment[start:end]
        inspect=inspect.replace('then return nil end','then return nil,"Attribute unavailable" end')
        inspect=inspect.replace('if occurrences~=1 then return nil,"Attribute unavailable" end','if occurrences~=1 then return nil,"Ambiguous attribute" end')
        inspect=inspect.replace('if length(ReadProp(value,"Modifiers"))~=0 then return nil,"Attribute unavailable" end','if length(ReadProp(value,"Modifiers"))~=0 then return nil,"Active modifiers" end')
        anchor='''            if not (finite(lo) and finite(hi) and finite(base) and finite(position))
                or hi<=lo or not finite(hi-lo) or position<0 or position>1 then return nil,"Attribute unavailable" end'''
        assert inspect.count(anchor)==1
        inspect=inspect.replace(anchor,'''            if not (finite(lo) and finite(hi) and finite(base) and finite(position)) or not finite(hi-lo) then return nil,"Range unreadable" end
            if hi<=lo then return nil,"Fixed native range" end
            if position<0 or position>1 then return nil,"Roll outside native limits" end''')
        inspect=inspect.replace('then return nil end','then return nil,"Range not representable" end')
        inspect=inspect.replace('math.abs(base)*0.00001) then return nil,"Attribute unavailable" end','math.abs(base)*0.00001) then return nil,"Base differs from native roll" end')
        fragment=fragment[:start]+inspect+(ROOT/'tools/attribute_audit.fragment.lua').read_text(encoding='utf-8')+'\n'+fragment[end:]
        anchor='            local percent=tonumber(ModMenu.Get(SID.items,fieldId))'
        fragment=fragment.replace(anchor,anchor+'\n            if AttributeEditor.absoluteInput and finite(percent) then percent=100*(percent-attributeSnapshot.min)/(attributeSnapshot.max-attributeSnapshot.min) end')
        fragment=fragment.replace('label="Position within each native range (0–100%). Lower may be better for some attributes."','label="Edit native base values within their current limits. Lower may be better for some attributes."')
        fragment=fragment.replace('{type="label",label=name,fill=true}', '{type="label",label=name.."  ["..string.format("%.6g",snapshot.min).." – "..string.format("%.6g",snapshot.max).."]",fill=true}')
        fragment=fragment.replace('label="%",default=snapshot.position*100,min=0,max=100', 'label="Value",default=snapshot.base,min=snapshot.min,max=snapshot.max')
        fragment=fragment.replace('report("[WARN] Enter a range position from 0 to 100%.")','report(AttributeEditor.absoluteInput and "[WARN] Enter a value within the shown limits." or "[WARN] Enter a range position from 0 to 100%.")')
        fragment=fragment.replace('report("[OK] Attribute range position updated to "..tostring(percent).."%.")','report(AttributeEditor.absoluteInput and ("[OK] Attribute base value updated to "..tostring(wanted)..".") or ("[OK] Attribute range position updated to "..tostring(percent).."%."))')
    components.append(fragment)
anchor='    -- ITEM_LAYOUT_BEGIN:'
assert source.count(anchor)==1
source=source.replace(anchor,'\n'.join(components)+'\n'+(ROOT/'tools/panel.fragment.lua').read_text(encoding='utf-8')+'\n'+anchor)
source=source.replace('ItemMgr.levelSelection=nil\n                    local item,current=resolve',
    'ItemMgr.levelSelection=nil\n                    ItemMgr.attributeSelection=nil;ItemMgr.catalystResult=nil;ItemMgr.catalystRequest=nil\n                    local item,current=resolve')
source=source.replace('ItemMgr.attributeSelection=nil -- Consume before native effects or delegates.',
    'ItemMgr.attributeSelection=nil -- Consume before native effects or delegates.\n                    ItemMgr.catalystResult=nil;ItemMgr.catalystRequest=nil')
source=source.replace('variant="secondary",onClick=function() end}', 'variant="secondary",onClick=ItemPanel.IsEquipment(item) and ItemPanel.SelectCallback(row) or function() end}')
source=source.replace('{type="label",label=row.name,fill=true}', '{type=ItemPanel.IsEquipment(row.item) and "button" or "label",id="im_item_open"..n,label=row.name,fill=true,onClick=ItemPanel.SelectCallback(row)}')
source=source.replace('if ok and equipped==false then LevelEditor.Append(cargoBody,row,n) end','-- Item names and overview slots open the dedicated editor.')
source=source.replace('    function ItemMgr.Tick(force)','    function ItemMgr.Tick(force)\n        if ItemMgr.editorOpening then return end')
anchor='        local current = ItemMgr.view\n        if force or fp ~= ItemMgr.fp then'
assert source.count(anchor)==1
source=source.replace(anchor,'        local current = ItemMgr.view\n        if current=="cargo" and ItemMgr.editorSelection then\n            current="editor"\n            fp=fp.."|editor|"..tostring(ItemMgr.editorSelection.item).."|"..tostring(ItemMgr.levelStatus).."|"..tostring(ItemMgr.attributeStatus).."|"..tostring(ItemMgr.catalystStatus)\n        end\n        if force or fp ~= ItemMgr.fp then')
anchor='            if current == "cargo" then'
assert source.count(anchor)==1
source=source.replace(anchor,'            if current=="editor" then\n                ItemPanel.Render(items)\n            elseif current == "cargo" then')
source=source.replace('preserveScroll=ItemMgr.renderedView==current','preserveScroll=ItemMgr.renderedView==current')
source=re.sub(r'^( +)ItemMgr.levelSelection = nil$',r'\1ItemMgr.CloseEditor()\n\1ItemMgr.levelSelection = nil',source,flags=re.MULTILINE)
source=source.replace('local function DisableAllRuntimeEffects()','local function DisableAllRuntimeEffects()\n    ItemMgr.CloseEditor()')
(ROOT/'CheatMenu/Scripts/main.lua').write_text(source,encoding='utf-8',newline='\n')
ui=(ROADMAP/'ItemLayoutCandidate/shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()
assert hashlib.sha256(ui).hexdigest()=='a6ea0036a83f2041339e6918a5338a0d08ca89d46829449e1434ab4f6a98628a'
(ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').write_bytes(ui)
print('Generated separate unified editor; installed files unchanged. Catalyst mutation not enabled.')
