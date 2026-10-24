    -- CATALYST_INSPECTOR_BEGIN: build-time inline, query only.
    local CatalystInspector = {}
    do
        local allowed={}
        for _,name in ipairs(CATS[1].arrays) do allowed[name]=true end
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
                        compatible[#compatible+1]={id=key,name=FTextStr(ReadProp(entry,"Name")) or key}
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
            for _,entry in ipairs(result.compatible) do
                items[#items+1]={type="label",label=entry.name.." ["..entry.id.."]"}
            end
        end
    end
    -- CATALYST_INSPECTOR_END
