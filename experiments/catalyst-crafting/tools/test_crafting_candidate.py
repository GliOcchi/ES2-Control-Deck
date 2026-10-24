"""Run the real composed UI and read-only native cost callbacks against fixtures."""
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
base=ROOT.parent/'UnifiedItemEditorCandidate/tools/test_unified_editor.py'
suite={'__file__':str(Path(__file__).resolve())}
exec(compile(base.read_text(encoding='utf-8'),str(base),'exec'),suite)
lua=suite['lua']
class NativeName:
    """Opaque userdata at the Lua boundary, rather than a permissive string mock."""
    def __init__(self,value):self.value=value
    def ToString(self):return self.value
    def type(self):return 'FName'
class NativeParam:
    def __init__(self,value):self.value=value
    def type(self):return 'RemoteUnrealParam'
    def get(self):return self.value
lua.globals().NativeName=NativeName
lua.globals().NativeParam=NativeParam
cost_fixture=r'''
local costMode='success';local costCalls=0;local rejectedNames=0;local affordCalls=0
local function returnedMap(values)
 if costMode=='direct_values' then return values end
 local result={}
 for key,value in pairs(values) do result[NativeParam(key)]=NativeParam(value) end
 return result
end
local function nativeName(value)
 if type(value)~='userdata' or value:type()~='FName' then rejectedNames=rejectedNames+1 end
 assert(type(value)=='userdata','Native FName input must be userdata, never a Lua string')
 assert(value:type()=='FName','A remote param is not FName userdata')
 return value:ToString()
end
local compatibleQuery=host.GetCompatibleCatalystsForItem
function host:GetCompatibleCatalystsForItem(...)
 if costMode=='incompatible' and queries>0 then local r=object(90);r.Cargo={};return r end
 local result=compatibleQuery(self,...)
 result.Cargo[1].Rarity=costMode=='bad_rarity' and -1 or 3
 local second=object(82);second.Name='Second catalyst';second.Rarity=4
 second.ItemTemplateID=NativeName('cat_second');result.Cargo[2]=second
 return result
end
function item:GetCraftingActionCount(kind)
 assert(inGame and kind==7)
 return costMode=='bad_actions' and -1 or 2
end
function inventoryHost:GetCraftingResources(kind,rarity,locked,actions,id)
 assert(inGame and nativeName(id)=='cat_test' and locked==0)
 assert((kind==7 and rarity==2 and actions==2) or (kind==5 and rarity==3 and actions==0))
 costCalls=costCalls+1
 if costMode=='empty_maps' then return {} end
 if kind==5 then return returnedMap({[NativeName('iron')]=10}) end
 if costMode=='throw' then error('native cost query unavailable') end
 if costMode=='negative' then return returnedMap({[NativeName('iron')]=-1}) end
 if costMode=='fractional' then return returnedMap({[NativeName('iron')]=1.5}) end
 if costMode=='duplicate' then return returnedMap({[NativeName('iron')]=1,[NativeName('IRON')]=2}) end
 if costMode=='nan' then return returnedMap({[NativeName('iron')]=0/0}) end
 if costMode=='string_keys' then return {iron=3} end
 if costMode=='oversized' then local t={};for i=1,129 do t[NativeName('r'..i)]=1 end;return returnedMap(t) end
 if costMode=='cancel_in_query' then ItemPanel.Close() end
 return returnedMap({[NativeName('iron')]=3,[NativeName('copper')]=2})
end
function inventoryHost:GetCombinedCraftingResourcesForCatalyst(id)
 error('Missing-resource expansion is not a full recipe quote')
end
function inventoryHost:GetTotalOwnedItemAmount(id,storage,otherShips)
 assert(inGame and nativeName(id)=='cat_test' and storage and otherShips)
 return costMode=='bad_owned' and -1 or 1
end
function inventoryHost:HasCraftingResources(map)
 assert(inGame and type(map)=='table')
 affordCalls=affordCalls+1
 for key in pairs(map) do assert(nativeName(key)) end
 return costMode=='bad_affordability' and 'true' or (costMode~='unaffordable')
end
'''
# Define the fixture before component code; the callback resolves ItemMgr's
# exported closure at execution time, just as the generated lifecycle does.
cost_fixture=cost_fixture.replace('ItemPanel.Close()', 'ItemMgr.CloseEditor()')
expose=suite['expose'].replace('return {panel=ItemPanel',
    'return {affordCalls=function() return affordCalls end,rejectedNames=function() return rejectedNames end,costMode=function(v) costMode=v end,costCalls=function() return costCalls end,pinned=function() local n=0;for _ in pairs(PinnedFns) do n=n+1 end;return n end,panel=ItemPanel')
expose=expose.replace('ItemPanel.Render(out);return out',
    'if ItemMgr.catalystDetail then CatalystInspector.RenderCosts(out) else ItemPanel.Render(out) end;return out')

def fresh(blocks=None):
    fixture=suite['fixture'].replace("return type(s)=='string' and s or nil", "if type(s)=='userdata' then return s:ToString() end;return type(s)=='string' and s or nil")
    augmentation=suite['augmentation'].replace("entry.ItemTemplateID='cat_test'", "entry.ItemTemplateID=NativeName('cat_test')")
    result=lua.execute(fixture+augmentation+cost_fixture+(blocks or suite['blocks'])+expose)
    lua.globals().f=result
    lua.execute('f.open();f.drain()')
    return result

fresh()
lua.execute('''
    local button=f.find(f.render(),'im_cat_cost1');assert(button)
    local oldRender=f.registered()
    button.onClick();button.onClick()
    assert(f.costCalls()==0 and f.state.catalystRequest)
    f.state.Tick(true);assert(f.registered()==oldRender)
    f.drain()
    assert(f.costCalls()==2 and f.queries()==2 and f.pinned()==0)
    assert(not f.state.catalystCostRequest)
    assert(f.rejectedNames()==0)
    local c=f.state.catalystCost
    assert(c and c.id=='cat_test' and c.owned==1 and c.actions==2)
    assert(c.application[1].name=='copper' and c.application[1].amount==2)
    assert(c.application[2].name=='iron' and c.fabrication[1].amount==10)
    assert(c.applicationAffordable==true and c.fabricationAffordable==true)
    assert(f.find(f.registered().items,'im_cat_back') and f.find(f.registered().items,'im_cat_refresh'))
    assert(not f.find(f.registered().items,'im_editor_current') and not f.find(f.render(),'im_cat_cost2'))
    f.find(f.render(),'im_cat_back').onClick()
    assert(not f.state.catalystDetail and f.find(f.registered().items,'im_cat_cost1'))
    assert(f.attrCalls()==0 and f.levelCalls()==0)
    f.panel.Close();assert(not f.state.catalystCost)
''')
for mode in ['throw','negative','fractional','duplicate','nan','string_keys','oversized','bad_rarity','bad_actions','bad_owned','bad_affordability','incompatible','cancel_in_query']:
    fresh()
    lua.globals().testMode=mode
    lua.execute('''
        f.costMode(testMode);f.find(f.render(),'im_cat_cost1').onClick();f.drain()
        assert(not f.state.catalystCost and not f.state.catalystRequest and f.pinned()==0)
        assert(f.attrCalls()==0 and f.levelCalls()==0)
    ''')
for change in ['f.item.Seed=555','f.item.ItemLevel=15','f.item.equipped=true','f.master(false)','f.menu(false)','f.panel.Close()','f.inv.address=777']:
    fresh()
    lua.execute("f.find(f.render(),'im_cat_cost1').onClick();"+change+''';f.drain()
        assert(not f.state.catalystCost and f.costCalls()==0 and f.pinned()==0)
        assert(f.attrCalls()==0 and f.levelCalls()==0)
    ''')
fresh()
lua.execute('''
    f.costMode('empty_maps');f.find(f.render(),'im_cat_cost1').onClick();f.drain()
    assert(f.state.catalystCost and f.affordCalls()==0)
    assert(f.state.catalystCost.applicationAffordable==nil and f.state.catalystCost.fabricationAffordable==nil)
    local body=f.render()
    local unknown=0
    for _,row in ipairs(body) do
        if row.label and row.label:find('unverified',1,true) then unknown=unknown+1 end
    end
    assert(unknown==2)
''')
fresh()
lua.execute('''
    f.find(f.render(),'im_cat_cost1').onClick();f.drain()
    local refresh=f.find(f.render(),'im_cat_refresh');refresh.onClick()
    f.find(f.render(),'im_cat_back').onClick();f.drain()
    assert(not f.state.catalystDetail and not f.state.catalystCostRequest and f.queries()==2)
    assert(f.find(f.registered().items,'im_cat_cost1'))
''')
fresh()
lua.execute('''
    f.costMode('unaffordable');f.find(f.render(),'im_cat_cost1').onClick();f.drain()
    assert(f.state.catalystCost and f.state.catalystCost.applicationAffordable==false)
    assert(f.state.catalystCost.fabricationAffordable==false)
''')
fresh()
lua.execute('''
    f.scheduler(true);f.find(f.render(),'im_cat_cost1').onClick()
    assert(not f.state.catalystRequest and f.pinned()==0 and f.costCalls()==0)
''')
fresh()
lua.execute('''
    f.costMode('direct_values');f.find(f.render(),'im_cat_cost1').onClick();f.drain()
    assert(f.state.catalystCost and f.rejectedNames()==0)
''')
# Mutation regressions demonstrate the fixture now catches both r1 mistakes:
# scalar catalyst argument and scalarized FName map keys. It must never accept
# either as a successful native cost query. This is not a simulated engine crash.
for correct,broken in [
    ('GetCraftingResources(7,state.rarity,0,actions,nativeCatalyst)',
     'GetCraftingResources(7,state.rarity,0,actions,catalyst)'),
    ('result[key]=value','result[name]=value')]:
    assert suite['blocks'].count(correct)==1
    fresh(suite['blocks'].replace(correct,broken))
    lua.execute('''
        f.find(f.render(),'im_cat_cost1').onClick();f.drain()
        assert(not f.state.catalystCost and f.rejectedNames()==1)
        assert(f.attrCalls()==0 and f.levelCalls()==0)
    ''')
fragment=(ROOT/'tools/crafting_costs.fragment.lua').read_text(encoding='utf-8')
for forbidden in [':ModifyItemWithCatalyst(',':CraftCatalyst(',':RemoveCraftingResources(',':SetAttribute(',':SetCustomData(']:
    assert forbidden not in fragment
print('PASS dedicated catalyst details/Back/Refresh and cancellation, direct fabrication recipe arguments, empty quote handling, strict FName/remote-map regressions, native cost guards and zero mutations. The direct recipe and new screen still require a focused runtime test.')
