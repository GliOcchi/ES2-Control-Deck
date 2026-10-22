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
