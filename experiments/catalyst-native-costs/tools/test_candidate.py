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
        # Only the old presentation assertion changes: installation no longer
        # claims an unknown material fee; fabrication still reports unavailable.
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
