"""Build an isolated navigation hardening candidate from exact QUERY_r4 bytes."""
from pathlib import Path
import hashlib

ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'CatalystCraftingCandidate'
def replace(s, old, new):
    assert s.count(old)==1, old[:100]
    return s.replace(old,new)
main=(BASE/'CheatMenu/Scripts/main.lua').read_bytes()
ui=(BASE/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()
assert hashlib.sha256(main).hexdigest()=='23114ea9dd944c95ccad5a02bdf7f1dec1e46979000c240f39900408f25c533e'
assert hashlib.sha256(ui).hexdigest()=='a6ea0036a83f2041339e6918a5338a0d08ca89d46829449e1434ab4f6a98628a'
main=main.decode().replace('\r\n','\n');ui=ui.decode().replace('\r\n','\n')
ui=replace(ui, 'function M.WidgetHovered(widget)\n    if widget == nil then',
    'function M.WidgetHovered(widget)\n    if not Util.IsValid(widget) then')
ui=replace(ui, 'function M.WidgetIsDown(widget)\n    if widget == nil then',
    'function M.WidgetIsDown(widget)\n    if not Util.IsValid(widget) then')
ui=replace(ui, '    ok, pressed = pcall(function()\n        return widget:HasMouseCapture()',
    '    if not Util.IsValid(widget) then return false end\n    ok, pressed = pcall(function()\n        return widget:HasMouseCapture()')
# A callback can rebuild/close the shell. Never continue polling its retired tree.
ui=replace(ui, '    local ctx = S.makeWidgetCtx()\n\n    -- Continuous polls',
    '    local ctx = S.makeWidgetCtx()\n    local generation = S.contentGen\n    local controls = S.liveControls\n\n    -- Continuous polls')
ui=replace(ui, '    for _, ctrl in ipairs(S.liveControls) do\n        if ctrl.kind == "dock" then',
    '    for _, ctrl in ipairs(controls) do\n        if not S.menuOpen or S.contentGen ~= generation or S.liveControls ~= controls then return end\n        if ctrl.kind == "dock" then')
ui=replace(ui, '    if Input.ConsumeMouseClick() then\n        -- List order.',
    '    if not S.menuOpen or S.contentGen ~= generation or S.liveControls ~= controls then return end\n    if Input.ConsumeMouseClick() then\n        -- List order.')
ui=replace(ui, '        for _, ctrl in ipairs(S.liveControls) do\n            if ctrl.kind == "dock" then',
    '        for _, ctrl in ipairs(controls) do\n            if not S.menuOpen or S.contentGen ~= generation or S.liveControls ~= controls then return end\n            if ctrl.kind == "dock" then')
ui=replace(ui, '    -- Collapse show/hide after ipairs so a press-edge + latch cannot both apply.',
    '    if not S.menuOpen or S.contentGen ~= generation or S.liveControls ~= controls then return end\n    -- Collapse show/hide after ipairs so a press-edge + latch cannot both apply.')
# Visibility does not remove registered tabs or diagnostic sections/data sources.
ui=replace(ui, '--- Seed / repair S.activeTab against the current Init list.', '''function M.Visible(S, name)
    return M.Has(S, name) and not (S.hiddenTabs and S.hiddenTabs[name])
end

function M.SetVisible(S, name, visible)
    if not M.Has(S, name) then return false end
    S.hiddenTabs = S.hiddenTabs or {}
    local hidden = visible ~= true
    if (S.hiddenTabs[name] == true) == hidden then return true end
    if hidden then
        local other = false
        for _, tab in ipairs(S.config.tabs) do
            if tab ~= name and M.Visible(S, tab) then other = true; break end
        end
        if not other then return false end
    end
    S.hiddenTabs[name] = hidden or nil
    if hidden and S.activeTab == name then
        S.activeTab = M.Visible(S, "Config") and "Config" or nil
    end
    if hidden and S.pendingTabId == name then S.pendingTabId = nil end
    M.Ensure(S)
    S.contentDirty = true
    if S.menuOpen and not S.visibilityRebuildScheduled then
        S.visibilityRebuildScheduled = true
        if not S.visibilityRebuildFn then
            S.visibilityRebuildFn = Util.PinFn(function()
                S.visibilityRebuildScheduled = false
                if not S.menuOpen then return end
                require("ES2TrainerUI.shell.build").BuildContent(S)
                Input.ClearClickState()
                InputMode.Reclaim()
            end)
        end
        ExecuteInGameThreadWithDelay(1, S.visibilityRebuildFn)
    end
    return true
end

--- Seed / repair S.activeTab against the current Init list.''')
ui=replace(ui, '    if M.Has(S, S.activeTab) then\n        return\n    end\n    S.activeTab = S.config.tabs[1]',
    '    if M.Visible(S, S.activeTab) then return end\n    S.activeTab = nil\n    for _, name in ipairs(S.config.tabs) do\n        if M.Visible(S, name) then S.activeTab = name; break end\n    end')
ui=replace(ui, '    if not M.Enabled(S) or tabId == nil then\n        return\n    end\n    if tabId == S.activeTab then',
    '    if not M.Visible(S, tabId) then return end\n    if tabId == S.activeTab then')
ui=replace(ui, '    if not M.Has(S, tabId) then\n        return\n    end\n    if tabId == S.activeTab then',
    '    if not M.Visible(S, tabId) then return end\n    if tabId == S.activeTab then')
ui=replace(ui, '    if not M.Has(S, tabId) then\n        error("ModMenu.SetTab:',
    '    if not M.Visible(S, tabId) then\n        error("ModMenu.SetTab:')
# Both layout variants use the same visibility filter.
ui=replace(ui, '    for i, name in ipairs(S.config.tabs) do\n        local active',
    '    for i, name in ipairs(S.config.tabs) do\n        if M.Visible(S, name) then\n        local active')
ui=replace(ui, '    AddSpacer(contentBox, "ES2UI_TabPad_" .. suffix, 8)',
    '    end -- visible tabs\n    AddSpacer(contentBox, "ES2UI_TabPad_" .. suffix, 8)')
ui=replace(ui, '        for i, name in ipairs(config.tabs) do\n            local active',
    '        for i, name in ipairs(config.tabs) do\n            if Tabs.Visible(S, name) then\n            local active')
ui=replace(ui, '    local railSlot = workspace:AddChildToHorizontalBox(railSize)',
    '    end -- visible navigation tabs\n    local railSlot = workspace:AddChildToHorizontalBox(railSize)')
ui=replace(ui, 'function ModMenu.SetTab(name)\n    return Tabs.Select(S, name)\nend', '''function ModMenu.SetTab(name)
    return Tabs.Select(S, name)
end

--- Show/hide a navigation entry without removing its sections.
function ModMenu.SetTabVisible(name, visible)
    return Tabs.SetVisible(S, name, visible)
end''')
# Low-volume native crash breadcrumbs; do not log every 16ms widget poll.
ui=replace(ui, '    S.activeTab = tabId\n    Debug("Tab -> " .. tabId)',
    '    Util.Log("NAV_SELECT " .. tostring(S.activeTab) .. " -> " .. tabId)\n    S.activeTab = tabId\n    Debug("Tab -> " .. tabId)')
ui=replace(ui, '    Build.BuildContent(S)\n    Input.ClearClickState()\n    InputMode.Reclaim()\nend',
    '    Build.BuildContent(S)\n    Input.ClearClickState()\n    InputMode.Reclaim()\n    Util.Log("NAV_READY " .. tabId .. " gen=" .. tostring(S.contentGen))\nend')
main=replace(main, '    masterEnabled = true,', '    masterEnabled = true,\n    showDiagnostics = false,')
main=replace(main, '                        elseif key == "master" then',
    '                        elseif key == "show_diagnostics" then\n                            Persist.showDiagnostics = CfgToBool(value) == true\n                        elseif key == "master" then')
main=replace(main, '            "master=" .. BoolToCfg(Persist.masterEnabled),',
    '            "master=" .. BoolToCfg(Persist.masterEnabled),\n            "show_diagnostics=" .. BoolToCfg(Persist.showDiagnostics),')
main=replace(main, 'RegisterHotkeyWidget("master", SID.settings, "hk_master_button")', '''-- Navigation visibility is independent of diagnostic logging and cheat states.
ModMenu.SetTabVisible("Diagnostics", Persist.showDiagnostics)
RegisterHotkeyWidget("master", SID.settings, "hk_master_button")''')
main=replace(main, '        { type = "label", label = "TRAINER CONTROL", sectionLabel = true },', '''        { type = "label", label = "NAVIGATION", sectionLabel = true },
        { type = "checkbox", id = "showdiagnostics", label = "Show Diagnostics",
          default = Persist.showDiagnostics, showState = true,
          tooltip = "Shows the Diagnostics tab. Diagnostic logging remains active.",
          onChange = function(on)
              Persist.showDiagnostics = on == true
              ModMenu.SetTabVisible("Diagnostics", Persist.showDiagnostics)
              SavePersistentConfig()
          end },
        { type = "separator" },
        { type = "label", label = "TRAINER CONTROL", sectionLabel = true },''')
for name,content in [('CheatMenu/Scripts/main.lua',main),('shared/ES2TrainerUI/ES2TrainerUI.lua',ui)]:
    p=ROOT/name;p.parent.mkdir(parents=True,exist_ok=True)
    p.write_text(content,encoding='utf-8',newline='\n')
    print(name,hashlib.sha256(p.read_bytes()).hexdigest())
# Existing regression harness reads its unchanged cost fragment from candidate.
(ROOT/'tools/crafting_costs.fragment.lua').write_bytes((BASE/'tools/crafting_costs.fragment.lua').read_bytes())
