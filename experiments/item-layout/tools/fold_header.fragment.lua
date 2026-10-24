    -- ITEM_FOLD_HEADER_BEGIN: sibling sort controls never toggle the fold header.
    if type(item.headerItems)=="table" and #item.headerItems>0 then
        local headerBox=umg.Construct("/Script/UMG.HorizontalBox",ctx.contentBox,namePrefix.."_HeaderBox")
        local headerSlot=headerBox:AddChildToHorizontalBox(headerBtn)
        headerSlot:SetSize({SizeRule=0,Value=0});headerSlot:SetVerticalAlignment(2)
        umg.AddToContent(ctx,headerBox)
        local oldBox,oldItem,oldPrefix,oldLayout=ctx.contentBox,ctx.item,ctx.namePrefix,ctx.layout
        ctx.contentBox=headerBox;ctx.layout="horizontal"
        for i,control in ipairs(item.headerItems) do
            ctx.item=control;ctx.namePrefix=namePrefix.."_HeaderAction_"..i
            Registry().get(control.type).build(ctx)
        end
        ctx.contentBox,ctx.item,ctx.namePrefix,ctx.layout=oldBox,oldItem,oldPrefix,oldLayout
    else
        umg.AddToContent(ctx,headerBtn,{fillVertical=true})
    end
    -- ITEM_FOLD_HEADER_END
