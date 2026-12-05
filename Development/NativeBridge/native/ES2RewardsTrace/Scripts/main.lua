-- Temporary read-only observer of native reward UFunctions. No gameplay writes.
-- All callbacks deliberately return nil to preserve the engine's return values.
if rawget(_G, "ES2RewardsTraceStarted") then return end
_G.ES2RewardsTraceStarted = true

local TAG = "[ES2RewardsTrace/v0.1.1] "
local LIMIT = 12 -- Per function and phase; at most 120 event records per session.
local sequence = 0
local counts, reported_errors, xp_scopes = {}, {}, {}

local function log(message)
    print(TAG .. message .. "\n")
end

local function unwrap(value)
    if value == nil then return nil end
    local ok, inner = pcall(function() return value:get() end)
    if ok then return inner end
    return value
end

local function valid(value)
    if value == nil then return false end
    local ok, result = pcall(function() return value:IsValid() end)
    return ok and result == true
end

local function text(value)
    value = unwrap(value)
    if value == nil then return "nil" end
    local kind = type(value)
    if kind == "number" or kind == "boolean" or kind == "string" then
        return tostring(value)
    end
    local ok, name = pcall(function() return value:GetFullName() end)
    if ok then return tostring(name) end
    ok, name = pcall(function() return value:ToString() end)
    if ok then return tostring(name) end
    return "unavailable"
end

local function read(object, name)
    local ok, value = pcall(function() return object[name] end)
    if ok then return text(value) end
    return "unavailable"
end

local function array_count(object, name)
    local ok, value = pcall(function() return object[name]:GetArrayNum() end)
    if ok and type(value) == "number" then return tostring(value) end
    return "unavailable"
end

local function thread_id()
    if type(GetCurrentThreadId) ~= "function" then return nil end
    local ok, id = pcall(GetCurrentThreadId)
    if not ok or id == nil then return nil end
    -- Pinned UE4SS returns a fresh ThreadId userdata, not a numeric Windows ID.
    -- ToString serializes std::thread::id; userdata identity is not a stable key.
    local converted, key = pcall(function() return id:ToString() end)
    if converted and type(key) == "string" and key ~= "" then return key end
    return nil
end

local function owner_of(component)
    if not valid(component) then return nil end
    local ok, owner = pcall(function() return component:GetOwner() end)
    if ok and valid(owner) then return owner end
    return nil
end

local function describe(component, owner, kind)
    local fields = {"component=" .. text(component), "owner=" .. text(owner)}
    if valid(owner) then fields[#fields + 1] = "NPCLevel=" .. read(owner, "NPCLevel") end
    if valid(component) then
        if kind == "loot" then
            for _, name in ipairs({"RandomLootFromTable", "LootID", "LootQuantityFactor",
                                   "LootRarityBonus", "bEnableLootDrop"}) do
                fields[#fields + 1] = name .. "=" .. read(component, name)
            end
            fields[#fields + 1] = "LootToDrop=" .. array_count(component, "LootToDrop")
            fields[#fields + 1] = "LastSpawnedPickups=" .. array_count(component, "LastSpawnedPickups")
        else
            for _, name in ipairs({"XP", "GainCondition", "NeededPlayerDamageRatio"}) do
                fields[#fields + 1] = name .. "=" .. read(component, name)
            end
        end
    end
    return table.concat(fields, " ")
end

local function emit(key, message)
    local n = counts[key] or 0
    if n >= LIMIT then return end
    counts[key] = n + 1
    sequence = sequence + 1
    log("EVENT seq=" .. sequence .. " " .. key .. " " .. message)
    if n + 1 == LIMIT then log("LIMIT " .. key .. "; further records suppressed") end
end

local function callback(spec, phase)
    return function(context, ...)
        local args = table.pack(...)
        local ok, err = pcall(function()
            local tid = thread_id()
            local component = unwrap(context)
            local owner
            if spec.death then owner = unwrap(args[1])
            elseif spec.key ~= "xp.add" then owner = owner_of(component) end
            if spec.key == "xp.death" and phase == "pre" and tid then
                local stack = xp_scopes[tid] or {}
                xp_scopes[tid] = stack
                -- Store strings only; never keep engine objects across callbacks.
                stack[#stack + 1] = "owner=" .. text(owner) .. " baseXP=" .. read(component, "XP")
            end
            local key = spec.key .. "." .. phase
            if (counts[key] or 0) < LIMIT then
                local detail
                if spec.key == "xp.add" then
                    local stack = tid and xp_scopes[tid]
                    local scope = stack and stack[#stack] or "unassociated"
                    -- Native post callback inserts ReturnValue before the input arguments.
                    local first = phase == "post" and 2 or 1
                    detail = "XP=" .. text(args[first]) .. " xp_death_scope={" .. scope .. "}"
                    if phase == "post" then detail = detail .. " result=" .. text(args[1]) end
                else
                    detail = describe(component, owner, spec.kind)
                    if spec.key == "loot.init" then
                        detail = detail .. " ItemLevelOverride=" .. text(args[1]) .. " Seed=" .. text(args[2])
                    elseif spec.key == "loot.drop" then
                        detail = detail .. " AllowSubsequentDrops=" .. text(args[1])
                    end
                end
                emit(key, "thread=" .. tostring(tid) .. " " .. detail)
            end
        end)
        if spec.key == "xp.death" and phase == "post" then
            local tid = thread_id()
            local stack = tid and xp_scopes[tid]
            if stack then
                stack[#stack] = nil
                if #stack == 0 then xp_scopes[tid] = nil end
            end
        end
        if not ok and not reported_errors[spec.key .. phase] then
            reported_errors[spec.key .. phase] = true
            log("ERROR " .. spec.key .. "." .. phase .. " " .. tostring(err))
        end
        -- Never return pcall's status or a diagnostic value to RegisterHook.
    end
end

local specs = {
    {key="loot.init", kind="loot", path="/Script/ES2.LootDropComponent:InitLootDrop"},
    {key="loot.death", kind="loot", death=true, path="/Script/ES2.LootDropComponent:OwnerHealthDepleted"},
    {key="loot.drop", kind="loot", path="/Script/ES2.LootDropComponent:DropLoot"},
    {key="xp.death", kind="xp", death=true, path="/Script/ES2.XPComponent:OwnerHealthDepleted"},
    {key="xp.add", kind="xp", path="/Script/ES2.GameplayLib:AddXP"},
}

if type(RegisterHook) ~= "function" or type(StaticFindObject) ~= "function" then
    log("ABORT missing UE4SS API; no hooks registered")
    return
end
for _, spec in ipairs(specs) do
    local ok, object = pcall(StaticFindObject, spec.path)
    if not ok or not valid(object) then
        log("ABORT missing " .. spec.path .. "; no hooks registered")
        return
    end
end
local registered = 0
for _, spec in ipairs(specs) do
    local ok, pre, post = pcall(RegisterHook, spec.path, callback(spec, "pre"), callback(spec, "post"))
    if ok then
        registered = registered + 1
        log("HOOK " .. spec.key .. " pre=" .. tostring(pre) .. " post=" .. tostring(post))
    else
        log("ERROR registration " .. spec.path .. " " .. tostring(pre))
    end
end
log("READY hooks=" .. registered .. "/5 read_only=true limit=" .. LIMIT .. "/phase; no reward changes")
