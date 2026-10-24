"""Exercise actual inline candidate code against deterministic UE4SS boundaries."""
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT.parents[1] / 'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime

source = (ROOT / 'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute('function compile(s) local fn, err=load(s); assert(fn,err) end')
lua.globals().compile(source)  # Full monolith, including the 200-local limit.
block = source.split('-- AUTOCOLLECT_CANDIDATE_BEGIN:', 1)[1]
block = block[block.index('\n'):].split('-- AUTOCOLLECT_CANDIDATE_END', 1)[0]
fixture = r'''
local AP={on=false,seen={},miss=0}
local Compat={}
local PinnedFns={}
local TrainerMasterEnabled=true
local queue, notifications={},{}
local pawn={valid=true}
local scheduleError=false
local function Valid(o) return o~=nil and o.valid==true end
local function GetPlayerPawn() return pawn end
local function NotifyOnNewObject(path,fn) notifications[#notifications+1]=fn end
local function PinOnce(fn)
 local wrapped
 wrapped=function(...) PinnedFns[wrapped]=nil; return fn(...) end
 PinnedFns[wrapped]=true
 return wrapped
end
local function ExecuteInGameThreadWithDelay(delay,fn)
 if scheduleError then error('scheduler unavailable') end
 queue[#queue+1]={delay=delay,fn=fn}
end
'''
expose = r'''
return {
 state=AP, enable=SetAutoPick, notify=AutoPickOnNew, reset=ResetAutoPickPending,
 master=function(on) TrainerMasterEnabled=on end,
 pawn=function(o) pawn=o end,
 scheduleError=function(on) scheduleError=on end,
 next=function()
  assert(#queue>0,'no callback scheduled')
  local q=table.remove(queue,1); q.fn(); return q.delay
 end,
 queued=function() return #queue end,
 pinned=function() local n=0; for _ in pairs(PinnedFns) do n=n+1 end; return n end,
 notifications=notifications,
 object=function(address)
  local o={valid=true,address=address,name='Pickup_'..address,calls=0}
  function o:GetAddress() return self.address end
  function o:GetFullName() return self.name end
  function o:InteractPullItem(ic,p)
   assert(ic==self.InteractPull and p==pawn)
   self.calls=self.calls+1
   if self.throw then error('native side effect then exception') end
  end
  return o
 end
}
'''

def run(case):
    rt = LuaRuntime(unpack_returned_tuples=True)
    rt.globals().f = rt.execute(fixture + block + expose)
    rt.execute(case)

run('''
assert(#f.notifications==4)
local o=f.object(1)
f.notify(o); assert(f.queued()==0 and next(f.state.seen)==nil)
f.enable(true)
for _,n in ipairs(f.notifications) do n(o) end
assert(f.queued()==1 and f.pinned()==1)
assert(f.next()==800 and o.calls==0)
assert(f.next()==600 and o.calls==0)
o.InteractPull={valid=true}
assert(f.next()==600 and o.calls==1 and f.queued()==0 and f.pinned()==0)
f.notify(o); assert(f.queued()==0)
f.enable(false); f.enable(true); f.notify(o); assert(f.queued()==0)
''')
run('''
f.enable(true)
local o=f.object(2); f.notify(o)
for i=1,4 do f.next() end
assert(o.calls==0 and f.state.miss==1 and next(f.state.seen)==nil)
assert(f.queued()==0 and f.pinned()==0)
o.InteractPull={valid=true}; f.notify(o); f.next(); assert(o.calls==1)
''')
run('''
f.enable(true)
local o=f.object(3); o.InteractPull={valid=true}; f.notify(o)
f.enable(false); f.enable(true); f.notify(o)
assert(f.queued()==2)
f.next(); assert(o.calls==0) -- Stale callback cannot consume the new record.
f.next(); assert(o.calls==1 and f.pinned()==0)
''')
run('''
f.enable(true)
local o=f.object(4); o.InteractPull={valid=true}; f.notify(o)
f.reset(true); f.notify(o)
f.next(); assert(o.calls==0)
f.next(); assert(o.calls==1)
f.reset(true); f.notify(o); o.valid=false
f.next(); assert(o.calls==1 and f.pinned()==0)
''')
run('''
f.enable(true)
local o=f.object(5); o.InteractPull={valid=true}; f.notify(o)
f.master(false); f.next(); assert(o.calls==0)
f.master(true); f.notify(o); f.pawn(nil); f.next(); assert(o.calls==0)
f.pawn({valid=true}); f.next(); assert(o.calls==1 and f.pinned()==0)
''')
run('''
f.enable(true)
local o=f.object(6); o.InteractPull={valid=true}; o.throw=true
f.notify(o); f.next(); f.notify(o)
assert(o.calls==1 and f.state.errors==1 and f.queued()==0 and f.pinned()==0)
''')
run('''
f.enable(true)
local o=f.object(7); o.InteractPull={valid=true}
f.scheduleError(true); f.notify(o)
assert(f.queued()==0 and f.pinned()==0 and next(f.state.seen)==nil)
f.scheduleError(false); f.notify(o); f.next(); assert(o.calls==1)
''')
run('''
f.enable(true)
local o=f.object(8); o.InteractPull={valid=true}; f.notify(o)
o.name='DifferentPickup'; f.next(); assert(o.calls==0 and f.pinned()==0)
f.notify(o); o.address=99; f.next(); assert(o.calls==0 and f.pinned()==0)
''')
assert source.count('ResetAutoPickPending(true)') == 2
print('PASS: full Lua 5.4 monolith compiles; readiness retries, duplicate events, '
      'toggle/travel cancellation, invalid identity, master OFF, fresh pawn, '
      'ambiguous native failures and scheduler cleanup verified.')
