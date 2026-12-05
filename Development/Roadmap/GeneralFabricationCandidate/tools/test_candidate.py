"""Run actual feedback/query regressions and exact proof-of-empty protocol tests."""
from pathlib import Path
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[1]
test=(ROOT.parent/'ButtonFeedbackCandidate/tools/test_candidate.py').read_text(encoding='utf-8')
scope={'__file__':str(Path(__file__).resolve())}
original_read=Path.read_text
def read_fixture(path,*args,**kwargs):
    value=original_read(path,*args,**kwargs)
    if path.name=='test_crafting_candidate.py':
        old = " assert(inGame and nativeName(id)=='cat_test' and storage and otherShips)"
        assert value.count(old)==1
        value=value.replace(old, """ if type(id)=='userdata' and id:type()=='FName' and nativeName(id)=='iron' then
  assert(inGame and storage and otherShips)
  return costMode=='unaffordable' and 0 or 15
 end
"""+old)
        assert value.count('assert(unknown==2)')==1
        value=value.replace('assert(unknown==2)','assert(unknown==0)')
    return value
with patch.object(Path,'read_text',read_fixture):
    exec(compile(test,str(ROOT/'tools/test_candidate.py'),'exec'),scope)
harness=scope['harness'];lua=harness['lua'];fresh=harness['fresh']
fresh()
lua.execute('''
 ES2CatalystCosts_Read=function() return true,'','OK_EMPTY' end
 f.find(f.render(),'im_cat_cost1').onClick();f.drain()
 local c=f.state.catalystCost
 assert(c and c.applicationVerified==true and #c.application==0 and c.applicationAffordable==true)
 -- Only fabrication needs an actual HasCraftingResources call; zero verified
 -- additional application materials never use a vacuous empty-map check.
 assert(f.affordCalls()==1 and f.attrCalls()==0 and f.levelCalls()==0)
 assert(c.fabrication[1].owned==15)
 local shown=false
 for _,row in ipairs(f.render()) do
  if row.label and row.label:find('(15 owned)',1,true) then shown=true end
 end
 assert(shown)
''')
for reply in ["return false,'','OK_EMPTY'", "return true,'iron|1\\n','OK_EMPTY'",
              "return true,'','OK'"]:
 fresh()
 lua.execute('ES2CatalystCosts_Read=function() '+reply+''' end
  f.find(f.render(),'im_cat_cost1').onClick();f.drain()
  local c=f.state.catalystCost
  assert(not c or c.applicationVerified~=true)
  assert(f.attrCalls()==0 and f.levelCalls()==0)
 ''')
reader=(ROOT/'native/ES2CatalystCostsNative/src/cost_reader.cpp').read_text(encoding='utf-8')
assert reader.index('if(first.count==0)')>reader.index('if(!equal(first,second))')
assert 'NATIVE_{}_STAGE_{}' in (ROOT/'native/ES2CatalystCostsNative/src/read_diagnostics.hpp').read_text(encoding='utf-8') and 'NATIVE_DATA_CHANGED' in reader
assert 'GetScriptLayout(8,4,4,4)' in reader and 'SetLayout.Size!=0x14' in reader
print('PASS verified-empty application quote accepted only with exact success/status/empty payload; unavailable or malformed replies never imply free application')

fresh()
lua.execute("""
 ES2CatalystCosts_Read=function() return true,'','OK_EMPTY' end
 f.find(f.render(),'im_cat_cost1').onClick();f.drain()
 local rows=f.render();local install,fabrication=0,0
 for _,row in ipairs(rows) do
  if row.label=='Uses 1 owned catalyst. No crafting materials required.' then install=install+1 end
  if row.label and row.label:find('FABRICATION MATERIALS',1,true) then fabrication=fabrication+1 end
  assert(not row.label or not row.label:find('APPLICATION MATERIALS',1,true))
 end
 assert(install==1 and fabrication==1)
 assert(f.attrCalls()==0 and f.levelCalls()==0)
""")
print('PASS explicit user semantics: fabrication materials and catalyst-only installation shown separately; no hypothetical installation material charge')

# Exercise the actual queued mutating callback with typed native-name fixtures.
harness['cost_fixture']=harness['cost_fixture'].replace('cat_test','catalyst_damage_uncommon')
harness['suite']['augmentation']=harness['suite']['augmentation'].replace("entry.ItemTemplateID='cat_test'","entry.ItemTemplateID=NativeName('catalyst_damage_uncommon')")
harness['cost_fixture']+=r"""
local freeMode='success';local applyCalls=0
local amounts={catalyst_damage_uncommon=0,iron=100,copper=100}
function ES2CatalystCosts_Read(rarity) assert(inGame and rarity==2);return true,'','OK_EMPTY' end
function inventoryHost:GetTotalOwnedItemAmount(name,a,b)
 assert(inGame and a and b);return amounts[nativeName(name)] or 0
end
local freeCatalog=host.GetCompatibleCatalystsForItem
function host:GetCompatibleCatalystsForItem(...)
 local result=freeCatalog(self,...)
 if freeMode=='catalog_change' then item.Seed=item.Seed+1 end
 return result
end
function host:ModifyItemWithCatalyst(target,name,preview)
 assert(inGame and target==item and nativeName(name)=='catalyst_damage_uncommon' and preview==false)
 applyCalls=applyCalls+1
 if freeMode=='throw' then error('native exception fixture') end
 if freeMode=='reenter' then FreeTest.button.onClick() end
 target.Catalysts={name}
 if freeMode~='unchanged_attributes' then attr.Value.BaseValue=attr.Value.BaseValue+5 end
 if freeMode=='resource_change' then amounts.iron=amounts.iron-1 end
 if freeMode=='owned_change' then amounts.catalyst_damage_uncommon=1 end
 if freeMode=='false_result' then return nil end
 return target
end
FreeTest={mode=function(v)freeMode=v end,calls=function()return applyCalls end,
 amount=function(k)return amounts[k] end}
"""
def free_setup():
 fresh()
 lua.execute("f.find(f.render(),'im_cat_cost1').onClick();f.drain();FreeTest.button=f.find(f.render(),'im_cat_apply_free');assert(FreeTest.button and FreeTest.button.enabled~=false,tostring(f.state.catalystStatus)..' / '..tostring(f.state.catalystCost and f.state.catalystCost.id))")

free_setup()
lua.execute("""
FreeTest.button.onClick();FreeTest.button.onClick();assert(FreeTest.calls()==0);f.drain()
assert(FreeTest.calls()==1 and #f.item.Catalysts==1 and f.attr.Value.BaseValue==25)
assert(FreeTest.amount('catalyst_damage_uncommon')==0 and FreeTest.amount('iron')==100)
assert(f.state.catalystStatus:find('[OK]',1,true) and not f.state.catalystRequest)
FreeTest.button.onClick();f.drain();assert(FreeTest.calls()==1)
""")
for change in ['f.item.Seed=999','f.inv.address=999','f.item.equipped=true','f.master(false)','f.menu(false)','f.panel.Close()',"f.item.AffixID='affix'",'f.item.InstalledChipIDs={1}']:
 free_setup()
 lua.execute("FreeTest.button.onClick();"+change+";f.drain();assert(FreeTest.calls()==0)")
for mode in ['throw','unchanged_attributes','resource_change','owned_change','false_result','reenter','catalog_change']:
 free_setup()
 lua.globals().freeTestMode=mode
 lua.execute("FreeTest.mode(freeTestMode);FreeTest.button.onClick();f.drain()")
 if mode=='catalog_change':lua.execute('assert(FreeTest.calls()==0)')
 elif mode=='reenter':lua.execute("assert(FreeTest.calls()==1 and f.state.catalystStatus:find('[OK]',1,true))")
 else:lua.execute("assert(FreeTest.calls()==1 and f.state.catalystStatus:find('[WARN]',1,true));FreeTest.button.onClick();f.drain();assert(FreeTest.calls()==1)")
free_setup()
lua.execute("ES2CatalystCosts_Read=function()return true,'iron|1\\n','OK' end;FreeTest.button.onClick();f.drain();assert(FreeTest.calls()==0)")
free_setup()
lua.execute("f.scheduler(true);FreeTest.button.onClick();assert(FreeTest.calls()==0 and not f.state.catalystRequest and f.pinned()==0)")
print('PASS actual native-wrapper free application callback: zero-owned success, typed FName/false-preview, attribute/resource readback, duplicate/reentrant suppression, stale/cancel guards, positive-cost refusal, scheduler failure and ambiguous outcomes without retries')

harness['cost_fixture']+=r"""
local removeCalls=0
function inventoryHost:RemoveOwnedItemAmount(name,amount)
 assert(inGame and nativeName(name)=='catalyst_damage_uncommon' and amount==1)
 removeCalls=removeCalls+1
 if freeMode=='remove_throw_before' then error('owned removal threw') end
 if freeMode=='remove_reenter' then OwnedTest.button.onClick() end
 if freeMode~='remove_noop' then amounts.catalyst_damage_uncommon=amounts.catalyst_damage_uncommon-(freeMode=='remove_two' and 2 or 1) end
 if freeMode=='remove_throw_after' then error('owned removal threw after effect') end
 if freeMode=='remove_resource_change' then amounts.iron=amounts.iron-1 end
 if freeMode=='remove_state_change' then item.Seed=item.Seed+1 end
 return freeMode~='remove_false'
end
OwnedTest={setOwned=function(v)amounts.catalyst_damage_uncommon=v end,removes=function()return removeCalls end}
"""
def owned_setup():
 fresh()
 lua.execute("OwnedTest.setOwned(2);f.find(f.render(),'im_cat_cost1').onClick();f.drain();OwnedTest.button=f.find(f.render(),'im_cat_install_owned');assert(OwnedTest.button and OwnedTest.button.enabled==true)")
owned_setup()
lua.execute("""
OwnedTest.button.onClick();OwnedTest.button.onClick();f.find(f.render(),'im_cat_apply_free').onClick();f.drain()
assert(FreeTest.calls()==1 and OwnedTest.removes()==1 and FreeTest.amount('catalyst_damage_uncommon')==1)
assert(FreeTest.amount('iron')==100 and f.state.catalystStatus:find('[OK]',1,true))
OwnedTest.button.onClick();f.drain();assert(OwnedTest.removes()==1)
""")
for mode in ['remove_false','remove_reenter','remove_noop','remove_throw_before','remove_throw_after','remove_two','remove_resource_change','remove_state_change']:
 owned_setup();lua.globals().ownedMode=mode
 lua.execute("FreeTest.mode(ownedMode);OwnedTest.button.onClick();f.drain();assert(FreeTest.calls()==1 and OwnedTest.removes()==1)")
 if mode in ['remove_false','remove_reenter']:
  lua.execute("assert(FreeTest.amount('catalyst_damage_uncommon')==1 and f.state.catalystStatus:find('[OK]',1,true))")
 else:
  lua.execute("assert(f.state.catalystStatus:find('[WARN]',1,true));OwnedTest.button.onClick();f.drain();assert(FreeTest.calls()==1 and OwnedTest.removes()==1)")
owned_setup()
lua.execute("OwnedTest.setOwned(0);OwnedTest.button.onClick();f.drain();assert(FreeTest.calls()==0 and OwnedTest.removes()==0)")
free_setup()
lua.execute("assert(f.find(f.render(),'im_cat_install_owned').enabled==false);FreeTest.button.onClick();f.drain();assert(OwnedTest.removes()==0)")
print('PASS actual owned install transaction: exactly one native catalyst consumption after item readback, fresh ownership refusal, mode exclusivity/reentrancy, false-return verification, no-op/partial/throw/resource/context ambiguities and no retries; free mode never removes ownership')

class SeedMap:
 def type(self):return 'TMap'
 def GetArrayNum(self):return 1
 def Find(self,key):
  assert key==3
  return lua.globals().NativeParam(-12345)
lua.globals().SeedMap=SeedMap
harness['cost_fixture']+=r"""
local craftMode='success';local crafts,inserts=0,0
pd.CraftingSeedsPerRarity={[3]=-12345}
local mathHost=object(61)
local craftStaticFind=StaticFindObject
StaticFindObject=function(path)
 if path=='/Script/Engine.Default__KismetMathLibrary' then return mathHost end
 return craftStaticFind(path)
end
function mathHost:MakeRandomStream(seed)
 assert(inGame and seed==-12345)
 return {InitialSeed=seed,Seed=craftMode=='bad_stream' and 0 or seed}
end
function host:IsBlueprintUnlocked(name,rarity)
 assert(inGame and nativeName(name)=='catalyst_damage_uncommon' and rarity==3)
 return craftMode~='locked'
end
local craftCatalog=host.GetCompatibleCatalystsForItem
function host:GetCompatibleCatalystsForItem(...)
 local result=craftCatalog(self,...)
 for _,entry in ipairs(result.Cargo) do function entry:GetCategoryID()return NativeName('catalyst') end end
 return result
end
local craftClassify=inventoryHost.IsItemValidForInventoryCategory
function inventoryHost:IsItemValidForInventoryCategory(target,category)
 if category==10 then return craftMode~='bad_category' and target.crafting==true end
 return craftClassify(self,target,category)
end
function host:CraftCatalyst(stream,rarity,category,name)
 assert(inGame and type(stream)=='table' and stream.InitialSeed==-12345 and stream.Seed==-12345)
 assert(rarity==3 and nativeName(category)=='catalyst' and nativeName(name)=='catalyst_damage_uncommon')
 crafts=crafts+1
 if craftMode=='craft_throw_before' then error('craft threw before debit') end
 if craftMode=='reenter' then CraftTest.button.onClick() end
 amounts.iron=amounts.iron-10
 if craftMode=='wrong_debit' then amounts.iron=amounts.iron-1 end
 if craftMode=='craft_throw_after' then error('craft threw after debit') end
 stream.Seed=777
 if craftMode=='nil_result' then return nil end
 local created=object(91);created.ItemTemplateID=name;created.Rarity=rarity;created.Amount=1;created.crafting=true
 if craftMode=='wrong_item' then created.ItemTemplateID=NativeName('wrong') end
 if craftMode=='wrong_amount' then created.Amount=2 end
 if craftMode=='wrong_rarity' then created.Rarity=2 end
 return created
end
function inventoryHost:AddItemToCraftingInventory(created,mark)
 assert(inGame and created.valid and nativeName(created.ItemTemplateID)=='catalyst_damage_uncommon' and mark==true)
 inserts=inserts+1
 if craftMode=='insert_throw_before' then error('insert threw before storage') end
 if craftMode~='insert_noop' then amounts.catalyst_damage_uncommon=amounts.catalyst_damage_uncommon+1 end
 if craftMode=='insert_two' then amounts.catalyst_damage_uncommon=amounts.catalyst_damage_uncommon+1 end
 if craftMode=='item_change' then item.Seed=item.Seed+1 end
 created.valid=false;setmetatable(created,{__index=function()error('access to consolidated item wrapper')end})
 if craftMode=='insert_throw_after' then error('insert threw after storage') end
 return craftMode~='insert_false'
end
CraftTest={mode=function(v)craftMode=v end,crafts=function()return crafts end,inserts=function()return inserts end,
 setIron=function(v)amounts.iron=v end,seedMap=function(v)pd.CraftingSeedsPerRarity=v end,
 seed=function()return pd.CraftingSeedsPerRarity[3] end}
"""
import sys
craft_id = {
    '--rare': 'catalyst_damage_rare',
    '--emp': 'catalyst_emp_charges',
    '--generic': 'catalyst_affix_rapid',
}.get(sys.argv[1] if len(sys.argv) > 1 else '', 'catalyst_damage_uncommon')
if craft_id != 'catalyst_damage_uncommon':
    harness['cost_fixture'] = harness['cost_fixture'].replace('catalyst_damage_uncommon', craft_id)
    harness['suite']['augmentation'] = harness['suite']['augmentation'].replace('catalyst_damage_uncommon', craft_id)
lua.globals().testedCraftID = craft_id

def craft_setup():
 fresh()
 lua.execute("f.find(f.render(),'im_cat_cost1').onClick();f.drain();CraftTest.button=f.find(f.render(),'im_cat_craft_one');assert(CraftTest.button and CraftTest.button.enabled==true)")
craft_setup()
lua.execute("""
CraftTest.button.onClick();CraftTest.button.onClick();f.find(f.render(),'im_cat_apply_free').onClick();f.drain()
assert(CraftTest.crafts()==1 and CraftTest.inserts()==1)
assert(FreeTest.amount(testedCraftID)==1 and FreeTest.amount('iron')==90)
assert(#f.item.Catalysts==0 and f.attr.Value.BaseValue==20 and CraftTest.seed()==-12345)
assert(f.state.catalystStatus:find('[OK]',1,true) and FreeTest.calls()==0 and OwnedTest.removes()==0)
CraftTest.button.onClick();f.drain();assert(CraftTest.crafts()==1)
""")
for mode in ['locked','bad_stream','craft_throw_before','craft_throw_after','nil_result','wrong_item','wrong_amount','wrong_rarity','bad_category','insert_throw_before','insert_throw_after','insert_noop','insert_two','wrong_debit','item_change','insert_false','reenter']:
 craft_setup();lua.globals().craftModeTest=mode
 lua.execute("CraftTest.mode(craftModeTest);CraftTest.button.onClick();f.drain()")
 if mode in ['locked','bad_stream']:lua.execute('assert(CraftTest.crafts()==0 and CraftTest.inserts()==0)')
 elif mode in ['insert_false','reenter']:lua.execute("assert(CraftTest.crafts()==1 and CraftTest.inserts()==1 and f.state.catalystStatus:find('[OK]',1,true))")
 else:
  lua.execute("assert(CraftTest.crafts()==1 and f.state.catalystStatus:find('[WARN]',1,true));CraftTest.button.onClick();f.drain();assert(CraftTest.crafts()==1)")
for change in ['f.item.Seed=999','f.inv.address=999','f.master(false)','f.menu(false)','f.panel.Close()','CraftTest.setIron(0)','CraftTest.seedMap({})','CraftTest.seedMap({[3]=2147483648})']:
 craft_setup();lua.execute('CraftTest.button.onClick();'+change+';f.drain();assert(CraftTest.crafts()==0 and CraftTest.inserts()==0)')
craft_setup();lua.execute('CraftTest.seedMap(SeedMap());CraftTest.button.onClick();f.drain();assert(CraftTest.crafts()==1 and CraftTest.inserts()==1)')
craft_setup();lua.execute('f.scheduler(true);CraftTest.button.onClick();assert(CraftTest.crafts()==0 and not f.state.catalystRequest and f.pinned()==0)')
if craft_id == 'catalyst_damage_uncommon':
 craft_setup();lua.execute("f.item.AffixID='powerful';local rows=f.render();assert(f.find(rows,'im_cat_apply_free').enabled==false and f.find(rows,'im_cat_install_owned').enabled==false);local reason=false;for _,r in ipairs(rows) do if r.label and r.label:find('Equipment has an affix.',1,true) then reason=true end end;assert(reason)")
print('PASS actual native fabrication callback: blueprint and persisted signed seed/stream admission, typed names, exact debit+one storage insertion, retired-wrapper discipline, source equipment unchanged, no fallback/retry, partial-effect ambiguity, stale/cancel/resource/seed refusal, false-return readback, TMap and table seed shapes; explicit disabled eligibility reason')

fresh()
lua.execute('''
 CraftTest.mode('locked')
 f.find(f.render(),'im_cat_cost1').onClick();f.drain()
 local rows=f.render()
 assert(f.state.catalystCost.blueprintUnlocked==false)
 assert(f.find(rows,'im_cat_craft_one').enabled==false)
 local shown=false
 for _,row in ipairs(rows) do
  if row.label and row.label:find('blueprint is locked',1,true) then shown=true end
 end
 assert(shown and CraftTest.crafts()==0 and CraftTest.inserts()==0)
''')
