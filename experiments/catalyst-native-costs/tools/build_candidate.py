"""Compose next read-only test: feedback/rarities plus precise native query status."""
from pathlib import Path
import hashlib,shutil
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'CatalystNativeCostCandidate'
POLISH=ROOT.parent/'ButtonFeedbackCandidate'
def replace(s,old,new):
 assert s.count(old)==1,old[:100]
 return s.replace(old,new)
for source in (BASE/'native').rglob('*'):
 if source.is_file():
  target=ROOT/source.relative_to(BASE);target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
p=ROOT/'native/ES2CatalystCostsNative/src/main.cpp'
s=p.read_text(encoding='utf-8').replace('0.1.0-read-only','0.2.0-read-only').replace('ES2CatalystCosts/0.1','ES2CatalystCosts/0.2')
p.write_text(s,encoding='utf-8',newline='\n')
p=ROOT/'native/ES2CatalystCostsNative/src/cost_reader.cpp';s=p.read_text(encoding='utf-8')
s=replace(s,'struct Snapshot { std::uint32_t count{};', 'struct Snapshot { std::uint32_t count{};std::uint32_t stage{};')
for old,new in [
 ('    using Singleton=U::UObject& (*)();','    result.stage=1;\n    using Singleton=U::UObject& (*)();'),
 ('    U::UObject* templates{};','    result.stage=2;\n    U::UObject* templates{};'),
 ('    auto* property=cls->FindProperty','    result.stage=3;\n    auto* property=cls->FindProperty'),
 ('    auto* key=map_property->GetKeyProp();','    result.stage=4;\n    auto* key=map_property->GetKeyProp();'),
 ('    const auto outer_layout=','    result.stage=5;\n    const auto outer_layout='),
 ('    const auto count=map->Num(),max=map->GetMaxIndex();','    result.stage=6;\n    const auto count=map->Num(),max=map->GetMaxIndex();'),
 ('    if(visited!=count || matches!=1','    result.stage=7;\n    if(visited!=count || matches!=1'),
 ('    const auto cost_layout=','    result.stage=8;\n    const auto cost_layout='),
 ('    const auto n=costs->Num(),max_cost=costs->GetMaxIndex();','    result.stage=9;\n    const auto n=costs->Num(),max_cost=costs->GetMaxIndex();'),
 ('    if(n<1 || n>128','    if(n<0 || n>128'),
 ('    return result.count==static_cast<std::uint32_t>(n);','    result.stage=10;\n    return result.count==static_cast<std::uint32_t>(n);'),
 ('?EXCEPTION_EXECUTE_HANDLER:EXCEPTION_CONTINUE_SEARCH){return false;}\n}\nbool equal',
  '?EXCEPTION_EXECUTE_HANDLER:EXCEPTION_CONTINUE_SEARCH){result.stage|=0x80000000u;return false;}\n}\nbool equal'),
 ('''        if(!gather(rarity,first) || !gather(rarity,second) || !equal(first,second)){
            reason="NATIVE_LAYOUT_OR_COST_UNAVAILABLE";return false;
        }''', '''        if(!gather(rarity,first) || !gather(rarity,second)){
            const auto stage=second.stage ? second.stage : first.stage;
            reason=std::format("NATIVE_{}_STAGE_{}",(stage&0x80000000u)?"READ_FAULT":"QUERY_UNAVAILABLE",stage&0x7fffffffu);
            return false;
        }
        if(!equal(first,second)){reason="NATIVE_DATA_CHANGED";return false;}
        // Only the exact, validated AddCatalystData field can certify zero
        // additional materials. This says nothing about catalyst ownership.
        if(first.count==0){reason="OK_EMPTY";return true;}''')]:s=replace(s,old,new)
p.write_text(s,encoding='utf-8',newline='\n')
main=(POLISH/'CheatMenu/Scripts/main.lua').read_text(encoding='utf-8')
ui=(POLISH/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()
assert hashlib.sha256(ui).hexdigest()=='227a3c0c25bbc2d4f999d5fb85c79367752228d40bc5595a76c567be5be2cda0'
main=replace(main,'            if success~=true or reason~="OK"',
 '            if success==true and reason=="OK_EMPTY" and text=="" then return {},true end\n            if success~=true or reason~="OK"')
main=replace(main,'                    if #applicationRows>0 then canApply=inventoryLib:HasCraftingResources(application) end',
 '                    if #applicationRows>0 then canApply=inventoryLib:HasCraftingResources(application)\n                    elseif applicationVerified then canApply=true end')
main=replace(main,'if #cost[group[1]]==0 then items[#items+1]={type="label",label="No material costs returned. This does not confirm a free action."} end',
 '''if #cost[group[1]]==0 then
                    local message=group[1]=="application" and cost.applicationVerified==true
                        and "No additional materials required. A catalyst is still required."
                        or "Material costs unavailable; this does not confirm a free action."
                    items[#items+1]={type="label",label=message}
                end''')
for name,data in [('CheatMenu/Scripts/main.lua',main.encode()),('shared/ES2TrainerUI/ES2TrainerUI.lua',ui)]:
 p=ROOT/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data);print(name,hashlib.sha256(data).hexdigest())
fragment=main.split('        -- CATALYST_COSTS_BEGIN:',1)[1].split('        -- CATALYST_COSTS_END',1)[0]
(ROOT/'tools/crafting_costs.fragment.lua').write_text(fragment,encoding='utf-8')
workflow=(BASE/'.github/workflows/build-catalyst-costs.yml').read_text(encoding='utf-8')
workflow=workflow.replace('v0.1.0-ReadOnly-Win64','v0.2.0-ReadOnly-Win64')
workflow=replace(workflow,'      - name: Fetch pinned SDK with existing authorized dependency', '''      - name: Reuse pinned SDK compilation in this private repository
        uses: actions/cache@v4
        with:
          path: |
            .ue4ss-src
            .ue4ss-build
          key: es2-costs-sdk-${{ runner.os }}-e3ba1016562d6c0868c410d0a71e88bfcdbf691b-v1
      - name: Fetch pinned SDK with existing authorized dependency''')
workflow=replace(workflow,'          git clone https://github.com/UE4SS-RE/RE-UE4SS.git .ue4ss-src\n          if ($LASTEXITCODE -ne 0) { throw "SDK clone failed" }',
 '''          if (-not (Test-Path -LiteralPath .ue4ss-src/.git)) {
            git clone https://github.com/UE4SS-RE/RE-UE4SS.git .ue4ss-src
            if ($LASTEXITCODE -ne 0) { throw "SDK clone failed" }
          }''')
workflow=replace(workflow,'          Copy-Item -Recurse experiments/catalyst-native-costs/native/ES2CatalystCostsNative .ue4ss-src/cppmods/ES2CatalystCostsNative',
 '''          $target = '.ue4ss-src/cppmods/ES2CatalystCostsNative'
          New-Item -ItemType Directory -Force -Path $target | Out-Null
          Get-ChildItem -LiteralPath experiments/catalyst-native-costs/native/ES2CatalystCostsNative | Copy-Item -Destination $target -Recurse -Force''')
line="          Add-Content .ue4ss-src/cppmods/CMakeLists.txt 'add_subdirectory(\"ES2CatalystCostsNative\")'"
workflow=replace(workflow,line,'''          $entry = 'add_subdirectory("ES2CatalystCostsNative")'
          if (-not ((Get-Content -LiteralPath .ue4ss-src/cppmods/CMakeLists.txt) -contains $entry)) {
            Add-Content .ue4ss-src/cppmods/CMakeLists.txt $entry
          }''')
p=ROOT/'.github/workflows/build-catalyst-costs.yml';p.parent.mkdir(parents=True,exist_ok=True);p.write_text(workflow,encoding='utf-8')
