"""Inline the read-only catalyst inspector into a separate stable-baseline copy."""
from pathlib import Path
import argparse
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline',type=Path,default=ROOT.parents[1]/'ControlDeck/CheatMenu/Scripts/main.lua')
source=parser.parse_args().baseline.read_text(encoding='utf-8')
fragment=(ROOT/'tools/catalyst_inspector.fragment.lua').read_text(encoding='utf-8')
row_anchor='group[#group+1] = { item=item, name=ItemName(item), arrName=arrName, idx=i }'
assert source.count(row_anchor)==1
source=source.replace(row_anchor,'group[#group+1] = { item=item, name=ItemName(item), arrName=arrName, idx=i, inventory=Addr(inv) }')
source=source.replace('    function ItemMgr.Select(view)',fragment+'\n    function ItemMgr.Select(view)')
source=source.replace('        ItemMgr.view = view','        ItemMgr.catalystResult = nil\n        ItemMgr.catalystRequest = nil\n        ItemMgr.view = view')
source=source.replace('{type="label",id="im_status",label=""}','{type="label",id="im_status",label=ItemMgr.catalystStatus or ""}')
source=source.replace('SHIP CARGO  /  READ ONLY','SHIP CARGO  /  CATALYST INSPECTOR')
source=source.replace('Live contents of your currently selected ship. No editing.',
    'Inspect installed and native compatible catalysts on unequipped equipment.')
anchor='''                                {type="label",id=qid,label=CargoText(e.item),width=70},
                            }}'''
assert source.count(anchor)==1
source=source.replace(anchor,anchor+'\n                            CatalystInspector.Append(items,e,n)')
old='            AB.seen, AP.seen, CT.fp = {}, {}, nil'
assert source.count(old)==2
source=source.replace(old,'            ItemMgr.catalystResult = nil\n        ItemMgr.catalystRequest = nil\n'+old)
source=source.replace('local function DisableAllRuntimeEffects()',
    'local function DisableAllRuntimeEffects()\n    ItemMgr.catalystResult = nil\n        ItemMgr.catalystRequest = nil')
source=source.replace('ModMenu.OnOpen(function()',
    'ModMenu.OnOpen(function()\n    ItemMgr.catalystResult = nil\n        ItemMgr.catalystRequest = nil\n    ItemMgr.fp = nil')
source=source.replace('-- ES2 Control Deck v0.6.3.1 BETA | Item Manager scroll retention + vendor refresh + HugRail',
    '-- ES2 Control Deck v0.6.3.1 BETA | Isolated read-only catalyst inspector')
with (ROOT/'CheatMenu/Scripts/main.lua').open('w',encoding='utf-8',newline='\n') as out:
    out.write(source)
print('Generated isolated inline catalyst inspector; stable source unchanged.')
