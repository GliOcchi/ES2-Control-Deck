 native read-only preflight; no crafting effects.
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
