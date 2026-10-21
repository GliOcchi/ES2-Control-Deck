    -- ATTRIBUTE_ROLL_CANDIDATE_BEGIN: build-time fragment, inlined in main.lua.
    local AttributeEditor = {}
    do
        local allowed={}
        for _,name in ipairs(CATS[1].arrays) do allowed[name]=true end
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
            if not count or not finite(index) or index<1 or index>count or index~=math.floor(index) then return nil end
            local attribute=ArrayAt(attributes,index)
            local id=FTextStr(ReadProp(attribute,"ItemAttributeID"))
            local pointer=address(attribute)
            if not id or id=="None" or id=="" or not pointer then return nil end
            local occurrences=0
            for i=1,count do
                local other=FTextStr(ReadProp(ArrayAt(attributes,i),"ItemAttributeID"))
                if other and other:lower()==id:lower() then occurrences=occurrences+1 end
            end
            if occurrences~=1 then return nil end
            local value=ReadProp(attribute,"Value")
            if length(ReadProp(value,"Modifiers"))~=0 then return nil end
            local lo,hi=ReadProp(attribute,"MinValue"),ReadProp(attribute,"MaxValue")
            local base,position=ReadProp(value,"BaseValue"),ReadProp(attribute,"ValuePositionInRange")
            if not (finite(lo) and finite(hi) and finite(base) and finite(position))
                or hi<=lo or not finite(hi-lo) or position<0 or position>1 then return nil end
            -- The native setter divides in float32, unlike Lua's double arithmetic.
            local width=hi-lo
            if math.abs(lo)>3.4028234663852886e38 or math.abs(hi)>3.4028234663852886e38
                or width>3.4028234663852886e38 or width<1.1754943508222875e-38 then return nil end
            local restored=lo+(hi-lo)*position
            if not finite(restored) or math.abs(restored-base)>math.max(0.00001,math.abs(base)*0.00001) then return nil end
            return attribute,{index=index,count=count,id=id,address=pointer,min=lo,max=hi,base=base,position=position}
        end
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
            if not finite(percent) or percent<0 or percent>100 then report("[WARN] Enter a range position from 0 to 100%."); return end
            ItemMgr.attributeBusy=true
            local fn=PinOnce(function()
                local ok,err=pcall(function()
                    if TrainerMasterEnabled~=true or not ModMenu.IsOpen() or ModMenu.GetTab()~="Items"
                        or ItemMgr.view~="cargo" or ItemMgr.attributeSelection~=selection then return end
                    ItemMgr.attributeSelection=nil -- Consume before native effects or delegates.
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
                        report("[OK] Attribute range position updated to "..tostring(percent).."%.")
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
            items[#items+1]={type="label",label="Position within each native range (0–100%). Lower may be better for some attributes."}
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
                        {type="label",label=name,fill=true},
                        {type="number",id=field,label="%",default=snapshot.position*100,min=0,max=100,fieldWidth=70},
                        {type="button",id="im_attr_apply"..index,label="APPLY",variant="warning",
                            onClick=function() AttributeEditor.Apply(selection,snapshot,field) end},
                    }}
                end
            end
            if editable==0 then items[#items+1]={type="label",label="No editable native ranges on this item."} end
        end
    end
    -- ATTRIBUTE_ROLL_CANDIDATE_END
