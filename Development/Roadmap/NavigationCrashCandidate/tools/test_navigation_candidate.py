"""Execute real candidate modules with destroyed-widget and rebuild fixtures."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
lua=LuaRuntime(unpack_returned_tuples=True)
ui=(ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_text(encoding='utf-8')
main=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
lua.eval('function(s) local f,e=load(s);assert(f,e) end')(main)
# Load bundle module definitions only, not the native entry point.
lua.execute(ui.split('-- ModMenu.lua (entry)',1)[0])
lua.execute('''
package.preload['UEHelpers.UEHelpers']=function() return {} end
local calls={pressed=0,hovered=0,capture=0}
local dead=setmetatable({}, {__index=function(_,k)
 if k=='IsValid' then return function() return false end end
 error('native access to destroyed widget: '..k)
end})
local input=require('ES2TrainerUI.core.input')
assert(input.WidgetHovered(dead)==false)
assert(input.WidgetIsDown(dead)==false)
local w={valid=true}
function w:IsValid() return self.valid end
function w:IsPressed() calls.pressed=calls.pressed+1;return true end
function w:IsHovered() calls.hovered=calls.hovered+1;return true end
function w:HasMouseCapture() calls.capture=calls.capture+1;return false end
assert(input.WidgetIsDown(w) and input.WidgetHovered(w))
function w:IsPressed() self.valid=false;return false end
assert(not input.WidgetIsDown(w) and calls.capture==0)
assert(not input.WidgetHovered(w) and calls.hovered==1)
print('PASS destroyed widget native calls blocked; valid input preserved; second dispatch revalidated')

local queued={}
ExecuteInGameThreadWithDelay=function(_,fn) queued[#queued+1]=fn end
local rebuilds=0
package.loaded['ES2TrainerUI.shell.build']={BuildContent=function(s)
 rebuilds=rebuilds+1;s.contentDirty=false;s.contentGen=(s.contentGen or 0)+1
end}
package.loaded['ES2TrainerUI.core.inputmode']={Reclaim=function() end}
local tabs=require('ES2TrainerUI.shell.tabs')
local s={config={tabs={'Stats','Config','Diagnostics'}},activeTab='Stats',menuOpen=false}
assert(tabs.SetVisible(s,'Diagnostics',false))
assert(tabs.Has(s,'Diagnostics') and not tabs.Visible(s,'Diagnostics'))
tabs.QueueSelect(s,'Diagnostics');assert(s.pendingTabId==nil)
tabs.Apply(s,'Diagnostics');assert(s.activeTab=='Stats')
assert(not pcall(tabs.Select,s,'Diagnostics'))
assert(tabs.SetVisible(s,'Diagnostics',true));tabs.Apply(s,'Diagnostics')
assert(s.activeTab=='Diagnostics')
s.menuOpen=true;s.pendingTabId='Diagnostics'
assert(tabs.SetVisible(s,'Diagnostics',false))
assert(s.activeTab=='Config' and s.pendingTabId==nil and #queued==1)
assert(tabs.SetVisible(s,'Diagnostics',true))
assert(tabs.SetVisible(s,'Diagnostics',false) and #queued==1)
queued[1]();queued={};assert(rebuilds==1)
tabs.Apply(s,'Diagnostics');assert(s.activeTab=='Config')
assert(tabs.SetVisible(s,'Stats',false))
assert(not tabs.SetVisible(s,'Config',false))
s.menuOpen=false;queued[1]();assert(rebuilds==1)
print('PASS diagnostics hidden/revealed, stale selection refused, Config recovery, coalesced rebuild and close cancellation')
''')
# Execute the actual local poll routine with intentionally synchronous rebuilds.
poll=ui.split('local function PollControls(S)',1)[1].split('\nfunction M.StartPoll(S)',1)[0]
lua.execute('''
local retired=0;local latch=0;local flush=0
local S={menuOpen=true,contentGen=1,liveControls={}}
local a={kind='test'};local b={kind='test'};S.liveControls={a,b}
local mode='generation'
local Confirm={Poll=function() return false end}
local Input={ConsumeMouseClick=function() latch=latch+1;return true end}
local Collapse={Flush=function() flush=flush+1 end}
local Tabs={Flush=function() flush=flush+1 end}
local Widgets={get=function() return {poll=function(ctrl)
 if ctrl==b then retired=retired+1;error('retired control polled') end
 if mode=='generation' then S.contentGen=S.contentGen+1
 elseif mode=='list' then S.liveControls={}
 elseif mode=='close' then S.menuOpen=false end
end} end}
S.makeWidgetCtx=function() return {} end
local function PollControls(S)
'''+poll+'''
for _,m in ipairs({'generation','list','close'}) do
 mode=m;S.menuOpen=true;S.liveControls={a,b};PollControls(S)
 assert(retired==0 and latch==0 and flush==0)
end
print('PASS polling aborts after generation/list changes or menu close, before retired controls/latch/flush')
''')
# Run all existing composed editor/cost fixtures against this exact candidate.
suite=ROOT.parent/'CatalystCraftingCandidate/tools/test_crafting_candidate.py'
exec(compile(suite.read_text(encoding='utf-8'),str(suite),'exec'),{'__file__':str(Path(__file__).resolve())})
