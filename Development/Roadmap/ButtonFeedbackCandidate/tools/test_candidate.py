"""Real button input/pulse routines and composed catalyst query regressions."""
from pathlib import Path
import sys
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/validation/python_deps'))
from lupa.lua54 import LuaRuntime
ui=(ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_text(encoding='utf-8')
main=(ROOT/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
rt=LuaRuntime(unpack_returned_tuples=True)
rt.eval('function(s) local f,e=load(s);assert(f,e) end')(main)
rt.execute(ui.split('-- ModMenu.lua (entry)',1)[0])
rt.execute('''
local Button=require('ES2TrainerUI.widgets.button')
local callbacks=0;local timers=0
ExecuteInGameThreadWithDelay=function() timers=timers+1 end
local w={valid=true,colors={}}
function w:SetBackgroundColor(c) assert(self.valid);self.colors[#self.colors+1]=c end
function w:SetIsEnabled(on) assert(self.valid);self.enabled=on end
local ctx={config={colors={buttonBg={R=.01,G=.02,B=.03,A=1},buttonText={R=1,G=1,B=1,A=1}}}}
ctx.IsValid=function(o) return o and o.valid==true end
ctx.Input={SuppressPressEdge=function(c)c.wasPressed=true end,IgnoreClicks=function()end,
 WidgetHovered=function() return true end,WidgetPressedEdge=function() return false end}
ctx.SafeCall=function(fn)fn()end;ctx.ReclaimMenuInput=function()end
local ctrl={widget=w,enabled=true,item={id='test',label='Test',onClick=function()callbacks=callbacks+1 end}}
assert(Button.pollClick(ctrl,ctx) and callbacks==1 and ctrl.feedbackTicks==10)
local clicked=w.colors[#w.colors];assert(clicked.R>.1)
for i=1,10 do Button.poll(ctrl,ctx) end
assert(not ctrl.feedbackTicks and callbacks==1 and timers==1)
local restored=w.colors[#w.colors];assert(restored.R==ctx.config.colors.buttonBg.R)
-- Pulse must not generate any timers of its own or invoke an action twice.
Button.feedback(ctrl,ctx,true);local n=#w.colors;w.valid=false
Button.feedback(ctrl,ctx,false);assert(not ctrl.feedbackTicks and #w.colors==n and timers==1)
w.valid=true;ctrl.enabled=false
assert(not Button.pollClick(ctrl,ctx) and callbacks==1)
ctrl.enabled=true
local rim={valid=true};function rim:SetBrushColor(c) assert(self.valid);self.last=c end
local base={R=.025,G=.17,B=.07,A=1}
ctrl.feedbackFrame=rim;ctrl.feedbackBaseColor=base
Button.feedback(ctrl,ctx,true);assert(rim.last.R>.5)
for i=1,10 do Button.feedback(ctrl,ctx,false) end
assert(rim.last==base and timers==1)
Button.feedback(ctrl,ctx,true);rim.valid=false
Button.feedback(ctrl,ctx,false);assert(not ctrl.feedbackTicks)
print('PASS real button click feedback, single callback, original color/rarity restoration, disabled and destroyed widgets; pulse adds no timer')
''')
# Existing native-query regressions execute against this actual composed candidate.
test=(ROOT.parent/'CatalystNativeCostCandidate/tools/test_candidate.py').read_text(encoding='utf-8')
line="assert (ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()==(ROOT.parent/'NavigationCrashCandidate/shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()"
assert test.count(line)==1
test=test.replace(line,"assert 'if not Util.IsValid(widget) then' in (ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_text(encoding='utf-8')")
test=test.replace('exact navigation UI preservation','navigation validity guard preservation')
scope={'__file__':str(Path(__file__).resolve())}
exec(compile(test,str(ROOT/'tools/test_candidate.py'),'exec'),scope)
harness=scope['scope']
lua=harness['lua'];fresh=harness['fresh']
# The UI fixture intentionally exposes label/enabled updates so pending state is
# verified before native execution and restored on completion/failure.
harness['cost_fixture']+='''
ModMenu.SetButtonLabel=function(section,id,value)
 ItemMgr.testButtons=ItemMgr.testButtons or {};ItemMgr.testButtons[id]=ItemMgr.testButtons[id] or {}
 ItemMgr.testButtons[id].label=value
end
ModMenu.SetButtonEnabled=function(section,id,on)
 ItemMgr.testButtons[id].enabled=on
end
'''
fresh()
lua.execute('''
 f.find(f.render(),'im_cat_cost1').onClick()
 assert(f.state.testButtons.im_cat_cost1.label=='READING...' and not f.state.testButtons.im_cat_cost1.enabled)
 f.drain()
 assert(f.state.testButtons.im_cat_cost1.label=='COSTS' and f.state.testButtons.im_cat_cost1.enabled)
 f.find(f.render(),'im_cat_refresh').onClick()
 assert(f.state.testButtons.im_cat_refresh.label=='READING...')
 f.drain()
 assert(f.state.testButtons.im_cat_refresh.label=='REFRESH COSTS' and f.state.testButtons.im_cat_refresh.enabled)
''')
fresh()
lua.execute('''
 f.scheduler(true);f.find(f.render(),'im_cat_cost1').onClick()
 assert(f.state.testButtons.im_cat_cost1.label=='COSTS' and f.state.testButtons.im_cat_cost1.enabled)
''')
harness['cost_fixture']=harness['cost_fixture'].replace("second.Name='Second catalyst';second.Rarity=4",
 "second.Name='Test catalyst';second.Rarity=2")
fresh()
lua.execute('''
 local first,second=false,false;local labels={}
 local function walk(rows)
  for _,child in ipairs(rows) do
   if child.label then labels[#labels+1]=child.label end
   if child.label=='Test catalyst [Rare]' then first=true end
   if child.label=='Test catalyst [Uncommon]' then second=true end
   if child.items then walk(child.items) end
  end
 end
 walk(f.render())
 assert(first and second,table.concat(labels,' / '))
 f.find(f.render(),'im_cat_cost1').onClick();f.drain()
 assert(f.state.catalystCost.name=='Test catalyst [Rare]')
''')
print('PASS pending Read/Refresh feedback and scheduler-failure reset; same-name different-rarity catalog entries and detail caption remain distinct')
