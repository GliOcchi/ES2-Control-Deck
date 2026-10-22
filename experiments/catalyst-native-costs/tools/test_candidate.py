"""Actual composed native-quote UI tests; Unreal execution is a separate gate."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
old=(ROOT.parent/'CatalystCraftingCandidate/tools/test_crafting_candidate.py').read_text(encoding='utf-8')
prefix,body=old.split('\nfresh()\n',1)
prefix=prefix.replace("assert((kind==7 and rarity==2 and actions==2) or (kind==5 and rarity==3 and actions==0))",
                      "assert(kind==5 and rarity==3 and actions==0,'Unsupported type7 public quote called')")
needle='# Define the fixture before component code;'
assert prefix.count(needle)==1
bridge=r'''
cost_fixture+=r"""
function FName(name)
 if costMode=='bad_construct' then return name end
 return NativeName(name)
end
function ES2CatalystCosts_Ready() return true end
function ES2CatalystCosts_Read(rarity)
 assert(inGame and rarity==2);costCalls=costCalls+1
 if costMode=='throw' then error('bridge Lua error') end
 if costMode=='empty_maps' then return false,'','NO_COSTS' end
 if costMode=='negative' then return true,'iron|-1\n','OK' end
 if costMode=='fractional' then return true,'iron|1.5\n','OK' end
 if costMode=='duplicate' then return true,'iron|1\niron|2\n','OK' end
 if costMode=='nan' then return true,'iron|nan\n','OK' end
 if costMode=='string_keys' then return true,'iron=3\n','OK' end
 if costMode=='oversized' then local t={};for i=1,129 do t[#t+1]='r'..i..'|1\n' end;return true,table.concat(t),'OK' end
 if costMode=='cancel_in_query' then ItemMgr.CloseEditor() end
 return true,'copper|2\niron|3\n','OK'
end
"""
'''
prefix=prefix.replace(needle,bridge+'\n'+needle)
body=body.replace("('GetCraftingResources(7,state.rarity,0,actions,nativeCatalyst)',\n     'GetCraftingResources(7,state.rarity,0,actions,catalyst)')",
                  "('GetCraftingResources(5,catalystRarity,0,0,nativeCatalyst)',\n     'GetCraftingResources(5,catalystRarity,0,0,catalyst)')")
body=body.replace("'cancel_in_query']:","'cancel_in_query','bad_construct']:")
compiled=prefix+'\nfresh()\n'+body
scope={'__file__':str(Path(__file__).resolve())}
exec(compile(compiled,str(ROOT/'tools/test_candidate.py'),'exec'),scope)
fresh=scope['fresh'];lua=scope['lua']
for unavailable in ['ES2CatalystCosts_Ready=nil',
                    'ES2CatalystCosts_Read=nil',
                    'ES2CatalystCosts_Ready=function() return false end',
                    "ES2CatalystCosts_Read=function() return false,'','WRONG_THREAD' end"]:
    fresh()
    lua.execute(unavailable+'''
        f.find(f.render(),'im_cat_cost1').onClick();f.drain()
        local c=f.state.catalystCost
        assert(c and c.applicationVerified==false and #c.application==0 and c.applicationAffordable==nil)
        assert(#c.fabrication==1 and c.fabricationAffordable==true)
        assert(f.attrCalls()==0 and f.levelCalls()==0)
    ''')
for response in ["return true,'','OK'", "return true,'iron|1','OK'",
                 "return true,'iron|2147483648\\n','OK'", "return true,'none|1\\n','OK'",
                 "return true,'IRON|1\\n','OK'", "return true,'iron|1\\n\\n','OK'",
                 "return 'true','iron|1\\n','OK'", "return true,'iron|1\\n','UNKNOWN'"]:
    fresh()
    lua.execute('ES2CatalystCosts_Read=function() '+response+''' end
        f.find(f.render(),'im_cat_cost1').onClick();f.drain()
        assert(not f.state.catalystCost and not f.state.catalystRequest)
        assert(f.attrCalls()==0 and f.levelCalls()==0)
    ''')
fresh()
lua.execute('''
 f.find(f.render(),'im_cat_cost1').onClick();f.drain()
 assert(f.state.catalystCost.applicationVerified==true and f.rejectedNames()==0)
''')
assert 'GetCraftingResources(7,' not in (ROOT/'tools/crafting_costs.fragment.lua').read_text(encoding='utf-8')
assert (ROOT/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()==(ROOT.parent/'NavigationCrashCandidate/shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()
print('PASS native quote protocol, typed Name inputs, unavailable-module isolation, malformed data refusal and exact navigation UI preservation; zero mutation callbacks.')
