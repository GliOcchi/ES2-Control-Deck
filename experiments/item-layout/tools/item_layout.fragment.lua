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
                variant="secondary",onClick=function() end}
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
                    {type="label",label=row.name,fill=true},
                    {type="label",id=qid,label=CargoText(row.item),width=70},
                }}
                local ok,equipped=pcall(function() return row.item:IsEquipped() end)
                if ok and equipped==false then LevelEditor.Append(cargoBody,row,n) end
            end
            if #cargo==0 then cargoBody[#cargoBody+1]={type="label",label="Cargo is empty."} end
        end
    end
    -- ITEM_LAYOUT_END
