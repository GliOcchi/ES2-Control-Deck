    -- ITEM_TILE_BEGIN: text-only UMG pseudo slot; no soft texture marshalling.
    if item.tile==true then
        local size=umg.Construct("/Script/UMG.SizeBox",ctx.contentBox,ctx.namePrefix.."_TileSize")
        local rim=umg.Construct("/Script/UMG.Border",size,ctx.namePrefix.."_TileRim")
        local button,label=umg.CreateTextButton(rim,ctx.namePrefix,item.label)
        local overlay=umg.Construct("/Script/UMG.Overlay",button,ctx.namePrefix.."_TileOverlay")
        local colorsByRarity={
            [1]={R=.38,G=.42,B=.44,A=1},[2]={R=.20,G=.55,B=.39,A=1},
            [3]={R=.15,G=.61,B=.70,A=1},[4]={R=.72,G=.20,B=.48,A=1},
            [5]={R=.77,G=.26,B=.21,A=1},[6]={R=.77,G=.57,B=.24,A=1}}
        pcall(function()
            size:SetWidthOverride(56);size:SetHeightOverride(56);size:SetContent(rim)
            rim:SetPadding({Left=2,Top=2,Right=2,Bottom=2})
            rim:SetBrushColor(colorsByRarity[item.rarity] or colorsByRarity[1])
            rim:SetContent(button)
            button:SetContent(overlay)
        end)
        -- UButton has no SetPadding in this build; never gate content attachment on it.
        local fallback=umg.Construct("/Script/UMG.TextBlock",overlay,ctx.namePrefix.."_Fallback")
        umg.SetLabelText(fallback,item.tileFallback or "ITEM")
        umg.StyleText(fallback,ctx.config.fontHint,ctx.config.colors.textMuted)
        pcall(function()
            local slot=overlay:AddChildToOverlay(fallback)
            slot:SetHorizontalAlignment(2);slot:SetVerticalAlignment(2)
        end)
        pcall(function()
            local slot=overlay:AddChildToOverlay(label)
            slot:SetHorizontalAlignment(1);slot:SetVerticalAlignment(1)
        end)
        if item.tileQuantity and item.tileQuantity~="" then
            local amount=umg.Construct("/Script/UMG.TextBlock",overlay,ctx.namePrefix.."_Amount")
            umg.SetLabelText(amount,item.tileQuantity)
            umg.StyleText(amount,ctx.config.fontHint,ctx.config.colors.textPrimary)
            pcall(function()
                local slot=overlay:AddChildToOverlay(amount)
                slot:SetHorizontalAlignment(3);slot:SetVerticalAlignment(3)
            end)
        end
        umg.ApplyNativeTooltip(button,item.tooltip)
        umg.AddToContent(ctx,size,{fill=false,padRight=6})
        table.insert(ctx.liveControls,{kind="button",sectionId=ctx.section.id,item=item,
            widget=button,labelWidget=label,sizer=size,enabled=true,wasPressed=false})
        return
    end
    -- ITEM_TILE_END
