"""Package exact navigation pair; retain guarded backup/readback installer."""
from pathlib import Path
import hashlib,json,sys,zipfile,re
ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'CatalystCraftingCandidate'
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
baseline={'CheatMenu/Scripts/main.lua':'23114ea9dd944c95ccad5a02bdf7f1dec1e46979000c240f39900408f25c533e',
 'shared/ES2TrainerUI/ES2TrainerUI.lua':'a6ea0036a83f2041339e6918a5338a0d08ca89d46829449e1434ab4f6a98628a'}
files={p:(ROOT/p).read_bytes() for p in baseline}
expected={p:hashlib.sha256(v).hexdigest() for p,v in files.items()}
files['README_NAVIGATION.md']=(ROOT/'docs/NAVIGATION_REVIEW.md').read_bytes()
files['BASELINE_SHA256.txt']=''.join(v+'  '+p+'\n' for p,v in baseline.items()).encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+p+'\n' for p,v in sorted(files.items())).encode()
name='ES2_Control_Deck_Navigation_CANDIDATE_r1.zip'
archive=ROOT/'deliverables'/name;archive.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(archive,'w',zipfile.ZIP_DEFLATED) as z:
 for p,v in sorted(files.items()):
  info=zipfile.ZipInfo(p,date_time=(2026,10,22,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED
  z.writestr(info,v)
report,_=verify(archive)
report.update({'members':expected,'installed':False,'baseline':baseline})
(ROOT/'validation').mkdir(exist_ok=True)
(ROOT/'validation/STAGED.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
installer=(BASE/'tools/install_crafting_candidate.py').read_text(encoding='utf-8')
installer=re.sub(r'^baseline=.*$', 'baseline='+repr(baseline),installer,flags=re.M)
installer=re.sub(r'^expected=.*$', 'expected='+repr(expected),installer,flags=re.M)
installer=installer.replace('ES2_Control_Deck_Catalyst_Costs_QUERY_r4.zip',name)
installer=installer.replace('299f6d4751f34e3d2eb026c5ccb1102750623b51347729f766992074b08e35f5',report['sha256'])
installer=installer.replace('catalyst_costs_query_r4','navigation_r1').replace('catalyst_cost_query_r4','navigation_r1')
installer=installer.replace('INSTALLED_QUERY_R4.json','INSTALLED_NAVIGATION_R1.json')
installer=installer.replace('Install reviewed catalyst-cost query r4; approved shared UI is unchanged after verified game exit; pass its source commit.',
 'Install navigation hardening main/UI pair after user-confirmed game exit; pass reviewed source commit.')
installer=installer.replace('Usage: install_item_layout.py','Usage: install_navigation_candidate.py')
(ROOT/'tools/install_navigation_candidate.py').write_text(installer,encoding='utf-8',newline='\n')
print(json.dumps(report,indent=2))
