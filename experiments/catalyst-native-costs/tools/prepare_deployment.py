"""Derive guarded r1->r2 upgrade/package tools; never modify installed files."""
from pathlib import Path
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'CatalystNativeCostCandidate'
baseline={
 'CheatMenu/Scripts/main.lua':'455d495e961b04e4020e283392c6a1d5d6fd3ba5060588e48e58383b60076653',
 'shared/ES2TrainerUI/ES2TrainerUI.lua':'62c6ac7e74c9b2ee41b66e012660df12cd2e517926e526d7a0383ef9403d4af5',
 'ES2CatalystCostsNative/dlls/main.dll':'366ca21e6375f7613f02511f7b046ac65b718b989029937262d6b5482d8e17f5',
 'ES2CatalystCostsNative/enabled.txt':'f1b2f662800122bed0ff255693df89c4487fbdcf453d3524a42d4ec20c3d9c04',
 'ES2CatalystCostsNative/BUILD_SOURCE.txt':'9e4f24ebd1e91abdda6d6606c4b1bcae50bb9117fb28911d527de79069893095'}
def replace(s,old,new):
 assert s.count(old)==1,old[:100]
 return s.replace(old,new)
s=(BASE/'tools/package_candidate.py').read_text(encoding='utf-8')
start=s.index('baseline=');end=s.index('\nfiles=',start)
s=s[:start]+'baseline='+repr(baseline)+s[end:]
s=replace(s,'files={name:(ROOT/name).read_bytes() for name in baseline}',
 "files={name:(ROOT/name).read_bytes() for name in ['CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua']}")
s=replace(s,"assert expected['shared/ES2TrainerUI/ES2TrainerUI.lua']==baseline['shared/ES2TrainerUI/ES2TrainerUI.lua']",
 "assert expected['shared/ES2TrainerUI/ES2TrainerUI.lua']=='227a3c0c25bbc2d4f999d5fb85c79367752228d40bc5595a76c567be5be2cda0'\nassert expected['CheatMenu/Scripts/main.lua']=='1e4dd217d5d375c51d4e17d60c4c5152cc2b382ed1da4134614c5f8c012a54a5'")
s=s.replace('QUERY_r1.zip','QUERY_r2.zip')
(ROOT/'tools/package_candidate.py').write_text(s,encoding='utf-8',newline='\n')
s=(BASE/'tools/install_candidate.py').read_text(encoding='utf-8')
s=replace(s,"require(set(baseline)=={'CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua'},'Unexpected baseline')",
 "require(set(baseline)=="+repr(set(baseline))+",'Unexpected baseline')")
s=replace(s,"require(not (MODS/'ES2CatalystCostsNative').exists(),'Separate query module already exists; review before replacement')",
 "require((MODS/'ES2CatalystCostsNative').is_dir(),'Expected installed r1 query module missing')")
s=replace(s,"directories=['CheatMenu','shared/ES2TrainerUI','ES2RewardsNative']",
 "directories=['CheatMenu','shared/ES2TrainerUI','ES2RewardsNative','ES2CatalystCostsNative']")
s=s.replace('native_cost_query_r1','native_cost_query_r2').replace('native_catalyst_cost_query_r1','native_catalyst_cost_query_r2')
s=s.replace('Lua backup mismatch: ','Baseline backup mismatch: ')
(ROOT/'tools/install_candidate.py').write_text(s,encoding='utf-8',newline='\n')
s=(BASE/'tools/test_installer.py').read_text(encoding='utf-8')
s=replace(s,"'ES2RewardsNative/enabled.txt':b'1'}", "'ES2RewardsNative/enabled.txt':b'1',\n       'ES2CatalystCostsNative/dlls/main.dll':b'old query dll',\n       'ES2CatalystCostsNative/enabled.txt':b'old enabled',\n       'ES2CatalystCostsNative/BUILD_SOURCE.txt':b'old native source'}")
s=replace(s,"baseline={n:sha(old[n]) for n in ['CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua']}",
 "baseline={n:sha(v) for n,v in old.items() if not n.startswith('ES2RewardsNative/')}")
s=replace(s,"'shared/ES2TrainerUI/ES2TrainerUI.lua':b'approved ui',\n   'ES2CatalystCostsNative/dlls/main.dll':b'fixture dll'",
 "'shared/ES2TrainerUI/ES2TrainerUI.lua':b'updated feedback ui',\n   'ES2CatalystCostsNative/dlls/main.dll':b'fixture dll'")
s=replace(s,"assert not (mods/'ES2CatalystCostsNative').exists()", "assert (mods/'ES2CatalystCostsNative/dlls/main.dll').read_bytes()==b'old query dll'")
s=s.replace('isolated success, mid-write rollback','isolated upgrade, existing DLL/UI rollback')
(ROOT/'tools/test_installer.py').write_text(s,encoding='utf-8',newline='\n')
print('Prepared exact existing-module upgrade tools; no install attempted')
