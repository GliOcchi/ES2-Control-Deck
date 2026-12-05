-- Read-only eligibility policy. The caller must freshly read every field.
local function category(value)
    if type(value) ~= "string" then return nil end
    value = value:lower()
    if value == "cat_consumable" then return "consumable" end
    if value == "cat_commodity" then return "commodity" end
    return nil
end

local function saleEligibility(item, options)
    if type(item) ~= "table" or type(options) ~= "table" then return nil end
    if item.favorite ~= false or item.equipped ~= false or item.missionRelevant ~= false then return nil end
    if type(item.quantity) ~= "number" or item.quantity ~= item.quantity
        or item.quantity < 1 or item.quantity > 2147483647
        or item.quantity ~= math.floor(item.quantity) then return nil end
    local primary, secondary = category(item.category), category(item.subcategory)
    if primary and secondary and primary ~= secondary then return nil end
    local selected = primary
    if not selected then return nil end
    if selected == "consumable" and options.consumables == true then return selected end
    if selected == "commodity" and options.commodities == true then return selected end
    return nil
end

return saleEligibility
