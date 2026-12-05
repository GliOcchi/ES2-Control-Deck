"""Compose reviewed inline editor components without enabling runtime modules."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
ROADMAP=ROOT.parent
source=(ROADMAP.parent/'ControlDeck/CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
level=(ROADMAP/'EquipmentLevelCandidate/CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
level=level[level.index('    -- LEVEL_EDITOR_CANDIDATE_BEGIN:'):level.index('    -- LEVEL_EDITOR_CANDIDATE_END')+len('    -- LEVEL_EDITOR_CANDIDATE_END')]
attribute=(ROADMAP/'AttributeRollCandidate/tools/attribute_editor.fragment.lua').read_text(encoding='utf-8')
catalyst=(ROADMAP/'CatalystInspectorCandidate/tools/catalyst_inspector.fragment.lua').read_text(encoding='utf-8')
fragments=[]
for name,fragment in [('LevelEditor',level),('AttributeEditor',attribute),('CatalystInspector',catalyst)]:
    # Forms append labels/rows. Subsequent buttons must still target the cargo row.
    import re
    fragment,n=re.subn(r'function '+name+r'\.Append\(items,row,(number|num)\)',r'function '+name+r'.Append(items,row,\1,controls)',fragment)
    if not n:
        fragment,n=re.subn(r'function '+name+r'\.Append\(items,row,(\w+)\)',r'function '+name+r'.Append(items,row,\1,controls)',fragment)
    assert n==1
    fragment,n=re.subn(r'local controls\s*=\s*items\[#items\]\.items',r'controls=controls or items[#items].items',fragment)
    assert n==1
    fragments.append(fragment)
coordination=r'''
    -- EQUIPMENT_COORDINATION_BEGIN: one visible selection across all three tools.
    do
        local levelOpen,attributeOpen,catalystOpen=LevelEditor.Open,AttributeEditor.Open,CatalystInspector.Open
        local function clear()
            ItemMgr.levelSelection=nil
            ItemMgr.attributeSelection=nil
            CatalystInspector.Cancel()
            ItemMgr.levelStatus=nil
            ItemMgr.attributeStatus=nil
            ItemMgr.catalystStatus=nil
            ItemMgr.fp=nil
        end
        function LevelEditor.Open(...)
            clear()
            return levelOpen(...)
        end
        function AttributeEditor.Open(...)
            clear()
            return attributeOpen(...)
        end
        function CatalystInspector.Open(...)
            -- Keep the one-query admission gate even when the button is clicked rapidly.
            if ItemMgr.catalystRequest then return end
            clear()
            return catalystOpen(...)
        end
    end
    -- EQUIPMENT_COORDINATION_END
'''
anchor='    function ItemMgr.Select(view)'
assert source.count(anchor)==1
source=source.replace(anchor,'\n'.join(fragments)+coordination+'\n'+anchor)
anchor='group[#group+1] = { item=item, name=ItemName(item), arrName=arrName, idx=i }'
assert source.count(anchor)==1
source=source.replace(anchor,anchor[:-2]+', inventory=Addr(inv) }')
anchor='''                                {type="label",id=qid,label=CargoText(e.item),width=70},
                            }}'''
assert source.count(anchor)==1
source=source.replace(anchor,anchor+'''
                            local editorControls=items[#items].items
                            LevelEditor.Append(items,e,n,editorControls)
                            AttributeEditor.Append(items,e,n,editorControls)
                            CatalystInspector.Append(items,e,n,editorControls)''')
clear='ItemMgr.levelSelection=nil; ItemMgr.attributeSelection=nil; ItemMgr.catalystResult=nil; ItemMgr.catalystRequest=nil'
source=source.replace('        ItemMgr.view = view','        '+clear+'\n        ItemMgr.view = view')
anchor='            AB.seen, AP.seen, CT.fp = {}, {}, nil'
assert source.count(anchor)==2
source=source.replace(anchor,'            '+clear+'\n'+anchor)
source=source.replace('local function DisableAllRuntimeEffects()','local function DisableAllRuntimeEffects()\n    '+clear)
source=source.replace('ModMenu.OnOpen(function()','ModMenu.OnOpen(function()\n    '+clear+'\n    ItemMgr.fp=nil')
source=source.replace('{type="label",id="im_status",label=""}',
    '{type="label",id="im_status",label=ItemMgr.levelStatus or ItemMgr.attributeStatus or ItemMgr.catalystStatus or ""}')
source=source.replace('SHIP CARGO  /  READ ONLY','SHIP CARGO  /  EQUIPMENT EDITOR')
source=source.replace('Live contents of your currently selected ship. No editing.',
    'Unequipped equipment: native level, bounded attribute ranges and catalyst inspection.')
source=source.replace('Item Manager scroll retention + vendor refresh + HugRail','Isolated integrated equipment editor',1)
(ROOT/'CheatMenu/Scripts/main.lua').write_text(source,encoding='utf-8',newline='\n')
print('Generated integrated equipment editor; installed stable script unchanged.')
