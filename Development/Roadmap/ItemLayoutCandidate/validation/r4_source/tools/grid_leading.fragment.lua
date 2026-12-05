    -- ITEM_GRID_LEADING_BEGIN
    if type(item.gridLeading)=="number" and item.gridLeading>0 then
        local spacer=umg.Construct("/Script/UMG.Spacer",rowBox,ctx.namePrefix.."_Leading")
        spacer:SetSize({X=item.gridLeading,Y=1})
        local slot=rowBox:AddChildToHorizontalBox(spacer)
        slot:SetSize({SizeRule=0,Value=0})
    end
    -- ITEM_GRID_LEADING_END
