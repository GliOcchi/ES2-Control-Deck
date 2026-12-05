-- ES2 Control Deck v0.6.3.1 BETA | Compact item overview + cargo sorting + level editor
local UEHelpers
do
    local ok, m = pcall(require, "UEHelpers")

    if ok then
        UEHelpers = m
        package.loaded["UEHelpers.UEHelpers"] = m
    end
end

local ModMenu
do
    local ok, ui = pcall(require, "ES2TrainerUI")
    if ok and type(ui) == "table" then
        ModMenu = ui
        print("[ES2 Control Deck] UI backend: ES2TrainerUI\n")
    else
        print("[ES2 Control Deck] ES2TrainerUI load failed: " .. tostring(ui) .. "\n")
        print("[ES2 Control Deck] Falling back to shared ModMenu.\n")
        ModMenu = require("ModMenu")
    end
end

-- Independent configuration files: user preferences vs saved cheat states.
-- The legacy ES2Trainer_state.cfg is never removed or overwritten.
local Persist = {
    available = false,
    remember = true,
    states = {},
    dock = "right",
    masterEnabled = true,
    showDiagnostics = false,
    hotkeys = {}, -- BLANK by default: no Master hotkey is forcibly assigned.
    configFile = "ES2_ControlDeck_Settings.cfg",
    statesFile = "ES2_ControlDeck_States.cfg",
    legacyFile = "ES2Trainer_state.cfg",
    lastSaveOk = false,
    lastError = nil,
}

local function BoolToCfg(v)
    return v == true and "1" or "0"
end

local function CfgToBool(v)
    if v == "1" or v == "true" or v == "TRUE" or v == "on" or v == "ON" then return true end
    if v == "0" or v == "false" or v == "FALSE" or v == "off" or v == "OFF" then return false end
    return nil
end

function Persist.FileExists(path)
    local f = io.open(path, "r")
    if f then f:close(); return true end
    return false
end

function Persist.LoadCfgFile(path, part, isLegacy)
    local f = io.open(path, "r")
    if not f then return false end
    local ok, err = pcall(function()
        for line in f:lines() do
            line = tostring(line or ""):gsub("\r$", "")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                local key, value = line:match("^([^=]+)=(.*)$")
                if key then
                    if part == "settings" then
                        if key == "remember" then
                            local b = CfgToBool(value)
                            if b ~= nil then Persist.remember = b end
                        elseif key == "show_diagnostics" then
                            Persist.showDiagnostics = CfgToBool(value) == true
                        elseif key == "master" then
                            local b = CfgToBool(value)
                            if b ~= nil then Persist.masterEnabled = b end
                        elseif key:sub(1, 7) == "hotkey." then
                            local action = key:sub(8)
                            if action ~= "" and action ~= "exploration" and action ~= "combat"
                                and action ~= "vanilla" then
                                local binding = value:upper()
                                -- Old default F8 (and earlier F9) becomes BLANK.
                                -- A legacy custom F8 is indistinguishable from the default;
                                -- users can explicitly rebind it afterward.
                                if binding == "BLANK" or binding == "NONE" or binding == "" or
                                    (isLegacy and action == "master" and (binding == "F8" or binding == "F9")) then
                                    Persist.hotkeys[action] = nil
                                else
                                    Persist.hotkeys[action] = binding
                                end
                            end
                        end
                    elseif part == "states" and key:sub(1, 6) == "state." then
                        local id = key:sub(7)
                        local b = CfgToBool(value)
                        if id ~= "" and id ~= "cheat.cheatmenu" and b ~= nil then
                            Persist.states[id] = b
                        end
                    end
                end
            end
        end
    end)
    f:close()
    if not ok then error("Could not read " .. path .. ": " .. tostring(err)) end
    return true
end

local function SavePersistentConfig()
    if type(io) ~= "table" or type(io.open) ~= "function" then
        Persist.available = false
        Persist.lastSaveOk = false
        Persist.lastError = "Lua file I/O unavailable"
        return false
    end
    local function WriteFile(path, lines)
        local f, err = io.open(path, "w")
        if not f then return false, err or "io.open failed" end
        local ok, writeErr = pcall(function()
            for _, line in ipairs(lines) do f:write(line, "\n") end
            f:flush()
        end)
        f:close()
        return ok, writeErr
    end

    local ok, a, b = pcall(function()
        local settings = {
            "# ES2 Control Deck settings v1 (separate from cheat states)",
            "remember=" .. BoolToCfg(Persist.remember),
            "master=" .. BoolToCfg(Persist.masterEnabled),
            "show_diagnostics=" .. BoolToCfg(Persist.showDiagnostics),
            "hotkey.master=" .. tostring(Persist.hotkeys.master or "BLANK"),
        }
        local hotkeys = {}
        for action, keyName in pairs(Persist.hotkeys or {}) do
            if action ~= "master" and type(action) == "string" and type(keyName) == "string" then
                hotkeys[#hotkeys + 1] = action
            end
        end
        table.sort(hotkeys)
        for _, action in ipairs(hotkeys) do
            settings[#settings + 1] = "hotkey." .. action .. "=" .. Persist.hotkeys[action]
        end
        local states = { "# ES2 Control Deck saved toggle states v1" }
        local ids = {}
        for id, value in pairs(Persist.states) do
            if id ~= "cheat.cheatmenu" and type(id) == "string" and type(value) == "boolean" then
                ids[#ids + 1] = id
            end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            states[#states + 1] = "state." .. id .. "=" .. BoolToCfg(Persist.states[id])
        end
        local settingsOK, settingsErr = WriteFile(Persist.configFile, settings)
        if not settingsOK then return false, "settings: " .. tostring(settingsErr) end
        local statesOK, statesErr = WriteFile(Persist.statesFile, states)
        if not statesOK then return false, "states: " .. tostring(statesErr) end
        return true
    end)
    local saved = ok and a == true
    Persist.available, Persist.lastSaveOk = saved, saved
    Persist.lastError = saved and nil or tostring(ok and b or a)
    return saved
end

local function LoadPersistentConfig()
    if type(io) ~= "table" or type(io.open) ~= "function" then
        Persist.lastError = "Lua file I/O unavailable"
        return
    end
    local hasSettings = Persist.FileExists(Persist.configFile)
    local hasStates = Persist.FileExists(Persist.statesFile)
    local hasLegacy = Persist.FileExists(Persist.legacyFile)
    local ok, err = pcall(function()
        if hasSettings then
            Persist.LoadCfgFile(Persist.configFile, "settings", false)
        elseif hasLegacy then
            Persist.LoadCfgFile(Persist.legacyFile, "settings", true)
        end
        if hasStates then
            Persist.LoadCfgFile(Persist.statesFile, "states", false)
        elseif hasLegacy then
            Persist.LoadCfgFile(Persist.legacyFile, "states", true)
        end
    end)
    if not ok then
        Persist.lastError = tostring(err)
        print("[ES2 Control Deck] CFG migration/load failed: " .. tostring(err))
        return
    end
    Persist.states["cheat.cheatmenu"] = nil
    -- Create both new files; do not delete or rewrite the legacy CFG.
    SavePersistentConfig()
end

LoadPersistentConfig()
Persist.dock = "right"

-- Do not cache PlayerController across loads/travel. In EVERSPACE 2 an old
-- controller can remain IsValid() even after a new controller has taken over,
-- which leaves pc.Pawn stale and also sends bCheatMenuShown to the wrong object.
-- Always use UEHelpers.GetPlayerController() as the source of truth.

local SharedMod = nil
do
    local ok, m = pcall(require, "ES2TrainerUI.core.shared")
    if not ok or type(m) ~= "table" then
        ok, m = pcall(require, "ModMenu.core.shared")
    end
    if ok and type(m) == "table" then
        SharedMod = m
    end
end

local function FindKey(name)
    local want = name:upper()
    for k, v in pairs(Key) do
        if type(k) == "string" and k:upper() == want then return v, k end
    end
    return nil, nil
end

local OpenKey = Key.INS
if OpenKey == nil then OpenKey = FindKey("INS") end

local CursorApplied = false

print("[ES2 Control Deck] v0.6.3.1 beta loaded; initializing UI.\n")

local BUILD_TAG = "0.6.3.1 BETA"
local MASTER_KEY_HINT = "BLANK"

ModMenu.Init({
    title      = "CONTROL DECK",
    instanceId = "ES2ControlDeck",
    key        = OpenKey,
    keyHint    = "INSERT",
    buildTag   = BUILD_TAG,
    masterHint = MASTER_KEY_HINT,
    dock       = "right",
    widthFrac  = 0.405,
    topFrac    = 0.045,
    bottomFrac = 0.045,
    rightFrac  = 0.012,
    theme      = "dark",

    -- 0.5.8.2 Darker Elegant palette.
    -- Values are authored for Unreal's linear FLinearColor space.
    colors = {
        -- Background / surfaces
        panelBg             = { R = 0.0030, G = 0.0056, B = 0.0080, A = 0.985 }, -- #0A1116
        panelBorder         = { R = 0.0356, G = 0.0578, B = 0.0723, A = 0.78  }, -- #35444C
        sectionHeaderBg     = { R = 0.0052, G = 0.0103, B = 0.0144, A = 0.94  }, -- #101A20
        fieldBg             = { R = 0.0080, G = 0.0160, B = 0.0222, A = 0.78  }, -- #162229

        -- Type
        textPrimary         = { R = 0.7758, G = 0.8469, B = 0.8714, A = 1.0   }, -- #E4EDF0
        textMuted           = { R = 0.3231, G = 0.3864, B = 0.4179, A = 1.0   }, -- #9AA7AD
        fieldText           = { R = 0.7758, G = 0.8469, B = 0.8714, A = 1.0   },
        fieldHint           = { R = 0.1812, G = 0.2269, B = 0.2542, A = 1.0   },

        -- Semantic accents
        textAccent          = { R = 0.6724, G = 0.3712, B = 0.0452, A = 1.0   }, -- #D6A43C
        sectionMark         = { R = 0.6724, G = 0.3712, B = 0.0452, A = 1.0   },
        textStatus          = { R = 0.1022, G = 0.4179, B = 0.2582, A = 1.0   }, -- #5AAD8B

        -- Neutral controls
        buttonBg            = { R = 0.0080, G = 0.0160, B = 0.0222, A = 0.62  },
        buttonText          = { R = 0.7758, G = 0.8469, B = 0.8714, A = 1.0   },
        buttonBgSecondary   = { R = 0.0123, G = 0.0242, B = 0.0331, A = 0.74  }, -- #1D2B33
        buttonTextSecondary = { R = 0.4452, G = 0.5029, B = 0.5395, A = 1.0   },
        buttonBgActive      = { R = 0.0123, G = 0.0242, B = 0.0331, A = 0.80  },
        buttonTextActive    = { R = 0.8308, G = 0.5972, B = 0.1946, A = 1.0   }, -- #EBCB7A
        buttonBgDisabled    = { R = 0.0048, G = 0.0086, B = 0.0115, A = 0.55  },
        buttonTextDisabled  = { R = 0.1329, G = 0.1589, B = 0.1750, A = 1.0   },

        -- Action colors only
        buttonBgPrimary     = { R = 0.0270, G = 0.0240, B = 0.0140, A = 0.98  },
        buttonTextPrimary   = { R = 0.9050, G = 0.6650, B = 0.2700, A = 1.0   },
        buttonBgSuccess     = { R = 0.0075, G = 0.0250, B = 0.0220, A = 0.98  },
        buttonTextSuccess   = { R = 0.8469, G = 0.9550, B = 0.9131, A = 1.0   },
        buttonBgDanger      = { R = 0.0320, G = 0.0120, B = 0.0160, A = 0.98  },
        buttonTextDanger    = { R = 0.9550, G = 0.8469, B = 0.8632, A = 1.0   },
        buttonBgWarning     = { R = 0.0290, G = 0.0240, B = 0.0150, A = 0.98  },
        buttonTextWarning   = { R = 0.8308, G = 0.5972, B = 0.1946, A = 1.0   },
        -- One-shot accent: restrained dark surface + Control Deck amber text.
        buttonBgInfo        = { R = 0.0123, G = 0.0242, B = 0.0331, A = 0.86  },
        buttonTextInfo      = { R = 0.8308, G = 0.5972, B = 0.1946, A = 1.0   }, -- #EBCB7A

        -- Menus / dialogs
        dropdownHeaderBg    = { R = 0.0080, G = 0.0160, B = 0.0222, A = 0.98  },
        dropdownHeaderText  = { R = 0.7758, G = 0.8469, B = 0.8714, A = 1.0   },
        dropdownOptionBg    = { R = 0.0052, G = 0.0103, B = 0.0144, A = 0.99  },
        dropdownOptionText  = { R = 0.6445, G = 0.7084, B = 0.7454, A = 1.0   },
        dropdownMore        = { R = 0.6724, G = 0.3712, B = 0.0452, A = 1.0   },
        overlayDim          = { R = 0.0015, G = 0.0024, B = 0.0033, A = 0.82  },
        confirmCardBg       = { R = 0.0052, G = 0.0103, B = 0.0144, A = 0.995 },
        confirmDivider      = { R = 0.0356, G = 0.0578, B = 0.0723, A = 0.82  },

        -- Scrollbars
        scrollTrack         = { R = 0.0052, G = 0.0103, B = 0.0144, A = 0.92  },
        scrollSlot          = { R = 0.0080, G = 0.0160, B = 0.0222, A = 0.98  },
        scrollThumb         = { R = 0.0356, G = 0.0578, B = 0.0723, A = 0.94  },
        scrollThumbHover    = { R = 0.0561, G = 0.0823, B = 0.1005, A = 0.98  },
        scrollThumbDrag     = { R = 0.0835, G = 0.1170, B = 0.1390, A = 1.0   },
    },

    fontScale  = 0.76,
    cursorMode = "engine",
    debug      = false,
    tabs       = { "Stats", "Systems", "Overrides", "Actions", "Items", "Loot", "Config", "Diagnostics" },

    canOpen = function()
        if SharedMod then
            pcall(function() SharedMod.Set(SharedMod.INPUT_SAVED, false) end)
        end
        pcall(function() if ScanContainers then ScanContainers() end end)
        return true
    end,
})

local SID = { player = "player", ship = "ship", loot = "loot", cheat = "cheat", actions = "actions", items = "items", settings = "settings", diagnostics = "diagnostics" }

local Ref = { GI = nil, PC = nil }

local function Valid(o)
    if o == nil then return false end
    local ok, v = pcall(function() return o:IsValid() end)
    return ok and v == true
end

local function FormatThousandsDot(n)
    local sign = ""
    if n < 0 then
        sign = "-"
        n = -n
    end

    local s = tostring(math.floor((n or 0) + 0.5))
    local out = {}

    while #s > 3 do
        table.insert(out, 1, string.sub(s, -3))
        s = string.sub(s, 1, #s - 3)
    end
    if #s > 0 then
        table.insert(out, 1, s)
    end

    return sign .. table.concat(out, ".")
end

local function FormatLocalizedNumber(n, decimals)
    if n == nil then return "--" end
    decimals = math.max(0, tonumber(decimals) or 0)

    if decimals == 0 then
        return FormatThousandsDot(tonumber(n) or 0)
    end

    local sign = ""
    local value = tonumber(n) or 0
    if value < 0 then
        sign = "-"
        value = -value
    end

    local factor = 10 ^ decimals
    local rounded = math.floor(value * factor + 0.5)
    local intPart = math.floor(rounded / factor)
    local fracPart = rounded % factor

    return string.format(
        "%s%s,%0" .. tostring(decimals) .. "d",
        sign,
        FormatThousandsDot(intPart),
        fracPart
    )
end

local function RefreshRefs()
    if not UEHelpers then return end

    local gi = UEHelpers.GetGameInstance()

    local pc = UEHelpers.GetPlayerController()
    Ref.GI = Valid(gi) and gi or nil
    Ref.PC = Valid(pc) and pc or nil

end

local function GetGI() return Valid(Ref.GI) and Ref.GI or nil end

local function GetPC()
    if UEHelpers and type(UEHelpers.GetPlayerController) == "function" then
        local current = nil
        pcall(function() current = UEHelpers.GetPlayerController() end)
        if Valid(current) then
            Ref.PC = current
            return current
        end
    end

    return Valid(Ref.PC) and Ref.PC or nil
end

local CHEAT_FLAG = {

    cheatmenu   = "bCheatsEnabled",
    coolconsume = "bCheatDisableConsumableInstallCooldowns",
    coolsecond  = "bCheatDisableSecondariesInstallCooldowns",

    enemydmg    = "bCheatShowEnemyDamageInHUD",
    hidemark    = "bCheatHideMarkers",
    hovermesh   = "bCheatDisplayHoveredMesh",
    locinfo     = "bCheatDisplayLocationInfo",
    trackdps    = "bCheatTrackDPS",
    locprogress = "bCheatShowLocationProgress",
    shipspeed   = "bDebugShowShipSpeed",
    nomarkers   = "bCheatDontUpdateMarkers",
    nosubtitle  = "bCheatHideSubtitles",

}

local CheatFlagCount = 0
for _ in pairs(CHEAT_FLAG) do CheatFlagCount = CheatFlagCount + 1 end

local TRUTH = {}
for id, attr in pairs(CHEAT_FLAG) do
    local name = attr
    TRUTH[id] = function()
        local gi = GetGI()
        if not gi then return nil end
        local v = nil
        pcall(function() v = gi[name] end)
        if v == nil then return nil end
        return v and true or false
    end
end

local KnownCheatAttrs = nil

local function SetCheatFlag(attr, on)
    local gi = GetGI()
    if not gi then return false, "Unable to access GameInstance" end

    if KnownCheatAttrs and not KnownCheatAttrs[attr] then
        return false, "Property name is not present in this version's detected list (see the probe log from the first menu open); write blocked"
    end
    local ok, err = pcall(function() gi[attr] = on and true or false end)
    return ok, err
end

local function ForEachPropInChain(clsObj, fn)
    local guard = 0
    while Valid(clsObj) and guard < 32 do
        if not pcall(function() clsObj:ForEachProperty(fn) end) then break end
        guard = guard + 1
        local parent = nil
        pcall(function() parent = clsObj:GetSuperStruct() end)
        clsObj = parent
    end
end

local function PropName(prop)
    local n = nil
    pcall(function() n = prop:GetFName():ToString() end)
    return n
end

local function ForEachFuncInChain(clsObj, fn)
    local guard = 0
    while Valid(clsObj) and guard < 32 do
        if not pcall(function() clsObj:ForEachFunction(fn) end) then break end
        guard = guard + 1
        local parent = nil
        pcall(function() parent = clsObj:GetSuperStruct() end)
        clsObj = parent
    end
end

local function ListCheatFuncs(obj, tag)
    local cls = nil
    pcall(function() cls = obj:GetClass() end)
    if not Valid(cls) then

        return
    end
    local list = {}
    ForEachFuncInChain(cls, function(f)
        local n = nil
        pcall(function() n = f:GetFName():ToString() end)
        if n and n:find("Cheat", 1, true) then

            local np = "?"
            pcall(function() np = f:GetNumParms() end)
            list[#list + 1] = n .. "(" .. tostring(np) .. ")"
        end
    end)

end

local AttrDumped = false
local function DumpCheatAttrs()
    if AttrDumped then return end
    local gi = GetGI()
    if not gi then return end
    local cls = nil
    pcall(function() cls = gi:GetClass() end)
    if not Valid(cls) then return end
    AttrDumped = true

    local names = {}
    ForEachPropInChain(cls, function(prop)
        local n = PropName(prop)
        if n and n:find("Cheat", 1, true) then
            names[#names + 1] = n
        end
    end)

    if #names == 0 then

        return
    end
    KnownCheatAttrs = {}
    for _, n in ipairs(names) do KnownCheatAttrs[n] = true end

    local bad = {}
    for id, attr in pairs(CHEAT_FLAG) do
        if not KnownCheatAttrs[attr] then bad[#bad + 1] = id .. "(" .. attr .. ")" end
    end
    if #bad > 0 then

    else

    end
end

local PawnDumped = false
local function DumpPawnAttrs()
    if PawnDumped then return end
    local pc = GetPC()
    if not pc then return end
    local pawn = nil
    pcall(function() pawn = pc.Pawn end)
    if not Valid(pawn) then return end

    local cls = nil
    pcall(function() cls = pawn:GetClass() end)
    if not Valid(cls) then return end
    PawnDumped = true

    local clsName = "?"
    pcall(function() clsName = cls:GetFName():ToString() end)

    local KEYWORDS = { "Health", "Shield", "Armor", "Hull", "Energy", "Boost",
                       "Damage", "Collect", "Tractor", "Loot", "Component" }
    local hits, total = {}, 0
    ForEachPropInChain(cls, function(prop)
        local n = PropName(prop)
        if not n then return end
        total = total + 1
        for _, kw in ipairs(KEYWORDS) do
            if n:find(kw, 1, true) then
                hits[#hits + 1] = n
                return
            end
        end
    end)

    ListCheatFuncs(pawn, "Pawn(" .. clsName .. ")")
end

local FuncProbed = false
local function ProbeCheatFuncs()
    if FuncProbed then return end
    local gi = GetGI()
    if not gi then return end
    FuncProbed = true

    ListCheatFuncs(gi, "GameInstance")
    local pc = GetPC()
    if pc then ListCheatFuncs(pc, "PlayerController") end

    local lib = nil
    pcall(function() lib = FindFirstOf("LIB_F_Cheats_C") end)
    if Valid(lib) then
        ListCheatFuncs(lib, "LIB_F_Cheats_C")
    else

    end
end

local function IsCallable(v)
    if v == nil then return false end
    local ok, alive = pcall(function() return v:IsValid() end)
    return ok and alive == true
end

local function FindClassWithFunc(fname)
    local classes = nil
    pcall(function() classes = FindAllOf("Class") end)
    if not classes then return nil end
    for _, cls in ipairs(classes) do
        local cn = nil
        pcall(function() cn = cls:GetFName():ToString() end)

        if cn and (cn:find("Cheat", 1, true) or cn:find("Lib", 1, true)) then
            local fn = nil
            pcall(function() fn = cls[fname] end)
            if IsCallable(fn) then return cls, cn end
        end
    end
    return nil
end

local function CallCheatFunc(fname)
    local pc = GetPC()
    local pawn, cm = nil, nil
    if pc then
        pcall(function() pawn = pc.Pawn end)
        pcall(function() cm = pc.CheatManager end)
    end
    local gm = nil
    pcall(function() gm = FindFirstOf("BP_GameModeBase_C") end)

    local notes = {}
    local function try(o, tag)
        if not Valid(o) then return false end
        local fn = nil
        pcall(function() fn = o[fname] end)
        if not IsCallable(fn) then
            notes[#notes + 1] = tag .. " has no such function"
            return false
        end
        local ok, err = pcall(function() fn(o) end)
        if ok then return true end
        notes[#notes + 1] = tag .. " call failed (" .. tostring(err) .. ")"
        return false
    end

    if try(pawn, "Ship Pawn") then return true, "Ship Pawn" end
    if try(pc, "PlayerController") then return true, "PlayerController" end
    if try(cm, "CheatManager") then return true, "CheatManager" end
    if try(gm, "GameMode") then return true, "GameMode" end

    local cls, cn = FindClassWithFunc(fname)
    if cls then

        local cdo = nil
        pcall(function() cdo = cls.ClassDefaultObject end)
        local errs = {}
        for _, ctx in ipairs({ cls, cdo }) do
            if ctx ~= nil then
                local ok, err = pcall(function() cls[fname](ctx) end)
                if ok then return true, "Class " .. cn end
                errs[#errs + 1] = tostring(err)
            end
        end
        notes[#notes + 1] = "Class " .. cn .. " failed with both contexts (" .. table.concat(errs, "/") .. ")"
    else
        notes[#notes + 1] = "Not found in full class scan"
    end
    return false, table.concat(notes, "; ")
end

local CHEAT_LIB = "/Game/Blueprints/FunctionLibraries/LIB_F_Cheats.Default__LIB_F_Cheats_C"

local function CallCheatFunc(fnName, on)
    local pc = GetPC()
    if not Valid(pc) then return end

    local ok, err = pcall(function()
        ExecuteInGameThread(function()
            local host = nil
            pcall(function() host = StaticFindObject(CHEAT_LIB) end)
            if host == nil then return end

            local f, alive = nil, false
            pcall(function() f = host[fnName] end)
            if f ~= nil then
                local a, r = pcall(function() return f:IsValid() end)
                alive = a and r == true
            end

            if not alive then
                local cls, cn = FindClassWithFunc(fnName)
                if cls then
                    pcall(function() f = cls[fnName] end)
                    if IsCallable(f) then
                        alive = true
                    end
                end
            end

            if not alive then return end

            -- Some built-in cheat-library functions expect cheats to be enabled.
            -- Keep the game's cheat menu OFF during normal play: temporarily
            -- enable the flag only while executing the requested function, then
            -- restore the exact previous value before returning.
            local gi = GetGI()
            local previousCheatState = nil
            local canRestoreCheatState = false

            if Valid(gi) then
                local rok, value = pcall(function() return gi.bCheatsEnabled end)
                if rok and type(value) == "boolean" then
                    previousCheatState = value
                    canRestoreCheatState = true

                    if value ~= true then
                        pcall(function() gi.bCheatsEnabled = true end)
                    end
                end
            end

            local cok, cerr = pcall(function() f(on, pc) end)

            if canRestoreCheatState and Valid(gi) then
                pcall(function() gi.bCheatsEnabled = previousCheatState end)
            end
        end)
    end)
end

-- "Always Allow Saving" implementation.
-- The original mod exposed the checkbox but never connected it to a game flag.
-- Prefer a real bool property when available, then fall back to likely cheat
-- library functions so this has a better chance of surviving game updates.
local AlwaysSaveState = { attr = nil }

local ALWAYS_SAVE_ATTR_CANDIDATES = {
    "bCheatAlwaysAllowSaving",
    "bCheatAllowSavingAnywhere",
    "bAlwaysAllowSaving",
    "bAllowSavingAnywhere",
    "bCheatCanAlwaysSave",
}

local ALWAYS_SAVE_FUNC_CANDIDATES = {
    "CheatAlwaysAllowSaving",
    "CheatAllowSavingAnywhere",
    "CheatAlwaysSave",
}

local function ReadBoolProp(obj, name)
    if not Valid(obj) or not name then return nil end
    local ok, v = pcall(function() return obj[name] end)
    if not ok or type(v) ~= "boolean" then return nil end
    return v
end

local function ResolveAlwaysSaveAttr()
    local gi = GetGI()
    if not Valid(gi) then return nil end

    -- Reuse a previously resolved property if it still exists on this instance.
    if AlwaysSaveState.attr ~= nil then
        local v = ReadBoolProp(gi, AlwaysSaveState.attr)
        if v ~= nil then return AlwaysSaveState.attr end
        AlwaysSaveState.attr = nil
    end

    -- Known/likely names first.
    for _, name in ipairs(ALWAYS_SAVE_ATTR_CANDIDATES) do
        if ReadBoolProp(gi, name) ~= nil then
            AlwaysSaveState.attr = name
            return name
        end
    end

    -- Update-resistant fallback: inspect bool properties whose names strongly
    -- resemble the built-in "Always Allow Saving" cheat.
    local cls = nil
    pcall(function() cls = gi:GetClass() end)
    if not Valid(cls) then return nil end

    local bestName, bestScore = nil, -1
    ForEachPropInChain(cls, function(prop)
        local name = PropName(prop)
        if not name then return end

        local low = name:lower()
        if not low:find("sav", 1, true) then return end

        local value = ReadBoolProp(gi, name)
        if value == nil then return end

        local score = 0
        if low:find("allow", 1, true) then score = score + 5 end
        if low:find("always", 1, true) then score = score + 4 end
        if low:find("cheat", 1, true) then score = score + 3 end
        if low:find("saving", 1, true) then score = score + 2 end
        if low:find("anywhere", 1, true) then score = score + 2 end

        -- Do not bind to generic autosave/save-state flags by accident.
        if score >= 5 and score > bestScore then
            bestName, bestScore = name, score
        end
    end)

    AlwaysSaveState.attr = bestName
    return bestName
end

local function SetAlwaysAllowSaving(on)
    on = (on == true)

    local gi = GetGI()
    if not Valid(gi) then
        RefreshRefs()
        gi = GetGI()
    end
    if not Valid(gi) then return false end

    local attr = ResolveAlwaysSaveAttr()
    if attr ~= nil then
        local ok = pcall(function() gi[attr] = on end)
        if ok then
            return true
        end
        AlwaysSaveState.attr = nil
    end

    -- Some builds may expose this through LIB_F_Cheats instead of a GI flag.
    -- Call all plausible names; CallCheatFunc safely ignores missing functions.
    for _, fnName in ipairs(ALWAYS_SAVE_FUNC_CANDIDATES) do
        pcall(function() CallCheatFunc(fnName, on) end)
    end

    return true
end

TRUTH.alwayssave = function()
    local gi = GetGI()
    if not Valid(gi) then return nil end
    local attr = ResolveAlwaysSaveAttr()
    if attr == nil then return nil end
    return ReadBoolProp(gi, attr)
end

local LAYERS = {
    hull   = { prop = "Health", name = "Hull Invincibility" },
    armor  = { prop = "Armor",  name = "Armor Invincibility" },
    shield = { prop = "Shield", name = "Shield Invincibility" },
}

local function SetLayerInvincible(layer, on)
    local cfg = LAYERS[layer]
    if cfg == nil then return end

    local pc = GetPC()
    if not Valid(pc) then  return end

    ExecuteInGameThread(function()

        local pawn = nil
        pcall(function() pawn = pc.Pawn end)
        if not Valid(pawn) then  return end

        local c = nil
        pcall(function() c = pawn[cfg.prop] end)
        if c == nil then  return end

        local val = on and 0.0 or -1.0
        local ok, err = pcall(function() c.DamageLimit = val end)

    end)
end

local Pending = {}
local ConfirmSec = 2.5

local function MakeSwitcher(sid, item)
    return function(on)
        on = on and true or false
        local attr = CHEAT_FLAG[item.id]
        if not attr then

            return
        end
        local ok, err = SetCheatFlag(attr, on)

        Pending[sid .. "." .. item.id] = { want = on, at = os.clock(), sid = sid, id = item.id }
    end
end

local function CheckPending()
    local now = os.clock()
    for key, p in pairs(Pending) do
        local f = TRUTH[p.id]
        local actual = nil
        if f then actual = f() end
        if actual == nil then
            Pending[key] = nil

        elseif actual == p.want then
            Pending[key] = nil

        elseif now - p.at > ConfirmSec then
            Pending[key] = nil

            ModMenu.Set(p.sid, p.id, actual)

        end
    end
end

local SW_OWNER = {
    coolconsume = SID.ship,
    coolsecond  = SID.ship,

    cheatmenu   = SID.cheat,
    alwayssave  = SID.cheat,
    enemydmg    = SID.cheat,
    hidemark    = SID.cheat,
    hovermesh   = SID.cheat,
    locinfo     = SID.cheat,
    trackdps    = SID.cheat,
    locprogress = SID.cheat,
    shipspeed   = SID.cheat,
    nomarkers   = SID.cheat,
    nosubtitle  = SID.cheat,
}

local function SyncSwitches()
    local report = {}
    for id, f in pairs(TRUTH) do
        local sid = SW_OWNER[id]
        if sid and not Pending[sid .. "." .. id] then
            local actual = f()
            if actual ~= nil and ModMenu.Get(sid, id) ~= actual then
                ModMenu.Set(sid, id, actual)
            end
            report[#report + 1] = id .. "=" .. (actual == nil and "?" or (actual and "1" or "0"))
        end
    end

end

-- JMAP-confirmed native API:
--   /Script/ES2.GameplayLib:GetPlayerShipType(Pawn) -> EShip
-- This is a static BlueprintPure native function and returns the actual player
-- ship type (Sentinel, Bomber, Gunship, etc.), not BP_Ship_Player.
local GAMEPLAY_LIB_CDO = "/Script/ES2.Default__GameplayLib"
local GameplayLibHost = nil

local ESHIP_NAMES = {
    [0]  = nil,
    [1]  = "Assault Fighter",
    [2]  = "Bomber",
    [3]  = "Defender",
    [4]  = "Interceptor",
    [5]  = "Gunship",
    [6]  = "Patrol Ship",
    [7]  = "Scout",
    [8]  = "Sentinel",
    [9]  = "Spec Ops",
    [10] = "Okkar Ship",
}

local ESHIP_STRING_NAMES = {
    assaultfighter = "Assault Fighter",
    bomber = "Bomber",
    defender = "Defender",
    interceptor = "Interceptor",
    gunship = "Gunship",
    patrolship = "Patrol Ship",
    scout = "Scout",
    sentinel = "Sentinel",
    specops = "Spec Ops",
    okkarship1 = "Okkar Ship",
}

local function GetGameplayLibHost()
    if Valid(GameplayLibHost) then return GameplayLibHost end

    local host = nil
    pcall(function() host = StaticFindObject(GAMEPLAY_LIB_CDO) end)
    GameplayLibHost = Valid(host) and host or nil
    return GameplayLibHost
end

local function NormalizeShipType(value)
    if value == nil then return nil end

    if type(value) == "number" then
        return ESHIP_NAMES[math.floor(value)]
    end

    local numeric = tonumber(value)
    if numeric ~= nil then
        return ESHIP_NAMES[math.floor(numeric)]
    end

    local raw = tostring(value)
    if raw == "" then return nil end

    local lower = string.lower(raw)
    lower = lower:gsub("^eship::", "")
    lower = lower:gsub("[^%w]", "")

    for key, display in pairs(ESHIP_STRING_NAMES) do
        if lower == key or string.find(lower, key, 1, true) then
            return display
        end
    end

    return nil
end

local function ReadPlayerShipType(pawn)
    if not Valid(pawn) then return nil end

    local host = GetGameplayLibHost()
    if not Valid(host) then return nil end

    local value = nil
    local ok = pcall(function()
        value = host:GetPlayerShipType(pawn)
    end)
    if not ok then return nil end

    return NormalizeShipType(value)
end

local function NameValueToString(value)
    if value == nil then return nil end

    local text = nil
    pcall(function()
        if value.ToString then
            text = value:ToString()
        end
    end)

    if text == nil or text == "" then
        pcall(function() text = tostring(value) end)
    end

    if type(text) ~= "string" or text == "" then
        return nil
    end

    if text == "None"
        or text:find("^userdata:")
        or text:find("^table:")
        or text:find("^TrivialObject:")
        or text:find("^UObject:")
    then
        return nil
    end

    return text
end

-- Navigation atlas -----------------------------------------------------------
-- Runtime reads stay deliberately tiny and stable:
--   PlayerData.CurrentSystem   (FName)
--   PlayerData.CurrentLocation (FName)
--
-- Names below are resolved offline from the user's decompressed save, JMAP
-- semantic fields, mission/site associations, and the game's fast-travel
-- locations. Unknown IDs always fall back to the raw ID.

-- Complete live catalog exported from LocationsSave / SystemsSave.
-- No runtime FText/MapLib resolution is used by Control Deck.
-- Source: ES2_LocationAtlas.tsv exported by ES2 Location Probe v0.6.

local SYSTEM_DISPLAY = {
    ["7"] = "Khione",
    ["1"] = "Ceto",
    ["2"] = "Union",
    ["4"] = "Khaït Nebula",
    ["6"] = "Drake",
    ["5"] = "Khaït Dominion",
    ["8"] = "Aethon",
    ["14"] = "Rhak Homeworlds",
    ["3"] = "Zharkov",
    ["9"] = "Ushak",
}

local LOCATION_DISPLAY = {
    -- KHIONE -------------------------------------------------------------
    ["S07L01P"] = "Boreas",
    ["S07L02"] = "Kheimon",
    ["S07ML01"] = "Khione Barrier",
    ["S07ML02"] = "Khione Belt",
    ["S07ML03"] = "Khione Gate",
    ["S07ML04"] = "Outer Flare Zone",
    ["S07ML05"] = "Inner Flare Zone",
    ["S07ML06"] = "Zethes Research Station",

    -- CETO ---------------------------------------------------------------
    ["S01L17"] = "Fort Cetus",
    ["S01L01"] = "Rhodia II",
    ["S01L02"] = "Rhodia Orbit",
    ["S01L03"] = "Ceto Outer Rim",
    ["S01L04"] = "Union Bridge",
    ["S01L05"] = "G&B Mining Grounds",
    ["S01L06P"] = "Charybdis Bowl",
    ["S01L07P"] = "Nephtys Plains",
    ["S01L08"] = "Alcyone Station",
    ["S01L09"] = "Nerea Transit Point",
    ["S01L10"] = "Siren's Sea",
    ["S01L11"] = "Fort Cetus",
    ["S01L14"] = "Palaemon's Wound",
    ["S01L15"] = "Ceto Orbit",
    ["S01L16"] = "Ghost Fleet",
    ["Map_MainMenu"] = "MainMenu", -- hidden
    ["S01ML17"] = "Ceto Cárdenas Rendezvous",
    ["S01ML01"] = "Station Debris",
    ["S01ML02"] = "Mining Remnants",
    ["S01ML03"] = "Outlaw Frontier",
    ["S01ML04"] = "Deserted Mining Station",
    ["S01ML05"] = "Grady&Brunt Refinery",
    ["S01ML06"] = "Abandoned Facility",
    ["S01ML07"] = "Outlaw Base",
    ["S01ML08"] = "Outlaw Outpost",
    ["S01ML09"] = "Destroyed Mining Station",
    ["S01ML10"] = "Asteroid Cluster",
    ["S01ML11"] = "Ship Wreck",
    ["S01ML12"] = "Mining Site",
    ["S01ML13"] = "Asteroid Field",
    ["S01ML14"] = "Derelict Station",
    ["S01ML15"] = "Abandoned Structure",
    ["S01ML16"] = "Abandoned Military Outpost",

    -- UNION --------------------------------------------------------------
    ["S02L01"] = "Ceto Transit Gate",
    ["S02L10"] = "The Gauntlet",
    ["S02L11"] = "Zharkov Border Control",
    ["S02L12"] = "Sato Orbit",
    ["S02L13"] = "Abidan II",
    ["S02L14"] = "Cartwright's Wake",
    ["S02L15"] = "Union Outer Rim",
    ["S02L16"] = "Volta Nebula",
    ["S02L17P"] = "Forlorn Vale",
    ["S02L02"] = "Ayres Relay Station",
    ["S02L03P"] = "Cephas Downs",
    ["S02L04"] = "Avonrest",
    ["S02L05"] = "Yawen Orbit",
    ["S02L06"] = "Prescott Starbase",
    ["S02L07"] = "Culver Food Farms",
    ["S02L08"] = "Anandra Bishop Starport",
    ["S02L09"] = "Noah Damaris Starport",
    ["S02ML01"] = "Asteroid Cluster",
    ["S02ML02"] = "Torn Station",
    ["S02ML03"] = "Okkar Oppressor Sphere",
    ["S02ML04"] = "Abandoned Transit Point",
    ["S02ML05"] = "Abandoned Transit Point",
    ["S02ML06"] = "**MiniLocation_06",
    ["S02ML07"] = "Abandoned Station",
    ["S02ML08"] = "Cracked Asteroids",
    ["S02ML12"] = "Warship Remains",
    ["S02ML13"] = "Station Wreck",
    ["S02ML14"] = "Freelancer Outpost",
    ["S02ML15"] = "Union Outer Rim",
    ["S02ML16"] = "Drake Passage",
    ["S02ML17"] = "Aethon Gate",
    ["S02ML18"] = "Khaït Passage",
    ["S02ML20"] = "Union Azorian Rendezvous",
    ["S02ML19"] = "Garrikun's Rest",

    -- KHAÏT NEBULA -------------------------------------------------------
    ["S04L01"] = "Immaculate Redemption",
    ["S04L02"] = "Abyss",
    ["S04L03P"] = "Athor I",
    ["S04L04"] = "Athorian Fault",
    ["S04ML01"] = "Rhaïm Gate",
    ["S04ML02"] = "Khosh Orbit",
    ["S04ML03"] = "BRI Bioplant",
    ["S04ML04"] = "Chabar Tower",
    ["S04ML05"] = "Ancient Citadel",
    ["S04ML06"] = "Okrot Trading Station",
    ["S04ML07"] = "The Ascension",
    ["S04ML08"] = "Khaït Wormhole",
    ["S04ML09"] = "Athor Orbit",
    ["S04ML10"] = "Chenat Equator",
    ["S04ML11"] = "Chenat Polar Region",

    -- DRAKE --------------------------------------------------------------
    ["S06L03"] = "Coalition Cargo Terminal",
    ["S06L05"] = "Quimper Belt",
    ["S06ML01"] = "Galiano Gate",
    ["S06ML02"] = "León Orbit",
    ["S06ML05"] = "Morana",
    ["S06ML06"] = "Alpha Draco Claim I",
    ["S06ML07"] = "Outer Rim",
    ["S06ML08"] = "Terra Nova Claim",
    ["S06ML09"] = "Drake Research Station",
    ["S06ML10"] = "Ross Orbit",
    ["S06ML11"] = "Alpha Draco Claim II",
    ["S06L01P"] = "Alpha Draco Thermal Plant",
    ["S06L02P"] = "Gilbert Naval Base",
    ["S06L04"] = "Letho Starport",
    ["S06ML03P"] = "Mota Rift",
    ["S06ML04P"] = "Gilbert Shelf",

    -- KHAÏT DOMINION -----------------------------------------------------
    ["S05ML01"] = "Necropolis",
    ["S05ML02"] = "Viridium Deposit",
    ["S05ML04"] = "**NotInUse",
    ["S05ML05"] = "Khaït Heliosphere",
    ["S05ML07"] = "**NotInUse",
    ["S05L02"] = "**NotInUse",
    ["S05ML03"] = "Dhazat Orbit",
    ["S05ML06"] = "Chendar Barrier",
    ["S05L01"] = "Shakut Waystations",
    ["S05L03P"] = "Khormot Cenotaph",
    ["S05ML08"] = "Talamuth Outpost",

    -- AETHON -------------------------------------------------------------
    ["S08ML01"] = "Union Hub",
    ["S08ML02"] = "Nemea Research Station",
    ["S08ML03"] = "Erymanthos Claim",
    ["S08ML04"] = "Aethon Freight Depot",
    ["S08ML05"] = "Augeas Watchpost",
    ["S08L01"] = "Eshahar's Tail",
    ["S08L02"] = "Byron Gate",

    -- RHAK HOMEWORLDS ----------------------------------------------------
    ["S14ML02"] = "Wreck Field",
    ["S14ML03"] = "Kharth Battlegrounds",
    ["S14ML04"] = "Crystal Ridge",
    ["S14ML06"] = "Portal Hub",
    ["S14ML01"] = "Cloister of Kalesh",
    ["S14ML07"] = "Rendezvous Point",
    ["S14ML08"] = "???",
    ["S14L03"] = "Ishazar",
    ["S14L01P"] = "Ghareth Refinery",
    ["S14L02P"] = "Swamps of Masut",
    ["S14ML05"] = "Ancient Ruin",

    -- ZHARKOV ------------------------------------------------------------
    ["S03L03"] = "Perun IV",
    ["S03L04"] = "Auction Site",
    ["S03ML01"] = "Smugglers' Backdoor",
    ["S03ML02"] = "Crash Site",
    ["S03ML03"] = "Union Border Control",
    ["S03ML04"] = "Abandoned Jumpgate",
    ["S03ML05"] = "Ancient Depot",
    ["S03ML06"] = "Ogni Mining Fields",
    ["S03ML07"] = "Navia Orbit",
    ["S03ML08"] = "Gas Field",
    ["S03ML09"] = "Outlaw Stronghold",
    ["S03ML11"] = "Ulyanova Rift",
    ["S03ML12"] = "Orlov Asteroid Belt",
    ["S03L01P"] = "Vesna Mining Colony",
    ["S03L02"] = "Devana Gas Orbit",
    ["S03ML10"] = "Vesna Mining Colony Orbit",
    ["S03ML13"] = "Navia Polar Orbit",

    -- USHAK --------------------------------------------------------------
    ["S09L03"] = "Khalet Distant Orbit",
    ["S09ML03"] = "Altar of Churak",
    ["S09ML01"] = "Towers of Herat",
    ["S09L02P"] = "Plateau of Murak",
    ["S09L01"] = "Temple of Eshahar",
    ["S09ML02"] = "Khordar Ruins",
    ["S09ML04"] = "Fallen Tower",
    ["S09L01M"] = "Trial of the Minds",

}

-- Live telemetry samples only while DIAGNOSTICS is the active tab; no
-- movement hooks or duplicate hull/shield/weapon gauges from the HUD.
local SessionTelemetry = { previous = nil, location = nil, distanceCm = 0, samples = 0 }

local function UpdateSessionTelemetry(position, locationKey, set)
    if locationKey and SessionTelemetry.location ~= locationKey then
        SessionTelemetry.location = locationKey
        SessionTelemetry.previous = nil
        SessionTelemetry.distanceCm = 0
        SessionTelemetry.samples = 0
    end

    if not position or type(position.X) ~= "number"
        or type(position.Y) ~= "number" or type(position.Z) ~= "number" then
        SessionTelemetry.previous = nil
        set("telemetrystatus", "[WAIT] TELEMETRY // Player ship unavailable")
        set("telemetrydelta", "--")
        set("telemetrydistance", FormatLocalizedNumber(SessionTelemetry.distanceCm / 100, 1) .. " m")
        set("telemetrysamples", tostring(SessionTelemetry.samples))
        return
    end

    local dx, dy, dz = 0, 0, 0
    if SessionTelemetry.previous then
        dx = position.X - SessionTelemetry.previous.X
        dy = position.Y - SessionTelemetry.previous.Y
        dz = position.Z - SessionTelemetry.previous.Z
        local step = math.sqrt(dx * dx + dy * dy + dz * dz)
        -- Exclude teleports/location streaming jumps from travelled distance.
        if step <= 100000 then
            SessionTelemetry.distanceCm = SessionTelemetry.distanceCm + step
        end
    end
    SessionTelemetry.previous = { X = position.X, Y = position.Y, Z = position.Z }
    SessionTelemetry.samples = SessionTelemetry.samples + 1
    set("telemetrystatus", "[OK] LIVE TELEMETRY // Sampling ~0.6 s while DIAGNOSTICS is selected")
    set("telemetrydelta", string.format("X %s  /  Y %s  /  Z %s",
        FormatLocalizedNumber(dx / 100, 1),
        FormatLocalizedNumber(dy / 100, 1),
        FormatLocalizedNumber(dz / 100, 1)))
    set("telemetrydistance", FormatLocalizedNumber(SessionTelemetry.distanceCm / 100, 1) .. " m")
    set("telemetrysamples", tostring(SessionTelemetry.samples))
end

local function RefreshInfo()
    local function set(id, txt) ModMenu.SetLabel(SID.player, id, txt) end

    -- Known-safe PlayerData reads only.
    local gi = GetGI()
    local pd = nil
    local currentLocationKey = nil
    if gi then pcall(function() pd = gi.PlayerData end) end

    if Valid(pd) then
        local lv, xp, cr = nil, nil, nil
        local systemID, locationID = nil, nil
        pcall(function() lv = pd.PlayerLevel end)
        pcall(function() xp = pd.XP end)
        pcall(function() cr = pd.credits end)
        pcall(function() systemID = pd.CurrentSystem end)
        pcall(function() locationID = pd.CurrentLocation end)

        set("level", lv ~= nil and tostring(lv) or "--")
        set("xp", xp ~= nil and (FormatLocalizedNumber(xp, 0) .. " XP") or "-- XP")
        set("credits", cr ~= nil and (FormatLocalizedNumber(cr, 0) .. " CR") or "-- CR")
        local rawSystem = NameValueToString(systemID)
        local rawLocation = NameValueToString(locationID)
        currentLocationKey = tostring(rawSystem or "?") .. "/" .. tostring(rawLocation or "?")

        -- Presentation-only lookup. Unknown IDs fall back to the raw runtime ID.
        local systemDisplay = (rawSystem and SYSTEM_DISPLAY[rawSystem]) or rawSystem
        local locationDisplay = (rawLocation and LOCATION_DISPLAY[rawLocation]) or rawLocation

        set("systemid", systemDisplay or "--")
        set("locationid", locationDisplay or "--")
    else
        set("level", "--")
        set("xp", "-- XP")
        set("credits", "-- CR")
        set("systemid", "--")
        set("locationid", "--")
    end

    -- Known-safe pawn position read only.
    local pc = GetPC()
    local pawn = nil
    if pc then pcall(function() pawn = pc.Pawn end) end

    if Valid(pawn) then
        set("shiptype", ReadPlayerShipType(pawn) or "--")

        local ok, loc = pcall(function() return pawn:K2_GetActorLocation() end)
        if ok and loc then
            set("posx", FormatLocalizedNumber(loc.X, 0))
            set("posy", FormatLocalizedNumber(loc.Y, 0))
            set("posz", FormatLocalizedNumber(loc.Z, 0))
        else
            set("posx", "--")
            set("posy", "--")
            set("posz", "--")
        end
    else
        set("shiptype", "--")
        set("posx", "--")
        set("posy", "--")
        set("posz", "--")
    end
end


-- Diagnostics-only data collection. No telemetry work occurs on other tabs,
-- including when the deck is closed. STATS keeps its ordinary, separate reads.
local function RefreshDiagnosticTelemetry()
    local function set(id, txt) ModMenu.SetLabel(SID.diagnostics, id, txt) end
    local gi = GetGI()
    local pd = nil
    local locationKey = nil
    if Valid(gi) then pcall(function() pd = gi.PlayerData end) end
    if Valid(pd) then
        local systemID, locationID = nil, nil
        pcall(function() systemID = pd.CurrentSystem end)
        pcall(function() locationID = pd.CurrentLocation end)
        locationKey = tostring(NameValueToString(systemID) or "?") .. "/" ..
                      tostring(NameValueToString(locationID) or "?")
    end
    local pc = GetPC()
    local pawn = nil
    if pc then pcall(function() pawn = pc.Pawn end) end
    local position = nil
    if Valid(pawn) then
        local ok, loc = pcall(function() return pawn:K2_GetActorLocation() end)
        if ok then position = loc end
    end
    UpdateSessionTelemetry(position, locationKey, set)
end

local function GetPlayerPawn()
    local pc = GetPC()
    if pc == nil and UEHelpers then
        local raw = nil
        pcall(function() raw = UEHelpers.GetPlayerController() end)
        if Valid(raw) then Ref.PC = raw; pc = raw end
    end
    local pawn = nil
    pcall(function() pawn = pc and pc.Pawn end)
    return Valid(pawn) and pawn or nil
end

local function TakeCursor()
    RefreshRefs()

    local pc = GetPC()
    if not Valid(pc) then
        CursorApplied = false
        return
    end

    local ok = pcall(function()
        pc.bCheatMenuShown = true
    end)
    CursorApplied = (ok == true)

end

local function ReleaseCursor()
    if not CursorApplied then return end

    CursorApplied = false
    local pc = GetPC()
    if not pc and UEHelpers then pc = UEHelpers.GetPlayerController() end
    if not Valid(pc) then return end

    local pawn = GetPlayerPawn()
    local pcls = nil
    if pawn then pcall(function() pcls = pawn:GetClass():GetFName():ToString() end) end
    local flying = (pawn ~= nil) and (pcls ~= "BP_MainMenuPawn_C")
    pcall(function() pc.bCheatMenuShown = (not flying) end)

end

local PersistKeys = {}
local ControlRegistry = {}

local LastActionFile = "ES2_ControlDeck_LastAction.txt"

local function TraceLastAction(status, action, on, source)
    if type(io) ~= "table" or type(io.open) ~= "function" then return end

    local f = io.open(LastActionFile, "w")
    if not f then return end

    f:write("ES2 CONTROL DECK // LAST ACTION\n")
    f:write("status=", tostring(status or "?"), "\n")
    f:write("action=", tostring(action or "?"), "\n")
    f:write("state=", (on == true) and "ON" or "OFF", "\n")
    f:write("source=", tostring(source or "?"), "\n")
    f:flush()
    f:close()
end

local function InvokeControlHandler(action, handler, on, source)
    if type(handler) ~= "function" then return true end

    TraceLastAction("BEGIN", action, on, source)
    print(string.format(
        "[ES2 Control Deck] BEGIN action=%s state=%s source=%s\n",
        tostring(action),
        on == true and "ON" or "OFF",
        tostring(source or "?")
    ))

    local ok, err = pcall(handler, on)

    if ok then
        TraceLastAction("OK", action, on, source)
        print(string.format(
            "[ES2 Control Deck] OK action=%s state=%s source=%s\n",
            tostring(action),
            on == true and "ON" or "OFF",
            tostring(source or "?")
        ))
        return true
    end

    TraceLastAction("LUA_ERROR", action, on, source)
    print(string.format(
        "[ES2 Control Deck] LUA_ERROR action=%s error=%s\n",
        tostring(action),
        tostring(err)
    ))
    return false
end
local ProgrammaticSetGuard = false
local TrainerMasterEnabled = (Persist.masterEnabled ~= false)

-- Inline hotkey UI ----------------------------------------------------------
-- Persistent controls use their normal state key as the hotkey action key:
-- e.g. "ship.hull", "loot.autopick", "cheat.alwayssave".
local HotkeyWidgets = {}
local HotkeyCaptureAction = nil

local function StateKey(sid, id)
    return tostring(sid) .. "." .. tostring(id)
end

local function HotkeyBadgeText(action)
    if HotkeyCaptureAction == action then
        return "[ ... ]"
    end

    local keyName = Persist.hotkeys[action]
    if type(keyName) == "string" and keyName ~= "" then
        return "[" .. keyName .. "]"
    end

    return "[--]"
end

local function RegisterHotkeyWidget(action, sid, widgetId)
    HotkeyWidgets[action] = { sid = sid, id = widgetId }
end

local function UpdateHotkeyWidget(action)
    local w = HotkeyWidgets[action]
    if not w then return end

    -- Hotkey badges are BUTTONS, not labels.
    pcall(function()
        ModMenu.SetButtonLabel(w.sid, w.id, HotkeyBadgeText(action))
    end)
    pcall(function()
        ModMenu.SetButtonActive(w.sid, w.id, HotkeyCaptureAction == action)
    end)
end

local function UpdateAllHotkeyWidgets()
    for action, _ in pairs(HotkeyWidgets) do
        UpdateHotkeyWidget(action)
    end
end

local function BeginHotkeyCapture(action)
    HotkeyCaptureAction = action
    UpdateAllHotkeyWidgets()
end

local function RememberedDefault(sid, id)
    if not Persist.remember then return false end
    local v = Persist.states[StateKey(sid, id)]
    return type(v) == "boolean" and v or false
end

local function SaveCheatState(sid, id, on)
    if Persist.remember then
        Persist.states[StateKey(sid, id)] = (on == true)
    end
    SavePersistentConfig()
end

-- -------------------------------------------------------------------------
-- Native hover help
-- -------------------------------------------------------------------------
-- Descriptions are kept out of the visible UI. ES2TrainerUI assigns these
-- strings to native UMG tooltips when the controls are created.
local CONTROL_TOOLTIPS = {
    hull = "Prevents hull integrity from taking damage.",
    armor = "Prevents armor integrity from taking damage.",
    shield = "Prevents shield integrity from taking damage.",

    boost = "Prevents ship energy from being depleted.",
    ammo = "Prevents secondary ammo from being depleted.",
    ult = "Prevents ULT charge from being depleted.",
    crit = "Forces attacks to critically hit.",

    infconsume = "Prevents consumables from being depleted.",
    infduration = "Prevents timed device effects from expiring.",
    nocool = "Removes device cooldowns.",
    coolconsume = "Removes the consumable equip delay.",
    coolsecond = "Removes the secondary weapon equip delay.",

    sensor = "Removes the normal sensor-range limit.",
    fastforward = "Allows auto-pilot fast-forward in any system. Hold SHIFT to use it.",

    autopick = "Automatically collects nearby compatible loot.",
    autoblast = "Automatically opens nearby compatible containers.",
    autoharvest = "Mines nearby minerals through their normal harvesting event. Auto-Collect is independent.",

    cheatmenu = "Enables the game's internal cheat flag for this session only.",
    alwayssave = "Allows saving where the game normally blocks it.",

    locinfo = "Shows extra map information unlocked by companion perks.",
    locprogress = "Shows location completion progress on the map.",

    enemydmg = "Shows enemy-damage information in the HUD.",
    shipspeed = "Shows the game's ship-speed debug readout in the HUD.",
    hidemark = "Hides supported world and HUD markers.",
    hovermesh = "Shows debug information for the hovered mesh.",
    trackdps = "Enables internal DPS tracking.",
    nomarkers = "Freezes supported HUD and world-marker updates.",
    nosubtitle = "Hides subtitles.",
}

local function TooltipFor(id)
    return CONTROL_TOOLTIPS[id]
end

local function Sw(id, label, onChange, sid)
    local default = false
    local wrapped = onChange
    local action = nil

    if sid ~= nil then
        local key = StateKey(sid, id)
        action = key
        PersistKeys[key] = { sid = sid, id = id }
        ControlRegistry[key] = { sid = sid, id = id, handler = onChange }
        default = RememberedDefault(sid, id)

        wrapped = function(on)
            if ProgrammaticSetGuard then return end
            SaveCheatState(sid, id, on)

            -- While Master Enable is OFF, toggles remain editable and their
            -- preferences are saved, but no runtime cheat is activated.
            if TrainerMasterEnabled ~= true then return end

            if onChange then
                return InvokeControlHandler(key, onChange, on, "UI")
            end
        end
    else
        wrapped = function(on)
            if ProgrammaticSetGuard then return end
            if TrainerMasterEnabled ~= true then return end
            if onChange then
                return InvokeControlHandler("session." .. tostring(id), onChange, on, "UI")
            end
        end
    end

    local toggle = {
        type = "checkbox",
        id = id,
        label = label,
        default = default,
        showState = true,
        tooltip = TooltipFor(id),
        onChange = wrapped,
    }

    -- Persisted trainer controls get a compact hotkey badge directly beside
    -- the toggle. The built-in cheat menu is session-only, so it intentionally
    -- does not get a bind.
    if action ~= nil then
        local hotkeyId = "__hk_" .. tostring(id)
        RegisterHotkeyWidget(action, sid, hotkeyId)

        return {
            type = "row",
            id = "__hkrow_" .. tostring(id),
            items = {
                {
                    type = "button",
                    id = hotkeyId,
                    label = HotkeyBadgeText(action),
                    variant = "secondary",
                    keycap = true,
                    tooltip = "Rebind hotkey. DEL clears.",
                    onClick = function()
                        BeginHotkeyCapture(action)
                    end,
                },
                toggle,
            },
        }
    end

    -- The built-in cheat menu is session-only, without a bind. Use an
    -- inert width-matched keycap so the checkbox aligns with other overrides.
    if id == "cheatmenu" then
        return {
            type = "row", id = "__sessionrow_cheatmenu",
            items = {
                { type = "button", id = "__session_keycap_cheatmenu", label = "[--]",
                  keycap = true, enabled = false,
                  tooltip = "Session-only option; no hotkey binding." },
                toggle,
            },
        }
    end

    return toggle
end

ModMenu.Register({ id = SID.player, title = "PLAYER STATS", tab = "Stats", items = {
    { type = "label", label = "PILOT", sectionLabel = true },
    {
        type = "row",
        id = "pilotmetrics",
        items = {
            { type = "label", id = "level",   label = "--",    card = true, cardTitle = "LEVEL",      cardStyle = "metric", fillWeight = 0.70 },
            { type = "label", id = "xp",      label = "-- XP", card = true, cardTitle = "EXPERIENCE", cardStyle = "metric", fillWeight = 1.15 },
            { type = "label", id = "credits", label = "-- CR", card = true, cardTitle = "CREDITS",    cardStyle = "metric", fillWeight = 1.05 },
        },
    },

    { type = "label", label = "SHIP", sectionLabel = true },
    {
        type = "row",
        id = "shipidentity",
        items = {
            { type = "label", id = "shiptype", label = "--", card = true, cardTitle = "TYPE", cardStyle = "metric", fillWeight = 1.0 },
        },
    },

    { type = "label", label = "NAVIGATION", sectionLabel = true },
    {
        type = "row",
        id = "navigationids",
        items = {
            { type = "label", id = "systemid",   label = "--", card = true, cardTitle = "SYSTEM",   cardStyle = "metric", fillWeight = 1.0 },
            { type = "label", id = "locationid", label = "--", card = true, cardTitle = "LOCATION", cardStyle = "metric", fillWeight = 1.35 },
        },
    },

    { type = "label", label = "POSITION", sectionLabel = true },
    {
        type = "row",
        id = "positionmetrics",
        items = {
            { type = "label", id = "posx", label = "--", card = true, cardTitle = "X", cardStyle = "axis", fillWeight = 1.0 },
            { type = "label", id = "posy", label = "--", card = true, cardTitle = "Y", cardStyle = "axis", fillWeight = 1.0 },
            { type = "label", id = "posz", label = "--", card = true, cardTitle = "Z", cardStyle = "axis", fillWeight = 1.0 },
        },
    },


}})

local NeedReapply = false

-- Runtime caches used by duration/consumable hooks.
local __durBench = {}
local __durLast = {}
local __durBusy = false
local __consumeBench = {}

local REAPPLY_ENABLED = true

-- Fast-Forward Anywhere -----------------------------------------------------
-- EVERSPACE 2 normally gates Shift fast-forward in auto-pilot behind each
-- system's Explorer Master reward. The game also allows it while cheats are
-- enabled. We exploit only that runtime gate: no challenge/save progression is
-- modified.
local FastForwardBridgeActive = false
local QuickSaveBridgeActive = false

local function SetFastForwardAnywhere(on)
    _G.__ES2FastForwardAnywhere = (on == true)
    -- If switched off while Shift is held, the poll loop releases the temporary
    -- cheat gate on its next tick.
end

local REAPPLY = {
    hull   = function(on) SetLayerInvincible("hull", on) end,
    armor  = function(on) SetLayerInvincible("armor", on) end,
    shield = function(on) SetLayerInvincible("shield", on) end,
    boost  = function(on) CallCheatFunc("CheatUnlimitedEnergy", on) end,
    ammo   = function(on) CallCheatFunc("CheatUnlimitedAmmo", on) end,
    ult    = function(on) CallCheatFunc("Cheat Unlimited ULT", on) end,
    crit   = function(on) CallCheatFunc("Cheat100PercentCrit", on) end,
    sensor = function(on) CallCheatFunc("CheatUnlimitedSensorRange", on) end,
    fastforward = function(on) SetFastForwardAnywhere(on) end,

    nocool = function(on)
        _G.__ES2NoCooldown = (on == true)
    end,

    infconsume = function(on)
        _G.__ES2InfConsumable = (on == true)
        if on ~= true then __consumeBench = {} end
    end,

    infduration = function(on)
        _G.__ES2InfDuration = (on == true)
        if on ~= true then
            __durBench = {}
            __durLast = {}
            __durBusy = false
        end
    end,
}

local shipItems = {
    { id = "hull",        name = LAYERS.hull.name },
    { id = "armor",       name = LAYERS.armor.name },
    { id = "shield",      name = LAYERS.shield.name },
    { id = "boost",       name = "Unlimited Energy" },
    { id = "ammo",        name = "Unlimited Secondary Ammo" },
    { id = "ult",         name = "Unlimited ULT" },
    { id = "infconsume",  name = "Unlimited Consumables" },
    { id = "infduration", name = "Infinite Device Duration" },
    { id = "nocool",      name = "No Device Cooldowns" },
    { id = "crit",        name = "100% Critical Hit Chance" },
    { id = "sensor",      name = "Unlimited Sensor Range" },
    { id = "fastforward", name = "Fast-Forward Anywhere  //  Hold Shift in Auto-Pilot" },
    { id = "coolconsume", name = "No Consumable Equip Delay" },
    { id = "coolsecond",  name = "No Secondary Weapon Equip Delay" },
}
local shipList = {}
local shipGroups = {
    { title = "DEFENSE", ids = {
        hull = true, armor = true, shield = true,
    }},
    { title = "COMBAT / WEAPONS", ids = {
        boost = true, ammo = true, ult = true, crit = true,
        coolsecond = true,
    }},
    { title = "DEVICES", ids = {
        infduration = true, nocool = true,
    }},
    { title = "CONSUMABLES", ids = {
        infconsume = true, coolconsume = true,
    }},
    { title = "SENSORS", ids = {
        sensor = true,
    }},
    { title = "TRAVEL", ids = {
        fastforward = true,
    }},
}

for gi, group in ipairs(shipGroups) do
    if gi > 1 then shipList[#shipList + 1] = { type = "separator" } end
    local body = {}
    shipList[#shipList + 1] = {
        type = "fold", id = "ship_group_" .. gi, label = group.title,
        dividerHeader = true, collapsed = group.collapsed == true, items = body,
    }

    for _, it in ipairs(shipItems) do
        if group.ids[it.id] then
            local handler = REAPPLY[it.id] or MakeSwitcher(SID.ship, it)
            body[#body + 1] = Sw(it.id, it.name, handler, SID.ship)
        end
    end
end

ModMenu.Register({ id = SID.ship, title = "SHIP SYSTEMS", tab = "Systems", items = shipList })

local Compat = {
    autoPickNotifyCount = 0,
    autoBlastNotify = nil,
    clientRestartHook = nil,
    clientRestartError = nil,
    deviceCooldownHook = nil,
    deviceCooldownError = nil,
    deviceDurationHook = nil,
    deviceDurationError = nil,
    consumableHook = nil,
    consumableError = nil,
}

local AP = _G.__ES2AutoPick
if AP == nil then
    AP = { on = false, seen = {}, registered = false, miss = 0 }
    _G.__ES2AutoPick = AP
end

local PinnedFns = {}

-- Permanent callbacks (poll loops) stay pinned for the lifetime of the mod.
local function PinFn(fn)
    PinnedFns[fn] = true
    return fn
end

-- One-shot callbacks unpin themselves after execution, preventing closures from
-- accumulating for an entire play session.
local function PinOnce(fn)
    local wrapped
    wrapped = function(...)
        PinnedFns[wrapped] = nil
        return fn(...)
    end
    PinnedFns[wrapped] = true
    return wrapped
end

-- AUTOCOLLECT_CANDIDATE_BEGIN: kept inline; no module loader changes.
local AutoPickOnNew, SetAutoPick, ResetAutoPickPending
do
    local epoch = {}

    ResetAutoPickPending = function(clearSeen)
        epoch = {} -- Old callbacks cannot act after toggles, master OFF or travel.
        if clearSeen then
            AP.seen = {}
        else
            for key, record in pairs(AP.seen) do
                if type(record) == "table" and record.attempted ~= true then
                    AP.seen[key] = nil
                end
            end
        end
    end

    local function Address(obj)
        local ok, value = pcall(function() return obj:GetAddress() end)
        if not ok or value == nil or value == 0 then return nil end
        return tostring(value)
    end

    local function Name(obj)
        local ok, value = pcall(function() return obj:GetFullName() end)
        return ok and type(value) == "string" and value or nil
    end

    AutoPickOnNew = function(obj)
        if AP.on ~= true or TrainerMasterEnabled ~= true then return end
        local key = Address(obj)
        if key == nil or AP.seen[key] ~= nil then return end
        local record = { epoch = epoch, name = Name(obj), attempted = false }
        AP.seen[key] = record -- Deduplicate overlapping base/derived notifications.

        local function release()
            if AP.seen[key] == record then AP.seen[key] = nil end
        end

        local schedule, attempt
        attempt = function(number)
            if record.epoch ~= epoch or AP.seen[key] ~= record then return end
            if AP.on ~= true or TrainerMasterEnabled ~= true or not Valid(obj) then
                release()
                return
            end
            if Address(obj) ~= key or (record.name and Name(obj) ~= record.name) then
                release()
                return
            end

            -- Resolve both references anew on every readiness attempt.
            local ic, pawn = nil, nil
            pcall(function() ic = obj.InteractPull end)
            pcall(function() pawn = GetPlayerPawn() end)
            if not (Valid(ic) and Valid(pawn)) then
                if number < 4 then
                    schedule(number + 1, 600)
                else
                    AP.miss = (AP.miss or 0) + 1
                    release() -- A later natural notification may try again.
                end
                return
            end

            -- Mark before invoking native code: even a thrown call might have
            -- side effects. Never replay it on timeout, error or notification.
            record.attempted = true
            AP.n = (AP.n or 0) + 1
            local ok = pcall(function() obj:InteractPullItem(ic, pawn) end)
            if not ok then AP.errors = (AP.errors or 0) + 1 end
        end
        schedule = function(number, delay)
            local fn = PinOnce(function() attempt(number) end)
            local ok = pcall(ExecuteInGameThreadWithDelay, delay, fn)
            if not ok then
                PinnedFns[fn] = nil
                release()
                AP.errors = (AP.errors or 0) + 1
            end
        end
        schedule(1, 800)
    end

    SetAutoPick = function(on)
        on = on and true or false
        if AP.on ~= on then ResetAutoPickPending(false) end
        AP.on = on
    end

    local n = 0
    for _, path in ipairs({
        "/Game/Blueprints/Pickups/BP_PickupBase.BP_PickupBase_C",
        "/Game/Blueprints/Pickups/BP_Pickup_Resource.BP_Pickup_Resource_C",
        "/Game/Blueprints/Pickups/BP_Pickup_Consumable.BP_Pickup_Consumable_C",
        "/Game/Blueprints/Pickups/BP_Pickup_Credits.BP_Pickup_Credits_C",
    }) do
        if pcall(function() NotifyOnNewObject(path, AutoPickOnNew) end) then n = n + 1 end
    end
    Compat.autoPickNotifyCount = n
end
-- AUTOCOLLECT_CANDIDATE_END

local AB = _G.__ES2AutoBlast
if AB == nil then
    AB = { on = false, seen = {}, registered = false, done = 0 }
    _G.__ES2AutoBlast = AB
end

local function BlastOne(obj, attempt, key)
    if AB.on ~= true or not Valid(obj) then return end
    local inv = nil
    pcall(function() inv = obj.Inventory end)
    if not Valid(inv) then
        if attempt <= 6 then
            local f
            f = PinOnce(function() BlastOne(obj, attempt + 1, key) end)
            ExecuteInGameThreadWithDelay(500, f)
        elseif key then

            AB.seen[key] = nil

        end
        return
    end

    AB.done = AB.done + 1
    local bn = AB.done

    local ok, err = pcall(function() obj:OpenContainerAndDropItsLoot() end)
    -- Never force bWasOpenedBefore/bEnabled from a Lua-side empty check.
    -- That could make partially looted containers inaccessible.
end

local function AutoBlastOnNew(obj)
    if AB.on ~= true then return end

    AB.calls = (AB.calls or 0) + 1
    local key = nil
    pcall(function() key = tostring(obj:GetAddress()) end)
    if key == nil or AB.seen[key] then
        AB.dup = (AB.dup or 0) + 1
        return
    end
    AB.seen[key] = true
    AB.total = (AB.total or 0) + 1

    local f
    f = PinOnce(function() BlastOne(obj, 1, key) end)
    ExecuteInGameThreadWithDelay(800, f)
end

do
    local okNotify = pcall(function()
        NotifyOnNewObject("/Game/Blueprints/Pickups/BP_ItemContainer.BP_ItemContainer_C", AutoBlastOnNew)
    end)
    Compat.autoBlastNotify = okNotify == true

end

local function BlastExisting()

    local arr = nil
    pcall(function() arr = FindAllOf("ItemContainer") end)
    if not arr then return end
    local n = 0
    for _, obj in ipairs(arr) do
        if Valid(obj) then
            local cls = nil
            pcall(function() cls = obj:GetClass():GetFName():ToString() end)

            if cls == "BP_ItemContainer_C" then
                local key = nil
                pcall(function() key = tostring(obj:GetAddress()) end)
                if key and not AB.seen[key] then
                    AB.seen[key] = true
                    AB.total = (AB.total or 0) + 1
                    n = n + 1
                    local f
                    f = PinOnce(function() BlastOne(obj, 1, key) end)
                    ExecuteInGameThreadWithDelay(800, f)
                end
            end
        end
    end

end

local function SetAutoBlast(on)
    AB.on = on and true or false
    if AB.on then
        AB.done = 0
        AB.calls, AB.dup = 0, 0
        pcall(BlastExisting)
    end

end

-- HARVEST_CANDIDATE_BEGIN: inline; no extension loader.
local AutoHarvest = { on=false, entries={}, seen={}, cursor=1, scanPending=false, calls=0 }
do
    local function finite(n)
        return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge
    end
    local function address(obj)
        if not Valid(obj) then return nil end
        local ok,n=pcall(function() return obj:GetAddress() end)
        return ok and n~=nil and n~=0 and tostring(n) or nil
    end
    local function world(obj)
        local level,w=nil,nil
        pcall(function() level=obj:GetLevel(); w=level.OwningWorld end)
        return address(w)
    end
    local function add(obj)
        if not AutoHarvest.on or #AutoHarvest.entries>=2048 then return end
        local key=address(obj)
        if not key or AutoHarvest.seen[key] then return end
        AutoHarvest.seen[key]=true
        AutoHarvest.entries[#AutoHarvest.entries+1]={obj=obj,key=key,grace=4}
    end
    function AutoHarvest.Reset()
        AutoHarvest.entries,AutoHarvest.seen={},{}
        AutoHarvest.cursor=1
        AutoHarvest.scanPending=AutoHarvest.on
    end
    function AutoHarvest.Set(on)
        on=on and true or false
        if AutoHarvest.on==on then return end
        AutoHarvest.on=on
        AutoHarvest.Reset()
        print("[ES2 Control Deck] Auto-Harvest " .. (on and "ON" or "OFF") .. "; range=2km")
    end
    function AutoHarvest.Tick()
        if not AutoHarvest.on or TrainerMasterEnabled~=true then return end
        local pawn=GetPlayerPawn()
        if not Valid(pawn) then return end
        local playerWorld=world(pawn)
        if not playerWorld then return end
        local pos=nil
        pcall(function() pos=pawn:K2_GetActorLocation() end)
        if not pos or not (finite(pos.X) and finite(pos.Y) and finite(pos.Z)) then return end
        local base=StaticFindObject("/Script/ES2.MinableBase")
        if not Valid(base) then return end
        if AutoHarvest.scanPending then
            -- One discovery pass per activation/travel, never a periodic Actor scan.
            AutoHarvest.scanPending=false
            local ok,all=pcall(FindAllOf,"MinableBase")
            if ok and all then for i=1,math.min(#all,2048) do add(all[i]) end end
        end
        local list=AutoHarvest.entries
        local limit=math.min(#list,64)
        local calls=0
        for _=1,limit do
            if #list==0 then break end
            if AutoHarvest.cursor>#list then AutoHarvest.cursor=1 end
            local index=AutoHarvest.cursor
            local entry=list[index]
            local obj=entry.obj
            local remove=false
            local ok,native=pcall(function() return Valid(obj) and obj:IsA(base) end)
            if not ok or native~=true or address(obj)~=entry.key then
                remove=true
            else
                local ownerWorld=world(obj)
                if ownerWorld and ownerWorld~=playerWorld then
                    remove=true
                else
                    local remaining,percentage,location=nil,nil,nil
                    pcall(function() remaining=obj.RemainingYield end)
                    pcall(function() percentage=obj.MinedPercentage end)
                    pcall(function() location=obj:K2_GetActorLocation() end)
                    if finite(percentage) and percentage>=1 then
                        remove=true
                    elseif not finite(remaining) or remaining<=0 or not ownerWorld then
                        entry.grace=entry.grace-1
                        remove=entry.grace<=0
                    elseif percentage==nil or (finite(percentage) and percentage>=0 and percentage<1) then
                        if location and finite(location.X) and finite(location.Y) and finite(location.Z) then
                            local dx,dy,dz=location.X-pos.X,location.Y-pos.Y,location.Z-pos.Z
                            local distance=dx*dx+dy*dy+dz*dz
                            if finite(distance) and distance<=200000*200000 then
                                -- This is the native mining-progress event, not loot creation.
                                local called=pcall(function() obj:OnAutoHarvesting() end)
                                AutoHarvest.calls=AutoHarvest.calls+1
                                calls=calls+1
                                if AutoHarvest.calls<=8 then
                                    local after=nil
                                    pcall(function() after=obj.RemainingYield end)
                                    print("[ES2 Control Deck] Auto-Harvest sample owner=" .. entry.key
                                        .. " yield=" .. tostring(remaining) .. "->" .. tostring(after)
                                        .. " call_ok=" .. tostring(called))
                                end
                                if not called then remove=true end -- Never repeat a failed native event.
                            end
                        end
                    end
                end
            end
            if remove then
                AutoHarvest.seen[entry.key]=nil
                list[index]=list[#list]
                list[#list]=nil
            else
                AutoHarvest.cursor=index+1
            end
            if calls>=4 then break end
        end
    end
    -- Native class exists before Lua startup; inheritance covers its BP children.
    local ok=pcall(NotifyOnNewObject,"/Script/ES2.MinableBase",add)
    if not ok then print("[ES2 Control Deck] Auto-Harvest notification unavailable; activation scan only.") end
    local tick=PinFn(function()
        local ok,err=pcall(AutoHarvest.Tick)
        if not ok then
            AutoHarvest.Set(false)
            print("[ES2 Control Deck] Auto-Harvest stopped: " .. tostring(err))
        end
    end)
    local ok,handle=pcall(LoopInGameThreadWithDelay,500,tick)
    if not ok or not handle then
        LoopAsync(500,PinFn(function() ExecuteInGameThread(tick) end))
    end
end
-- HARVEST_CANDIDATE_END

local LoadGen = 0

local function SampleContainers()
    local arr = nil
    pcall(function() arr = FindAllOf("ItemContainer") end)
    if not arr then return 0, 0 end
    local total, ready = 0, 0
    for _, o in ipairs(arr) do
        if Valid(o) then
            total = total + 1
            local inv = nil
            pcall(function() inv = o.Inventory end)
            if Valid(inv) then ready = ready + 1 end
        end
    end
    return total, ready
end

local function WaitLoadThenBlast(gen, lastN, tries)
    if gen ~= LoadGen then return end
    local total, ready = SampleContainers()

    if total > 0 and total == lastN then

        if AB.on == true then pcall(BlastExisting) end
        return
    end
    if tries >= 8 then

        return
    end
    local f
    f = PinOnce(function()
        WaitLoadThenBlast(gen, total, tries + 1)
    end)
    ExecuteInGameThreadWithDelay(700, f)
end

local CT = _G.__ES2ContainerList
if CT == nil then
    CT = {}
    _G.__ES2ContainerList = CT
end

CT.list = {}
CT.nm   = {}

local function DistToPawn(obj)
    local pawn = GetPlayerPawn()
    if not Valid(pawn) then return nil end
    local a, b = nil, nil
    pcall(function() a = obj:K2_GetActorLocation() end)
    pcall(function() b = pawn:K2_GetActorLocation() end)
    if a == nil or b == nil then return nil end
    local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
    return math.sqrt(dx * dx + dy * dy + dz * dz) / 100000.0
end

local CONTAINER_NAME = {
    ["BP_Cargo_Drone_C"] = "Cargo Drone",
}

local function ReadProp(obj, name)
    local v = nil
    pcall(function() v = obj[name] end)
    return v
end

local function FTextStr(v)
    if v == nil then return nil end
    local s = nil
    if type(v) == "string" then
        s = v
    elseif type(v) == "userdata" then
        pcall(function() s = v:ToString() end)
    end
    if s == nil then return nil end
    s = tostring(s)
    return (#s > 0) and s or nil
end

local function ContainerName(obj, cls)
    return FTextStr(ReadProp(obj, "ScreenNameSecret"))
        or FTextStr(ReadProp(obj, "OriginalScreenName"))
        or CONTAINER_NAME[cls] or cls
end

-- Read-only, multi-source check for real cargo depletion. A successful Open
-- interaction and ItemContainer:IsEmpty() alone are never sufficient.
-- Nil/failed native reads fail CLOSED: retain the row to protect partial loot.
local function IsVerifiedEmptyContainer(obj)
    if not Valid(obj) then return false end
    local inv = nil
    local okInv = pcall(function() inv = obj.Inventory end)
    if not okInv or not Valid(inv) then return false end

    local okEmpty, empty = pcall(function() return obj:IsEmpty() end)
    if not okEmpty or empty ~= true then return false end

    local okCargo, cargoEmpty = pcall(function() return inv:IsCargoEmpty() end)
    if not okCargo or cargoEmpty ~= true then return false end

    local okFirst, firstCargo = pcall(function() return inv:GetFirstCargoItem() end)
    if not okFirst then return false end
    return not Valid(firstCargo)
end

-- Container interaction is deliberately left to the game's own state machine.
-- The former MarkBoxOpened() changed bWasOpenedBefore / Interact.bEnabled
-- after a single IsEmpty() result, even during partially completed looting.
-- That unsafe cleanup is suspended until inventory emptiness can be verified.

CT.hidden = {}
CT.emptyChecks = {}

local function MarkRowDone(i)
    if CT.hidden[i] == true then return end
    local ok, hidden = pcall(function()
        return ModMenu.SetItemVisible(SID.loot, "rw" .. i, false)
    end)
    if not ok or hidden ~= true then return end
    CT.hidden[i] = true
    local remaining = 0
    for idx, obj in ipairs(CT.list) do
        if Valid(obj) and CT.hidden[idx] ~= true then remaining = remaining + 1 end
    end
    pcall(function()
        ModMenu.SetLabel(SID.loot, "nearby_count",
            string.format("NEARBY CONTAINERS  //  %d FOUND", remaining))
    end)
end

-- Conservative two-check debounce, run only while the Control Deck is open.
-- A temporary empty result during loot transfer must NOT immediately hide a row.
-- CONTAINER_WORLD_BEGIN: read-only membership, inlined at build time.
local ContainerWorld = {}
do
    local function address(object)
        if not Valid(object) then return nil end
        local ok,value=pcall(function() return object:GetAddress() end)
        if not ok or value==nil or value==0 then return nil end
        return tostring(value)
    end
    local function world(actor)
        if not Valid(actor) then return nil end
        local ok,level=pcall(function() return actor:GetLevel() end)
        if not ok or not Valid(level) then return nil end
        local ok,owner=pcall(function() return level.OwningWorld end)
        return ok and address(owner) or nil
    end
    function ContainerWorld.Current()
        return world(GetPlayerPawn())
    end
    function ContainerWorld.Matches(actor,expectedWorld)
        if not expectedWorld then return false end
        local actorWorld=world(actor)
        return actorWorld~=nil and actorWorld==expectedWorld
    end
    function ContainerWorld.CanAct(actor)
        -- No persistent world cache: travel can invalidate both list and pawn.
        return ContainerWorld.Matches(actor,ContainerWorld.Current())
    end
end
-- CONTAINER_WORLD_END

local function VerifyContainerRowsTick()
    local currentWorld=ContainerWorld.Current()
    if not currentWorld then return end
    for i, obj in ipairs(CT.list) do
        if CT.hidden[i] ~= true then
            if not Valid(obj) or not ContainerWorld.Matches(obj,currentWorld) then
                MarkRowDone(i)
            elseif IsVerifiedEmptyContainer(obj) then
                local count = (CT.emptyChecks[i] or 0) + 1
                CT.emptyChecks[i] = count
                if count >= 2 then MarkRowDone(i) end
            else
                CT.emptyChecks[i] = 0
            end
        end
    end
end

local function RowAction(i, mode)
    local obj = CT.list[i]
    if not ContainerWorld.CanAct(obj) then return end

    local tag = "Row " .. i .. " [" .. (CT.nm[i] or "?") .. "]"
    if Valid(obj) and IsVerifiedEmptyContainer(obj) then
        -- Two independent checks (here and on next HUD poll) must agree.
        CT.emptyChecks[i] = math.max(1, CT.emptyChecks[i] or 0)
        return
    end
    if not Valid(obj) then

        MarkRowDone(i)
        return
    end
    if mode == "blast" then
        local ok, err = pcall(function() if ContainerWorld.CanAct(obj) then obj:OpenContainerAndDropItsLoot() end end)

        -- The call returning successfully does not imply the container is empty.
        -- Keep its list row available until a later manual refresh / destruction.
        return
    end

    local ic, pawn = nil, GetPlayerPawn()
    pcall(function() ic = obj.Interact end)
    if ic == nil or not Valid(pawn) then

        return
    end

    local lt = nil
    pcall(function() lt = ic:type() end)
    if lt ~= "UObject" then

        return
    end

    local cn = nil
    pcall(function() cn = ic:GetClass():GetFName():ToString() end)
    if cn == nil or not (string.find(cn, "Interact") or string.find(cn, "Component")) then

        return
    end

    local ok, err = pcall(function() if ContainerWorld.CanAct(obj) then obj:InteractWithContainer(ic, pawn) end end)

    -- Opening the inventory UI is NOT equivalent to collecting every item.
    -- Do not hide the row, mark the box opened or disable its interaction.
end

local function Repopulate(found)

    local items = {
        { type = "label", label = "AUTOMATION", sectionLabel = true },
        Sw("autopick",  "Auto-Collect Loot", SetAutoPick, SID.loot),
        Sw("autoblast", "Auto-Open Containers", SetAutoBlast, SID.loot),
        Sw("autoharvest", "Auto-Harvest Minerals  //  2 km", AutoHarvest.Set, SID.loot),
        { type = "separator" },
        { type = "label", id = "nearby_count", label = string.format("NEARBY CONTAINERS  //  %d FOUND", #found), sectionLabel = true },
    }
    for i, e in ipairs(found) do

        items[#items + 1] = { type = "row", id = "rw" .. i, items = {
            { type = "button", id = "co" .. i, label = "Open", variant = "success",
              tooltip = "Attempts the normal container interaction.",
              onClick = function() RowAction(i, "open") end },
            { type = "button", id = "cb" .. i, label = "Force Open", variant = "danger",
              tooltip = "Uses the fallback container-opening method.",
              onClick = function() RowAction(i, "blast") end },
            { type = "label",  id = "cn" .. i, label = e.name },
            { type = "label",  id = "cd" .. i, label = e.txt },
        } }
    end
    if #found == 0 then
        items[#items + 1] = { type = "label", label = "No containers available in this location." }
    end

    ModMenu.Register({ id = SID.loot, title = "LOOT SYSTEMS", tab = "Loot", items = items })

end

local DIAG_KEY = { "Loot", "Empty", "Open", "Interact", "Can", "Lock", "Enable",
                   "Active", "Visible", "Hidden", "Item", "Inventory", "Spawn", "State" }
local function DiagHit(n)
    if not n then return false end
    for _, k in ipairs(DIAG_KEY) do
        if n:find(k, 1, true) then return true end
    end
    return false
end

function ScanContainers()
    local currentWorld=ContainerWorld.Current()
    if not currentWorld then
        CT.list, CT.nm, CT.hidden, CT.emptyChecks = {}, {}, {}, {}
        CT.fp=nil
        Repopulate({})
        return
    end
    local arr = nil
    pcall(function() arr = FindAllOf("ItemContainer") end)
    if not arr or #arr == 0 then

        CT.list, CT.nm = {}, {}
        CT.hidden, CT.emptyChecks = {}, {}
        Repopulate({})
        return
    end

    local found, emptied = {}, 0
    for _, obj in ipairs(arr) do
        if Valid(obj) and ContainerWorld.Matches(obj,currentWorld) then

            local cls = "?"
            pcall(function() cls = obj:GetClass():GetFName():ToString() end)

            if cls ~= "BP_Cargo_Drone_C" then
                -- Read-only depletion check. No writes to native container state.
                if not IsVerifiedEmptyContainer(obj) then
                    local d = DistToPawn(obj)
                    found[#found + 1] = { obj = obj, cls = cls, name = ContainerName(obj, cls),
                                          d = d or 9e9,
                                          txt = d and string.format("%.2f km", d) or "?" }
                end
            end
        end
    end
    table.sort(found, function(x, y) return x.d < y.d end)

    local kinds = {}
    for _, e in ipairs(found) do kinds[e.name] = (kinds[e.name] or 0) + 1 end
    local kk = {}
    for k, v in pairs(kinds) do kk[#kk + 1] = k .. "×" .. v end

    local byCls = {}
    for _, e in ipairs(found) do byCls[e.cls] = (byCls[e.cls] or 0) + 1 end
    local cs = {}
    for k, v in pairs(byCls) do cs[#cs + 1] = k .. "×" .. v end
    table.sort(cs)

    do
        local seg = {}
        for _, e in ipairs(found) do
            if e.cls == "BP_ItemContainer_C" then
                local inv, emp, key = nil, nil, nil
                pcall(function() inv = e.obj.Inventory end)
                pcall(function() emp = e.obj:IsEmpty() end)
                pcall(function() key = tostring(e.obj:GetAddress()) end)
                seg[#seg + 1] = string.format("%s %.2fkm Inv=%s Empty=%s %s",
                    e.name, e.d, (Valid(inv) and "Yes" or "No"), tostring(emp),
                    (key and AB.seen[key]) and "Blasted" or "Not blasted")
            end
        end

    end

    if not CT.propDumped then
        local clsObj = nil
        for _, e in ipairs(found) do
            if e.cls == "BP_ItemContainer_C" then
                pcall(function() clsObj = e.obj:GetClass() end)
                break
            end
        end
        if clsObj then
            CT.propDumped = true
            local names = {}
            ForEachPropInChain(clsObj, function(p)
                local n = PropName(p)
                if DiagHit(n) then names[#names + 1] = n end
            end)

        end
    end

    CT.list, CT.nm = {}, {}
    CT.hidden, CT.emptyChecks = {}, {}

    local fp = {}
    for i, e in ipairs(found) do
        CT.list[i] = e.obj
        CT.nm[i] = e.name
        local a = "?"
        pcall(function() a = tostring(e.obj:GetAddress()) end)
        fp[i] = a .. "|" .. e.name
    end
    fp = table.concat(fp, ",")
    if fp == CT.fp then

        return
    end
    CT.fp = fp

    Repopulate(found)

end

Repopulate({})

-- ==========================================================================
-- ITEMS: material warehouse + ship cargo (read-only)
-- No inventory is scanned outside the active Items tab. Current ship inventory
-- comes exclusively from InventoryLib:GetInventoryOfCurrentShip() (JMAP), not
-- FindAllOf("Inventory"), which can silently select an NPC or station inventory.
-- ==========================================================================
local ItemMgr = { view = "cargo", fp = nil, quantities = {}, ready = false }
do -- Isolate item-manager implementation from UE4SS's 200-local chunk limit.
    local CATS = {
        { name = "EQUIPMENT", arrays = {"PrimaryWeapons", "SecondaryWeapons", "EnergyCores", "Sensors", "Shields", "Platings", "thrusters", "CargoUnits"} },
        { name = "CONSUMABLES", arrays = {"Consumables"} },
        { name = "DEVICES", arrays = {"Devices"} },
        { name = "CARGO", arrays = {"Cargo"} },
    }
    local ViewRows = {}
    local MaxRows = 250

    local function ArrayLen(arr)
        if arr == nil then return 0 end
        local ok, n = pcall(function() return #arr end)
        if ok and type(n) == "number" then return math.max(0, math.floor(n)) end
        ok, n = pcall(function() return arr:GetArrayNum() end)
        return ok and type(n) == "number" and math.max(0, math.floor(n)) or 0
    end

    local function ArrayAt(arr, idx)
        if arr == nil then return nil end
        local ok, v = pcall(function() return arr[idx] end)
        return ok and v or nil
    end

    local function GetCraftArray()
        local pd = nil
        local gi = GetGI()
        if Valid(gi) then pcall(function() pd = gi.PlayerData end) end
        if not Valid(pd) then return nil, "PlayerData unavailable" end
        local craft = ReadProp(pd, "CraftingResources")
        if not Valid(craft) then return nil, "CraftingResources unavailable" end
        local arr = ReadProp(craft, "Cargo")
        if arr == nil then return nil, "CraftingResources.Cargo unavailable" end
        return arr, nil
    end

    local function GetShipInventory()
        local host = nil
        pcall(function() host = StaticFindObject("/Script/ES2.Default__InventoryLib") end)
        if not Valid(host) then return nil, "InventoryLib unavailable" end
        local ok, inv = pcall(function() return host:GetInventoryOfCurrentShip() end)
        if ok and Valid(inv) then return inv, nil end
        return nil, "Current ship inventory unavailable"
    end

    local function ItemName(item)
        local name = FTextStr(ReadProp(item, "Name"))
        if name and name ~= "" then return name end
        local id = ReadProp(item, "ID") or ReadProp(item, "ItemID")
        if id ~= nil then
            local ok, txt = pcall(function() return id:ToString() end)
            if ok and txt and tostring(txt) ~= "" then return tostring(txt) end
        end
        return "Unnamed item"
    end

    local function ItemNum(item, prop)
        local v = ReadProp(item, prop)
        return type(v) == "number" and math.floor(v) or 0
    end

    local function Addr(item)
        local ok, v = pcall(function() return item:GetAddress() end)
        return ok and tostring(v) or tostring(item)
    end

    local function CargoText(item)
        local qty = ItemNum(item, "Amount")
        local level = ItemNum(item, "ItemLevel")
        local stack = nil
        pcall(function() stack = item:IsStackable() end)
        if stack == true or (stack == nil and qty > 1) then return "x" .. FormatLocalizedNumber(qty) end
        if level > 0 then return "Lv " .. level end
        return "x" .. FormatLocalizedNumber(qty)
    end

    local LevelCargoDiagnostics={count=0}
    local function ScanCargo()
        local inv, err = GetShipInventory()
        if not inv then return {}, "!" .. tostring(err), err end
        local rows, parts = {}, {"ship=" .. Addr(inv)}
        local total = 0
        local cargoSlots,cargoValid=0,0
        for _, cat in ipairs(CATS) do
            local group = {}
            for _, arrName in ipairs(cat.arrays) do
                local arr = ReadProp(inv, arrName)
                local n = ArrayLen(arr)
                if arrName=="Cargo" then cargoSlots=n end
                for i = 1, n do
                    local item = ArrayAt(arr, i)
                    if Valid(item) then
                        if arrName=="Cargo" then cargoValid=cargoValid+1 end
                        group[#group+1] = { item=item, name=ItemName(item), arrName=arrName, idx=i, inventory=Addr(inv) }
                    end
                end
            end
            table.sort(group, function(a,b) return a.name:lower() < b.name:lower() end)
            if #group > 0 then
                rows[#rows+1] = { heading = cat.name }
                for _, e in ipairs(group) do
                    total = total + 1
                    if total <= MaxRows then
                        rows[#rows+1] = e
                        parts[#parts+1] = e.arrName .. ":" .. e.idx .. ":" .. Addr(e.item) .. ":" .. e.name .. ":" .. ItemNum(e.item,"ItemLevel") .. ":" .. ItemNum(e.item,"Amount")
                    end
                end
            end
        end
        local fingerprint=table.concat(parts, "|")
        if LevelCargoDiagnostics.last~=fingerprint and LevelCargoDiagnostics.count<8 then
            LevelCargoDiagnostics.last=fingerprint
            LevelCargoDiagnostics.count=LevelCargoDiagnostics.count+1
            print("[ES2 Control Deck] LEVEL_CARGO inventory="..Addr(inv).." slots="..cargoSlots.." valid="..cargoValid)
        end
        return rows, fingerprint, nil, total
    end

    local function ScanMaterials()
        local arr, err = GetCraftArray()
        if not arr then return {}, "!" .. tostring(err), err end
        local rows, parts = {}, {}
        local n = ArrayLen(arr)
        for idx = 1, n do
            local item = ArrayAt(arr, idx)
            if Valid(item) then
                local e = { item=item, idx=idx, name=ItemName(item) }
                rows[#rows+1] = e
            end
        end
        table.sort(rows, function(a,b) return a.name:lower() < b.name:lower() end)
        local total = #rows
        for i = #rows, MaxRows+1, -1 do rows[i] = nil end
        for _, e in ipairs(rows) do
            parts[#parts+1] = e.idx .. ":" .. Addr(e.item) .. ":" .. e.name
        end
        return rows, table.concat(parts,"|"), nil, total
    end

    local function WriteMaterial(idx, delta)
        -- Always re-resolve the current material inventory; do not keep stale
        -- pointers across loads and station transfers.
        local arr, err = GetCraftArray()
        local item = arr and ArrayAt(arr, idx)
        if not Valid(item) then return false, err or "Material no longer available" end
        local old = ItemNum(item, "Amount")
        local wanted = math.max(0, math.min(99999, old+delta))
        local ok, msg = pcall(function() item.Amount = wanted end)
        if not ok then return false, "Write failed: " .. tostring(msg) end
        local actual = ItemNum(item, "Amount")
        if actual ~= wanted then return false, "Write not confirmed (read back " .. actual .. ")" end
        return true, actual
    end

    local function Status(str)
        pcall(function() ModMenu.SetLabel(SID.items, "im_status", str) end)
    end

    -- Update quantity TextBlocks in-place. Re-registering the ITEMS section
    -- after each +/- click rebuilds the right-hand ScrollBox and jumps to top.
    -- List membership/order is still checked by ItemMgr.Tick(false) on its
    -- existing ~1-second polling schedule; only row values update here.
    local function RefreshQuantityLabels(view)
        for _, e in ipairs(ViewRows) do
            if Valid(e.item) then
                local value = view == "cargo" and CargoText(e.item)
                    or FormatLocalizedNumber(ItemNum(e.item, "Amount"))
                if ItemMgr.quantities[e.qid] ~= value then
                    ItemMgr.quantities[e.qid] = value
                    ModMenu.SetLabel(SID.items, e.qid, value)
                end
            end
        end
    end

    local function StepMaterial(idx, direction)
        local count = tonumber(ModMenu.Get(SID.items, "material_step")) or 10
        count = math.max(1, math.min(99999, math.floor(math.abs(count))))
        local ok, result = WriteMaterial(idx, direction * count)
        if not ok then
            Status("[WARN] " .. tostring(result))
            return
        end
        -- Keep the same UMG widgets and ScrollBox offset after a quantity edit.
        RefreshQuantityLabels("materials")
        Status("[OK] Material quantity updated to " .. FormatLocalizedNumber(result))
    end

    local function FillAll()
        -- Called only after the UI's native confirmation dialog is accepted.
        local arr, err = GetCraftArray()
        if not arr then Status("[WARN] " .. tostring(err)); return end
        local wrote, failed = 0, 0
        for i=1,ArrayLen(arr) do
            local item = ArrayAt(arr,i)
            if Valid(item) then
                local ok = pcall(function() item.Amount = 9999 end)
                if ok and ItemNum(item,"Amount") == 9999 then wrote=wrote+1 else failed=failed+1 end
            end
        end
        -- Fill All should also preserve the user's position in the warehouse.
        RefreshQuantityLabels("materials")
        Status(string.format("[OK] Filled %d materials; %d could not be updated",wrote,failed))
        print(string.format("[ES2 Control Deck] Materials Fill All: confirmed=%d failed=%d",wrote,failed))
    end

    -- LEVEL_EDITOR_CANDIDATE_BEGIN: inline, no runtime module loader.
    local LevelEditor = {}
    do
        local allowed = {}
        for _, name in ipairs(CATS[1].arrays) do allowed[name] = true end
        allowed.Cargo=true

        local function cargoEquipment(item)
            local found,host=pcall(StaticFindObject,"/Script/ES2.Default__InventoryLib")
            if not found or not Valid(host) then return false end
            -- Exact reflected EInventoryCategory equipment slots, not ID heuristics.
            for category=0,7 do
                local ok,accepted=pcall(function() return host:IsItemValidForInventoryCategory(item,category) end)
                if not ok then return false end
                if accepted==true then return true end
            end
            return false
        end

        local function identity(object)
            if not Valid(object) then return nil end
            local ok, address = pcall(function() return object:GetAddress() end)
            if not ok or address == nil or address == 0 then return nil end
            return tostring(address)
        end

        local function resolve(arrayName, index)
            if not allowed[arrayName] or type(index) ~= "number" or index < 1
                or index ~= math.floor(index) then return nil end
            RefreshRefs()
            local gi = GetGI()
            local pd = Valid(gi) and ReadProp(gi, "PlayerData") or nil
            local inv = GetShipInventory()
            local array = Valid(inv) and ReadProp(inv, arrayName) or nil
            local item = index <= ArrayLen(array) and ArrayAt(array,index) or nil
            if not (Valid(pd) and Valid(inv) and Valid(item)) then return nil end
            if arrayName=="Cargo" and not cargoEquipment(item) then return nil end
            local ok, equipped = pcall(function() return item:IsEquipped() end)
            if not ok or equipped ~= false then return nil end
            local template = FTextStr(ReadProp(item,"ItemTemplateID"))
            local seed = ReadProp(item,"Seed")
            local level = ReadProp(item,"ItemLevel")
            if not template or template == "None" or type(seed) ~= "number"
                or seed ~= seed or type(level) ~= "number" or level ~= level then return nil end
            local snapshot = { arrayName=arrayName,index=index,gi=identity(gi),
                pd=identity(pd),inv=identity(inv),item=identity(item),
                template=template,seed=seed,level=level }
            if not (snapshot.gi and snapshot.pd and snapshot.inv and snapshot.item) then return nil end
            return item,snapshot
        end

        local function same(a,b)
            for _,key in ipairs({"arrayName","index","gi","pd","inv","item","template","seed","level"}) do
                if a[key] ~= b[key] then return false end
            end
            return true
        end

        local function report(message)
            ItemMgr.levelStatus=message
            Status(message)
            print("[ES2 Control Deck] Level editor: " .. message)
        end

        function LevelEditor.Open(arrayName,index,expected)
            if TrainerMasterEnabled ~= true or ItemMgr.view ~= "cargo" then return end
            ItemMgr.levelSelection=nil
            ItemMgr.fp=nil
            local item,snapshot=resolve(arrayName,index)
            if not item or type(expected)~="table" or not expected.inv or not expected.item
                or not expected.template or type(expected.seed)~="number"
                or snapshot.inv~=expected.inv or snapshot.item~=expected.item
                or snapshot.template~=expected.template or snapshot.seed~=expected.seed then
                report("[WAIT] Select unequipped equipment in the current ship.")
                ItemMgr.Tick(true)
                return
            end
            ItemMgr.levelSelection=snapshot
            ItemMgr.levelStatus=""
            ItemMgr.fp=nil
            ItemMgr.Tick(true)
        end

        function LevelEditor.Apply(selection)
            if ItemMgr.levelBusy or ItemMgr.levelSelection ~= selection then return end
            local wanted=tonumber(ModMenu.Get(SID.items,"im_edit_level"))
            if not wanted or wanted~=wanted or wanted<1 or wanted>100 or wanted~=math.floor(wanted) then
                report("[WARN] Enter a whole level from 1 to 100."); return
            end
            ItemMgr.levelBusy=true
            local fn=PinOnce(function()
                local ok,err=pcall(function()
                    if TrainerMasterEnabled~=true or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items"
                        or ItemMgr.view~="cargo" or ItemMgr.levelSelection~=selection then return end
                    -- Consume the request before a native call; never replay on error.
                    ItemMgr.levelSelection=nil
                    ItemMgr.attributeSelection=nil;ItemMgr.catalystResult=nil;ItemMgr.catalystRequest=nil
                    local item,current=resolve(selection.arrayName,selection.index)
                    if not item or not same(selection,current) then
                        report("[WARN] Equipment changed. Select it again."); return
                    end
                    local host=StaticFindObject("/Script/ES2.Default__ItemLib")
                    if not Valid(host) then report("[WAIT] ItemLib unavailable."); return end
                    local called,why=pcall(function() host:CheatSetItemLevel(item,wanted) end)
                    local after=Valid(item) and ReadProp(item,"ItemLevel") or nil
                    ItemMgr.fp=nil
                    if not called then
                        report("[WARN] Native update raised an error; read back " .. tostring(after) .. ". " .. tostring(why))
                    elseif after~=wanted then
                        report("[WARN] Requested level not confirmed; read back " .. tostring(after) .. ".")
                    else
                        report("[OK] Equipment level updated to " .. wanted .. ".")
                    end
                end)
                ItemMgr.levelBusy=false
                if not ok then report("[WARN] Level update stopped: " .. tostring(err)) end
            end)
            local scheduled,err=pcall(ExecuteInGameThread,fn)
            if not scheduled then
                PinnedFns[fn]=nil
                ItemMgr.levelBusy=false
                ItemMgr.levelSelection=nil
                report("[WARN] Could not schedule level update: " .. tostring(err))
            end
        end

        function LevelEditor.Append(items,row,number)
            if not allowed[row.arrName] then return end
            if row.arrName=="Cargo" and not cargoEquipment(row.item) then return end
            local expected={inv=row.inventory,item=identity(row.item),
                template=FTextStr(ReadProp(row.item,"ItemTemplateID")),seed=ReadProp(row.item,"Seed")}
            local arrayName,index=row.arrName,row.idx
            local controls=items[#items].items
            controls[#controls+1]={type="button",id="im_edit_open"..number,label="EDIT LEVEL",
                variant="secondary",tooltip="Edit unequipped equipment. Level changes recalculate item attributes.",
                onClick=function() LevelEditor.Open(arrayName,index,expected) end}
            local selection=ItemMgr.levelSelection
            if not selection or selection.arrayName~=row.arrName or selection.index~=row.idx then return end
            local item,current=resolve(selection.arrayName,selection.index)
            if not item or not same(selection,current) then ItemMgr.levelSelection=nil; return end
            items[#items+1]={type="label",label="Level changes recalculate this item's attributes."}
            items[#items+1]={type="row",id="im_edit_level_row",items={
                {type="number",id="im_edit_level",label="Level",default=current.level,
                    min=1,max=100,integer=true,fieldWidth=90},
                {type="button",id="im_edit_apply",label="APPLY",variant="warning",
                    onClick=function() LevelEditor.Apply(selection) end},
            }}
        end
    end
    -- LEVEL_EDITOR_CANDIDATE_END

    -- ATTRIBUTE_ROLL_CANDIDATE_BEGIN: build-time fragment, inlined in main.lua.
    local AttributeEditor = {}
    do
        local allowed={}
        for _,name in ipairs(CATS[1].arrays) do allowed[name]=true end
        allowed.Cargo=true
        local function cargoEquipment(item)
            local found,host=pcall(StaticFindObject,"/Script/ES2.Default__InventoryLib")
            if not found or not Valid(host) then return false end
            -- Exact reflected EInventoryCategory equipment slots, not ID heuristics.
            for category=0,7 do
                local ok,accepted=pcall(function() return host:IsItemValidForInventoryCategory(item,category) end)
                if not ok then return false end
                if accepted==true then return true end
            end
            return false
        end


        local function finite(value)
            return type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
        end
        local function length(array)
            if array==nil then return nil end
            local ok,count=pcall(function() return #array end)
            if not ok then ok,count=pcall(function() return array:GetArrayNum() end) end
            if not ok or not finite(count) or count<0 or count>256 or count~=math.floor(count) then return nil end
            return count
        end
        local function address(object)
            if not Valid(object) then return nil end
            local ok,value=pcall(function() return object:GetAddress() end)
            return ok and value~=nil and value~=0 and tostring(value) or nil
        end
        local function equal(a,b)
            for key,value in pairs(a) do if b[key]~=value then return false end end
            for key,value in pairs(b) do if a[key]~=value then return false end end
            return true
        end
        local function resolve(arrayName,index)
            if not allowed[arrayName] or not finite(index) or index<1 or index~=math.floor(index) then return nil end
            RefreshRefs()
            local gi=GetGI()
            local pd=Valid(gi) and ReadProp(gi,"PlayerData") or nil
            local inv=GetShipInventory()
            local array=Valid(inv) and ReadProp(inv,arrayName) or nil
            local count=length(array)
            local item=count and index<=count and ArrayAt(array,index) or nil
            if not Valid(pd) or not Valid(item) then return nil end
            if arrayName=="Cargo" and not cargoEquipment(item) then return nil end
            local ok,equipped=pcall(function() return item:IsEquipped() end)
            if not ok or equipped~=false then return nil end
            -- Reconstructed affix/chip/catalyst modifiers need their own editing phase.
            if length(ReadProp(item,"Catalysts"))~=0 or length(ReadProp(item,"InstalledChipIDs"))~=0 then return nil end
            local affix=FTextStr(ReadProp(item,"AffixID"))
            if affix~="None" then return nil end
            local snapshot={arrayName=arrayName,index=index,gi=address(gi),pd=address(pd),
                inv=address(inv),item=address(item),template=FTextStr(ReadProp(item,"ItemTemplateID")),
                seed=ReadProp(item,"Seed"),level=ReadProp(item,"ItemLevel"),
                rarity=ReadProp(item,"Rarity"),grade=ReadProp(item,"Grade")}
            if not (snapshot.gi and snapshot.pd and snapshot.inv and snapshot.item and snapshot.template)
                or snapshot.template=="None" or snapshot.template==""
                or not finite(snapshot.seed) or not finite(snapshot.level)
                or not finite(snapshot.rarity) or not finite(snapshot.grade) then return nil end
            return item,snapshot
        end
        local function inspect(item,index)
            local attributes=ReadProp(item,"Attributes")
            local count=length(attributes)
            if not count or not finite(index) or index<1 or index>count or index~=math.floor(index) then return nil,"Attribute unavailable" end
            local attribute=ArrayAt(attributes,index)
            local id=FTextStr(ReadProp(attribute,"ItemAttributeID"))
            local pointer=address(attribute)
            if not id or id=="None" or id=="" or not pointer then return nil,"Attribute unavailable" end
            local occurrences=0
            for i=1,count do
                local other=FTextStr(ReadProp(ArrayAt(attributes,i),"ItemAttributeID"))
                if other and other:lower()==id:lower() then occurrences=occurrences+1 end
            end
            if occurrences~=1 then return nil,"Ambiguous attribute" end
            local value=ReadProp(attribute,"Value")
            if length(ReadProp(value,"Modifiers"))~=0 then return nil,"Active modifiers" end
            local lo,hi=ReadProp(attribute,"MinValue"),ReadProp(attribute,"MaxValue")
            local base,position=ReadProp(value,"BaseValue"),ReadProp(attribute,"ValuePositionInRange")
            if not (finite(lo) and finite(hi) and finite(base) and finite(position)) or not finite(hi-lo) then return nil,"Range unreadable" end
            if hi<=lo then return nil,"Fixed native range" end
            if position<0 or position>1 then return nil,"Roll outside native limits" end
            -- The native setter divides in float32, unlike Lua's double arithmetic.
            local width=hi-lo
            if math.abs(lo)>3.4028234663852886e38 or math.abs(hi)>3.4028234663852886e38
                or width>3.4028234663852886e38 or width<1.1754943508222875e-38 then return nil,"Attribute unavailable" end
            local restored=lo+(hi-lo)*position
            if not finite(restored) or math.abs(restored-base)>math.max(0.00001,math.abs(base)*0.00001) then return nil,"Base differs from native roll" end
            return attribute,{index=index,count=count,id=id,address=pointer,min=lo,max=hi,base=base,position=position}
        end
        -- ATTRIBUTE_AUDIT_BEGIN: read-only reasons; never relax a write guard.
        function AttributeEditor.Describe(item,index)
            local attribute,state=inspect(item,index)
            if attribute then return true,nil end
            return false,state
        end
        function AttributeEditor.Audit(item)
            local rows={}
            local attrs=ReadProp(item,"Attributes")
            for i=1,math.min(length(attrs) or 0,64) do
                local a=ArrayAt(attrs,i);local v=ReadProp(a,"Value")
                local editable,reason=AttributeEditor.Describe(item,i)
                rows[#rows+1]=table.concat({tostring(i),tostring(FTextStr(ReadProp(a,"ItemAttributeID"))),
                    "valid="..tostring(Valid(a)),"base="..tostring(ReadProp(v,"BaseValue")),"min="..tostring(ReadProp(a,"MinValue")),
                    "max="..tostring(ReadProp(a,"MaxValue")),"roll="..tostring(ReadProp(a,"ValuePositionInRange")),
                    "modifiers="..tostring(length(ReadProp(v,"Modifiers"))),
                    editable and "editable" or tostring(reason or "Unknown range")}," | ")
            end
            local signature=table.concat(rows,"\n")
            if AttributeEditor.lastAudit~=signature and (AttributeEditor.auditCount or 0)<8 then
                AttributeEditor.lastAudit=signature;AttributeEditor.auditCount=(AttributeEditor.auditCount or 0)+1
                for _,row in ipairs(rows) do print("[ES2 Control Deck] ATTRIBUTE_AUDIT "..row.."\n") end
            end
        end
        -- ATTRIBUTE_AUDIT_END

        local function report(message)
            ItemMgr.attributeStatus=message
            Status(message)
            print("[ES2 Control Deck] Attribute editor: "..message)
        end
        function AttributeEditor.Open(arrayName,index,expected)
            if TrainerMasterEnabled~=true or ItemMgr.view~="cargo" then return end
            ItemMgr.attributeSelection=nil
            ItemMgr.fp=nil
            local item,snapshot=resolve(arrayName,index)
            if not item or type(expected)~="table" or not expected.inv or not expected.item
                or not expected.template or not finite(expected.seed)
                or snapshot.inv~=expected.inv or snapshot.item~=expected.item
                or snapshot.template~=expected.template or snapshot.seed~=expected.seed then
                report("[WAIT] Select unequipped equipment without affixes, chips or catalysts.")
                ItemMgr.Tick(true)
                return
            end
            ItemMgr.attributeSelection={item=snapshot}
            ItemMgr.attributeStatus=""
            ItemMgr.fp=nil
            ItemMgr.Tick(true)
        end
        function AttributeEditor.Apply(selection,attributeSnapshot,fieldId)
            if ItemMgr.attributeBusy or ItemMgr.attributeSelection~=selection then return end
            local percent=tonumber(ModMenu.Get(SID.items,fieldId))
            if AttributeEditor.absoluteInput and finite(percent) then percent=100*(percent-attributeSnapshot.min)/(attributeSnapshot.max-attributeSnapshot.min) end
            if not finite(percent) or percent<0 or percent>100 then report(AttributeEditor.absoluteInput and "[WARN] Enter a value within the shown limits." or "[WARN] Enter a range position from 0 to 100%."); return end
            ItemMgr.attributeBusy=true
            local fn=PinOnce(function()
                local ok,err=pcall(function()
                    if TrainerMasterEnabled~=true or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items"
                        or ItemMgr.view~="cargo" or ItemMgr.attributeSelection~=selection then return end
                    ItemMgr.attributeSelection=nil -- Consume before native effects or delegates.
                    ItemMgr.catalystResult=nil;ItemMgr.catalystRequest=nil
                    local item,current=resolve(selection.item.arrayName,selection.item.index)
                    if not item or not equal(current,selection.item) then report("[WARN] Equipment changed. Select it again."); return end
                    local attribute,state=inspect(item,attributeSnapshot.index)
                    if not attribute or not equal(state,attributeSnapshot) then report("[WARN] Attribute changed. Select it again."); return end
                    local wanted=state.min+(state.max-state.min)*(percent/100)
                    if not finite(wanted) or wanted<state.min or wanted>state.max then report("[WARN] Invalid native range."); return end
                    -- Native setter updates the compact saved position and notifications.
                    local called,result=pcall(function() return item:SetAttribute(attribute.ItemAttributeID,wanted) end)
                    local after,back=inspect(item,state.index)
                    ItemMgr.fp=nil
                    if not called then
                        report("[WARN] Native attribute call raised an error. No automatic retry.")
                    elseif not after or back.id~=state.id or back.address~=state.address
                        or back.min~=state.min or back.max~=state.max
                        or math.abs(back.base-wanted)>math.max(0.00001,math.abs(wanted)*0.00001)
                        or math.abs(back.position-percent/100)>0.00001 then
                        report("[WARN] Native attribute state was not confirmed. No automatic retry.")
                    else
                        report(AttributeEditor.absoluteInput and ("[OK] Attribute base value updated to "..tostring(wanted)..".") or ("[OK] Attribute range position updated to "..tostring(percent).."%."))
                    end
                end)
                ItemMgr.attributeBusy=false
                if not ok then report("[WARN] Attribute update stopped: "..tostring(err)) end
            end)
            local ok,err=pcall(ExecuteInGameThread,fn)
            if not ok then
                PinnedFns[fn]=nil
                ItemMgr.attributeBusy=false
                ItemMgr.attributeSelection=nil
                report("[WARN] Could not schedule attribute update: "..tostring(err))
            end
        end
        function AttributeEditor.Append(items,row,number)
            if not allowed[row.arrName] then return end
            local expected={inv=row.inventory,item=address(row.item),
                template=FTextStr(ReadProp(row.item,"ItemTemplateID")),seed=ReadProp(row.item,"Seed")}
            local arrayName,index=row.arrName,row.idx
            local controls=items[#items].items
            controls[#controls+1]={type="button",id="im_attr_open"..number,label="ATTRIBUTES",variant="secondary",
                tooltip="Adjust native attribute ranges on unequipped equipment without affixes, chips or catalysts.",
                onClick=function() AttributeEditor.Open(arrayName,index,expected) end}
            local selection=ItemMgr.attributeSelection
            if not selection or selection.item.arrayName~=row.arrName or selection.item.index~=row.idx then return end
            local item,current=resolve(row.arrName,row.idx)
            if not item or not equal(current,selection.item) then ItemMgr.attributeSelection=nil; return end
            items[#items+1]={type="label",label="Edit native base values within their current limits. Lower may be better for some attributes."}
            local count=length(ReadProp(item,"Attributes")) or 0
            local editable=0
            for index=1,count do
                local attribute,snapshot=inspect(item,index)
                if attribute then
                    editable=editable+1
                    local field="im_attr_value"..index
                    local name=snapshot.id
                    pcall(function()
                        local host=StaticFindObject("/Script/ES2.Default__ItemLib")
                        local template=host:GetAttributeTemplate(attribute.ItemAttributeID)
                        name=FTextStr(template.Name) or name
                    end)
                    items[#items+1]={type="row",id="im_attr_row"..index,items={
                        {type="label",label=name.."  ["..string.format("%.6g",snapshot.min).." – "..string.format("%.6g",snapshot.max).."]",fill=true},
                        {type="number",id=field,label="Value",default=snapshot.base,min=snapshot.min,max=snapshot.max,fieldWidth=70},
                        {type="button",id="im_attr_apply"..index,label="APPLY",variant="warning",
                            onClick=function() AttributeEditor.Apply(selection,snapshot,field) end},
                    }}
                end
            end
            if editable==0 then items[#items+1]={type="label",label="No editable native ranges on this item."} end
        end
    end
    -- ATTRIBUTE_ROLL_CANDIDATE_END

    -- CATALYST_INSPECTOR_BEGIN: build-time inline, query only.
    local CatalystInspector = {}
    do
        local allowed={}
        for _,name in ipairs(CATS[1].arrays) do allowed[name]=true end
        allowed.Cargo=true
        local function cargoEquipment(item)
            local found,host=pcall(StaticFindObject,"/Script/ES2.Default__InventoryLib")
            if not found or not Valid(host) then return false end
            -- Exact reflected EInventoryCategory equipment slots, not ID heuristics.
            for category=0,7 do
                local ok,accepted=pcall(function() return host:IsItemValidForInventoryCategory(item,category) end)
                if not ok then return false end
                if accepted==true then return true end
            end
            return false
        end


        local function finite(v)
            return type(v)=="number" and v==v and v~=math.huge and v~=-math.huge
        end
        local function length(a)
            if a==nil then return nil end
            local ok,n=pcall(function() return #a end)
            if not ok then ok,n=pcall(function() return a:GetArrayNum() end) end
            if not ok or not finite(n) or n<0 or n>256 or n~=math.floor(n) then return nil end
            return n
        end
        local function address(o)
            if not Valid(o) then return nil end
            local ok,v=pcall(function() return o:GetAddress() end)
            return ok and v~=nil and v~=0 and tostring(v) or nil
        end
        local function id(v)
            local s=FTextStr(v)
            if not s or s=="" or s:lower()=="none" then return nil end
            return s
        end
        local function installed(item)
            local a=ReadProp(item,"Catalysts")
            local n=length(a)
            if not n then return nil end
            local result,seen={},{}
            for i=1,n do
                local value=id(ArrayAt(a,i))
                if not value or seen[value:lower()] then return nil end
                seen[value:lower()]=true
                result[#result+1]=value
            end
            return result
        end
        local function equal(a,b)
            for k,v in pairs(a) do if b[k]~=v then return false end end
            for k,v in pairs(b) do if a[k]~=v then return false end end
            return true
        end
        local function resolve(arrayName,index)
            if not allowed[arrayName] or not finite(index) or index<1 or index~=math.floor(index) then return nil end
            RefreshRefs()
            local gi=GetGI()
            local pd=Valid(gi) and ReadProp(gi,"PlayerData") or nil
            local inv=GetShipInventory()
            local a=Valid(inv) and ReadProp(inv,arrayName) or nil
            local n=length(a)
            local item=n and index<=n and ArrayAt(a,index) or nil
            if not Valid(pd) or not Valid(item) then return nil end
            if arrayName=="Cargo" and not cargoEquipment(item) then return nil end
            local ok,equipped=pcall(function() return item:IsEquipped() end)
            if not ok or equipped~=false then return nil end
            local ids=installed(item)
            if not ids then return nil end
            local state={arrayName=arrayName,index=index,gi=address(gi),pd=address(pd),
                inv=address(inv),item=address(item),template=id(ReadProp(item,"ItemTemplateID")),
                seed=ReadProp(item,"Seed"),level=ReadProp(item,"ItemLevel"),
                rarity=ReadProp(item,"Rarity"),grade=ReadProp(item,"Grade")}
            if not (state.gi and state.pd and state.inv and state.item and state.template)
                or not finite(state.seed) or not finite(state.level) or not finite(state.grade)
                or not finite(state.rarity) or state.rarity<1 or state.rarity>6
                or state.rarity~=math.floor(state.rarity) then return nil end
            -- Separate scalar entries preserve order and avoid delimiter collisions.
            state.catalystCount=#ids
            for i,value in ipairs(ids) do state["catalyst"..i]=value end
            return item,state,ids
        end
        local function report(text)
            ItemMgr.catalystStatus=text
            ItemMgr.fp=nil
            Status(text)
        end
        function CatalystInspector.Cancel()
            ItemMgr.catalystDetail=nil
            ItemMgr.catalystCostRequest=nil
            ItemMgr.catalystCost=nil
            ItemMgr.catalystRequest=nil
            ItemMgr.catalystResult=nil
        end
        function CatalystInspector.Open(arrayName,index,expected)
            if TrainerMasterEnabled~=true or ItemMgr.view~="cargo" or ItemMgr.catalystRequest then return end
            ItemMgr.catalystResult=nil
            local item,state=resolve(arrayName,index)
            if not item or type(expected)~="table" or not expected.inv or not expected.item
                or not expected.template or not finite(expected.seed)
                or state.inv~=expected.inv or state.item~=expected.item
                or state.template~=expected.template or state.seed~=expected.seed then
                report("[WAIT] Select current unequipped equipment again.")
                ItemMgr.Tick(true)
                return
            end
            local request={state=state}
            ItemMgr.catalystRequest=request
            report("Reading native catalyst compatibility...")
            local fn=PinOnce(function()
                local ok,err=pcall(function()
                    if ItemMgr.catalystRequest~=request or TrainerMasterEnabled~=true
                        or ItemMgr.view~="cargo" or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" then return end
                    local current,snapshot,ids=resolve(arrayName,index)
                    if not current or not equal(snapshot,state) then report("[WAIT] Equipment changed; query discarded."); return end
                    local host=StaticFindObject("/Script/ES2.Default__ItemLib")
                    if not Valid(host) then report("[WAIT] Native item library unavailable."); return end
                    -- Allocates a transient result inventory. Never add it to player cargo.
                    local results=host:GetCompatibleCatalystsForItem(current,state.rarity,false,false)
                    if not Valid(results) then report("[WAIT] Native compatibility query returned no inventory."); return end
                    local cargo=ReadProp(results,"Cargo")
                    local count=length(cargo)
                    if not count then report("[WAIT] Compatibility result is unreadable or too large."); return end
                    local compatible,seen={},{}
                    for i=1,count do
                        local entry=ArrayAt(cargo,i)
                        local key=Valid(entry) and id(ReadProp(entry,"ItemTemplateID")) or nil
                        if not key or seen[key:lower()] then report("[WAIT] Native compatibility result is ambiguous."); return end
                        seen[key:lower()]=true
                        compatible[#compatible+1]={id=key,name=FTextStr(ReadProp(entry,"Name")) or key,rarity=ReadProp(entry,"Rarity")}
                    end
                    local after,back=resolve(arrayName,index)
                    if ItemMgr.catalystRequest~=request or TrainerMasterEnabled~=true
                        or ItemMgr.view~="cargo" or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items"
                        or not after or not equal(state,back) then report("[WAIT] Equipment changed; query discarded."); return end
                    ItemMgr.catalystResult={state=state,installed=ids,compatible=compatible}
                    report("Native compatibility only; unlocks and ownership are not required by this query.")
                end)
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                if not ok then report("[WAIT] Catalyst query failed. Select again to retry.") end
                ItemMgr.Tick(true)
            end)
            local ok=pcall(ExecuteInGameThread,fn)
            if not ok then
                PinnedFns[fn]=nil
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                report("[WAIT] Could not schedule catalyst query.")
            end
        end
        -- CATALYST_COSTS_BEGIN: native read-only preflight; no crafting effects.
        local function nativeType(value)
            if type(value)~="userdata" then return nil end
            local ok,name=pcall(function() return value:type() end)
            return ok and name or nil
        end
        local function localValue(value)
            -- This SDK's returned map table holds RemoteUnrealParam entries.
            -- Copy them now, before another native call reuses return storage.
            if nativeType(value)=="RemoteUnrealParam" then return value:get() end
            return value
        end
        local function costMap(raw)
            if type(raw)~="table" then return nil end
            local result,seen,count={},{},0
            for remoteKey,remoteValue in pairs(raw) do
                local key,value=localValue(remoteKey),localValue(remoteValue)
                local name=id(key)
                if nativeType(key)~="FName" or not name or #name>128 or seen[name:lower()] or not finite(value)
                    or value<0 or value>2147483647 or value~=math.floor(value) then return nil end
                seen[name:lower()]=true;count=count+1
                if count>128 then return nil end
                -- Native NameProperty inputs require FName userdata. Keep the
                -- actual returned key; scalar strings are for display only.
                result[key]=value
            end
            return result
        end
        local function costRows(map,inventory)
            local rows={}
            for key,amount in pairs(map) do
                local row={name=id(key),amount=amount}
                if inventory and nativeType(key)=="FName" then
                    local ok,owned=pcall(function() return inventory:GetTotalOwnedItemAmount(key,true,true) end)
                    if ok and finite(owned) and owned>=0 and owned<=2147483647 and owned==math.floor(owned) then
                        row.owned=owned
                    end
                end
                rows[#rows+1]=row
            end
            table.sort(rows,function(a,b) return a.name:lower()<b.name:lower() end)
            return rows
        end

        local function applicationQuote(rarity)
            if type(ES2CatalystCosts_Ready)~="function" or type(ES2CatalystCosts_Read)~="function" then
                return {},false
            end
            local ok,ready=pcall(ES2CatalystCosts_Ready)
            if not ok or ready~=true then return {},false end
            local success,text,reason=ES2CatalystCosts_Read(rarity)
            if success==false then
                print("[ES2 Control Deck] CATALYST_NATIVE_COST_UNAVAILABLE "..tostring(reason).."\n")
                return {},false
            end
            if success==true and reason=="OK_EMPTY" and text=="" then return {},true end
            if success~=true or reason~="OK" or type(text)~="string" or #text==0 or #text>20000
                or text:sub(-1)~="\n" then error("Malformed native application quote") end
            local result,seen,count={},{},0
            for line in text:gmatch("([^\n]*)\n") do
                local name,number=line:match("^([a-z0-9_]+)|([0-9]+)$")
                local amount=tonumber(number)
                if not name or #name>128 or name=="none" or seen[name]
                    or not finite(amount) or amount<1 or amount>2147483647 or amount~=math.floor(amount) then
                    error("Invalid native application material")
                end
                seen[name]=true;count=count+1
                if count>128 then error("Oversized native application quote") end
                -- Explicit construction produces actual NameProperty userdata;
                -- scalar IDs are never passed directly into HasCraftingResources.
                local key=FName(name)
                if nativeType(key)~="FName" or id(key)~=name then error("Native material name unavailable") end
                result[key]=amount
            end
            if count<1 then error("Empty native application quote") end
            return result,true
        end

        local function CatalystCaption(entry)
            local rarities={[1]="Common",[2]="Uncommon",[3]="Rare",[4]="Superior",[5]="Ascendant",[6]="Legendary"}
            local rarity=rarities[entry.rarity]
            return entry.name.." ["..(rarity or entry.id).."]"
        end
        function CatalystInspector.ReadCosts(catalyst,expected,buttonID)
            if ItemMgr.catalystRequest or ItemMgr.levelBusy or ItemMgr.attributeBusy
                or TrainerMasterEnabled~=true or ItemMgr.view~="cargo"
                or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" then return end
            local result=ItemMgr.catalystResult
            if not result or type(expected)~="table" or not equal(result.state,expected) then return end
            local chosen
            for _,entry in ipairs(result.compatible) do if entry.id==catalyst then chosen=CatalystCaption(entry) end end
            if not chosen or not id(catalyst) then return end
            local arrayName,index=expected.arrayName,expected.index
            local item,state=resolve(arrayName,index)
            if not item or not equal(state,expected) then report("[WAIT] Equipment changed. Refresh this item.");return end
            local request={};ItemMgr.catalystRequest=request;ItemMgr.catalystCostRequest=request
            ItemMgr.catalystDetail={state=state,id=catalyst,name=chosen}
            
            local function busy(on)
                if not buttonID then return end
                pcall(function()
                    ModMenu.SetButtonLabel(SID.items,buttonID,on and "READING..." or
                        (buttonID=="im_cat_refresh" and "REFRESH COSTS" or "COSTS"))
                    ModMenu.SetButtonEnabled(SID.items,buttonID,not on)
                end)
            end
            busy(true)
            report("Reading native crafting costs...")
            local fn=PinOnce(function()
                local ok=pcall(function()
                    local function current()
                        if ItemMgr.catalystRequest~=request or ItemMgr.levelBusy or ItemMgr.attributeBusy
                            or TrainerMasterEnabled~=true or ItemMgr.view~="cargo"
                            or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items"
                            or ItemMgr.catalystResult~=result then return end
                        local object,snapshot=resolve(arrayName,index)
                        if object and equal(snapshot,state) then return object end
                    end
                    local target=current()
                    if not target then return end
                    local itemLib=StaticFindObject("/Script/ES2.Default__ItemLib")
                    local inventoryLib=StaticFindObject("/Script/ES2.Default__InventoryLib")
                    if not Valid(itemLib) or not Valid(inventoryLib) then error("Missing native library") end
                    -- Re-query compatibility now, rather than trust a cached catalog.
                    print("[ES2 Control Deck] CATALYST_COST_STAGE compatibility\n")
                    local compatible=itemLib:GetCompatibleCatalystsForItem(target,state.rarity,false,false)
                    if not Valid(compatible) then error("No native catalog") end
                    local cargo=ReadProp(compatible,"Cargo");local count=length(cargo)
                    if not count then error("Unreadable catalog") end
                    local matches,nativeCatalyst,catalystRarity=0,nil,nil
                    for i=1,count do
                        local entry=ArrayAt(cargo,i)
                        local nativeID=Valid(entry) and ReadProp(entry,"ItemTemplateID") or nil
                        if id(nativeID)==catalyst then
                            matches=matches+1;nativeCatalyst=nativeID;catalystRarity=ReadProp(entry,"Rarity")
                        end
                    end
                    if matches~=1 or nativeType(nativeCatalyst)~="FName" or not current() then error("Compatibility or native ID unavailable") end
                    if not finite(catalystRarity) or catalystRarity<1 or catalystRarity>6
                        or catalystRarity~=math.floor(catalystRarity) then error("Catalyst rarity unavailable") end
                    -- Enum value7 is ModifyWithCatalyst, verified in this game's reflection.
                    print("[ES2 Control Deck] CATALYST_COST_STAGE action_count\n")
                    local actions=target:GetCraftingActionCount(7)
                    if not finite(actions) or actions<0 or actions>2147483647 or actions~=math.floor(actions) then error("Unreadable action count") end
                    print("[ES2 Control Deck] CATALYST_COST_STAGE application_map\n")
                    local application,applicationVerified=applicationQuote(state.rarity)
                    if not application then error("Unreadable application map") end
                    print("[ES2 Control Deck] CATALYST_COST_STAGE fabrication_map\n")
                    -- CombinedCraftingResources starts from MISSING ingredients;
                    -- an empty deficit is not the complete fabrication recipe.
                    local fabrication=costMap(inventoryLib:GetCraftingResources(5,catalystRarity,0,0,nativeCatalyst))
                    if not application or not fabrication then error("Unreadable cost map") end
                    print("[ES2 Control Deck] CATALYST_COST_STAGE owned_count\n")
                    local owns=inventoryLib:GetTotalOwnedItemAmount(nativeCatalyst,true,true)
                    if not finite(owns) or owns<0 or owns>2147483647 or owns~=math.floor(owns) then error("Unreadable catalyst count") end
                    print("[ES2 Control Deck] CATALYST_COST_STAGE application_affordability\n")
                    local applicationRows,fabricationRows=costRows(application),costRows(fabrication,inventoryLib)
                    local canApply=nil
                    if #applicationRows>0 then canApply=inventoryLib:HasCraftingResources(application)
                    elseif applicationVerified then canApply=true end
                    print("[ES2 Control Deck] CATALYST_COST_STAGE fabrication_affordability\n")
                    local canFabricate=nil
                    if #fabricationRows>0 then canFabricate=inventoryLib:HasCraftingResources(fabrication) end
                    if (#applicationRows>0 and type(canApply)~="boolean")
                        or (#fabricationRows>0 and type(canFabricate)~="boolean") then error("Unreadable affordability") end
                    local blueprintOK,blueprint=pcall(function()
                        return itemLib:IsBlueprintUnlocked(nativeCatalyst,catalystRarity)
                    end)
                    if not current() or target:GetCraftingActionCount(7)~=actions then error("Item changed during query") end
                    ItemMgr.catalystCost={state=state,id=catalyst,name=chosen,actions=actions,owned=owns,
                        application=applicationRows,fabrication=fabricationRows,
                        applicationAffordable=canApply,fabricationAffordable=canFabricate,applicationVerified=applicationVerified}
                    if blueprintOK and type(blueprint)=="boolean" then
                        ItemMgr.catalystCost.blueprintUnlocked=blueprint
                    end
                    print("[ES2 Control Deck] CATALYST_COST_AUDIT "..catalyst.." | owned="..owns
                        .." | application_entries="..#applicationRows.." | fabrication_entries="..#fabricationRows
                        .." | native_application="..tostring(applicationVerified).." | application_materials="..tostring(canApply).." | fabrication_materials="..tostring(canFabricate).."\n")
                    for _,kind in ipairs({"application","fabrication"}) do
                        for _,entry in ipairs(ItemMgr.catalystCost[kind]) do
                            print("[ES2 Control Deck] CATALYST_COST_ROW "..kind.." | "..entry.name.." | "..entry.amount.."\n")
                        end
                    end
                    report("Cost query only. No catalyst or materials consumed.")
                end)
                local ownedRequest=ItemMgr.catalystRequest==request
                if ownedRequest then busy(false);ItemMgr.catalystRequest=nil end
                if ItemMgr.catalystCostRequest==request then ItemMgr.catalystCostRequest=nil end
                if not ok and ownedRequest then ItemMgr.catalystCost=nil;report("[WAIT] Cost query failed. Refresh this item before retrying.") end
                if ownedRequest then ItemMgr.Tick(true) end
            end)
            if not pcall(ExecuteInGameThread,fn) then
                PinnedFns[fn]=nil
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                if ItemMgr.catalystCostRequest==request then ItemMgr.catalystCostRequest=nil end
                busy(false)
                report("[WAIT] Could not schedule cost query.")
            end
        end
        function CatalystInspector.AppendCosts(items,state,selectedID)
            local cost=ItemMgr.catalystCost
            if not cost or cost.id~=selectedID or not equal(cost.state,state) then return end
            items[#items+1]={type="label",label=cost.name,sectionLabel=true}
            items[#items+1]={type="label",label="Owned catalysts: "..cost.owned}
            items[#items+1]={type="label",label="INSTALLATION",sectionLabel=true}
            items[#items+1]={type="label",label="Uses 1 owned catalyst. No crafting materials required."}
            if cost.owned==0 then items[#items+1]={type="label",label="No catalyst owned."} end
            local outcome=cost.fabricationAffordable==true and " — available"
                or cost.fabricationAffordable==false and " — missing materials" or " — unavailable"
            items[#items+1]={type="label",label="FABRICATION MATERIALS"..outcome}
            if #cost.fabrication==0 then
                items[#items+1]={type="label",label="Fabrication material costs unavailable."}
            end
            for _,entry in ipairs(cost.fabrication) do
                items[#items+1]={type="label",label=entry.name.." ×"..entry.amount..(entry.owned and " ("..entry.owned.." owned)" or "")}
            end
            items[#items+1]={type="label",label="Crafting consumes materials. Installation consumes the catalyst."}
        end
        function CatalystInspector.CloseCosts()
            local request=ItemMgr.catalystCostRequest
            if request and ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
            ItemMgr.catalystCostRequest=nil;ItemMgr.catalystDetail=nil;ItemMgr.fp=nil
            ItemMgr.Tick(true)
        end
        function CatalystInspector.RenderCosts(items)
            local detail=ItemMgr.catalystDetail
            items[#items+1]={type="label",label="CATALYST DETAILS",sectionLabel=true}
            items[#items+1]={type="row",items={{type="button",id="im_cat_back",label="BACK TO EQUIPMENT",
                onClick=CatalystInspector.CloseCosts}}}
            if not detail then return end
            local item,state=resolve(detail.state.arrayName,detail.state.index)
            if not item or not equal(state,detail.state) then
                items[#items+1]={type="label",label="Equipment changed. Return to the item list and select it again."};return
            end
            items[#items+1]={type="label",label=detail.name,sectionLabel=true}
            items[#items+1]={type="label",label="Equipment: "..(FTextStr(ReadProp(item,"Name")) or state.template)}
            items[#items+1]={type="row",items={{type="button",id="im_cat_refresh",label="REFRESH COSTS",
                onClick=function() CatalystInspector.ReadCosts(detail.id,detail.state,"im_cat_refresh") end}}}
            items[#items+1]={type="separator"}
            items[#items+1]={type="label",label=ItemMgr.catalystStatus or "Reading native crafting costs..."}
            CatalystInspector.AppendCosts(items,state,detail.id)
            if CatalystInspector.AppendActions then CatalystInspector.AppendActions(items,state,detail) end
            if CatalystInspector.AppendFabrication then CatalystInspector.AppendFabrication(items,state,detail) end
        end
        -- CATALYST_COSTS_END
        -- CATALYST_FREE_APPLY_BEGIN: zero-cost reflected native path, first-install kinetic test.
        local freeAttempts={}
        local function installationBlockReason(item,state,catalyst)
            if not item or not state or state.arrayName~="Cargo" then return "Select current unequipped equipment in cargo." end
            if state.catalystCount~=0 then return "Equipment already has a catalyst. Replacement is not supported in this test." end
            local chips=length(ReadProp(item,"InstalledChipIDs"))
            if chips==nil then return "Equipment chip data is unavailable." end
            if chips~=0 then return "Equipment has installed chips. This test requires equipment without chips." end
            if FTextStr(ReadProp(item,"AffixID"))~="None" then return "Equipment has an affix. This test requires equipment without an affix, such as plain Equalizer or Autocannon." end
            if catalyst~="catalyst_damage_uncommon" and catalyst~="catalyst_damage_rare" then return "This installation test currently supports Kinetic Damage [Uncommon], Kinetic Damage [Rare], and EMP Charges." end
            return nil
        end
        local function freeEligible(item,state,catalyst)
            return installationBlockReason(item,state,catalyst)==nil
        end
        local function attributeFingerprint(item)
            local attributes=ReadProp(item,"Attributes");local count=length(attributes)
            if not count or count<1 or count>128 then return nil end
            local values,seen={},{}
            for i=1,count do
                local attr=ArrayAt(attributes,i)
                if not Valid(attr) then return nil end
                local key=id(ReadProp(attr,"ItemAttributeID"))
                if not key or seen[key:lower()] then return nil end
                seen[key:lower()]=true
                local value=ReadProp(attr,"Value")
                local base=ReadProp(value,"BaseValue")
                local lo,hi=ReadProp(attr,"MinValue"),ReadProp(attr,"MaxValue")
                local position=ReadProp(attr,"ValuePositionInRange")
                local modifiers=length(ReadProp(value,"Modifiers"))
                if not finite(base) or not finite(lo) or not finite(hi) or not finite(position)
                    or not modifiers then return nil end
                values[#values+1]=key:lower()..":"..string.format("%a:%a:%a:%a:%d",base,lo,hi,position,modifiers)
            end
            table.sort(values)
            return table.concat(values,"|")
        end
        local function attemptKey(state)
            return table.concat({state.gi,state.pd,state.inv,state.item,state.template,tostring(state.seed)},"|")
        end
        function CatalystInspector.ApplyCatalyst(detail,mode)
            if mode~="free" and mode~="owned" then return end
            if ItemMgr.catalystRequest or ItemMgr.levelBusy or ItemMgr.attributeBusy
                or ItemMgr.catalystDetail~=detail or TrainerMasterEnabled~=true
                or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" or ItemMgr.view~="cargo" then return end
            local expected={}
            for k,v in pairs(detail.state) do expected[k]=v end
            local item,state=resolve(expected.arrayName,expected.index)
            if not item or not equal(state,expected) or not freeEligible(item,state,detail.id) then return end
            local key=attemptKey(state)
            if freeAttempts[key] then report("[WAIT] This equipment already had an application attempt. No repeat is allowed in this session.");return end
            local request={};ItemMgr.catalystRequest=request
            local catalyst=detail.id -- Freeze selection before scheduling.
            report(mode=="free" and "Preparing free catalyst application..." or "Preparing owned catalyst installation...")
            local fn=PinOnce(function()
                local attempted=false
                local ok,err=pcall(function()
                    local function current()
                        if ItemMgr.catalystRequest~=request or ItemMgr.catalystDetail~=detail
                            or ItemMgr.levelBusy or ItemMgr.attributeBusy or TrainerMasterEnabled~=true
                            or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" or ItemMgr.view~="cargo" then return end
                        local target,snapshot=resolve(expected.arrayName,expected.index)
                        if target and equal(snapshot,expected) and freeEligible(target,snapshot,catalyst) then return target end
                    end
                    local target=current();if not target or freeAttempts[key] then return end
                    local beforeAttributes=attributeFingerprint(target)
                    if not beforeAttributes then error("Equipment attributes unavailable") end
                    local host=StaticFindObject("/Script/ES2.Default__ItemLib")
                    local inventory=StaticFindObject("/Script/ES2.Default__InventoryLib")
                    if not Valid(host) or not Valid(inventory) then error("Native libraries unavailable") end
                    local catalog=host:GetCompatibleCatalystsForItem(target,expected.rarity,false,false)
                    local cargo=Valid(catalog) and ReadProp(catalog,"Cargo") or nil
                    local count=length(cargo);if not count then error("Compatibility unavailable") end
                    local matches,nativeID,catalystRarity=0,nil,nil
                    for i=1,count do
                        local entry=ArrayAt(cargo,i)
                        local value=Valid(entry) and ReadProp(entry,"ItemTemplateID") or nil
                        if id(value)==catalyst then matches=matches+1;nativeID=value;catalystRarity=ReadProp(entry,"Rarity") end
                    end
                    if matches~=1 or nativeType(nativeID)~="FName" or not finite(catalystRarity)
                        or catalystRarity<1 or catalystRarity>6 or catalystRarity~=math.floor(catalystRarity) then error("Catalyst is not currently compatible") end
                    -- This public wrapper is used for free application ONLY when
                    -- its authoritative exact-build resource map certifies zero.
                    local application,verified=applicationQuote(expected.rarity)
                    if verified~=true or next(application)~=nil then error("Zero installation cost not verified") end
                    local recipe=costMap(inventory:GetCraftingResources(5,catalystRarity,0,0,nativeID))
                    if not recipe then error("Resource observation unavailable") end
                    local before={}
                    local function owned(name)
                        local amount=inventory:GetTotalOwnedItemAmount(name,true,true)
                        if not finite(amount) or amount<0 or amount>2147483647 or amount~=math.floor(amount) then error("Unreadable owned amount") end
                        return amount
                    end
                    local beforeOwned=owned(nativeID)
                    if mode=="owned" and beforeOwned<1 then error("No owned catalyst available") end
                    for name in pairs(recipe) do before[name]=owned(name) end
                    target=current()
                    if not target or attributeFingerprint(target)~=beforeAttributes then error("Equipment changed before application") end
                    freeAttempts[key]=true -- Consume before native effects or delegates.
                    attempted=true
                    ItemMgr.catalystCost=nil;ItemMgr.catalystResult=nil
                    print("[ES2 Control Deck] CATALYST_APPLY_BEGIN mode="..mode.." id="..catalyst.." owned="..beforeOwned.."\n")
                    -- Matching PDB/thunk: Item*, FName, false preview -> Item*.
                    -- No array append, manual resource removal, fallback or retry.
                    local returned=host:ModifyItemWithCatalyst(target,nativeID,false)
                    local after,back,ids=resolve(expected.arrayName,expected.index)
                    if not after or not Valid(returned) or address(returned)~=expected.item then error("Native result identity not confirmed") end
                    for _,field in ipairs({"gi","pd","inv","item","template","seed","level","rarity","grade"}) do
                        if back[field]~=expected[field] then error("Source equipment changed during application") end
                    end
                    if #ids~=1 or ids[1]~=catalyst then error("Installed catalyst not confirmed") end
                    local afterAttributes=attributeFingerprint(after)
                    if not afterAttributes or afterAttributes==beforeAttributes then error("Native attribute recalculation not confirmed") end
                    if owned(nativeID)~=beforeOwned then error("Catalyst ownership changed before accounting") end
                    for name,amount in pairs(before) do if owned(name)~=amount then error("Observed fabrication resources changed") end end
                    if mode=="owned" then
                        -- Consume once only after native item/attribute readback.
                        -- A false return is not a retry signal; verify actual count.
                        local removed=inventory:RemoveOwnedItemAmount(nativeID,1)
                        print("[ES2 Control Deck] CATALYST_OWNED_REMOVE returned="..tostring(removed).."\n")
                    end
                    local expectedOwned=beforeOwned-(mode=="owned" and 1 or 0)
                    local afterOwned=owned(nativeID)
                    if afterOwned~=expectedOwned then error("Catalyst accounting not confirmed") end
                    for name,amount in pairs(before) do if owned(name)~=amount then error("Observed fabrication resources changed during accounting") end end
                    local final,finalState,finalIDs=resolve(expected.arrayName,expected.index)
                    if not final or not equal(finalState,back) or #finalIDs~=1 or finalIDs[1]~=catalyst
                        or attributeFingerprint(final)~=afterAttributes then error("Equipment changed during catalyst accounting") end
                    print("[ES2 Control Deck] CATALYST_APPLY_VERIFIED mode="..mode.." id="..catalyst.." owned_before="..beforeOwned.." owned_after="..afterOwned.." observed_resources_unchanged=true attributes_changed=true\n")
                    report(mode=="free" and "[OK] Free catalyst applied. Check equipment stats and persistence."
                        or "[OK] Owned catalyst installed. One catalyst consumed; no crafting materials spent.")
                end)
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                if attempted then
                    ItemMgr.catalystDetail=nil;ItemMgr.catalystCost=nil;ItemMgr.catalystResult=nil
                    ItemMgr.editorSelection=nil;ItemMgr.attributeSelection=nil;ItemMgr.levelSelection=nil
                    print("[ES2 Control Deck] CATALYST_APPLY_END mode="..mode.." ok="..tostring(ok).."\n")
                end
                if not ok then
                    report(attempted and "[WARN] Application outcome needs inspection. No retry or refund was performed."
                        or "[WAIT] Application refused before changes. Refresh this item.")
                    print("[ES2 Control Deck] CATALYST_APPLY_REFUSED attempted="..tostring(attempted).." reason="..tostring(err).."\n")
                end
                ItemMgr.fp=nil
                if ModMenu.IsOpen() and ModMenu.GetTab()=="Items" then ItemMgr.Tick(true) end
            end)
            if not pcall(ExecuteInGameThread,fn) then
                PinnedFns[fn]=nil
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                report("[WAIT] Could not schedule catalyst application.")
            end
        end
        function CatalystInspector.ApplyFree(detail) return CatalystInspector.ApplyCatalyst(detail,"free") end
        function CatalystInspector.ApplyOwned(detail) return CatalystInspector.ApplyCatalyst(detail,"owned") end
        function CatalystInspector.AppendActions(items,state,detail)
            local cost=ItemMgr.catalystCost
            local item,current=resolve(state.arrayName,state.index)
            local reason=installationBlockReason(item,current,detail.id)
            if not item or not current or not equal(current,state) then reason="Equipment changed. Select it again." end
            if not reason and (not cost or cost.id~=detail.id or not equal(cost.state,state)
                or cost.applicationVerified~=true or #cost.application~=0) then reason="Read and verify catalyst details before installation." end
            local attempted=current and freeAttempts[attemptKey(current)]
            if not reason and attempted then reason="An application was already attempted on this equipment in this session. No repeat is allowed." end
            items[#items+1]={type="label",label="CATALYST ACTIONS",sectionLabel=true}
            items[#items+1]={type="label",label="INSTALL OWNED uses one catalyst. APPLY FREE uses neither a catalyst nor materials."}
            if reason then items[#items+1]={type="label",label=reason} end
            items[#items+1]={type="button",id="im_cat_install_owned",label="INSTALL OWNED",variant="success",
                tooltip="Consumes one owned catalyst. No crafting materials are spent.",
                enabled=reason==nil and cost.owned>0,onClick=function() CatalystInspector.ApplyOwned(detail) end}
            items[#items+1]={type="button",id="im_cat_apply_free",label="APPLY FREE",variant="warning",
                enabled=reason==nil,onClick=function() CatalystInspector.ApplyFree(detail) end}
            if not reason and cost.owned==0 then items[#items+1]={type="label",label="No owned catalyst available. Craft one or use APPLY FREE."} end
        end
        -- CATALYST_FREE_APPLY_END
        -- CATALYST_FABRICATION_BEGIN: native one-unit fabrication, explicit resource debit.
        local fabricationSupported={catalyst_damage_uncommon=true,catalyst_damage_rare=true,catalyst_emp_charges=true}
        local craftAttempts={}
        local function fabricationKey(state,catalyst)
            return table.concat({state.gi,state.pd,catalyst},"|")
        end
        local function craftingSeed(rarity)
            local gi=GetGI();local pd=Valid(gi) and ReadProp(gi,"PlayerData") or nil
            if not Valid(pd) then return nil end
            local raw=ReadProp(pd,"CraftingSeedsPerRarity")
            local value
            if nativeType(raw)=="TMap" then
                local count=length(raw)
                if not count or count<1 or count>16 then return nil end
                local ok,found=pcall(function() return raw:Find(rarity) end)
                if not ok then return nil end
                value=localValue(found)
            elseif type(raw)=="table" then
                local count,matches=0,0
                for k,v in pairs(raw) do
                    count=count+1;if count>16 then return nil end
                    k=localValue(k)
                    if not finite(k) or k~=math.floor(k) or k<1 or k>6 then return nil end
                    if k==rarity then matches=matches+1;value=localValue(v) end
                end
                if matches~=1 then return nil end
            else return nil end
            if not finite(value) or value~=math.floor(value) or value< -2147483648 or value>2147483647 then return nil end
            return value
        end
        function CatalystInspector.CraftOne(detail)
            if ItemMgr.catalystRequest or ItemMgr.levelBusy or ItemMgr.attributeBusy
                or ItemMgr.catalystDetail~=detail or TrainerMasterEnabled~=true
                or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" or ItemMgr.view~="cargo"
                or not fabricationSupported[detail.id] then return end
            local expected={};for k,v in pairs(detail.state) do expected[k]=v end
            local catalyst=detail.id;local key=fabricationKey(expected,catalyst)
            local item,state=resolve(expected.arrayName,expected.index)
            if not item or not equal(state,expected) or craftAttempts[key] then return end
            local request={};ItemMgr.catalystRequest=request
            report("Preparing native catalyst fabrication...")
            local fn=PinOnce(function()
                local attempted=false
                local ok,err=pcall(function()
                    local function current()
                        if ItemMgr.catalystRequest~=request or ItemMgr.catalystDetail~=detail
                            or ItemMgr.levelBusy or ItemMgr.attributeBusy or TrainerMasterEnabled~=true
                            or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" or ItemMgr.view~="cargo" then return end
                        local target,snapshot=resolve(expected.arrayName,expected.index)
                        if target and equal(snapshot,expected) then return target end
                    end
                    local target=current();if not target then return end
                    if type(ES2CatalystCosts_Ready)~="function" or ES2CatalystCosts_Ready()~=true then error("Exact game build unavailable") end
                    local originalAttributes=attributeFingerprint(target)
                    if not originalAttributes then error("Equipment state unavailable") end
                    local host=StaticFindObject("/Script/ES2.Default__ItemLib")
                    local inventory=StaticFindObject("/Script/ES2.Default__InventoryLib")
                    local mathLib=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
                    if not Valid(host) or not Valid(inventory) or not Valid(mathLib) then error("Native fabrication library unavailable") end
                    local catalog=host:GetCompatibleCatalystsForItem(target,expected.rarity,false,false)
                    local cargo=Valid(catalog) and ReadProp(catalog,"Cargo") or nil
                    local count=length(cargo);if not count then error("Compatibility unavailable") end
                    local matches,nativeID,category,rarity=0,nil,nil,nil
                    for i=1,count do
                        local entry=ArrayAt(cargo,i)
                        local value=Valid(entry) and ReadProp(entry,"ItemTemplateID") or nil
                        if id(value)==catalyst then
                            matches=matches+1;nativeID=value;rarity=ReadProp(entry,"Rarity")
                            category=entry:GetCategoryID()
                        end
                    end
                    if matches~=1 or nativeType(nativeID)~="FName" or nativeType(category)~="FName" or not id(category)
                        or not finite(rarity) or rarity<1 or rarity>6 or rarity~=math.floor(rarity) then error("Catalyst metadata unavailable") end
                    if host:IsBlueprintUnlocked(nativeID,rarity)~=true then error("Catalyst blueprint is locked") end
                    local seed=craftingSeed(rarity)
                    if seed==nil then error("Native crafting seed unavailable; no seed was created or overwritten") end
                    -- Exact reflection has BOTH InitialSeed and Seed as int32,
                    -- offsets0/4, size8. Pinned UE4SS copies this ref table in/out.
                    local stream=mathLib:MakeRandomStream(seed)
                    if type(stream)~="table" or stream.InitialSeed~=seed or stream.Seed~=seed then error("Native random stream unavailable") end
                    local recipe=costMap(inventory:GetCraftingResources(5,rarity,0,0,nativeID))
                    if not recipe or next(recipe)==nil then error("Fabrication recipe unavailable") end
                    local before,required,positive={},{},0
                    local function owned(name)
                        local amount=inventory:GetTotalOwnedItemAmount(name,true,true)
                        if not finite(amount) or amount<0 or amount>2147483647 or amount~=math.floor(amount) then error("Owned amount unavailable") end
                        return amount
                    end
                    local beforeOwned=owned(nativeID)
                    for name,amount in pairs(recipe) do
                        if id(name)==catalyst then error("Self-referential fabrication recipe") end
                        before[name]=owned(name);required[name]=amount
                        if amount>0 then positive=positive+1 end
                        if before[name]<amount then error("Insufficient fabrication materials") end
                    end
                    if positive<1 or inventory:HasCraftingResources(recipe)~=true then error("Fabrication affordability not confirmed") end
                    target=current()
                    if not target or attributeFingerprint(target)~=originalAttributes or craftingSeed(rarity)~=seed
                        or owned(nativeID)~=beforeOwned then error("Fabrication context changed") end
                    for name,amount in pairs(before) do if owned(name)~=amount then error("Materials changed before fabrication") end end
                    if craftAttempts[key] then return end
                    craftAttempts[key]=true;attempted=true -- No retry after native debit begins.
                    ItemMgr.catalystCost=nil
                    print("[ES2 Control Deck] CATALYST_CRAFT_BEGIN id="..catalyst.." rarity="..rarity.." owned="..beforeOwned.."\n")
                    local created=host:CraftCatalyst(stream,rarity,category,nativeID)
                    if not Valid(created) or id(ReadProp(created,"ItemTemplateID"))~=catalyst
                        or ReadProp(created,"Rarity")~=rarity or ReadProp(created,"Amount")~=1
                        or inventory:IsItemValidForInventoryCategory(created,10)~=true then error("Created catalyst not confirmed; materials may already be spent") end
                    local inserted=inventory:AddItemToCraftingInventory(created,true)
                    created=nil -- Native insertion may consolidate/destroy it. Never reuse wrapper.
                    print("[ES2 Control Deck] CATALYST_CRAFT_INSERT returned="..tostring(inserted).."\n")
                    local afterOwned=owned(nativeID)
                    if afterOwned~=beforeOwned+1 then error("Crafted catalyst ownership not confirmed") end
                    for name,amount in pairs(before) do
                        local after=owned(name)
                        print("[ES2 Control Deck] CATALYST_CRAFT_MATERIAL id="..id(name).." before="..amount.." required="..required[name].." after="..after.."\n")
                        if after~=amount-required[name] then error("Native fabrication debit not confirmed") end
                    end
                    local after,back=resolve(expected.arrayName,expected.index)
                    if not after or not equal(back,expected) or attributeFingerprint(after)~=originalAttributes then error("Source equipment changed during fabrication") end
                    print("[ES2 Control Deck] CATALYST_CRAFT_VERIFIED id="..catalyst.." owned_before="..beforeOwned.." owned_after="..afterOwned.." recipe_debit_confirmed=true equipment_unchanged=true\n")
                    report("[OK] One catalyst crafted using materials. It has not been installed.")
                end)
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                if attempted then ItemMgr.catalystCost=nil end
                if not ok then
                    report(attempted and "[WARN] Fabrication outcome needs inspection. No retry or refund was performed."
                        or "[WAIT] Fabrication refused before changes. Check blueprint, materials and native crafting availability.")
                    print("[ES2 Control Deck] CATALYST_CRAFT_REFUSED attempted="..tostring(attempted).." reason="..tostring(err).."\n")
                end
                print("[ES2 Control Deck] CATALYST_CRAFT_END attempted="..tostring(attempted).." ok="..tostring(ok).."\n")
                ItemMgr.fp=nil
                if ModMenu.IsOpen() and ModMenu.GetTab()=="Items" then ItemMgr.Tick(true) end
            end)
            if not pcall(ExecuteInGameThread,fn) then
                PinnedFns[fn]=nil
                if ItemMgr.catalystRequest==request then ItemMgr.catalystRequest=nil end
                report("[WAIT] Could not schedule fabrication.")
            end
        end
        function CatalystInspector.AppendFabrication(items,state,detail)
            local cost=ItemMgr.catalystCost
            if not cost or not equal(cost.state,state) or cost.id~=detail.id then return end
            items[#items+1]={type="label",label="FABRICATION",sectionLabel=true}
            items[#items+1]={type="label",label="Creates one catalyst using the shown materials. Requires its unlocked blueprint; does not install it."}
            items[#items+1]={type="button",id="im_cat_craft_one",label="CRAFT ONE",variant="warning",
                enabled=fabricationSupported[detail.id] and cost.fabricationAffordable==true and #cost.fabrication>0
                    and cost.blueprintUnlocked~=false and not craftAttempts[fabricationKey(state,detail.id)],onClick=function() CatalystInspector.CraftOne(detail) end}
            if not fabricationSupported[detail.id] then
                items[#items+1]={type="label",label="This fabrication test currently supports Kinetic Damage [Uncommon], Kinetic Damage [Rare], and EMP Charges."}
            elseif cost.blueprintUnlocked==false then
                items[#items+1]={type="label",label="Catalyst blueprint is locked. Refresh costs after unlocking it."}
            elseif craftAttempts[fabricationKey(state,detail.id)] then
                items[#items+1]={type="label",label="This catalyst has already had a fabrication attempt in this session."}
            elseif cost.fabricationAffordable~=true then
                items[#items+1]={type="label",label="Required fabrication materials are missing or unavailable."}
            end
        end
        -- CATALYST_FABRICATION_END



        function CatalystInspector.Append(items,row,number)
            if not allowed[row.arrName] then return end
            local expected={inv=row.inventory,item=address(row.item),template=id(ReadProp(row.item,"ItemTemplateID")),seed=ReadProp(row.item,"Seed")}
            local arrayName,index=row.arrName,row.idx
            local controls=items[#items].items
            controls[#controls+1]={type="button",id="im_catalyst_open"..number,label="CATALYSTS",variant="secondary",
                tooltip="Inspect native compatibility on unequipped equipment.",
                onClick=function() CatalystInspector.Open(arrayName,index,expected) end}
            local result=ItemMgr.catalystResult
            if not result or result.state.arrayName~=arrayName or result.state.index~=index then return end
            local item,state=resolve(arrayName,index)
            if not item or not equal(state,result.state) then ItemMgr.catalystResult=nil; return end
            items[#items+1]={type="label",label="Installed catalysts: "..#result.installed}
            for _,key in ipairs(result.installed) do items[#items+1]={type="label",label=key} end
            items[#items+1]={type="label",label="Native compatible catalysts: "..#result.compatible}
            for n,entry in ipairs(result.compatible) do
                local key,expected=entry.id,result.state
                items[#items+1]={type="row",items={{type="label",label=CatalystCaption(entry),fill=true},
                    {type="button",id="im_cat_cost"..n,label="COSTS",tooltip="Read native fabrication and application costs.",
                    onClick=function() CatalystInspector.ReadCosts(key,expected,"im_cat_cost"..n) end}}}
            end
        end
    end
    -- CATALYST_INSPECTOR_END

    -- UNIFIED_ITEM_PANEL_BEGIN
    local ItemPanel={}
    do
        local allowed={Cargo=true}
        for _,name in ipairs(CATS[1].arrays) do allowed[name]=true end
        local function identity(o) return Valid(o) and Addr(o) or nil end
        local function expectedFor(row)
            return {inv=row.inventory,item=identity(row.item),template=FTextStr(ReadProp(row.item,"ItemTemplateID")),seed=ReadProp(row.item,"Seed")}
        end
        function ItemPanel.IsEquipment(item)
            local ok,host=pcall(StaticFindObject,"/Script/ES2.Default__InventoryLib")
            if not ok or not Valid(host) then return false end
            for category=0,7 do
                local read,accepted=pcall(function() return host:IsItemValidForInventoryCategory(item,category) end)
                if not read then return false end
                if accepted==true then return true end
            end
            return false
        end
        local function resolve(arrayName,index)
            if not allowed[arrayName] or type(index)~="number" or index<1 or index~=math.floor(index) then return end
            RefreshRefs()
            local gi=GetGI();local pd=Valid(gi) and ReadProp(gi,"PlayerData") or nil
            local inv=GetShipInventory();local arr=Valid(inv) and ReadProp(inv,arrayName) or nil
            local item=index<=ArrayLen(arr) and ArrayAt(arr,index) or nil
            if not Valid(pd) or not Valid(item) or not ItemPanel.IsEquipment(item) then return end
            local ok,equipped=pcall(function() return item:IsEquipped() end)
            if not ok or type(equipped)~="boolean" then return end
            local s={gi=identity(gi),pd=identity(pd),inv=identity(inv),item=identity(item),
                template=FTextStr(ReadProp(item,"ItemTemplateID")),seed=ReadProp(item,"Seed"),arrayName=arrayName,index=index}
            if not s.gi or not s.pd or not s.inv or not s.item or not s.template or type(s.seed)~="number" or s.seed~=s.seed then return end
            return item,s,equipped
        end
        local function same(a,b)
            for _,key in ipairs({"gi","pd","inv","item","template","seed","arrayName","index"}) do if a[key]~=b[key] then return false end end
            return true
        end
        function ItemPanel.Close()
            ItemMgr.editorSelection=nil;ItemMgr.levelSelection=nil;ItemMgr.attributeSelection=nil
            CatalystInspector.Cancel();ItemMgr.fp=nil
        end
        function ItemPanel.Open(arrayName,index,expected)
            if TrainerMasterEnabled~=true or ItemMgr.view~="cargo" or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items" then return end
            ItemPanel.Close()
            local item,state,equipped=resolve(arrayName,index)
            if not item or type(expected)~="table" or state.inv~=expected.inv or state.item~=expected.item
                or state.template~=expected.template or state.seed~=expected.seed then
                Status("[WAIT] Item moved. Select it again.");ItemMgr.Tick(true);return
            end
            ItemMgr.editorSelection=state
            ItemMgr.levelStatus=nil;ItemMgr.attributeStatus=nil;ItemMgr.catalystStatus=nil
            if not equipped then
                ItemMgr.editorOpening=true
                local ok,err=pcall(function()
                    ModMenu.Set(SID.items,"im_edit_level",ItemNum(item,"ItemLevel"))
                    local attrs=ReadProp(item,"Attributes")
                    for i=1,math.min(ArrayLen(attrs),256) do
                        local value=ReadProp(ArrayAt(attrs,i),"Value")
                        local base=ReadProp(value,"BaseValue")
                        if type(base)=="number" and base==base then ModMenu.Set(SID.items,"im_attr_value"..i,base) end
                    end
                    LevelEditor.Open(arrayName,index,expected)
                    AttributeEditor.Open(arrayName,index,expected)
                    AttributeEditor.Audit(item)
                    CatalystInspector.Open(arrayName,index,expected)
                end)
                ItemMgr.editorOpening=false
                if not ok then ItemPanel.Close();Status("[WAIT] Could not open item editor. Select again.") end
            end
            ItemMgr.Tick(true)
        end
        function ItemPanel.SelectCallback(row)
            local arrayName,index,expected=row.arrName,row.idx,expectedFor(row)
            return function() ItemPanel.Open(arrayName,index,expected) end
        end
        local function section(items,id,title,body)
            if #body==0 then body[1]={type="label",label="Refresh this item to read the current values."} end
            items[#items+1]={type="fold",id=id,label=title,dividerHeader=true,collapsed=false,items=body}
        end
        function ItemPanel.Render(items)
            local selection=ItemMgr.editorSelection
            local item,state,equipped=resolve(selection.arrayName,selection.index)
            items[#items+1]={type="row",items={{type="button",id="im_editor_back",label="BACK TO ITEMS",onClick=function() ItemPanel.Close();ItemMgr.Tick(true) end}}}
            if not item or not same(selection,state) then
                ItemPanel.Close();items[#items+1]={type="label",label="Item or ship changed. Return to the list and select again."};return
            end
            local row={item=item,arrName=state.arrayName,idx=state.index,inventory=state.inv}
            items[#items+1]={type="label",label=ItemName(item),sectionLabel=true}
            items[#items+1]={type="label",label="Level "..ItemNum(item,"ItemLevel")}
            items[#items+1]={type="row",items={{type="button",id="im_editor_refresh",label="REFRESH ITEM",onClick=ItemPanel.SelectCallback(row)}}}
            if equipped then
                items[#items+1]={type="label",label="Equipped: read only. Unequip, then select this item in Cargo to edit."}
            end
            local attributes=ReadProp(item,"Attributes")
            local readout={}
            for i=1,math.min(ArrayLen(attributes),256) do
                local attr=ArrayAt(attributes,i);local value=ReadProp(attr,"Value")
                local rawName=FTextStr(ReadProp(attr,"ItemAttributeID")) or "Attribute"
                local name=rawName:gsub("_"," "):gsub("^%l",string.upper)
                pcall(function()
                    local host=StaticFindObject("/Script/ES2.Default__ItemLib")
                    name=FTextStr(host:GetAttributeTemplate(attr.ItemAttributeID).Name) or name
                end)
                local base=ReadProp(value,"BaseValue")
                local formatted=type(base)=="number" and string.format("%.6g",base) or "Unavailable"
                local editable,reason=AttributeEditor.Describe(item,i)
                readout[#readout+1]={type="label",label=name..": "..formatted..(not editable and ("  ["..tostring(reason or "Read only").."]") or "")}
            end
            section(items,"im_editor_current","CURRENT BASE VALUES",readout)
            if equipped then
                local ids=ReadProp(item,"Catalysts");local installed={}
                for i=1,math.min(ArrayLen(ids),64) do installed[#installed+1]={type="label",label=FTextStr(ArrayAt(ids,i)) or "Catalyst"} end
                if #installed==0 then installed[1]={type="label",label="No installed catalysts."} end
                section(items,"im_editor_catalysts","CATALYSTS",installed);return
            end
            for _,tool in ipairs({{LevelEditor,"LEVEL","level"},{AttributeEditor,"ATTRIBUTES","attributes"},{CatalystInspector,"CATALYSTS","catalysts"}}) do
                local out={{type="row",items={}}}
                tool[1].Append(out,row,0)
                table.remove(out,1) -- Entry buttons are replaced by the selected item's dedicated screen.
                local message=tool[3]=="level" and (ItemMgr.levelStatus or "") or tool[3]=="attributes" and (ItemMgr.attributeStatus or "") or ItemMgr.catalystStatus
                if message and message~="" then table.insert(out,1,{type="label",label=message}) end
                section(items,"im_editor_"..tool[3],tool[2],out)
            end
        end
    end
    AttributeEditor.absoluteInput=true
    ItemMgr.CloseEditor=ItemPanel.Close
    do
        local levelApply,attributeApply=LevelEditor.Apply,AttributeEditor.Apply
        function LevelEditor.Apply(...)
            if ItemMgr.attributeBusy then return end
            return levelApply(...)
        end
        function AttributeEditor.Apply(...)
            if ItemMgr.levelBusy then return end
            return attributeApply(...)
        end
    end
    -- UNIFIED_ITEM_PANEL_END

    -- ITEM_LAYOUT_BEGIN: compact read-only equipped overview; Cargo editing only.
    local ItemLayout = {sort="name"}
    do
        local slotOrder={PrimaryWeapons=1,SecondaryWeapons=2,EnergyCores=3,Shields=4,
            Platings=5,Sensors=6,thrusters=7,CargoUnits=8,Consumables=9,Devices=10}
        local function textCall(item,method)
            local ok,value=pcall(function() return item[method](item) end)
            return ok and FTextStr(value) or nil
        end
        function ItemLayout.Key(row)
            local name=tostring(row.name or ""):lower()
            local category=textCall(row.item,"GetCategoryName") or "Unknown"
            local sub=textCall(row.item,"GetSubCategoryName") or ""
            local level=ItemNum(row.item,"ItemLevel")
            return {name=name,kind=(category.." / "..sub):lower(),level=level,
                pointer=Addr(row.item),slot=row.idx,category=row.arrName}
        end
        function ItemLayout.Less(a,b)
            local x,y=a.sortKey,b.sortKey
            if ItemLayout.sort=="type" and x.kind~=y.kind then return x.kind<y.kind end
            if ItemLayout.sort=="level" and x.level~=y.level then return x.level>y.level end
            if x.name~=y.name then return x.name<y.name end
            if x.kind~=y.kind then return x.kind<y.kind end
            if x.level~=y.level then return x.level>y.level end
            if x.category~=y.category then return x.category<y.category end
            if x.slot~=y.slot then return x.slot<y.slot end
            return x.pointer<y.pointer
        end
        function ItemLayout.Sort(mode)
            if mode~="type" and mode~="level" then return end
            ItemLayout.sort=ItemLayout.sort==mode and "name" or mode
            ItemMgr.fp=nil
            ItemMgr.Tick(true)
        end
        local function nativeIcons(rows)
            local wanted,icons={},{}
            for _,row in ipairs(rows) do if row.item then wanted[Addr(row.item)]=true end end
            local ok,widgets=pcall(function() return FindAllOf("WG_Item_Icon_C") end)
            if not ok or not widgets then return icons end
            for _,widget in ipairs(widgets) do
                pcall(function()
                    if not Valid(widget) then return end
                    local item=widget.ItemRef
                    if not Valid(item) or not wanted[Addr(item)] then return end
                    local image=widget.Image_Icon
                    if not Valid(image) then return end
                    local texture=image.Brush.ResourceObject
                    if Valid(texture) and texture:GetClass():GetFullName()=="Class /Script/Engine.Texture2D" then icons[Addr(item)]=texture end
                end)
            end
            local count=0;for _ in pairs(icons) do count=count+1 end
            local status=tostring(#widgets)..":"..count
            if ItemLayout.iconDiagnostic~=status and (ItemLayout.iconDiagnosticCount or 0)<6 then
                ItemLayout.iconDiagnostic=status;ItemLayout.iconDiagnosticCount=(ItemLayout.iconDiagnosticCount or 0)+1
                print("[ES2 Control Deck] ITEM_ICONS native_widgets="..#widgets.." matched_textures="..count)
            end
            return icons
        end
        local function tile(row,icons)
            local item=row.item
            local level=ItemNum(item,"ItemLevel")
            local amount=ItemNum(item,"Amount")
            -- No soft-texture reads: UE4SS crashes copying this build's Icon value.
            local category=textCall(item,"GetSubCategoryName") or row.name
            if category=="" then category=row.name end
            local fallback=tostring(category):sub(1,3):upper()
            return {type="button",id="im_slot_"..row.arrName.."_"..row.idx,label=level>0 and tostring(level) or "",
                tile=true,tileTexture=icons[Addr(item)],tileFallback=fallback,tileQuantity=amount>1 and tostring(amount) or "",
                rarity=ItemNum(item,"Rarity"),tooltip=row.name,
                variant="secondary",onClick=ItemPanel.IsEquipment(item) and ItemPanel.SelectCallback(row) or function() end}
        end
        function ItemLayout.Append(items,rows)
            local icons=nativeIcons(rows) -- Current UI hard textures only; no cross-travel cache.
            local equipment,consumables,devices,cargo={},{},{},{}
            for _,row in ipairs(rows) do
                if not row.heading then
                    if row.arrName=="Cargo" then
                        row.sortKey=ItemLayout.Key(row);cargo[#cargo+1]=row
                    elseif row.arrName=="Consumables" then consumables[#consumables+1]=row
                    elseif row.arrName=="Devices" then devices[#devices+1]=row
                    else equipment[#equipment+1]=row end
                end
            end
            local function slotsLess(a,b)
                local x,y=slotOrder[a.arrName] or 99,slotOrder[b.arrName] or 99
                return x~=y and x<y or (x==y and a.idx<b.idx)
            end
            local function grid(title,group)
                if #group==0 then return end
                table.sort(group,slotsLess)
                local body={}
                items[#items+1]={type="fold",id="im_group_"..title,label=title,dividerHeader=true,collapsed=false,items=body}
                local controls=nil
                local previousBand=nil
                local gridRows={}
                for n,row in ipairs(group) do
                    local band=(slotOrder[row.arrName] or 99)<=2 and "weapons" or "modules"
                    if not controls or #controls>=6 or band~=previousBand then
                        controls={}
                        local line={type="row",id="im_grid_"..title.."_"..n,items=controls}
                        body[#body+1]=line;gridRows[#gridRows+1]=line
                    end
                    controls[#controls+1]=tile(row,icons)
                    previousBand=band
                end
                if title=="EQUIPMENT" then
                    local columns=0
                    for _,line in ipairs(gridRows) do columns=math.max(columns,#line.items) end
                    for _,line in ipairs(gridRows) do line.gridLeading=(columns-#line.items)*62/2 end
                end
            end
            grid("EQUIPMENT",equipment)
            grid("CONSUMABLES",consumables)
            grid("DEVICES",devices)
            table.sort(cargo,ItemLayout.Less)
            local cargoBody={}
            items[#items+1]={type="fold",id="im_group_CARGO",label="CARGO",dividerHeader=true,collapsed=false,items=cargoBody,headerItems={
                {type="button",id="im_sort_type",label="#",sortIcon="type",active=ItemLayout.sort=="type",
                    tooltip="Type first, then name A–Z. Click again for name A–Z only.",onClick=function() ItemLayout.Sort("type") end},
                {type="button",id="im_sort_level",label="*",sortIcon="level",active=ItemLayout.sort=="level",
                    tooltip="Level high to low, then name A–Z. Click again for name A–Z only.",onClick=function() ItemLayout.Sort("level") end},
            }}
            for n,row in ipairs(cargo) do
                local qid="im_cargo_q"..n
                ViewRows[#ViewRows+1]={item=row.item,qid=qid}
                cargoBody[#cargoBody+1]={type="row",id="im_crow"..n,items={
                    {type=ItemPanel.IsEquipment(row.item) and "button" or "label",id="im_item_open"..n,label=row.name,fill=true,onClick=ItemPanel.SelectCallback(row)},
                    {type="label",id=qid,label=CargoText(row.item),width=70},
                }}
                local ok,equipped=pcall(function() return row.item:IsEquipped() end)
                -- Item names and overview slots open the dedicated editor.
            end
            if #cargo==0 then cargoBody[#cargoBody+1]={type="label",label="Cargo is empty."} end
        end
    end
    -- ITEM_LAYOUT_END

    function ItemMgr.Select(view)
        if view ~= "cargo" and view ~= "materials" then return end
        ItemMgr.CloseEditor()
        ItemMgr.levelSelection = nil
        ItemMgr.view = view
        ItemMgr.fp = nil
        ItemMgr.Tick(true)
    end

    function ItemMgr.Tick(force)
        if ItemMgr.editorOpening then return end
        if ItemMgr.catalystCostRequest then return end -- Render the completed query once, without an interim scroll rebuild.
        if not ModMenu.IsOpen() or ModMenu.GetTab() ~= "Items" then return end
        RefreshRefs()  -- resist stale PlayerData references after travel
        local rows, fp, err, total
        if ItemMgr.view == "cargo" then
            rows, fp, err, total = ScanCargo()
        else
            rows, fp, err, total = ScanMaterials()
        end
        local current = ItemMgr.view
        if current=="cargo" and ItemMgr.editorSelection then
            current="editor"
            fp=fp.."|editor|"..tostring(ItemMgr.editorSelection.item).."|"..tostring(ItemMgr.levelStatus).."|"..tostring(ItemMgr.attributeStatus).."|"..tostring(ItemMgr.catalystStatus)
        end
        if current=="editor" and ItemMgr.catalystDetail then
            current="catalyst_cost"
            fp=fp.."|catalyst_cost|"..ItemMgr.catalystDetail.id
        end
        if force or fp ~= ItemMgr.fp then
            local items = {
                {type="label",label="ITEM MANAGER",sectionLabel=true},
                {type="row",id="im_nav",items={
                    {type="button",id="im_show_cargo",label="SHIP CARGO",variant="secondary",active=current=="cargo",onClick=function() ItemMgr.Select("cargo") end},
                    {type="button",id="im_show_material",label="MATERIAL WAREHOUSE",variant="secondary",active=current=="materials",onClick=function() ItemMgr.Select("materials") end},
                }},
                {type="label",id="im_status",label=ItemMgr.levelStatus or ""},
                {type="separator"},
            }
            ViewRows = {}
            if current=="catalyst_cost" then
                items={}
                CatalystInspector.RenderCosts(items)
            elseif current=="editor" then
                ItemPanel.Render(items)
            elseif current == "cargo" then
                items[#items+1] = {type="label",label="SHIP CARGO  /  EQUIPMENT LEVEL EDITOR",sectionLabel=true}
                items[#items+1] = {type="label",label="Unequip equipment before editing its level. Other cargo remains read only."}
                if err then
                    items[#items+1] = {type="label",label="[WAIT] " .. err}
                elseif #rows == 0 then
                    items[#items+1] = {type="label",label="No cargo items found."}
                else
                    ItemLayout.Append(items,rows)
                end
                items[#items+1] = {type="label",id="im_summary",label=string.format("%d item(s)  //  Live update every ~1 second%s",total or 0,(total or 0)>MaxRows and "  //  first 250 displayed" or "")}
            else
                items[#items+1] = {type="label",label="MATERIAL WAREHOUSE",sectionLabel=true}
                items[#items+1] = {type="label",label="Choose a step amount, then use - / + to change held quantity."}
                items[#items+1] = {type="row",id="im_step_row",items={
                    {type="label",label="STEP"},
                    {type="number",id="material_step",label="",default=10,min=1,max=99999,integer=true,fieldWidth=90},
                }}
                items[#items+1] = {type="button",id="fill_all",label="FILL ALL  ·  9999",variant="warning",onClick=FillAll,
                    confirm={title="Fill All Materials",message="Set the quantity of every listed material to 9999? This modifies your save-game resources.",confirmLabel="Fill to 9999",cancelLabel="Cancel",variant="warning"},
                    tooltip="Advanced save-changing action. Opens a confirmation dialog."}
                items[#items+1] = {type="separator"}
                if err then
                    items[#items+1] = {type="label",label="[WAIT] " .. err}
                elseif #rows==0 then
                    items[#items+1] = {type="label",label="No materials found in CraftingResources.Cargo."}
                else
                    for n,e in ipairs(rows) do
                        local qid="im_mat_q" .. n
                        ViewRows[#ViewRows+1] = {item=e.item,qid=qid}
                        local idx=e.idx
                        items[#items+1] = {type="row",id="im_mrow"..n,items={
                            {type="label",label=e.name,fill=true},
                            {type="label",id=qid,label=FormatLocalizedNumber(ItemNum(e.item,"Amount")),width=58},
                            {type="button",id="im_minus"..n,label="-",variant="danger",onClick=function() StepMaterial(idx,-1) end},
                            {type="button",id="im_plus"..n,label="+",variant="success",onClick=function() StepMaterial(idx,1) end},
                        }}
                    end
                end
                items[#items+1]={type="label",id="im_summary",label=string.format("%d material(s)  //  Save-changing controls%s",total or 0,(total or 0)>MaxRows and "  //  first 250 displayed" or "")}
            end
            ItemMgr.fp = fp
            ItemMgr.quantities = {}
            ModMenu.Register({id=SID.items,title="ITEM MANAGER",tab="Items",items=items,hideHeader=true,preserveScroll=ItemMgr.renderedView==current})
            ItemMgr.renderedView=current
        else
            RefreshQuantityLabels(current)
        end
    end

    -- Seed a hidden-tab placeholder; first actual scan occurs on tab selection.
    ModMenu.Register({id=SID.items,title="ITEM MANAGER",tab="Items",hideHeader=true,items={
        {type="label",label="ITEM MANAGER",sectionLabel=true},
        {type="label",label="Open the Items tab to read ship cargo and materials."},
    }})
end -- Items implementation scope

-- One-shot equipment sync.
-- This is intentionally the same minimal call path proven by the standalone
-- ES2 Equipment Level Probe v0.2. No caching, no cheat-flag manipulation.
local function ActionSetEquipmentToPlayerLevel()
    local host = nil
    local okFind, findErr = pcall(function()
        host = StaticFindObject("/Script/ES2.Default__InventoryLib")
    end)

    if not okFind or not Valid(host) then
        print("[ES2 Control Deck] Equipment level sync: InventoryLib unavailable: " .. tostring(findErr))
        return
    end

    local okCall, callErr = pcall(function()
        host:SetAllEquipmentToPlayerLevel()
    end)

    if okCall then
        print("[ES2 Control Deck] Equipment Levels -> Player Level: SUCCESS")
    else
        print("[ES2 Control Deck] Equipment Levels -> Player Level: FAILED: " .. tostring(callErr))
    end
end

do -- Isolate OVERRIDES locals (UE4SS Lua 200-local limit).
-- CREDITS / one-shot: backend already proven in ES2_CreditsProbe_v0_1.
-- UFunction signature (JMAP): CheatChangeCredits(credits:IntProperty,
-- __WorldContext:ObjectProperty). The probe invoked fn(signedDelta, pc).
-- Execute only on deliberate UI click; never enable cheats persistently.
local function ChangeCreditsOneShot(signedDelta)
    if type(signedDelta) ~= "number" or signedDelta ~= math.floor(signedDelta)
        or signedDelta == 0 or signedDelta < -2147483647 or signedDelta > 2147483647 then
        print("[ES2 Control Deck] Credits: refused zero/invalid amount\n")
        return false
    end
    local pc = GetPC()
    local gi = GetGI()
    if not Valid(pc) or not Valid(gi) then
        print("[ES2 Control Deck] Credits: player controller / game instance unavailable\n")
        return false
    end
    local host = nil
    local found = pcall(function() host = StaticFindObject(CHEAT_LIB) end)
    if not found or not Valid(host) then
        print("[ES2 Control Deck] Credits: LIB_F_Cheats unavailable\n")
        return false
    end

    local fn = nil
    local okFn = pcall(function() fn = host.CheatChangeCredits end)
    if not okFn or fn == nil then
        print("[ES2 Control Deck] Credits: CheatChangeCredits unavailable\n")
        return false
    end

    -- If the original state cannot be safely read, abort rather than risk
    -- leaving the built-in cheat menu enabled after a failed call.
    local previous = nil
    local readable = pcall(function() previous = gi.bCheatsEnabled end)
    if not readable or type(previous) ~= "boolean" then
        print("[ES2 Control Deck] Credits: cannot read cheat flag safely\n")
        return false
    end
    local callOk, callErr = pcall(function()
        if previous ~= true then gi.bCheatsEnabled = true end
        -- UE4SS native function ref is callable as a userdata, not :method.
        fn(signedDelta, pc)
    end)
    local restoreOk, restoreErr = pcall(function()
        if Valid(gi) then gi.bCheatsEnabled = previous end
    end)
    if not restoreOk then
        print("[ES2 Control Deck] Credits: FLAG RESTORE FAILED: " .. tostring(restoreErr) .. "\n")
    end
    if not callOk then
        print("[ES2 Control Deck] Credits: call failed: " .. tostring(callErr) .. "\n")
        return false
    end
    print("[ES2 Control Deck] Credits: applied signed delta " .. tostring(signedDelta) .. "\n")
    -- The delta already executed; reset the form even if restoration reports
    -- trouble, to prevent an accidental duplicate click. The log stays loud.
    return true
end

local cheatItems = {
    { id = "cheatmenu",  name = "Built-in Cheat Menu  //  Session only" },
    { id = "alwayssave", name = "Always Allow Saving" },
    { id = "enemydmg",   name = "Show Enemy Damage in HUD" },
    { id = "shipspeed",  name = "Show Ship Speed" },
    { id = "hidemark",   name = "Hide Markers" },
    { id = "hovermesh",  name = "Display Hovered Mesh Info" },
    { id = "locinfo",    name = "Display Location Info" },
    { id = "trackdps",   name = "Track DPS" },
    { id = "locprogress",name = "Show Location Progress" },
    { id = "nomarkers",  name = "Freeze Marker Updates" },
    { id = "nosubtitle", name = "Hide Subtitles" },
}
local cheatList = {}
local cheatGroups = {
    { title = "GAMEPLAY", ids = { cheatmenu = true, alwayssave = true } },
    { title = "HUD / DISPLAY", ids = {
        shipspeed = true, hidemark = true, nosubtitle = true,
    }},
    { title = "MAP / MARKERS", ids = {
        locinfo = true, locprogress = true, nomarkers = true,
    }},
    { title = "COMBAT READOUTS", ids = {
        enemydmg = true, trackdps = true,
    }},
    { title = "DEBUG", collapsed = true, ids = { hovermesh = true } },
}

for gi, group in ipairs(cheatGroups) do
    if gi > 1 then cheatList[#cheatList + 1] = { type = "separator" } end
    local body = {}
    cheatList[#cheatList + 1] = {
        type = "fold", id = "cheat_group_" .. gi, label = group.title,
        dividerHeader = true, collapsed = group.collapsed == true, items = body,
    }

    for _, it in ipairs(cheatItems) do
        if group.ids[it.id] then
            local handler = (it.id == "alwayssave") and SetAlwaysAllowSaving
                            or MakeSwitcher(SID.cheat, it)

            if it.id == "cheatmenu" then
                -- Session-only by design: default OFF and never written to the
                -- persistent state file.
                body[#body + 1] = Sw(it.id, it.name, handler)
            else
                body[#body + 1] = Sw(it.id, it.name, handler, SID.cheat)
            end
        end
    end
end

-- Manual-only ship dealer refresh; adapted from the in-game tested
-- ES2VendorRefreshProbe v0.4 (F7). No keybind or automatic reapply.
-- PlayerData.ChangeShipOffersTimestamp belongs to the save: do not leave
-- it at zero on rejected/error calls. On success keep the GAME-WRITTEN value.
local VendorRefreshBusy = false
local VendorRefreshLastAttempt = nil
local VENDOR_REFRESH_INTERVAL = 4 -- seconds; matches validated standalone probe

local function VendorRefreshReport(message)
    local messageText = tostring(message)
    print("[ES2 Control Deck] Vendor Refresh: " .. messageText .. "\n")
    pcall(function() ModMenu.SetLabel(SID.actions, "ship_dealer_status", messageText) end)
end

local function VendorTimestampGet(pd)
    local t
    local ok, err = pcall(function() t = pd.ChangeShipOffersTimestamp end)
    if not ok or type(t) ~= "number" or t ~= t
        or t == math.huge or t == -math.huge then
        return nil, "cannot read a finite timestamp: " .. tostring(err)
    end
    return t
end

local function VendorTimestampWrite(pd, number)
    local ok, err = pcall(function() pd.ChangeShipOffersTimestamp = number end)
    if not ok then return false, "write failed: " .. tostring(err) end
    local check, why = VendorTimestampGet(pd)
    if check == nil then return false, "verification failed: " .. tostring(why) end
    if math.abs(check - number) > 0.01 then
        return false, "verification mismatch: requested=" .. tostring(number)
            .. " read=" .. tostring(check)
    end
    return true
end

local function ActionRefreshShipDealer()
    if VendorRefreshBusy then
        VendorRefreshReport("Another refresh is in progress. Please wait.")
        return false
    end

    local now
    pcall(function() now = os.time() end)
    if type(now) == "number" and VendorRefreshLastAttempt ~= nil
        and now - VendorRefreshLastAttempt < VENDOR_REFRESH_INTERVAL then
        VendorRefreshReport("Please wait " .. tostring(math.max(1,
            VENDOR_REFRESH_INTERVAL - (now - VendorRefreshLastAttempt))) .. "s before retrying.")
        return false
    end

    VendorRefreshBusy = true
    local okRun, accepted, message = pcall(function()
        -- Resolve live GameInstance instead of reusing an old map's cached refs.
        local gi
        pcall(function() gi = FindFirstOf("BP_GameInstance_C") end)
        if not Valid(gi) then return false, "GameInstance unavailable." end
        local pd
        pcall(function() pd = gi.PlayerData end)
        if not Valid(pd) then return false, "PlayerData unavailable." end

        local station
        local gotStation = pcall(function() station = pd.CurrentStation end)
        if not gotStation or station == nil then
            return false, "Cannot read CurrentStation. Dock at a ship dealer."
        end
        local stationText
        pcall(function() if station.ToString then stationText = station:ToString() end end)
        if not stationText then
            pcall(function() stationText = tostring(station) end)
        end
        if type(stationText) ~= "string" or stationText == ""
            or stationText:find("^userdata:") or stationText:find("^table:") then
            return false, "Cannot confirm station context. Refresh blocked."
        end
        local normalized = stationText:lower():gsub("[^%w]", "")
        if normalized == "none" or normalized == "fnamenone" then
            return false, "Not docked at a station."
        end

        local before, timestampError = VendorTimestampGet(pd)
        if before == nil then return false, timestampError end
        if before < 0 then
            return false, "Unexpected negative cooldown timestamp; no change made."
        end

        local host
        pcall(function() host = StaticFindObject("/Script/ES2.Default__ItemLib") end)
        if not Valid(host) then return false, "Native ItemLib unavailable." end

        if type(now) == "number" then VendorRefreshLastAttempt = now end
        local modified = false
        if before ~= 0 then
            local resetOk, resetErr = VendorTimestampWrite(pd, 0.0)
            if not resetOk then
                local restoreOk, restoreErr = VendorTimestampWrite(pd, before)
                if not restoreOk then
                    print("[ES2 Control Deck] Vendor Refresh WARNING: restore after reset failure failed: "
                        .. tostring(restoreErr) .. "\n")
                    return false, "Timestamp restore failed. Do not save; check log."
                end
                return false, "Cooldown reset failed: " .. tostring(resetErr)
            end
            modified = true
        end

        local callOk, nativeResult = pcall(function()
            return host:TryToChangeShipOffersOnCurrentStation()
        end)
        local after = VendorTimestampGet(pd)
        local nativeAccepted = callOk and nativeResult == true
        print(string.format("[ES2 Control Deck] Vendor Refresh: native_ok=%s native_result=%s timestamp_before=%s timestamp_after=%s\n",
            tostring(callOk), tostring(nativeResult), tostring(before), tostring(after)))

        if modified and (not nativeAccepted or after == nil or after <= 0) then
            local restoreOk, restoreErr = VendorTimestampWrite(pd, before)
            if not restoreOk then
                print("[ES2 Control Deck] Vendor Refresh WARNING: original timestamp restore failed: "
                    .. tostring(restoreErr) .. "\n")
                return false, "Timestamp restore failed. Do not save; check log."
            end
            if nativeAccepted then
                return false, "Native call succeeded but did not write a new timestamp. Original restored."
            end
        end
        if not callOk then
            return false, "Native function failed: " .. tostring(nativeResult)
        end
        if not nativeAccepted then
            return false, "The game declined the refresh. No offers changed."
        end
        if after == nil or after <= 0 then
            return false, "Invalid timestamp after native call. Check the log."
        end
        return true, "Accepted! Offers may update after a few seconds. Reopen dealer if needed."
    end)

    VendorRefreshBusy = false
    if not okRun then
        VendorRefreshReport("Lua error: " .. tostring(accepted) .. ". Check log.")
        return false
    end
    VendorRefreshReport(message or (accepted and "Accepted." or "Refresh rejected."))
    return accepted == true
end

-- One-shot actions live in a distinct tab, not alongside persistent overrides.
-- SHOP_TRANSFER_OBSERVER_BEGIN
-- Passive post-call observation. The callback never returns a replacement value.
local ShopObserver = {}
do
    local path = "/Game/Blueprints/FunctionLibraries/LIB_F_ItemManagement.LIB_F_ItemManagement_C:TransferItemsUniversal"
    local registered, pending, deadline, remaining = false, false, 0, 0
    local baseline, creditHook, gameplayCreditHook

    local function address(object)
        return Valid(object) and tostring(object:GetAddress()) or "unavailable"
    end

    local function snapshot()
        local gameplay = StaticFindObject("/Script/ES2.Default__GameplayLib")
        if not Valid(gameplay) or gameplay:IsPlayerDockedToAnyStation(false) ~= true then return nil, "not_docked" end
        local station = gameplay:GetCurrentlyDockedToStation()
        local host = StaticFindObject("/Script/ES2.Default__InventoryLib")
        if not Valid(station) or not Valid(host) then return nil, "station_or_inventory_library" end
        local inv = host:GetInventoryOfCurrentShip()
        local gi = GetGI()
        local data = Valid(gi) and ReadProp(gi, "PlayerData") or nil
        local credits = Valid(data) and ReadProp(data, "credits") or nil
        local cargo = Valid(inv) and ReadProp(inv, "Cargo") or nil
        if cargo == nil or type(credits) ~= "number" then return nil, "cargo_or_credits" end
        local ok, count = pcall(function() return #cargo end)
        if not ok then count = cargo:GetArrayNum() end
        if type(count) ~= "number" or count < 0 or count > 512 or count ~= math.floor(count) then return nil, "cargo_size" end
        local totals = {}
        for i = 1, count do
            local item = cargo[i]
            -- Cargo is a slot array. Empty slots carry no inventory quantity.
            if Valid(item) then
                local template = ReadProp(item, "ItemTemplateID")
                local id = template and template:ToString()
                local amount = ReadProp(item, "Amount")
                if type(id) ~= "string" or id == "" or type(amount) ~= "number"
                    or amount < 1 or amount > 2147483647 or amount ~= math.floor(amount) then return nil, "cargo_item_" .. i end
                totals[id] = (totals[id] or 0) + amount
            end
        end
        return {station=address(station), inventory=address(inv), player=address(data), credits=credits, totals=totals}
    end

    local function compare(after)
        local removedID, removedAmount, changes = nil, nil, 0
        for id, old in pairs(baseline.totals) do
            local delta = old - (after.totals[id] or 0)
            if delta ~= 0 then
                changes = changes + 1
                if delta > 0 then removedID, removedAmount = id, delta end
            end
        end
        for id in pairs(after.totals) do
            if not baseline.totals[id] then changes = changes + 1 end
        end
        return changes, removedID, removedAmount, after.credits - baseline.credits
    end

    local function read(context, source, target, inventory, amount, drag, multi, feasibility, world, success, result, technical)
        local after = snapshot()
        if not after or after.station ~= baseline.station or after.inventory ~= baseline.inventory
            or after.player ~= baseline.player then
            remaining = 0
            return
        end
        local from, to, destination = source:get(), target:get(), inventory:get()
        local parent = Valid(from) and ReadProp(from, "ParentInventory") or nil
        local sourceID = address(ReadProp(from, "InventoryObject"))
        local feasibilityOnly, accepted, quantity = feasibility:get(), success:get(), amount:get()
        local credits = after.credits
        print("[ES2 Control Deck] SHOP_TRANSFER_OBSERVED"
            .. " source_inventory=" .. sourceID
            .. " target_inventory=" .. address(ReadProp(to, "InventoryObject"))
            .. " requested_inventory=" .. address(ReadProp(destination, "InventoryRef"))
            .. " source_rebuy=" .. tostring(ReadProp(parent, "IsRebuyInventory"))
            .. " target_rebuy=" .. tostring(ReadProp(destination, "IsRebuyInventory"))
            .. " amount=" .. tostring(quantity)
            .. " drag=" .. tostring(drag:get()) .. " multi=" .. tostring(multi:get())
            .. " feasibility=" .. tostring(feasibilityOnly)
            .. " success=" .. tostring(accepted) .. " result=" .. tostring(result:get())
            .. " technical=" .. tostring(technical:get()) .. " credits_after=" .. tostring(credits) .. "\n")
        if feasibilityOnly == true then return end
        remaining = 0
        local changes, removedID, removedAmount, creditDelta = compare(after)
        local matched = feasibilityOnly == false and accepted == true and sourceID == baseline.inventory
            and changes == 1 and removedAmount ~= nil and removedAmount == quantity and creditDelta > 0
        print("[ES2 Control Deck] SHOP_TRANSFER_DELTA"
            .. " matched=" .. tostring(matched) .. " cargo_changes=" .. changes
            .. " template=" .. tostring(removedID) .. " removed=" .. tostring(removedAmount)
            .. " credits_delta=" .. tostring(creditDelta) .. "\n")

    end

    local function observe(...)
        if remaining <= 0 or os.time() >= deadline then return end
        remaining = remaining - 1
        print("[ES2 Control Deck] SHOP_TRANSFER_OBSERVER_CALLBACK\n")
        local ok = pcall(read, ...)
        if not ok then print("[ES2 Control Deck] SHOP_TRANSFER_OBSERVER_READ_UNAVAILABLE\n") end
    end

    local function observeCredits(context, amount, transferType, buyback)
        if not baseline or os.time() >= deadline or baseline.creditEvents >= 8 then return end
        pcall(function()
            local value = amount:get()
            if type(value) ~= "number" or value <= 0 or transferType:get() ~= 3 then return end
            if address(context:get()) ~= baseline.player then return end
            baseline.creditEvents = baseline.creditEvents + 1
            print("[ES2 Control Deck] SHOP_ITEM_CREDIT_OBSERVED"
                .. " amount=" .. value .. " buyback=" .. tostring(buyback:get()) .. "\n")
        end)
    end

    local function observeGameplayCredits(_, amount, transferType, buyback)
        if not baseline or os.time() >= deadline or baseline.creditEvents >= 8 then return end
        pcall(function()
            local value = amount:get()
            if type(value) ~= "number" or value <= 0 or transferType:get() ~= 3 then return end
            local gi = GetGI()
            if not Valid(gi) or address(ReadProp(gi, "PlayerData")) ~= baseline.player then return end
            baseline.creditEvents = baseline.creditEvents + 1
            print("[ES2 Control Deck] SHOP_GAMEPLAY_CREDIT_OBSERVED"
                .. " amount=" .. value .. " buyback=" .. tostring(buyback:get()) .. "\n")
        end)
    end

    function ShopObserver.Arm()
        if pending then return end
        pending = true
        local callback = PinOnce(function()
            pending = false
            if not registered then
                local ok, pre, post = pcall(RegisterHook, path, observe)
                if not ok or type(pre) ~= "number" or type(post) ~= "number" then
                    ModMenu.SetLabel(SID.actions, "shop_observer_status", "Open the game's item shop first, then arm again.")
                    print("[ES2 Control Deck] SHOP_TRANSFER_OBSERVER_HOOK_UNAVAILABLE\n")
                    return
                end
                registered = true
            end
            remaining, baseline = 0, nil
            local ok, current, reason = pcall(snapshot)
            if not ok or not current then
                ModMenu.SetLabel(SID.actions, "shop_observer_status", "Dock at an item shop with readable cargo and try again.")
                print("[ES2 Control Deck] SHOP_TRANSFER_OBSERVER_BASELINE_UNAVAILABLE reason="
                    .. tostring(ok and reason or current) .. "\n")
                return
            end
            if not creditHook then
                local ok, pre, post = pcall(RegisterHook,
                    "/Script/ES2.PlayerData:OnCreditsChanged", function() end, observeCredits)
                creditHook = ok and type(pre) == "number" and type(post) == "number"
                if not creditHook then
                    print("[ES2 Control Deck] SHOP_ITEM_CREDIT_HOOK_UNAVAILABLE\n")
                end
            end
            if not gameplayCreditHook then
                local ok, pre, post = pcall(RegisterHook,
                    "/Script/ES2.GameplayLib:ChangeCredits", function() end, observeGameplayCredits)
                gameplayCreditHook = ok and type(pre) == "number" and type(post) == "number"
                if not gameplayCreditHook then
                    print("[ES2 Control Deck] SHOP_GAMEPLAY_CREDIT_HOOK_UNAVAILABLE\n")
                end
            end
            baseline = current
            baseline.creditEvents = 0
            deadline, remaining = os.time() + 120, 16
            ModMenu.SetLabel(SID.actions, "shop_observer_status", "Armed for 2 minutes. Return to the item shop and make one normal sale.")
            print("[ES2 Control Deck] SHOP_TRANSFER_OBSERVER_ARMED\n")
        end)
        if not pcall(ExecuteInGameThread, callback) then
            PinnedFns[callback] = nil
            pending = false
        end
    end
    function ShopObserver.Check()
        if pending then return end
        pending = true
        local callback = PinOnce(function()
            pending = false
            local function status(message)
                ModMenu.SetLabel(SID.actions, "shop_observer_status", message)
            end
            if not baseline or os.time() >= deadline then
                status("Arm the observer before selling.")
                return
            end
            local ok, after = pcall(snapshot)
            if not ok or not after or after.station ~= baseline.station
                or after.inventory ~= baseline.inventory or after.player ~= baseline.player then
                status("Station or cargo context changed. Arm again at the shop.")
                return
            end
            local changes, item, removed, credits = compare(after)
            remaining, baseline = 0, nil
            print("[ES2 Control Deck] SHOP_TRANSFER_MANUAL_DELTA cargo_changes=" .. changes
                .. " template=" .. tostring(item) .. " removed=" .. tostring(removed)
                .. " credits_delta=" .. credits .. "\n")
            status("Comparison recorded. See log for cargo and credit changes.")
        end)
        if not pcall(ExecuteInGameThread, callback) then
            PinnedFns[callback] = nil
            pending = false
        end
    end

end
-- SHOP_TRANSFER_OBSERVER_END

local actionItems = {
    { type = "label", label = "EQUIPMENT", sectionLabel = true },
    {
        type = "button", id = "equipment_to_player_level",
        label = "RUN  ·  Equipment Levels -> Player Level",
        tooltip = "Executes once. Sets current equipment to your current player level.",
        variant = "info", onClick = ActionSetEquipmentToPlayerLevel,
    },
    { type = "separator" },
    { type = "label", label = "CREDITS", sectionLabel = true },
    {
        type = "creditcontrol", id = "credit_control",
        onAdd = function(amount) return ChangeCreditsOneShot(amount) end,
        onRemove = function(amount) return ChangeCreditsOneShot(-amount) end,
    },
    { type = "separator" },
    { type = "label", label = "SHIP DEALER  /  OFFERS", sectionLabel = true },
    {
        type = "button", id = "ship_dealer_refresh",
        label = "REFRESH  ·  Ship Dealer Offers",
        tooltip = "Manual refresh at a docked ship dealer. Ignores only the ship-offer timer. A short update delay is normal.",
        variant = "info", onClick = ActionRefreshShipDealer,
    },
    { type = "label", id = "ship_dealer_status", label = "Dock at a ship dealer, then refresh. Wait at least 4s between requests." },
    { type = "separator" },
    { type = "label", label = "ITEM SHOP TEST", sectionLabel = true },
    { type = "button", id = "shop_observer_arm", label = "ARM SALE OBSERVER", onClick = ShopObserver.Arm },
    { type = "button", id = "shop_observer_check", label = "CHECK SALE RESULT", onClick = ShopObserver.Check },
    { type = "label", id = "shop_observer_status", label = "Observes one manual test session. Open the game's item shop first." },
}

ModMenu.Register({ id = SID.cheat, title = "OVERRIDES", tab = "Overrides", items = cheatList })
ModMenu.Register({ id = SID.actions, title = "ACTIONS", tab = "Actions", items = actionItems })
end -- OVERRIDES isolated scope


-- ==========================================================================
-- Master Enable
-- ==========================================================================
local MasterUISetGuard = false

local function DisableAllRuntimeEffects()
    ItemMgr.CloseEditor()
    ItemMgr.CloseEditor()
    ItemMgr.levelSelection = nil
    -- Disable every managed feature without changing its UI/preference state.
    for action, info in pairs(ControlRegistry) do
        if info.handler then
            InvokeControlHandler(action, info.handler, false, "MASTER_OFF")
        end
    end

    -- Built-in cheat menu is session-only and deliberately never restored.
    pcall(function() SetCheatFlag("bCheatsEnabled", false) end)
    ProgrammaticSetGuard = true
    pcall(function() ModMenu.Set(SID.cheat, "cheatmenu", false) end)
    ProgrammaticSetGuard = false

    FastForwardBridgeActive = false
    QuickSaveBridgeActive = false
end

local function ApplyCurrentRuntimeEffects()
    if TrainerMasterEnabled ~= true then return end

    for action, info in pairs(ControlRegistry) do
        local on = false
        pcall(function() on = (ModMenu.Get(info.sid, info.id) == true) end)
        if info.handler then
            InvokeControlHandler(action, info.handler, on, "MASTER_ON")
        end
    end

    -- Safety invariant: Master restore never enables the game's built-in cheat
    -- menu. It remains an explicit session-only control.
    pcall(function() SetCheatFlag("bCheatsEnabled", false) end)
    ProgrammaticSetGuard = true
    pcall(function() ModMenu.Set(SID.cheat, "cheatmenu", false) end)
    ProgrammaticSetGuard = false
end

local function UpdateMasterStatus()
    pcall(function()
        ModMenu.SetLabel(
            SID.settings,
            "masterstatus",
            TrainerMasterEnabled
                and "Trainer Runtime: ACTIVE"
                or "Trainer Runtime: SUSPENDED  //  saved toggles preserved"
        )
    end)
end

local function SetTrainerMasterEnabled(on, updateUI)
    TrainerMasterEnabled = (on == true)
    Persist.masterEnabled = TrainerMasterEnabled

    if updateUI then
        MasterUISetGuard = true
        pcall(function() ModMenu.Set(SID.settings, "master", TrainerMasterEnabled) end)
        MasterUISetGuard = false
    end

    if TrainerMasterEnabled then
        ApplyCurrentRuntimeEffects()
    else
        DisableAllRuntimeEffects()
    end

    SavePersistentConfig()
    UpdateMasterStatus()
end

-- ==========================================================================
-- v2.8.2: Inline configurable hotkeys
-- ==========================================================================
-- Discover keyboard keys directly from UE4SS's Key table instead of keeping a
-- hard-coded F1-F12 list. This lets the trainer use letters, numbers, numpad,
-- arrows, navigation keys, punctuation, Ctrl/Alt, function keys, etc.
--
-- Reserved by the trainer:
--   F5      = native Quicksave bridge
--   INSERT  = open/close trainer
--   DELETE  = clear selected hotkey
--   ESCAPE  = cancel capture / close trainer
--   SHIFT   = Fast-Forward Anywhere
local RESERVED_HOTKEY_NAMES = {
    F5 = true,

    INS = true,
    INSERT = true,

    DELETE = true,
    DEL = true,

    ESC = true,
    ESCAPE = true,

    SHIFT = true,
    LEFTSHIFT = true,
    RIGHTSHIFT = true,
    LEFT_SHIFT = true,
    RIGHT_SHIFT = true,
}

local function IsKeyboardKeyName(name)
    if type(name) ~= "string" or name == "" then return false end

    local upper = name:upper()
    if RESERVED_HOTKEY_NAMES[upper] then return false end

    -- Ignore non-keyboard inputs exposed in the same Key table.
    local blockedFragments = {
        "MOUSE",
        "GAMEPAD",
        "TOUCH",
        "MOTION",
        "GESTURE",
        "THUMBSTICK",
        "STICK",
        "TRIGGER",
        "WHEEL",
        "AXIS",
    }
    for _, fragment in ipairs(blockedFragments) do
        if upper:find(fragment, 1, true) then return false end
    end

    if upper == "LMB" or upper == "RMB" or upper == "MMB" then return false end
    if upper == "ANYKEY" or upper == "NONE" or upper == "INVALID" then return false end

    return true
end

local function BuildBindableKeyboardKeys()
    local out = {}

    for name, keyObj in pairs(Key or {}) do
        if IsKeyboardKeyName(name) and keyObj ~= nil then
            out[#out + 1] = {
                name = tostring(name),
                key = keyObj,
            }
        end
    end

    table.sort(out, function(a, b)
        return a.name:upper() < b.name:upper()
    end)

    return out
end

local BINDABLE_KEYBOARD_KEYS = BuildBindableKeyboardKeys()

local EnsureRuntimeKeyRegistered = nil

local function FindHotkeyOwner(keyName, exceptAction)
    if not keyName then return nil end

    for action, current in pairs(Persist.hotkeys) do
        if action ~= exceptAction and current == keyName then
            return action
        end
    end

    return nil
end

local function AssignHotkey(action, keyName)
    if action == nil then return false end

    if keyName ~= nil then
        local upper = tostring(keyName):upper()
        if RESERVED_HOTKEY_NAMES[upper] then return false end
    end

    -- One key controls one action. Assigning an occupied key automatically
    -- clears the previous owner so bindings can never double-fire.
    local previousOwner = FindHotkeyOwner(keyName, action)
    if previousOwner ~= nil then
        Persist.hotkeys[previousOwner] = nil
        UpdateHotkeyWidget(previousOwner)
    end

    Persist.hotkeys[action] = keyName
    HotkeyCaptureAction = nil

    SavePersistentConfig()

    if keyName ~= nil and EnsureRuntimeKeyRegistered ~= nil then
        pcall(EnsureRuntimeKeyRegistered, keyName)
    end

    UpdateAllHotkeyWidgets()
    return true
end

local function ClearHotkey(action)
    if action == nil then return end

    Persist.hotkeys[action] = nil
    HotkeyCaptureAction = nil
    SavePersistentConfig()
    UpdateAllHotkeyWidgets()
end

local function ResetMasterHotkey()
    ClearHotkey("master")
end

-- ==========================================================================
-- Control Deck diagnostics / compatibility
-- ==========================================================================
local function DiagSet(id, value)
    pcall(function() ModMenu.SetLabel(SID.diagnostics, id, value) end)
end

local function DiagState(ok, label, detail)
    local prefix
    if ok == true then
        prefix = "[OK] "
    elseif ok == false then
        prefix = "[FAIL] "
    else
        prefix = "[WAIT] "
    end
    if detail and detail ~= "" then
        return prefix .. label .. "  //  " .. detail
    end
    return prefix .. label
end

local function CountPinnedCallbacks()
    local n = 0
    for _ in pairs(PinnedFns) do n = n + 1 end
    return n
end

local function RunCompatibilityScan()
    RefreshRefs()

    local gi = GetGI()
    local pc = GetPC()
    local pawn = GetPlayerPawn()

    local gameOK = Valid(gi) and Valid(pc)
    DiagSet("game", DiagState(
        gameOK,
        "Core Game References",
        (Valid(gi) and "GI OK" or "GI missing")
            .. " / " .. (Valid(pc) and "PC OK" or "PC missing")
            .. " / " .. (Valid(pawn) and "Pawn OK" or "Pawn not loaded")
    ))

    local cheatHost = nil
    pcall(function() cheatHost = StaticFindObject(CHEAT_LIB) end)
    local cheatLibOK = cheatHost ~= nil
    DiagSet("cheatlib", DiagState(
        cheatLibOK,
        "LIB_F_Cheats",
        cheatLibOK and "available" or "unavailable"
    ))

    local saveAttr = nil
    pcall(function() saveAttr = ResolveAlwaysSaveAttr() end)
    DiagSet("alwayssave", DiagState(
        saveAttr ~= nil,
        "Always Allow Saving",
        saveAttr and ("property: " .. tostring(saveAttr)) or "save bypass property not found"
    ))

    DiagSet("restart", DiagState(
        Compat.clientRestartHook,
        "ClientRestart Reapply Hook",
        Compat.clientRestartError and tostring(Compat.clientRestartError) or nil
    ))

    DiagSet("cooldown", DiagState(
        Compat.deviceCooldownHook,
        "Device Cooldown Hook",
        Compat.deviceCooldownError and tostring(Compat.deviceCooldownError) or nil
    ))

    DiagSet("duration", DiagState(
        Compat.deviceDurationHook,
        "Device Duration Hook",
        Compat.deviceDurationError and tostring(Compat.deviceDurationError) or nil
    ))

    DiagSet("consumable", DiagState(
        Compat.consumableHook,
        "Consumable Amount Hook",
        Compat.consumableError and tostring(Compat.consumableError) or nil
    ))

    local lootOK = (Compat.autoPickNotifyCount or 0) > 0 and Compat.autoBlastNotify == true
    DiagSet("loot", DiagState(
        lootOK,
        "Loot Automation",
        string.format(
            "pickup %d/4  •  containers %s",
            Compat.autoPickNotifyCount or 0,
            Compat.autoBlastNotify == true and "OK" or "FAIL"
        )
    ))

    DiagSet("persist", DiagState(
        Persist.available,
        "Persistence",
        Persist.available
            and tostring(Persist.configFile or "state file writable")
            or tostring(Persist.lastError or "unavailable")
    ))

    local inputOK = (#BINDABLE_KEYBOARD_KEYS > 0)
    DiagSet("input", DiagState(
        inputOK,
        "Input / Hotkeys",
        inputOK
            and string.format(
                "%d bindable keys  •  %d runtime binds",
                #BINDABLE_KEYBOARD_KEYS,
                RegisteredKeyboardHotkeys or 0
            )
            or "input API unavailable"
    ))

    DiagSet("runtime", DiagState(
        true,
        "Runtime",
        string.format(
            "Master %s  •  %d pinned callbacks",
            TrainerMasterEnabled and "ON" or "OFF",
            CountPinnedCallbacks()
        )
    ))

    local criticalOK = gameOK
        and cheatLibOK
        and Persist.available
        and Compat.clientRestartHook == true
        and Compat.deviceCooldownHook == true
        and Compat.deviceDurationHook == true
        and Compat.consumableHook == true

    DiagSet(
        "overall",
        criticalOK
            and "PASS"
            or "CHECK WARNINGS BELOW"
    )
end

local function UpdatePersistenceStatus(message)
    local status = message

    if status == nil then
        if not Persist.available then
            status = "Persistence ERROR: " .. tostring(Persist.lastError or "state file is not writable")
        elseif Persist.remember then
            status = "Cheat states: SAVED TO DISK"
        else
            status = "Cheat states: SESSION ONLY"
        end
    end

    pcall(function()
        ModMenu.SetLabel(SID.settings, "persiststatus", status)
    end)
end

local function SetRememberCheats(on)
    Persist.remember = (on == true)

    if Persist.remember then
        for key, info in pairs(PersistKeys) do
            local value = nil
            pcall(function() value = ModMenu.Get(info.sid, info.id) end)
            if type(value) == "boolean" then
                Persist.states[key] = value
            end
        end
    else
        Persist.states = {}
    end

    SavePersistentConfig()
    UpdatePersistenceStatus()
end

local function ClearSavedCheatStates()
    Persist.states = {}
    local ok = SavePersistentConfig()

    if ok then
        UpdatePersistenceStatus("Saved cheat states cleared.")
    else
        UpdatePersistenceStatus()
    end
end

local persistenceStatus
if Persist.available then
    persistenceStatus = Persist.remember and "Cheat states: SAVED TO DISK" or "Cheat states: SESSION ONLY"
else
    persistenceStatus = "Persistence ERROR: " .. tostring(Persist.lastError or "state file is not writable")
end

-- Navigation visibility is independent of diagnostic logging and cheat states.
ModMenu.SetTabVisible("Diagnostics", Persist.showDiagnostics)
RegisterHotkeyWidget("master", SID.settings, "hk_master_button")

ModMenu.Register({
    id = SID.settings,
    title = "CONFIGURATION",
    tab = "Config",
    items = {
        { type = "label", label = "NAVIGATION", sectionLabel = true },
        { type = "checkbox", id = "showdiagnostics", label = "Show Diagnostics",
          default = Persist.showDiagnostics, showState = true,
          tooltip = "Shows the Diagnostics tab. Diagnostic logging remains active.",
          onChange = function(on)
              Persist.showDiagnostics = on == true
              ModMenu.SetTabVisible("Diagnostics", Persist.showDiagnostics)
              SavePersistentConfig()
          end },
        { type = "separator" },
        { type = "label", label = "TRAINER CONTROL", sectionLabel = true },
        {
            type = "checkbox",
            id = "master",
            label = "Master Enable",
            default = TrainerMasterEnabled,
            showState = true,
            tooltip = "Suspends or reapplies Control Deck runtime effects without changing saved toggle preferences.",
            onChange = function(on)
                if MasterUISetGuard then return end
                SetTrainerMasterEnabled(on, false)
            end,
        },
        {
            type = "label",
            id = "masterstatus",
            label = TrainerMasterEnabled
                and "Trainer Runtime: ACTIVE"
                or "Trainer Runtime: SUSPENDED  //  saved toggles preserved",
        },

        { type = "separator" },
        { type = "label", label = "HOTKEY", sectionLabel = true },
        {
            type = "row",
            items = {
                { type = "label", label = "Master Toggle" },
                {
                    type = "button",
                    id = "hk_master_button",
                    label = HotkeyBadgeText("master"),
                    variant = "secondary",
                    keycap = true,
                    tooltip = "Rebind Master Toggle. DEL clears.",
                    onClick = function() BeginHotkeyCapture("master") end,
                },
            },
        },
        {
            type = "button",
            id = "resetmasterhotkey",
            label = "Reset to [--]",
            tooltip = "Clears the Master Toggle hotkey (no default binding).",
            variant = "secondary",
            onClick = ResetMasterHotkey,
        },
        { type = "label", label = "Select a keycap and press any key. DEL clears; ESC cancels." },
        { type = "label", label = "Reserved: INSERT menu  •  F5 Quicksave  •  SHIFT Fast-Forward" },

        { type = "separator" },
        { type = "label", label = "PERSISTENCE", sectionLabel = true },
        {
            type = "checkbox",
            id = "remember",
            label = "Remember States",
            default = Persist.remember == true,
            showState = true,
            tooltip = "Saves toggle preferences to disk and restores them on the next launch.",
            onChange = SetRememberCheats,
        },
        { type = "label", id = "persiststatus", label = persistenceStatus },
        { type = "label", id = "persistfile",
          label = "Settings: " .. Persist.configFile .. "  //  States: " .. Persist.statesFile },
        { type = "separator" },
        {
            type = "button",
            id = "clearsaved",
            label = "Clear Saved States",
            tooltip = "Clears saved toggle preferences from the Control Deck state file.",
            variant = "secondary",
            onClick = ClearSavedCheatStates,
        },
    },
})

ModMenu.Register({
    id = SID.diagnostics,
    title = "SYSTEM STATUS",
    tab = "Diagnostics",
    items = {
        { type = "label", id = "overall", label = "NOT SCANNED", card = true, cardTitle = "COMPATIBILITY", cardStyle = "summary" },
        { type = "label", label = "SUBSYSTEMS", sectionLabel = true },
        { type = "label", id = "game", label = "[WAIT] Core Game References", status = true },
        { type = "label", id = "cheatlib", label = "[WAIT] LIB_F_Cheats", status = true },
        { type = "label", id = "alwayssave", label = "[WAIT] Always Allow Saving", status = true },
        { type = "label", id = "restart", label = "[WAIT] ClientRestart Reapply Hook", status = true },
        { type = "label", id = "cooldown", label = "[WAIT] Device Cooldown Hook", status = true },
        { type = "label", id = "duration", label = "[WAIT] Device Duration Hook", status = true },
        { type = "label", id = "consumable", label = "[WAIT] Consumable Amount Hook", status = true },
        { type = "label", id = "loot", label = "[WAIT] Loot Automation", status = true },
        { type = "label", id = "persist", label = "[WAIT] Persistence", status = true },
        { type = "label", id = "input", label = "[WAIT] Input / Hotkeys", status = true },
        { type = "label", id = "runtime", label = "[WAIT] Runtime", status = true },
    { type = "label", label = "LIVE TELEMETRY", sectionLabel = true },
    { type = "label", id = "telemetrystatus", label = "[WAIT] TELEMETRY // Waiting for player ship", status = true },
    {
        type = "row", id = "telemetrymetrics", items = {
            { type = "label", id = "telemetrydistance", label = "0,0 m", card = true,
              cardTitle = "TRACKED MOVEMENT*", cardStyle = "metric", fillWeight = 1.2 },
            { type = "label", id = "telemetrysamples", label = "0", card = true,
              cardTitle = "SAMPLES", cardStyle = "data", fillWeight = 0.8 },
        },
    },
    { type = "label", id = "telemetrydelta", label = "--", card = true,
      cardTitle = "POSITION CHANGE  /  LAST SAMPLE (m)", cardStyle = "technical" },
    { type = "label", label = "*Collected only on the DIAGNOSTICS tab; large travel jumps are excluded." },
        { type = "separator" },
        {
            type = "button",
            id = "runscan",
            label = "RUN COMPATIBILITY SCAN",
            tooltip = "Checks Control Deck compatibility and runtime hooks.",
            variant = "success",
            onClick = RunCompatibilityScan,
        },
    },
})

local function RestoreRememberedLocalState()
    Persist.states["cheat.cheatmenu"] = nil

    if not Persist.remember or TrainerMasterEnabled ~= true then
        AutoHarvest.Set(false)
        AP.on = false
        AB.on = false
        _G.__ES2NoCooldown = false
        _G.__ES2InfConsumable = false
        _G.__ES2InfDuration = false
        _G.__ES2FastForwardAnywhere = false
        return
    end

    AutoHarvest.Set(RememberedDefault(SID.loot, "autoharvest"))
    AP.on = RememberedDefault(SID.loot, "autopick")
    AB.on = RememberedDefault(SID.loot, "autoblast")

    _G.__ES2NoCooldown = RememberedDefault(SID.ship, "nocool")
    _G.__ES2InfConsumable = RememberedDefault(SID.ship, "infconsume")
    _G.__ES2InfDuration = RememberedDefault(SID.ship, "infduration")
    _G.__ES2FastForwardAnywhere = RememberedDefault(SID.ship, "fastforward")
end

RestoreRememberedLocalState()

ModMenu.OnOpen(function()
    ItemMgr.CloseEditor()
    ItemMgr.levelSelection = nil
    ItemMgr.fp = nil
    -- The tracking window starts anew whenever the deck is opened.
    SessionTelemetry.previous = nil
    SessionTelemetry.location = nil
    SessionTelemetry.distanceCm = 0
    SessionTelemetry.samples = 0
    -- Credits are never persisted or carried across menu sessions.
    ModMenu.Set(SID.actions, "credit_control", 0)

    UpdatePersistenceStatus()
    UpdateMasterStatus()
    UpdateAllHotkeyWidgets()

    RefreshRefs()

    SyncSwitches()

    if ModMenu.GetTab() == "Stats" then
        RefreshInfo()
    elseif ModMenu.GetTab() == "Diagnostics" then
        RefreshDiagnosticTelemetry()
    elseif ModMenu.GetTab() == "Items" then
        ItemMgr.fp = nil
        ItemMgr.Tick(true)
    end
    RunCompatibilityScan()

    TakeCursor()

    if NeedReapply and not REAPPLY_ENABLED then
        NeedReapply = false
        local rn = 0
        for id, handler in pairs(REAPPLY) do
            local on = nil
            pcall(function() on = ModMenu.Get(SID.ship, id) end)
            if on == true then handler(true); rn = rn + 1 end
        end

    end

end)

-- Quicksave bridge ----------------------------------------------------------
-- EVERSPACE 2 handles F5 itself; we do not create a second save routine here.
-- When "Always Allow Saving" is ON but the built-in cheat subsystem is OFF,
-- briefly expose bCheatsEnabled while the native F5 input is being processed.
-- This preserves the safe "cheat menu OFF" behavior during normal gameplay.
local QuickSaveBridgeGen = 0
local QuickSaveBridgeMs = 300

local quickSaveKey = FindKey("F5")
if quickSaveKey then
    RegisterKeyBind(quickSaveKey, function()
        if TrainerMasterEnabled ~= true then return end

        local alwaysSaveOn = false
        local builtInMenuOn = false

        pcall(function()
            alwaysSaveOn = (ModMenu.Get(SID.cheat, "alwayssave") == true)
        end)
        pcall(function()
            builtInMenuOn = (ModMenu.Get(SID.cheat, "cheatmenu") == true)
        end)

        -- If the bypass is not requested, or the built-in cheat subsystem is
        -- already enabled, let the game's native F5 behavior run untouched.
        if not alwaysSaveOn or builtInMenuOn then return end

        RefreshRefs()
        local gi = GetGI()
        if not Valid(gi) then return end

        local okRead, previous = pcall(function()
            return gi.bCheatsEnabled
        end)
        if not okRead or type(previous) ~= "boolean" or previous == true then
            return
        end

        local okSet = pcall(function()
            gi.bCheatsEnabled = true
        end)
        if not okSet then return end

        QuickSaveBridgeActive = true
        QuickSaveBridgeGen = QuickSaveBridgeGen + 1
        local myGen = QuickSaveBridgeGen

        local restoreFn
        restoreFn = PinOnce(function()
            if myGen ~= QuickSaveBridgeGen then return end

            RefreshRefs()
            local currentGI = GetGI()
            if not Valid(currentGI) then return end

            -- Never turn cheats off behind the user's back if they enabled the
            -- session-only Built-in Cheat Menu during this short window.
            local menuNowOn = false
            pcall(function()
                menuNowOn = (ModMenu.Get(SID.cheat, "cheatmenu") == true)
            end)

            QuickSaveBridgeActive = false

            -- If Shift fast-forward currently owns the temporary cheat gate,
            -- leave it enabled; that bridge will turn it off on Shift release.
            if not menuNowOn and not FastForwardBridgeActive then
                pcall(function()
                    currentGI.bCheatsEnabled = previous
                end)
            end
        end)

        ExecuteInGameThreadWithDelay(QuickSaveBridgeMs, restoreFn)
    end)
end

-- Shift fast-forward bridge -------------------------------------------------
-- Shift is a modifier in UE4SS and cannot be used reliably as a standalone
-- RegisterKeyBind key, so poll Unreal's native IsInputKeyDown(FKey) instead.
local function MakeEngineFKey(name)
    if not UEHelpers or type(UEHelpers.FindOrAddFName) ~= "function" then
        return nil
    end

    local ok, fname = pcall(function()
        return UEHelpers.FindOrAddFName(name)
    end)
    if not ok or fname == nil then return nil end
    return { KeyName = fname }
end

local LeftShiftFKey = MakeEngineFKey("LeftShift")
local RightShiftFKey = MakeEngineFKey("RightShift")

local function IsEngineKeyDown(pc, fkey)
    if not Valid(pc) or fkey == nil then return false end

    local ok, result = pcall(function()
        return pc:IsInputKeyDown(fkey) == true
    end)
    if ok then return result == true end

    -- Some UE4SS builds accept the FName instead of an FKey table.
    if fkey.KeyName ~= nil then
        ok, result = pcall(function()
            return pc:IsInputKeyDown(fkey.KeyName) == true
        end)
        if ok then return result == true end
    end

    return false
end

local function SetFeatureFromHotkey(action)
    local info = ControlRegistry[action]
    if info == nil then return end

    local current = false
    pcall(function()
        current = (ModMenu.Get(info.sid, info.id) == true)
    end)
    local newState = not current

    ProgrammaticSetGuard = true
    pcall(function() ModMenu.Set(info.sid, info.id, newState) end)
    ProgrammaticSetGuard = false

    SaveCheatState(info.sid, info.id, newState)

    if TrainerMasterEnabled == true and info.handler then
        InvokeControlHandler(action, info.handler, newState, "HOTKEY")
    end
end

local function TriggerHotkeyAction(action)
    if action == "master" then
        SetTrainerMasterEnabled(not TrainerMasterEnabled, true)
        return
    end

    SetFeatureFromHotkey(action)
end

local function ActionForHotkey(keyName)
    if type(keyName) ~= "string" then return nil end

    for action, boundKey in pairs(Persist.hotkeys) do
        if boundKey == keyName then
            if action == "master" or ControlRegistry[action] ~= nil then
                return action
            end
        end
    end

    return nil
end

-- Runtime key registration --------------------------------------------------
-- Only keys that are actually assigned get RegisterKeyBind callbacks. This is
-- intentionally less invasive than registering the entire keyboard.
local BindableKeyByName = {}
for _, entry in ipairs(BINDABLE_KEYBOARD_KEYS) do
    BindableKeyByName[entry.name] = entry.key
end

local RegisteredRuntimeKeys = {}
local RegisteredKeyboardHotkeys = 0

EnsureRuntimeKeyRegistered = function(keyName)
    if type(keyName) ~= "string" or keyName == "" then return false end
    if RegisteredRuntimeKeys[keyName] then return true end

    local keyObj = BindableKeyByName[keyName]
    if keyObj == nil then
        keyObj = FindKey(keyName)
    end
    if keyObj == nil then return false end

    local ok = pcall(function()
        RegisterKeyBind(keyObj, function()
            if ModMenu.IsOpen() then return end

            local action = ActionForHotkey(keyName)
            if action ~= nil then
                pcall(TriggerHotkeyAction, action)
            end
        end)
    end)

    if ok then
        RegisteredRuntimeKeys[keyName] = true
        RegisteredKeyboardHotkeys = RegisteredKeyboardHotkeys + 1
        return true
    end

    return false
end

for _, keyName in pairs(Persist.hotkeys) do
    if type(keyName) == "string" and keyName ~= "" then
        pcall(EnsureRuntimeKeyRegistered, keyName)
    end
end

-- DEL clears the selected binding while the menu is open.
do
    local deleteKey = FindKey("DELETE")
    if deleteKey == nil then deleteKey = FindKey("DEL") end

    if deleteKey ~= nil then
        pcall(function()
            RegisterKeyBind(deleteKey, function()
                if not ModMenu.IsOpen() then return end

                local action = HotkeyCaptureAction
                if action ~= nil then
                    ClearHotkey(action)
                end
            end)
        end)
    end
end

-- Dynamic in-menu keyboard capture ----------------------------------------
-- Scan only while a hotkey badge is selected. Outside capture mode this loop
-- exits immediately and does no keyboard work.
local CaptureDown = {}
local CaptureFallbackFKeys = {}

local function CaptureKeyDown(pc, entry)
    if not Valid(pc) or entry == nil then return false end

    if entry.key ~= nil then
        local ok, down = pcall(function()
            return pc:IsInputKeyDown(entry.key) == true
        end)
        if ok then return down == true end
    end

    local fallback = CaptureFallbackFKeys[entry.name]
    if fallback == nil then
        fallback = MakeEngineFKey(entry.name)
        CaptureFallbackFKeys[entry.name] = fallback or false
    elseif fallback == false then
        fallback = nil
    end

    if fallback ~= nil then
        local ok, down = pcall(function()
            return pc:IsInputKeyDown(fallback) == true
        end)
        if ok then return down == true end
    end

    return false
end

local function DynamicHotkeyCapturePoll()
    if HotkeyCaptureAction == nil or not ModMenu.IsOpen() then
        CaptureDown = {}
        return
    end

    local pc = GetPC()
    if not Valid(pc) then return end

    for _, entry in ipairs(BINDABLE_KEYBOARD_KEYS) do
        local down = CaptureKeyDown(pc, entry)
        local wasDown = CaptureDown[entry.name] == true

        if down and not wasDown then
            local action = HotkeyCaptureAction
            CaptureDown = {}
            AssignHotkey(action, entry.name)
            return
        end

        CaptureDown[entry.name] = down
    end
end

local CapturePollMs = 35
local okCapturePoll, CapturePollHandle =
    pcall(LoopInGameThreadWithDelay, CapturePollMs, PinFn(DynamicHotkeyCapturePoll))

if not okCapturePoll or not CapturePollHandle then
    LoopAsync(CapturePollMs, PinFn(function()
        ExecuteInGameThread(DynamicHotkeyCapturePoll)
    end))
end

local function ReleaseFastForwardBridge()
    if not FastForwardBridgeActive then return end
    FastForwardBridgeActive = false

    -- Never disable cheats if the user explicitly enabled the session-only
    -- Built-in Cheat Menu, or if F5 still needs the temporary cheat gate.
    local menuOn = false
    pcall(function()
        menuOn = (ModMenu.Get(SID.cheat, "cheatmenu") == true)
    end)
    if menuOn or QuickSaveBridgeActive then return end

    RefreshRefs()
    local gi = GetGI()
    if Valid(gi) then
        pcall(function() gi.bCheatsEnabled = false end)
    end
end

local function FastForwardPoll()
    if TrainerMasterEnabled ~= true then
        ReleaseFastForwardBridge()
        return
    end

    if _G.__ES2FastForwardAnywhere ~= true then
        ReleaseFastForwardBridge()
        return
    end

    RefreshRefs()
    local pc = GetPC()
    if not Valid(pc) then
        ReleaseFastForwardBridge()
        return
    end

    local shiftDown = IsEngineKeyDown(pc, LeftShiftFKey)
                   or IsEngineKeyDown(pc, RightShiftFKey)

    local menuOn = false
    pcall(function()
        menuOn = (ModMenu.Get(SID.cheat, "cheatmenu") == true)
    end)

    -- If the built-in cheat subsystem is intentionally enabled, the game
    -- already grants fast-forward everywhere; do not interfere with it.
    if menuOn then
        FastForwardBridgeActive = false
        return
    end

    if shiftDown then
        local gi = GetGI()
        if not Valid(gi) then return end

        -- Keep the gate true for the full duration of the held Shift key.
        -- Reasserting it also makes this robust if another short-lived bridge
        -- (such as F5) finishes while Shift is still down.
        pcall(function() gi.bCheatsEnabled = true end)
        FastForwardBridgeActive = true
    else
        ReleaseFastForwardBridge()
    end
end

local FastForwardPollMs = 50
local okFastForwardPoll, FastForwardPollHandle =
    pcall(LoopInGameThreadWithDelay, FastForwardPollMs, PinFn(FastForwardPoll))

if not okFastForwardPoll or not FastForwardPollHandle then
    LoopAsync(FastForwardPollMs, PinFn(function()
        ExecuteInGameThread(FastForwardPoll)
    end))
end

local escKey = FindKey("ESCAPE")
if escKey then
    RegisterKeyBind(escKey, function()
        if HotkeyCaptureAction ~= nil then
            HotkeyCaptureAction = nil
                    UpdateAllHotkeyWidgets()
        end

        if ModMenu.IsOpen() then ModMenu.Close() end
    end)
end

do -- Scope polling internals to stay below UE4SS Lua 200-local limit.

local PollMs = 200
local Ticks = 0
local WasOpen = false
local LastVisibleTab = nil
local TabTicks = 0

local function PollTick()
    local isOpen = ModMenu.IsOpen()
    if WasOpen and not isOpen then
        pcall(ReleaseCursor)
    end
    WasOpen = isOpen
    if not isOpen then
        LastVisibleTab = nil
        return
    end

    Ticks = Ticks + 1
    local tab = ModMenu.GetTab()
    if tab ~= LastVisibleTab then
        LastVisibleTab = tab
        TabTicks = 0
        -- Never bridge gaps spent on another tab into a telemetry distance.
        SessionTelemetry.previous = nil
        if tab == "Items" then
            ItemMgr.fp = nil
            ItemMgr.Tick(true)
        end
        if tab == "Diagnostics" then
            SessionTelemetry.location = nil
            SessionTelemetry.distanceCm = 0
            SessionTelemetry.samples = 0
        end
    end
    TabTicks = TabTicks + 1
    local ok, err = pcall(function()
        if tab == "Stats" and TabTicks % 3 == 1 then
            RefreshInfo()
        elseif tab == "Diagnostics" and TabTicks % 3 == 1 then
            RefreshDiagnosticTelemetry()
        elseif tab == "Items" and TabTicks % 5 == 0 then
            ItemMgr.Tick(false)
        end
        if next(Pending) and Ticks % 3 == 0 then CheckPending() end
        if Ticks % 6 == 0 then VerifyContainerRowsTick() end
    end)
end

local okPoll, PollHandle = pcall(LoopInGameThreadWithDelay, PollMs, PinFn(PollTick))

if not okPoll or not PollHandle then
    LoopAsync(PollMs, PinFn(function()
        ExecuteInGameThread(PollTick)
    end))
end

end -- poll internals

local ReapplyId = 0

local function ReapplyAll()
    if TrainerMasterEnabled ~= true then return end

    local n = 0

    for id, handler in pairs(REAPPLY) do
        local on = nil
        pcall(function() on = ModMenu.Get(SID.ship, id) end)
        if on == true then

            handler(true)

            n = n + 1
        end
    end

    -- Reapply GameInstance-backed switches that are currently ON.
    for id, attr in pairs(CHEAT_FLAG) do
        -- The built-in cheat menu is deliberately session-only and is never
        -- auto-reapplied after loading/changing location.
        if id ~= "cheatmenu" then
            local sid = SW_OWNER[id]
            if sid ~= nil then
                local on = nil
                pcall(function() on = ModMenu.Get(sid, id) end)
                if on == true then
                    pcall(function() SetCheatFlag(attr, true) end)
                end
            end
        end
    end

    local alwaysSaveOn = nil
    pcall(function() alwaysSaveOn = ModMenu.Get(SID.cheat, "alwayssave") end)
    if alwaysSaveOn == true then
        pcall(function() SetAlwaysAllowSaving(true) end)
    end

end

local function TryReapply(id, attempt)

    if id ~= ReapplyId then

        return
    end
    if attempt > 15 then

        return
    end
    local pc = GetPC()
    local pawn = nil
    if pc then pcall(function() pawn = pc.Pawn end) end

    if not Valid(pawn) then

        local f
        f = PinOnce(function() TryReapply(id, attempt + 1) end)
        ExecuteWithDelay(2000, f)
        return
    end

    ReapplyAll()

end

if REAPPLY_ENABLED then
    local okh, errh = pcall(function()
        RegisterHook("/Script/Engine.PlayerController:ClientRestart", function(self)

            ItemMgr.CloseEditor()
            ItemMgr.levelSelection = nil
            AutoHarvest.Reset()
            ResetAutoPickPending(true)
            AB.seen, CT.fp = {}, nil
            NeedReapply = true
            AB.total, AB.calls, AB.dup, AB.done = 0, 0, 0, 0
            __durBench, __consumeBench = {}, {}
            __durLast, __durBusy = {}, false
            FastForwardBridgeActive = false
            QuickSaveBridgeActive = false

            if AB.on == true then
                LoadGen = LoadGen + 1
                local gen = LoadGen
                local f
                f = PinOnce(function()
                    WaitLoadThenBlast(gen, -1, 1)
                end)
                ExecuteInGameThreadWithDelay(1500, f)
            end

            local pc = nil
            pcall(function() pc = self:get() end)

            if not Valid(pc) then

                pcall(function() if self:IsValid() then pc = self end end)

            end
            if Valid(pc) then
                Ref.PC = pc

            else

            end
            ReapplyId = ReapplyId + 1

            TryReapply(ReapplyId, 1)

        end)
    end)
    Compat.clientRestartHook = okh == true
    Compat.clientRestartError = nil
    if not okh then Compat.clientRestartError = errh end
else

    local okh, errh = pcall(function()
        RegisterHook("/Script/Engine.PlayerController:ClientRestart", function(self)

            ItemMgr.CloseEditor()
            ItemMgr.levelSelection = nil
            AutoHarvest.Reset()
            ResetAutoPickPending(true)
            AB.seen, CT.fp = {}, nil

            NeedReapply = true

            AB.total, AB.calls, AB.dup, AB.done = 0, 0, 0, 0
            __durBench, __consumeBench = {}, {}
            __durLast, __durBusy = {}, false
            FastForwardBridgeActive = false
            QuickSaveBridgeActive = false

            if AB.on == true then
                LoadGen = LoadGen + 1
                local gen = LoadGen
                local f
                f = PinOnce(function()
                    WaitLoadThenBlast(gen, -1, 1)
                end)
                ExecuteInGameThreadWithDelay(1500, f)
            end
        end)
    end)
    Compat.clientRestartHook = okh == true
    Compat.clientRestartError = nil
    if not okh then Compat.clientRestartError = errh end
end

local function RealObj(p)
    if p == nil then return nil end
    local o = p
    pcall(function() if p.get then o = p:get() end end)
    return o
end

local okr, errr = pcall(RegisterHook, "/Script/ES2.DeviceBase:GetRemainingCoolDownRatio",
    function(self, ...)
        if _G.__ES2NoCooldown ~= true then return end

        local obj = RealObj(self)
        if not obj then return end

        pcall(function() obj:ClearCooldowns() end)
        pcall(function() obj:SetRemainingCooldownRatio(0.0) end)
    end)
Compat.deviceCooldownHook = okr == true
Compat.deviceCooldownError = nil
if not okr then Compat.deviceCooldownError = errr end

local okq, errq = pcall(RegisterHook, "/Script/ES2.DeviceBase:GetRemainingDeviceDurationRatio",
    function(self, ...)
        if _G.__ES2InfDuration ~= true or __durBusy then return end
        local obj = RealObj(self)
        if not obj then return end
        local key = nil
        pcall(function() key = obj:GetAddress() end)
        if not key then return end
        local now = os.clock()
        local last = __durLast[key]
        -- Per-device throttle: a device must not prevent a different device
        -- from receiving its refresh in the same 10ms window.
        if last and now - last < 0.01 then return end
        __durLast[key] = now
        __durBusy = true
        local ok = pcall(function()
            local rem = obj:GetRemainingDeviceDuration()
            if type(rem) ~= "number" then return end
            if rem <= 0 then __durBench[key] = nil; return end
            local base = __durBench[key]
            if base == nil or rem > base then
                __durBench[key] = rem
            elseif rem < base then
                obj:ChangeRemainingDeviceDuration(base - rem)
            end
        end)
        __durBusy = false
        if not ok then __durBench[key] = nil end
    end,
    function(self, ...)
        -- The upstream build also tops up the displayed ratio. Only while ON.
        -- The native duration is extended by the pre-hook above.
        if _G.__ES2InfDuration ~= true then return end
        return 1.0
    end)
Compat.deviceDurationHook = okq == true
Compat.deviceDurationError = nil
if not okq then Compat.deviceDurationError = errq end

local okc, errc = pcall(RegisterHook, "/Script/ES2.Item:GetRemainingCoolDownRatio",
    function(self, ...)
        if _G.__ES2InfConsumable ~= true then return end
        local obj = RealObj(self)
        if not obj then return end
        local key, cur = nil, nil
        pcall(function() key = obj:GetAddress() end)
        pcall(function() cur = obj.Amount end)
        if not key or type(cur) ~= "number" then return end
        local bench = __consumeBench[key]
        if bench == nil then

            local b = (cur < 2) and 2 or cur
            __consumeBench[key] = b
            if cur < b then pcall(function() obj.Amount = b end) end
        elseif cur > bench then
            __consumeBench[key] = cur
        elseif cur < bench then
            pcall(function() obj.Amount = bench end)
        end
    end)
Compat.consumableHook = okc == true
Compat.consumableError = nil
if not okc then Compat.consumableError = errc end

-- If the mod is loaded while a save is already active, apply remembered
-- GameInstance/Pawn cheats without waiting for the next ClientRestart.
if Persist.remember and TrainerMasterEnabled then
    local f
    f = PinOnce(function()
        RefreshRefs()
        ReapplyId = ReapplyId + 1
        TryReapply(ReapplyId, 1)

        if AB.on == true then
            pcall(BlastExisting)
        end
    end)
    ExecuteInGameThreadWithDelay(1500, f)
end

-- Refresh diagnostics after all hook registrations have completed.
do
    local f
    f = PinOnce(function()
        pcall(RunCompatibilityScan)
    end)
    ExecuteInGameThreadWithDelay(2000, f)
end
