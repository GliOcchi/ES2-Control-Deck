from pathlib import Path
import sys
sys.path.insert(0,str(Path('Development/LootCandidate/validation/python_deps').resolve()))
from lupa.lua54 import LuaRuntime
lua=LuaRuntime()
code=Path('Development/Roadmap/GeneralFabricationCandidate/tools/sale_eligibility.lua').read_text(encoding='utf-8')
lua.globals().eligibility=lua.execute(code)
lua.execute("""
local base={favorite=false,equipped=false,missionRelevant=false,quantity=3,category='cat_consumable'}
local options={consumables=true,commodities=true}
assert(eligibility(base,options)=='consumable')
base.category='CAT_COMMODITY';assert(eligibility(base,options)=='commodity')
options.commodities=false;assert(eligibility(base,options)==nil)
options.commodities=true
for _,key in ipairs({'favorite','equipped','missionRelevant'}) do
 base[key]=true;assert(eligibility(base,options)==nil)
 base[key]=nil;assert(eligibility(base,options)==nil)
 base[key]=false
end
for _,q in ipairs({0,-1,1.5,math.huge,2147483648}) do
 base.quantity=q;assert(eligibility(base,options)==nil)
end
base.quantity=1
base.category='cat_weapon';base.subcategory='cat_commodity'
assert(eligibility(base,options)==nil)
base.category='cat_consumable';base.subcategory='cat_commodity'
assert(eligibility(base,options)==nil)
base.category=nil;base.subcategory='cat_commodity'
assert(eligibility(base,options)==nil)
""")
print('PASS: separate opt-ins, protected and unreadable items, bad quantities, mixed and unknown categories')
