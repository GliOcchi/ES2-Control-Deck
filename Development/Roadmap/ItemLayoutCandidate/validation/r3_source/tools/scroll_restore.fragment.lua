    -- ITEM_SCROLL_RESTORE_BEGIN
    if restoreOffset~=nil then
        local pending={widget=rightScroll,offset=restoreOffset,tab=S.activeTab,generation=S.contentGen}
        S.pendingScrollRestore=pending
        pcall(function() rightScroll:SetScrollOffset(restoreOffset) end)
        ExecuteInGameThreadWithDelay(32,Util.PinFn(function()
            if S.pendingScrollRestore~=pending then return end
            S.pendingScrollRestore=nil
            if S.menuOpen and S.activeTab==pending.tab and S.contentGen==pending.generation
                and S.contentScroll==pending.widget and IsValid(pending.widget) then
                pcall(function() pending.widget:SetScrollOffset(pending.offset) end)
            end
        end))
    else
        S.pendingScrollRestore=nil
    end
    -- ITEM_SCROLL_RESTORE_END
