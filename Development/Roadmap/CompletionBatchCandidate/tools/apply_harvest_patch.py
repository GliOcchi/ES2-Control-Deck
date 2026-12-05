"""Generate a bounded inline mineral-harvesting experiment from the stable Lua."""
from pathlib import Path
import argparse
ROOT=Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline',type=Path,default=ROOT.parents[1]/'ControlDeck/CheatMenu/Scripts/main.lua')
source=parser.parse_args().baseline.read_text(encoding='utf-8')
code=r'''-- HARVEST_CANDIDATE_BEGIN: inline; no extension loader.
local AutoHarvest = { on=false, entries={}, seen={}, cursor=1, scanPending=false, calls=0 }
do
    local function finite(n)
        return type(n)=="number" and n==n and n~=math.huge and n~=-math.huge
    end
    local function address(obj)
        if not Valid(obj) then return nil end
        local ok,n=pcall(function() return obj:GetAddress() end)
        return ok and n~=nil and n~=0 and tostring(n) or nil
    end
    local function world(obj)
        local level,w=nil,nil
        pcall(function() level=obj:GetLevel(); w=level.OwningWorld end)
        return address(w)
    end
    local function add(obj)
        if not AutoHarvest.on or #AutoHarvest.entries>=2048 then return end
        local key=address(obj)
        if not key or AutoHarvest.seen[key] then return end
        AutoHarvest.seen[key]=true
        AutoHarvest.entries[#AutoHarvest.entries+1]={obj=obj,key=key,grace=4}
    end
    function AutoHarvest.Reset()
        AutoHarvest.entries,AutoHarvest.seen={},{}
        AutoHarvest.cursor=1
        AutoHarvest.scanPending=AutoHarvest.on
    end
    function AutoHarvest.Set(on)
        on=on and true or false
        if AutoHarvest.on==on then return end
        AutoHarvest.on=on
        AutoHarvest.Reset()
        print("[ES2 Control Deck] Auto-Harvest " .. (on and "ON" or "OFF") .. "; range=2km")
    end
    function AutoHarvest.Tick()
        if not AutoHarvest.on or TrainerMasterEnabled~=true then return end
        local pawn=GetPlayerPawn()
        if not Valid(pawn) then return end
        local playerWorld=world(pawn)
        if not playerWorld then return end
        local pos=nil
        pcall(function() pos=pawn:K2_GetActorLocation() end)
        if not pos or not (finite(pos.X) and finite(pos.Y) and finite(pos.Z)) then return end
        local base=StaticFindObject("/Script/ES2.MinableBase")
        if not Valid(base) then return end
        if AutoHarvest.scanPending then
            -- One discovery pass per activation/travel, never a periodic Actor scan.
            AutoHarvest.scanPending=false
            local ok,all=pcall(FindAllOf,"MinableBase")
            if ok and all then for i=1,math.min(#all,2048) do add(all[i]) end end
        end
        local list=AutoHarvest.entries
        local limit=math.min(#list,64)
        local calls=0
        for _=1,limit do
            if #list==0 then break end
            if AutoHarvest.cursor>#list then AutoHarvest.cursor=1 end
            local index=AutoHarvest.cursor
            local entry=list[index]
            local obj=entry.obj
            local remove=false
            local ok,native=pcall(function() return Valid(obj) and obj:IsA(base) end)
            if not ok or native~=true or address(obj)~=entry.key then
                remove=true
            else
                local ownerWorld=world(obj)
                if ownerWorld and ownerWorld~=playerWorld then
                    remove=true
                else
                    local remaining,percentage,location=nil,nil,nil
                    pcall(function() remaining=obj.RemainingYield end)
                    pcall(function() percentage=obj.MinedPercentage end)
                    pcall(function() location=obj:K2_GetActorLocation() end)
                    if finite(percentage) and percentage>=1 then
                        remove=true
                    elseif not finite(remaining) or remaining<=0 or not ownerWorld then
                        entry.grace=entry.grace-1
                        remove=entry.grace<=0
                    elseif percentage==nil or (finite(percentage) and percentage>=0 and percentage<1) then
                        if location and finite(location.X) and finite(location.Y) and finite(location.Z) then
                            local dx,dy,dz=location.X-pos.X,location.Y-pos.Y,location.Z-pos.Z
                            local distance=dx*dx+dy*dy+dz*dz
                            if finite(distance) and distance<=200000*200000 then
                                -- This is the native mining-progress event, not loot creation.
                                local called=pcall(function() obj:OnAutoHarvesting() end)
                                AutoHarvest.calls=AutoHarvest.calls+1
                                calls=calls+1
                                if AutoHarvest.calls<=8 then
                                    local after=nil
                                    pcall(function() after=obj.RemainingYield end)
                                    print("[ES2 Control Deck] Auto-Harvest sample owner=" .. entry.key
                                        .. " yield=" .. tostring(remaining) .. "->" .. tostring(after)
                                        .. " call_ok=" .. tostring(called))
                                end
                                if not called then remove=true end -- Never repeat a failed native event.
                            end
                        end
                    end
                end
            end
            if remove then
                AutoHarvest.seen[entry.key]=nil
                list[index]=list[#list]
                list[#list]=nil
            else
                AutoHarvest.cursor=index+1
            end
            if calls>=4 then break end
        end
    end
    -- Native class exists before Lua startup; inheritance covers its BP children.
    local ok=pcall(NotifyOnNewObject,"/Script/ES2.MinableBase",add)
    if not ok then print("[ES2 Control Deck] Auto-Harvest notification unavailable; activation scan only.") end
    local tick=PinFn(function()
        local ok,err=pcall(AutoHarvest.Tick)
        if not ok then
            AutoHarvest.Set(false)
            print("[ES2 Control Deck] Auto-Harvest stopped: " .. tostring(err))
        end
    end)
    local ok,handle=pcall(LoopInGameThreadWithDelay,500,tick)
    if not ok or not handle then
        LoopAsync(500,PinFn(function() ExecuteInGameThread(tick) end))
    end
end
-- HARVEST_CANDIDATE_END

'''
anchor='local LoadGen = 0'
assert source.count(anchor)==1
source=source.replace(anchor,code+anchor)
source=source.replace('        Sw("autoblast", "Auto-Open Containers", SetAutoBlast, SID.loot),',
    '        Sw("autoblast", "Auto-Open Containers", SetAutoBlast, SID.loot),\n        Sw("autoharvest", "Auto-Harvest Minerals  //  2 km", AutoHarvest.Set, SID.loot),')
source=source.replace('    autoblast = "Automatically opens nearby compatible containers.",',
    '    autoblast = "Automatically opens nearby compatible containers.",\n    autoharvest = "Mines nearby minerals through their normal harvesting event. Auto-Collect is independent.",')
old='            AB.seen, AP.seen, CT.fp = {}, {}, nil'
assert source.count(old)==2
source=source.replace(old,'            AutoHarvest.Reset()\n'+old)
source=source.replace('        AP.on = false\n        AB.on = false',
    '        AutoHarvest.Set(false)\n        AP.on = false\n        AB.on = false')
source=source.replace('    AP.on = RememberedDefault(SID.loot, "autopick")',
    '    AutoHarvest.Set(RememberedDefault(SID.loot, "autoharvest"))\n    AP.on = RememberedDefault(SID.loot, "autopick")')
source=source.replace('-- ES2 Control Deck v0.6.3.1 BETA | Item Manager scroll retention + vendor refresh + HugRail',
    '-- ES2 Control Deck v0.6.3.1 BETA | Isolated Auto-Harvest candidate')
with (ROOT/'CheatMenu/Scripts/main.lua').open('w',encoding='utf-8',newline='\n') as out:
    out.write(source)
print('Generated isolated inline Auto-Harvest candidate; stable source unchanged.')
