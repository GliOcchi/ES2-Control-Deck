"""Isolated button feedback and catalyst rarity labels on installed native-query r1."""
from pathlib import Path
import hashlib
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'CatalystNativeCostCandidate'
main=(BASE/'CheatMenu/Scripts/main.lua').read_bytes()
ui=(BASE/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()
assert hashlib.sha256(main).hexdigest()=='455d495e961b04e4020e283392c6a1d5d6fd3ba5060588e48e58383b60076653'
assert hashlib.sha256(ui).hexdigest()=='62c6ac7e74c9b2ee41b66e012660df12cd2e517926e526d7a0383ef9403d4af5'
main=main.decode().replace('\r\n','\n');ui=ui.decode().replace('\r\n','\n')
def replace(s,old,new):
 assert s.count(old)==1,old[:100]
 return s.replace(old,new)
ui=replace(ui,'function Button.validate(item, sectionId, index)',r'''
-- Feedback is serviced only by the current tree's poll pass. No timer captures
-- a native widget that could have been destroyed by a tab/content rebuild.
function Button.feedback(ctrl, ctx, start)
    if start then
        if ctrl.enabled==false or not ctx.IsValid(ctrl.widget) then return end
        ctrl.feedbackTicks=10
    elseif not ctrl.feedbackTicks then return
    else ctrl.feedbackTicks=ctrl.feedbackTicks-1 end
    if not ctx.IsValid(ctrl.widget) then ctrl.feedbackTicks=nil;return end
    local active=ctrl.feedbackTicks>0
    if ctrl.feedbackFrame then
        if not ctx.IsValid(ctrl.feedbackFrame) then ctrl.feedbackTicks=nil;return end
        pcall(function() ctrl.feedbackFrame:SetBrushColor(active
            and {R=.55,G=.34,B=.055,A=1} or ctrl.feedbackBaseColor) end)
    elseif active then
        pcall(function() ctrl.widget:SetBackgroundColor({R=.20,G=.115,B=.025,A=1}) end)
    else
        Button.applyChrome(ctrl,ctx)
    end
    if not active then ctrl.feedbackTicks=nil end
end

function Button.validate(item, sectionId, index)''')
ui=replace(ui,'labelWidget=label,sizer=size,enabled=true,wasPressed=false}\n        Button.applyChrome',
 'labelWidget=label,sizer=size,enabled=true,wasPressed=false,feedbackFrame=frame,feedbackBaseColor=rimColor}\n        Button.applyChrome')
ui=replace(ui,'widget=button,labelWidget=label,sizer=size,enabled=true,wasPressed=false})',
 'widget=button,labelWidget=label,sizer=size,enabled=true,wasPressed=false,feedbackFrame=rim,feedbackBaseColor=rarityColor})')
ui=replace(ui,'local function FireClick(ctrl, ctx)\n    ctx.Input.SuppressPressEdge(ctrl)',
 'local function FireClick(ctrl, ctx)\n    Button.feedback(ctrl,ctx,true)\n    ctx.Input.SuppressPressEdge(ctrl)')
ui=replace(ui,'function Button.poll(ctrl, ctx)\n    if ctrl.enabled == false then',
 'function Button.poll(ctrl, ctx)\n    Button.feedback(ctrl,ctx,false)\n    if ctrl.enabled == false then')
# Retain the native rarity instead of dropping it while building display data.
main=replace(main,'compatible[#compatible+1]={id=key,name=FTextStr(ReadProp(entry,"Name")) or key}',
 'compatible[#compatible+1]={id=key,name=FTextStr(ReadProp(entry,"Name")) or key,rarity=ReadProp(entry,"Rarity")}')
needle='        function CatalystInspector.ReadCosts(catalyst,expected)'
main=replace(main,needle,r'''
        local function CatalystCaption(entry)
            local rarities={[1]="Common",[2]="Uncommon",[3]="Rare",[4]="Superior",[5]="Ascendant",[6]="Legendary"}
            local rarity=rarities[entry.rarity]
            return entry.name.." ["..(rarity or entry.id).."]"
        end
        function CatalystInspector.ReadCosts(catalyst,expected,buttonID)''')
main=replace(main,'if entry.id==catalyst then chosen=entry.name end',
 'if entry.id==catalyst then chosen=CatalystCaption(entry) end')
main=replace(main,'report("Reading native crafting costs...")',r'''
            local function busy(on)
                if not buttonID then return end
                pcall(function()
                    ModMenu.SetButtonLabel(SID.items,buttonID,on and "READING..." or
                        (buttonID=="im_cat_refresh" and "REFRESH COSTS" or "COSTS"))
                    ModMenu.SetButtonEnabled(SID.items,buttonID,not on)
                end)
            end
            busy(true)
            report("Reading native crafting costs...")''')
main=replace(main,'                if ownedRequest then ItemMgr.catalystRequest=nil end',
 '                if ownedRequest then busy(false);ItemMgr.catalystRequest=nil end')
main=replace(main,'                report("[WAIT] Could not schedule cost query.")',
 '                busy(false)\n                report("[WAIT] Could not schedule cost query.")')
main=replace(main,'CatalystInspector.ReadCosts(detail.id,detail.state) end',
 'CatalystInspector.ReadCosts(detail.id,detail.state,"im_cat_refresh") end')
main=replace(main,'items={{type="label",label=entry.name,fill=true}',
 'items={{type="label",label=CatalystCaption(entry),fill=true}')
main=replace(main,'CatalystInspector.ReadCosts(key,expected) end',
 'CatalystInspector.ReadCosts(key,expected,"im_cat_cost"..n) end')
for name,text in [('CheatMenu/Scripts/main.lua',main),('shared/ES2TrainerUI/ES2TrainerUI.lua',ui)]:
 p=ROOT/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text(text,encoding='utf-8',newline='\n')
 print(name,hashlib.sha256(p.read_bytes()).hexdigest())
# Existing query regression harness reads a fragment alongside the composed main.
fragment=main.split('        -- CATALYST_COSTS_BEGIN:',1)[1].split('        -- CATALYST_COSTS_END',1)[0]
(ROOT/'tools/crafting_costs.fragment.lua').write_text(fragment,encoding='utf-8')
