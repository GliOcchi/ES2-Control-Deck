"""Run generated container scan/actions/depletion UI against world fixtures."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua=LuaRuntime(unpack_returned_tuples=True)
lua.eval('function(s) local f,e=load(s); assert(f,e) end')(source)
world=source.split('-- CONTAINER_WORLD_BEGIN:',1)[1].split('\n',1)[1].split('-- CONTAINER_WORLD_END',1)[0]
core=source[source.index('local function MarkRowDone(i)'):source.index('\nRepopulate({})')]
# Membership is inserted between MarkRowDone and Verify; load it once here.
core=core[:core.index('-- CONTAINER_WORLD_BEGIN:')]+core[core.index('-- CONTAINER_WORLD_END')+len('-- CONTAINER_WORLD_END'):]
fixture=r'''
local function object(id)
 return {valid=true,address=id,GetAddress=function(self) return self.address end}
end
local w1,w2=object(100),object(200)
local level1,streamed,other=object(10),object(11),object(20)
level1.OwningWorld=w1;streamed.OwningWorld=w1;other.OwningWorld=w2
local pawn={valid=true,level=level1,GetLevel=function(self) return self.level end}
local all,visible,scans={},0,0
local reads,opened,blasted=0,0,0
local switchDuringEmpty=false
local CT={list={},nm={},hidden={},emptyChecks={},propDumped=true}
local AB={seen={}}
local SID={loot='loot'}
local function Valid(o) return o and o.valid==true end
local function GetPlayerPawn() return pawn end
local function ReadProp(o,k) return o and o[k] end
local function FTextStr(s) return s end
local function FindAllOf(kind) assert(kind=='ItemContainer');scans=scans+1;return all end
local function DistToPawn(o) return o.distance end
local function ContainerName(o) return o.name end
local function IsVerifiedEmptyContainer(o)
 if switchDuringEmpty then pawn.level=other end
 return o.empty==true
end
local function ForEachPropInChain() end
local function PropName() end
local function Sw(id) return {id=id} end
local function SetAutoPick() end
local function SetAutoBlast() end
local ModMenu={SetItemVisible=function() visible=visible+1;return true end,SetLabel=function() end,Register=function() end}
local function actor(id,level,cls)
 local backing=object(id)
 backing.level=level; backing.name='Box '..id;backing.distance=id/100;backing.empty=false
 function backing:GetLevel() return self.level end
 function backing:GetClass() return {GetFName=function() return {ToString=function() return cls or 'BP_ItemContainer_C' end} end} end
 backing.Interact={type=function() return 'UObject' end,GetClass=function() return {GetFName=function() return {ToString=function() return 'InteractComponent' end} end} end}
 backing.OpenContainerAndDropItsLoot=function() blasted=blasted+1 end
 backing.InteractWithContainer=function() opened=opened+1 end
 local proxy=setmetatable({},{__index=backing,__newindex=function() error('Native container state write forbidden') end})
 return proxy,backing
end
'''
expose=r'''
return {world=ContainerWorld,scan=ScanContainers,action=RowAction,tick=VerifyContainerRowsTick,
 ct=CT,pawn=pawn,w1=w1,w2=w2,level=level1,streamed=streamed,other=other,
 actor=actor,all=function(v) all=v end,switchDuringEmpty=function() switchDuringEmpty=true end,
 counts=function() return {opened=opened,blasted=blasted,hidden=visible,scans=scans} end}
'''
f=lua.execute(fixture+world+core+expose)
lua.globals().f=f
lua.execute(r'''
local real,realState=f.actor(1,f.level)
local streamed,streamState=f.actor(2,f.streamed)
local foreign=f.actor(3,f.other)
local template=f.actor(4,nil)
local invalid,bad=f.actor(5,f.level);bad.valid=false
local drone=f.actor(6,f.level,'BP_Cargo_Drone_C')
f.all({real,streamed,foreign,template,invalid,drone});f.scan()
assert(#f.ct.list==2 and f.ct.list[1]==real and f.ct.list[2]==streamed)
assert(f.world.Matches(streamed,f.world.Current()))
f.action(1,'open');f.action(1,'blast')
assert(f.counts().opened==1 and f.counts().blasted==1 and f.counts().hidden==0)
-- Partial cargo remains listed; actual native container flags are read-only.
f.tick();assert(f.counts().hidden==0)
realState.empty=true
f.tick();assert(f.counts().hidden==0)
realState.empty=false
f.tick();realState.empty=true;f.tick();f.tick()
assert(f.counts().hidden==1)
-- Travel invalidates an already rendered source row before either action.
f.pawn.level=f.other
f.action(2,'open');f.action(2,'blast')
assert(f.counts().opened==1 and f.counts().blasted==1)
f.tick();assert(f.counts().hidden==2)
-- No current world: clear list without running another global scan.
f.pawn.level=nil;local before=f.counts().scans;f.scan()
assert(#f.ct.list==0 and f.counts().scans==before)
f.pawn.level=f.level;f.all({streamed});f.scan();assert(#f.ct.list==1)
-- Reentrant state reads may change context; action boundary must check again.
f.switchDuringEmpty();f.action(1,'blast');assert(f.counts().blasted==1)
''')
# Faulting reflection must reject rather than use actor name/outer fallbacks.
lua.execute(r'''
local o={valid=true,GetLevel=function() error('not an actor') end}
assert(f.world.Matches(o,'100')==false)
assert(f.world.Matches(nil,'100')==false)
assert(f.world.Matches(o,nil)==false)
''')
print('PASS: full monolith; actual scan/action/depletion code, phantom/foreign exclusion, streamed levels, travel and reentrant action refusal, missing-world no scan, partial-container debounce and readonly native flags. Gameplay pending.')
