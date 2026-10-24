    -- ITEM_TILE_BEGIN: fixed overlay outside Button content padding.
    if item.tile==true then
        local size=umg.Construct("/Script/UMG.SizeBox",ctx.contentBox,ctx.namePrefix.."_TileSize")
        local rim=umg.Construct("/Script/UMG.Border",size,ctx.namePrefix.."_TileRim")
        local surface=umg.Construct("/Script/UMG.Border",rim,ctx.namePrefix.."_TileSurface")
        local overlay=umg.Construct("/Script/UMG.Overlay",surface,ctx.namePrefix.."_TileOverlay")
        local button=umg.CreateTextButton(overlay,ctx.namePrefix,"")
        local colorsByRarity={
            [1]={R=.10,G=.12,B=.13,A=1},[2]={R=.025,G=.17,B=.07,A=1},
            [3]={R=.018,G=.19,B=.23,A=1},[4]={R=.27,G=.018,B=.10,A=1},
            [5]={R=.28,G=.055,B=.025,A=1},[6]={R=.30,G=.17,B=.025,A=1}}
        size:SetWidthOverride(56);size:SetHeightOverride(56);size:SetContent(rim)
        rim:SetPadding({Left=2,Top=2,Right=2,Bottom=2})
        local rarityColor=colorsByRarity[item.rarity] or colorsByRarity[1]
        rim:SetBrushColor(rarityColor);rim:SetContent(surface)
        surface:SetPadding({Left=0,Top=0,Right=0,Bottom=0})
        surface:SetBrushColor({R=rarityColor.R*.22,G=rarityColor.G*.22,B=rarityColor.B*.22,A=1});surface:SetContent(overlay)
        button:SetBackgroundColor({R=0,G=0,B=0,A=0}) -- Remove the pale native Button outline.
        local clickSlot=overlay:AddChildToOverlay(button)
        clickSlot:SetHorizontalAlignment(0);clickSlot:SetVerticalAlignment(0)
        local function addVisual(widget,horizontal,vertical)
            widget:SetVisibility(3) -- HitTestInvisible; input stays on the button beneath.
            local slot=overlay:AddChildToOverlay(widget)
            slot:SetHorizontalAlignment(horizontal);slot:SetVerticalAlignment(vertical)
            return slot
        end
        local hasTexture=false
        if item.tileTexture then
            pcall(function()
                local texture=item.tileTexture
                if not texture:IsValid() or texture:GetClass():GetFullName()~="Class /Script/Engine.Texture2D" then return end
                local art=umg.Construct("/Script/UMG.Image",overlay,ctx.namePrefix.."_ItemArt")
                art:SetBrushFromTexture(texture,false);art:SetDesiredSizeOverride({X=48,Y=48})
                addVisual(art,2,2);hasTexture=true
            end)
        end
        if not hasTexture then
            local fallback=umg.Construct("/Script/UMG.TextBlock",overlay,ctx.namePrefix.."_Fallback")
            umg.SetLabelText(fallback,item.tileFallback or "ITEM")
            umg.StyleText(fallback,11,ctx.config.colors.textMuted)
            addVisual(fallback,2,2)
        end
        local label=umg.Construct("/Script/UMG.TextBlock",overlay,ctx.namePrefix.."_Level")
        umg.SetLabelText(label,item.label);umg.StyleText(label,12,ctx.config.colors.textPrimary)
        local badge=umg.Construct("/Script/UMG.Border",overlay,ctx.namePrefix.."_LevelBadge")
        badge:SetPadding({Left=2,Top=0,Right=2,Bottom=0})
        badge:SetBrushColor({R=rarityColor.R*.55,G=rarityColor.G*.55,B=rarityColor.B*.55,A=1});badge:SetContent(label)
        label:SetVisibility(3)
        if item.label~="" then addVisual(badge,1,1) end
        if item.tileQuantity and item.tileQuantity~="" then
            local amount=umg.Construct("/Script/UMG.TextBlock",overlay,ctx.namePrefix.."_Amount")
            umg.SetLabelText(amount,item.tileQuantity);umg.StyleText(amount,12,ctx.config.colors.textPrimary)
            addVisual(amount,3,3)
        end
        umg.ApplyNativeTooltip(button,item.tooltip)
        umg.AddToContent(ctx,size,{fill=false,padRight=6})
        table.insert(ctx.liveControls,{kind="button",sectionId=ctx.section.id,item=item,
            widget=button,labelWidget=label,sizer=size,enabled=true,wasPressed=false})
        return
    end
    -- ITEM_TILE_END
