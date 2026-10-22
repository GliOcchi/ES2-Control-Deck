"""Inline read-only native crafting preflight into the reviewed Unified r2."""
from pathlib import Path
import hashlib

ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'UnifiedItemEditorCandidate'
source=(BASE/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
assert hashlib.sha256(source.encode()).hexdigest()=='459aa9d54b9fe4e8d1796471d603a92cfea11e84c99cf42d6947ae7234f5247a'
anchor='        function CatalystInspector.Append(items,row,number)'
assert source.count(anchor)==1
source=source.replace(anchor,(ROOT/'tools/crafting_costs.fragment.lua').read_text(encoding='utf-8')+'\n'+anchor)
anchor='''            for _,entry in ipairs(result.compatible) do
                items[#items+1]={type="label",label=entry.name.." ["..entry.id.."]"}
            end'''
assert source.count(anchor)==1
source=source.replace(anchor,'''            for n,entry in ipairs(result.compatible) do
                local key,expected=entry.id,result.state
                items[#items+1]={type="row",items={{type="label",label=entry.name,fill=true},
                    {type="button",id="im_cat_cost"..n,label="COSTS",tooltip="Read native fabrication and application costs.",
                    onClick=function() CatalystInspector.ReadCosts(key,expected) end}}}
            end''')
anchor='    function ItemMgr.Tick(force)\n        if ItemMgr.editorOpening then return end'
assert source.count(anchor)==1
source=source.replace(anchor,anchor+'\n        if ItemMgr.catalystCostRequest then return end -- Render the completed query once, without an interim scroll rebuild.')
anchor='        if force or fp ~= ItemMgr.fp then'
assert source.count(anchor)==1
source=source.replace(anchor,'''        if current=="editor" and ItemMgr.catalystDetail then
            current="catalyst_cost"
            fp=fp.."|catalyst_cost|"..ItemMgr.catalystDetail.id
        end
'''+anchor)
anchor='            if current=="editor" then'
assert source.count(anchor)==1
source=source.replace(anchor,'''            if current=="catalyst_cost" then
                items={}
                CatalystInspector.RenderCosts(items)
            elseif current=="editor" then''')
anchor='''        function CatalystInspector.Cancel()
            ItemMgr.catalystRequest=nil'''
assert source.count(anchor)==1
source=source.replace(anchor,'''        function CatalystInspector.Cancel()
            ItemMgr.catalystDetail=nil
            ItemMgr.catalystCostRequest=nil
            ItemMgr.catalystCost=nil
            ItemMgr.catalystRequest=nil''')
for name,data in [('CheatMenu/Scripts/main.lua',source.encode()),
                  ('shared/ES2TrainerUI/ES2TrainerUI.lua',(BASE/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes())]:
    dest=ROOT/name;dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(data)
print('Generated isolated read-only catalyst cost candidate. No installed file changed.')
