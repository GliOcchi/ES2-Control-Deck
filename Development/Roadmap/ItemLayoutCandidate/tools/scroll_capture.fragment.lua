    -- ITEM_SCROLL_CAPTURE_BEGIN
    local keepScroll=false
    for _,section in ipairs(S.sections) do
        if section.preserveScroll==true and Tabs.SectionVisible(S,section) then keepScroll=true;break end
    end
    local restoreOffset=nil
    if keepScroll and S.contentScrollTab==S.activeTab and IsValid(S.contentScroll) then
        local pending=S.pendingScrollRestore
        if pending and pending.widget==S.contentScroll and pending.tab==S.activeTab then
            restoreOffset=pending.offset
        else
            local ok,value=pcall(function() return S.contentScroll:GetScrollOffset() end)
            if ok and type(value)=="number" and value==value and value>=0 and value<math.huge then restoreOffset=value end
        end
    end
    -- ITEM_SCROLL_CAPTURE_END
