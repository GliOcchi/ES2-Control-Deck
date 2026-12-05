"""Generate an isolated list/action world-membership filter from stable Lua."""
from pathlib import Path
import argparse
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline',type=Path,default=ROOT.parents[1]/'ControlDeck/CheatMenu/Scripts/main.lua')
source=parser.parse_args().baseline.read_text(encoding='utf-8')
fragment=(ROOT/'tools/container_world.fragment.lua').read_text(encoding='utf-8')
anchor='local function VerifyContainerRowsTick()'
assert source.count(anchor)==1
source=source.replace(anchor,fragment+'\n'+anchor+'\n    local currentWorld=ContainerWorld.Current()\n    if not currentWorld then return end')
anchor='''            if not Valid(obj) then
                MarkRowDone(i)
            elseif IsVerifiedEmptyContainer(obj) then'''
assert source.count(anchor)==1
source=source.replace(anchor,'''            if not Valid(obj) or not ContainerWorld.Matches(obj,currentWorld) then
                MarkRowDone(i)
            elseif IsVerifiedEmptyContainer(obj) then''')
anchor='''local function RowAction(i, mode)
    local obj = CT.list[i]'''
assert source.count(anchor)==1
source=source.replace(anchor,anchor+'\n    if not ContainerWorld.CanAct(obj) then return end')
for native in ['obj:OpenContainerAndDropItsLoot()', 'obj:InteractWithContainer(ic, pawn)']:
    anchor='pcall(function() '+native+' end)'
    # Touch only the list's RowAction body, never automatic blast logic.
    start=source.index('local function RowAction(i, mode)')
    end=source.index('local function Repopulate(found)',start)
    action=source[start:end]
    assert action.count(anchor)==1
    action=action.replace(anchor,'pcall(function() if ContainerWorld.CanAct(obj) then '+native+' end end)')
    source=source[:start]+action+source[end:]
anchor='''function ScanContainers()

    local arr = nil'''
assert source.count(anchor)==1
source=source.replace(anchor,'''function ScanContainers()
    local currentWorld=ContainerWorld.Current()
    if not currentWorld then
        CT.list, CT.nm, CT.hidden, CT.emptyChecks = {}, {}, {}, {}
        CT.fp=nil
        Repopulate({})
        return
    end
    local arr = nil''')
anchor='''    local found, emptied = {}, 0
    for _, obj in ipairs(arr) do
        if Valid(obj) then'''
assert source.count(anchor)==1
source=source.replace(anchor,'''    local found, emptied = {}, 0
    for _, obj in ipairs(arr) do
        if Valid(obj) and ContainerWorld.Matches(obj,currentWorld) then''')
source=source.replace('Item Manager scroll retention + vendor refresh + HugRail','Isolated container world membership candidate',1)
(ROOT/'CheatMenu/Scripts/main.lua').write_text(source,encoding='utf-8',newline='\n')
print('Generated isolated container membership candidate; stable source unchanged.')
