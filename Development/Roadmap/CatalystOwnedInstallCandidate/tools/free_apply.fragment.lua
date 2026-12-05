        -- CATALYST_FREE_APPLY_BEGIN: zero-cost reflected native path, first-install kinetic test.
        local freeAttempts={}
        local function freeEligible(item,state,catalyst)
            return state and state.arrayName=="Cargo" and state.catalystCount==0
                and length(ReadProp(item,"InstalledChipIDs"))==0
                and FTextStr(ReadProp(item,"AffixID"))=="None"
                and (catalyst=="catalyst_damage_uncommon" or catalyst=="catalyst_damage_rare")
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
            if not item or not equal(current,state) or not cost or cost.id~=detail.id
                or not equal(cost.state,state) or cost.applicationVerified~=true
                or #cost.application~=0 or not freeEligible(item,state,detail.id) then return end
            items[#items+1]={type="label",label="CATALYST ACTIONS — first-install kinetic test",sectionLabel=true}
            items[#items+1]={type="label",label="INSTALL OWNED uses one catalyst. APPLY FREE uses neither a catalyst nor materials. Both require unequipped equipment without an affix, chips or existing catalysts."}
            items[#items+1]={type="button",id="im_cat_install_owned",label="INSTALL OWNED",variant="success",
                tooltip="Consumes one owned catalyst. No crafting materials are spent.",
                enabled=cost.owned>0 and not freeAttempts[attemptKey(state)],onClick=function() CatalystInspector.ApplyOwned(detail) end}
            items[#items+1]={type="button",id="im_cat_apply_free",label="APPLY FREE",variant="warning",
                enabled=not freeAttempts[attemptKey(state)],onClick=function() CatalystInspector.ApplyFree(detail) end}
        end
        -- CATALYST_FREE_APPLY_END
