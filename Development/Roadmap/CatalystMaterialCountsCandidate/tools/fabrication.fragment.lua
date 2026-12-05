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
