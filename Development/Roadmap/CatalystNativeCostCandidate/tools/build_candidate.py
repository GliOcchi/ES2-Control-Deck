"""Compose read-only native application quote into the tested navigation build."""
from pathlib import Path
import hashlib
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'NavigationCrashCandidate'
main=(BASE/'CheatMenu/Scripts/main.lua').read_bytes()
ui=(BASE/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()
assert hashlib.sha256(main).hexdigest()=='e2ea944c3d40b8f7b9950e93022cc3aea4aca176a9258d70936092839eb3d008'
assert hashlib.sha256(ui).hexdigest()=='62c6ac7e74c9b2ee41b66e012660df12cd2e517926e526d7a0383ef9403d4af5'
main=main.decode().replace('\r\n','\n')
fragment=(BASE/'tools/crafting_costs.fragment.lua').read_text(encoding='utf-8')
helper=r'''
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
'''
assert fragment.count('        function CatalystInspector.ReadCosts(')==1
new=fragment.replace('        function CatalystInspector.ReadCosts(',helper+'        function CatalystInspector.ReadCosts(')
old='local application=costMap(inventoryLib:GetCraftingResources(7,state.rarity,0,actions,nativeCatalyst))'
assert new.count(old)==1
new=new.replace(old,'local application,applicationVerified=applicationQuote(state.rarity)')
new=new.replace('applicationAffordable=canApply,fabricationAffordable=canFabricate}',
 'applicationAffordable=canApply,fabricationAffordable=canFabricate,applicationVerified=applicationVerified}')
new=new.replace('.." | application_materials="..tostring(canApply)',
 '.." | native_application="..tostring(applicationVerified).." | application_materials="..tostring(canApply)')
new=new.replace('            items[#items+1]={type="label",label="Owned catalysts: "..cost.owned}',
 '''            items[#items+1]={type="label",label="Owned catalysts: "..cost.owned}
            if cost.applicationVerified~=true then
                items[#items+1]={type="label",label="Application costs unavailable. Application remains disabled."}
            end''')
assert fragment in main
main=main.replace(fragment,new)
for name,data in [('CheatMenu/Scripts/main.lua',main.encode()),('shared/ES2TrainerUI/ES2TrainerUI.lua',ui),
                  ('tools/crafting_costs.fragment.lua',new.encode())]:
 p=ROOT/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
 print(name,hashlib.sha256(data).hexdigest())
