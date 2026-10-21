"""Build a single-purpose inline level editor from the frozen stable script."""
from pathlib import Path
import argparse

ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline',type=Path,default=ROOT.parents[1]/'ControlDeck/CheatMenu/Scripts/main.lua')
source=parser.parse_args().baseline.read_text(encoding='utf-8')
code=r'''    -- LEVEL_EDITOR_CANDIDATE_BEGIN: inline, no runtime module loader.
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

'''
anchor='    function ItemMgr.Select(view)'
assert source.count(anchor)==1
source=source.replace(anchor,code+anchor)
row_anchor='group[#group+1] = { item=item, name=ItemName(item), arrName=arrName, idx=i }'
assert source.count(row_anchor)==1
source=source.replace(row_anchor,'group[#group+1] = { item=item, name=ItemName(item), arrName=arrName, idx=i, inventory=Addr(inv) }')
# Bound diagnostics to changed snapshots, never periodic log spam or mutations.
scan_start=source.index('    local function ScanCargo()')
scan_end=source.index('    local function ScanMaterials()',scan_start)
scan=source[scan_start:scan_end]
scan=scan.replace('        local total = 0','        local total = 0\n        local cargoSlots,cargoValid=0,0',1)
scan=scan.replace('                local n = ArrayLen(arr)','                local n = ArrayLen(arr)\n                if arrName=="Cargo" then cargoSlots=n end',1)
scan=scan.replace('                    if Valid(item) then','                    if Valid(item) then\n                        if arrName=="Cargo" then cargoValid=cargoValid+1 end',1)
anchor='        return rows, table.concat(parts, "|"), nil, total'
assert scan.count(anchor)==1
scan=scan.replace(anchor,'''        local fingerprint=table.concat(parts, "|")
        if LevelCargoDiagnostics.last~=fingerprint and LevelCargoDiagnostics.count<8 then
            LevelCargoDiagnostics.last=fingerprint
            LevelCargoDiagnostics.count=LevelCargoDiagnostics.count+1
            print("[ES2 Control Deck] LEVEL_CARGO inventory="..Addr(inv).." slots="..cargoSlots.." valid="..cargoValid)
        end
        return rows, fingerprint, nil, total''')
source=source[:scan_start]+'    local LevelCargoDiagnostics={count=0}\n'+scan+source[scan_end:]
source=source.replace('        ItemMgr.view = view','        ItemMgr.levelSelection = nil\n        ItemMgr.view = view')
source=source.replace('{type="label",id="im_status",label=""}', '{type="label",id="im_status",label=ItemMgr.levelStatus or ""}')
source=source.replace('SHIP CARGO  /  READ ONLY','SHIP CARGO  /  EQUIPMENT LEVEL EDITOR')
source=source.replace('Live contents of your currently selected ship. No editing.',
                      'Unequip equipment before editing its level. Other cargo remains read only.')
anchor='''                                {type="label",id=qid,label=CargoText(e.item),width=70},
                            }}'''
assert source.count(anchor)==1
source=source.replace(anchor,anchor+'\n                            LevelEditor.Append(items,e,n)')
old='            AB.seen, AP.seen, CT.fp = {}, {}, nil'
assert source.count(old)==2
source=source.replace(old,'            ItemMgr.levelSelection = nil\n'+old)
source=source.replace('local function DisableAllRuntimeEffects()',
                      'local function DisableAllRuntimeEffects()\n    ItemMgr.levelSelection = nil')
source=source.replace('ModMenu.OnOpen(function()',
                      'ModMenu.OnOpen(function()\n    ItemMgr.levelSelection = nil\n    ItemMgr.fp = nil')
source=source.replace('-- ES2 Control Deck v0.6.3.1 BETA | Item Manager scroll retention + vendor refresh + HugRail',
                      '-- ES2 Control Deck v0.6.3.1 BETA | Isolated equipment level candidate')
with (ROOT/'CheatMenu/Scripts/main.lua').open('w',encoding='utf-8',newline='\n') as out:
    out.write(source)
print('Generated isolated native equipment level editor; stable source unchanged.')
