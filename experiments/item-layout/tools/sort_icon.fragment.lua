    -- ITEM_SORT_ICON_BEGIN: existing native Texture2D only, never a soft pointer.
    if item.sortIcon=="type" or item.sortIcon=="level" then
        local size=umg.Construct("/Script/UMG.SizeBox",ctx.contentBox,ctx.namePrefix.."_IconSize")
        local frame=umg.Construct("/Script/UMG.Border",size,ctx.namePrefix.."_IconFrame")
        local overlay=umg.Construct("/Script/UMG.Overlay",frame,ctx.namePrefix.."_IconOverlay")
        local button=umg.CreateTextButton(overlay,ctx.namePrefix,"")
        local label=umg.Construct("/Script/UMG.TextBlock",overlay,ctx.namePrefix.."_IconFallback")
        umg.SetLabelText(label,item.label);umg.StyleText(label,14,ctx.config.colors.textPrimary)
        size:SetWidthOverride(24);size:SetHeightOverride(24);size:SetContent(frame)
        frame:SetPadding({Left=1,Top=1,Right=1,Bottom=1});frame:SetContent(overlay)
        local buttonSlot=overlay:AddChildToOverlay(button)
        buttonSlot:SetHorizontalAlignment(0);buttonSlot:SetVerticalAlignment(0)
        local stem="icon_sorting_"..item.sortIcon.."_28x28_2x"
        local ok,texture=pcall(function()
            local value=StaticFindObject("/Game/UI/Images/Icons/Sort/"..stem.."."..stem)
            if value and value:IsValid() and value:GetClass():GetFullName()=="Class /Script/Engine.Texture2D" then return value end
        end)
        local diagnostic=item.sortIcon..":"..tostring(ok and texture~=nil)
        Button.sortIconLogged=Button.sortIconLogged or {}
        if not Button.sortIconLogged[diagnostic] then
            Button.sortIconLogged[diagnostic]=true
            print("[ES2 Control Deck] SORT_ICON "..diagnostic)
        end
        local visual=label
        if ok and texture then
            local image=umg.Construct("/Script/UMG.Image",overlay,ctx.namePrefix.."_SortArt")
            image:SetBrushFromTexture(texture,false)
            image:SetDesiredSizeOverride({X=18,Y=18});visual=image
        end
        visual:SetVisibility(3)
        local visualSlot=overlay:AddChildToOverlay(visual)
        visualSlot:SetHorizontalAlignment(2);visualSlot:SetVerticalAlignment(2)
        umg.ApplyNativeTooltip(button,item.tooltip)
        umg.AddToContent(ctx,size,{fill=false,padRight=4,vAlign=2})
        local ctrl={kind="button",sectionId=ctx.section.id,item=item,widget=button,
            labelWidget=label,sizer=size,enabled=true,wasPressed=false}
        Button.applyChrome(ctrl,ctx)
        table.insert(ctx.liveControls,ctrl)
        return
    end
    -- ITEM_SORT_ICON_END
