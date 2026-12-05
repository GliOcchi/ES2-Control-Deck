    -- ITEM_DIVIDER_HEADER_BEGIN: only the leading +/- is interactive.
    local headerRow=umg.Construct("/Script/UMG.HorizontalBox",ctx.contentBox,namePrefix.."_Divider")
    local markSize=umg.Construct("/Script/UMG.SizeBox",headerRow,namePrefix.."_MarkSize")
    local markOverlay=umg.Construct("/Script/UMG.Overlay",markSize,namePrefix.."_MarkOverlay")
    headerBtn=umg.Construct("/Script/UMG.Button",markOverlay,namePrefix.."_Toggle")
    headerBtn:SetBackgroundColor({R=0,G=0,B=0,A=0});headerBtn:SetClickMethod(1)
    markSize:SetWidthOverride(14);markSize:SetHeightOverride(18);markSize:SetContent(markOverlay)
    local inputSlot=markOverlay:AddChildToOverlay(headerBtn)
    inputSlot:SetHorizontalAlignment(0);inputSlot:SetVerticalAlignment(0)
    mark=umg.Construct("/Script/UMG.TextBlock",markOverlay,namePrefix.."_Mark")
    umg.StyleText(mark,fontSize,colors.sectionMark);umg.SetLabelText(mark,Mark(collapsed));mark:SetVisibility(3)
    local markSlot=markOverlay:AddChildToOverlay(mark)
    markSlot:SetHorizontalAlignment(2);markSlot:SetVerticalAlignment(2)
    local leading=headerRow:AddChildToHorizontalBox(markSize)
    leading:SetVerticalAlignment(2);leading:SetPadding({Left=0,Top=0,Right=4,Bottom=0})
    local title=umg.Construct("/Script/UMG.TextBlock",headerRow,namePrefix.."_Title")
    umg.StyleText(title,fontSize,colors.textMuted);umg.SetLabelText(title,tostring(item.label))
    local titleSlot=headerRow:AddChildToHorizontalBox(title)
    titleSlot:SetVerticalAlignment(2);titleSlot:SetPadding({Left=0,Top=0,Right=9,Bottom=0})
    local oldBox,oldItem,oldPrefix,oldLayout=ctx.contentBox,ctx.item,ctx.namePrefix,ctx.layout
    ctx.contentBox=headerRow;ctx.layout="horizontal"
    for i,control in ipairs(item.headerItems or {}) do
        ctx.item=control;ctx.namePrefix=namePrefix.."_HeaderAction_"..i
        Registry().get(control.type).build(ctx)
    end
    ctx.contentBox,ctx.item,ctx.namePrefix,ctx.layout=oldBox,oldItem,oldPrefix,oldLayout
    local ruleSize=umg.Construct("/Script/UMG.SizeBox",headerRow,namePrefix.."_RuleSize")
    local rule=umg.Construct("/Script/UMG.Border",ruleSize,namePrefix.."_Rule")
    ruleSize:SetHeightOverride(1);rule:SetBrushColor({R=.227,G=.271,B=.298,A=.36});ruleSize:SetContent(rule)
    local ruleSlot=headerRow:AddChildToHorizontalBox(ruleSize)
    ruleSlot:SetSize({SizeRule=1,Value=1});ruleSlot:SetVerticalAlignment(2)
    umg.AddToContent(ctx,headerRow);umg.AddItemPad(ctx,namePrefix.."_HeaderPad",7)
    -- ITEM_DIVIDER_HEADER_END
