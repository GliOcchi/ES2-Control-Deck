"""Exercise the actual inline harvest implementation with a bounded actor fixture."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
source=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua=LuaRuntime(unpack_returned_tuples=True)
lua.globals().source=source
lua.execute('local fn,err=load(source); assert(fn,err)')
block=source.split('-- HARVEST_CANDIDATE_BEGIN:',1)[1]
block=block[block.index('\n'):].split('-- HARVEST_CANDIDATE_END',1)[0]
fixture=r'''
local TrainerMasterEnabled=true
local notification,poll
local scans,checks=0,0
local all={}
local base={valid=true}
local function Valid(o) return o~=nil and o.valid==true end
local function object(id)
 local o={valid=true,id=id}
 function o:GetAddress() return self.id end
 return o
end
local ownWorld=object(1)
local pawn=object(2)
pawn.position={X=0,Y=0,Z=0}
pawn.level={OwningWorld=ownWorld}
function pawn:GetLevel() return self.level end
function pawn:K2_GetActorLocation() return self.position end
local function GetPlayerPawn() return pawn end
local function StaticFindObject(path) assert(path=='/Script/ES2.MinableBase'); return base end
local function FindAllOf(name) assert(name=='MinableBase'); scans=scans+1; return all end
local function NotifyOnNewObject(path,fn)
 assert(path=='/Script/ES2.MinableBase' and notification==nil)
 notification=fn
end
local function PinFn(fn) return fn end
local function LoopInGameThreadWithDelay(delay,fn) assert(delay==500); poll=fn; return 1 end
local function LoopAsync() error('unexpected fallback') end
local function ExecuteInGameThread() error('unexpected fallback') end
local function print() end
'''
expose=r'''
return {
 state=AutoHarvest,enable=AutoHarvest.Set,reset=AutoHarvest.Reset,tick=poll,
 notify=notification,existing=all,pawn=pawn,world=ownWorld,
 scans=function() return scans end,
 checks=function() return checks end,
 master=function(on) TrainerMasterEnabled=on end,
 object=object,
 node=function(id,x)
  local o=object(id)
  o.native=true; o.RemainingYield=10; o.MinedPercentage=0
  o.position={X=x or 0,Y=0,Z=0}; o.level={OwningWorld=ownWorld}; o.calls=0
  function o:GetLevel() return self.level end
  function o:K2_GetActorLocation() return self.position end
  function o:IsA(cls) checks=checks+1; assert(cls==base); return self.native end
  function o:OnAutoHarvesting()
   self.calls=self.calls+1
   if self.throw then error('native event error') end
   self.RemainingYield=self.RemainingYield-1
  end
  return o
 end
}
'''
def run(case):
    rt=LuaRuntime(unpack_returned_tuples=True)
    rt.globals().f=rt.execute(fixture+block+expose)
    rt.execute(case)

run('''
local a=f.node(10); f.existing[1]=a
f.tick(); f.notify(a); assert(f.scans()==0 and #f.state.entries==0 and a.calls==0)
f.enable(true); f.tick(); assert(f.scans()==1 and a.calls==1)
f.notify(a); f.notify(a); assert(#f.state.entries==1)
f.tick(); assert(a.calls==2 and f.scans()==1)
f.enable(false); f.tick(); assert(#f.state.entries==0 and a.calls==2)
''')
run('''
f.enable(true)
local inside=f.node(10,200000); local outside=f.node(11,200001)
local otherWorld=f.node(12); otherWorld.level.OwningWorld=f.object(999)
local impostor=f.node(13); impostor.native=false
local invalid=f.node(14); invalid.valid=false
for _,o in ipairs({inside,outside,otherWorld,impostor,invalid}) do f.notify(o) end
f.tick()
assert(inside.calls==1 and outside.calls==0 and otherWorld.calls==0 and impostor.calls==0 and invalid.calls==0)
''')
run('''
f.enable(true)
local a=f.node(10); a.RemainingYield=0; f.notify(a)
for i=1,3 do f.tick() end
assert(a.calls==0 and #f.state.entries==1)
a.RemainingYield=2; f.tick(); assert(a.calls==1)
f.tick(); f.tick(); f.tick(); f.tick(); f.tick()
assert(a.calls==2 and #f.state.entries==0)
''')
run('''
f.enable(true)
local a=f.node(10); a.throw=true; f.notify(a)
f.tick(); f.tick(); assert(a.calls==1 and #f.state.entries==0)
''')
run('''
f.enable(true)
for i=1,2050 do f.notify(f.node(i+10,300000)) end
assert(#f.state.entries==2048)
local before=f.checks(); f.tick(); assert(f.checks()-before<=64 and f.state.calls==0)
f.reset(); assert(#f.state.entries==0)
for i=1,10 do f.notify(f.node(i+5000)) end
f.tick(); assert(f.state.calls==4)
f.tick(); assert(f.state.calls==8)
''')
for mutation in [
    'a.position.X=0/0', 'a.position.Y=math.huge', 'a.RemainingYield=0/0',
    'a.MinedPercentage=0/0', 'a.MinedPercentage=-1', 'a.MinedPercentage=1',
    'a.level.OwningWorld=nil', 'f.pawn.position.Z=math.huge', 'f.master(false)',
]:
    run('f.enable(true); local a=f.node(10); f.notify(a); '+mutation+'; f.tick(); assert(a.calls==0)')
run('''
f.enable(true); local a=f.node(10); f.notify(a)
f.pawn.valid=false; f.tick(); assert(f.scans()==0 and a.calls==0)
f.pawn.valid=true; f.tick(); assert(f.scans()==1 and a.calls==1)
f.reset(); assert(#f.state.entries==0)
''')
assert source.count('            AutoHarvest.Reset()\n            ResetAutoPickPending(true)\n            AB.seen')==2
print('PASS: Lua 5.4 monolith compiles; OFF default, one discovery pass, '
      'native class/world filters, finite 2 km range, depletion/readiness, '
      '64 checks/4 calls per tick, 2048-node cap, travel and native-error cleanup.')
