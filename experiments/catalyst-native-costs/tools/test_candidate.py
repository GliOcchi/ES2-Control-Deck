"""Run actual feedback/query regressions and exact proof-of-empty protocol tests."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
test=(ROOT.parent/'ButtonFeedbackCandidate/tools/test_candidate.py').read_text(encoding='utf-8')
scope={'__file__':str(Path(__file__).resolve())}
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
assert 'NATIVE_{}_STAGE_{}' in reader and 'NATIVE_DATA_CHANGED' in reader
print('PASS verified-empty application quote accepted only with exact success/status/empty payload; unavailable or malformed replies never imply free application')
