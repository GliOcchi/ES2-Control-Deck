    -- ITEM_SORT_ICON_BEGIN: existing native Texture2D only, never a soft pointer.
    if item.sortIcon=="type" or item.sortIcon=="level" then
        local size=umg.Construct("/Script/UMG.SizeBox",ctx.contentBox,ctx.namePrefix.."_IconSize")
        local frame=umg.Construct("/Script/UMG.Border",size,ctx.namePrefix.."_IconFrame")
        local button,label=umg.CreateTextButton(frame,ctx.namePrefix,item.label)
        size:SetWidthOverride(32);size:SetHeightOverride(32);size:SetContent(frame)
        frame:SetPadding({Left=1,Top=1,Right=1,Bottom=1});frame:SetContent(button)
        local stem="icon_sorting_"..item.sortIcon.."_28x28_2x"
        local ok,texture=pcall(function()
            local value=StaticFindObject("/Game/UI/Images/Icons/Sort/"..stem.."."..stem)
            if value and value:IsValid() and value:GetClass():GetFullName()=="Class /Script/Engine.Texture2D" then return value end
        end)
        if ok and texture then
            local iconSize=umg.Construct("/Script/UMG.SizeBox",button,ctx.namePrefix.."_ArtSize")
            local image=umg.Construct("/Script/UMG.Image",iconSize,ctx.namePrefix.."_SortArt")
            image:SetBrushFromTexture(texture,false)
            image:SetVisibility(4)
            iconSize:SetWidthOverride(24);iconSize:SetHeightOverride(24);iconSize:SetContent(image)
            button:SetContent(iconSize)
        end
        umg.ApplyNativeTooltip(button,item.tooltip)
        umg.AddToContent(ctx,size,{fill=false,padRight=6,vAlign=2})
        local ctrl={kind="button",sectionId=ctx.section.id,item=item,widget=button,
            labelWidget=label,sizer=size,enabled=true,wasPressed=false}
        Button.applyChrome(ctrl,ctx)
        table.insert(ctx.liveControls,ctrl)
        return
    end
    -- ITEM_SORT_ICON_END
