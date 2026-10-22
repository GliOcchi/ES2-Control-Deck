"""Package the reviewed query candidate and derive a guarded installer."""
from pathlib import Path
import hashlib,json,sys,zipfile

ROOT=Path(__file__).resolve().parents[1]
BASE=ROOT.parent/'UnifiedItemEditorCandidate'
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
old='b553911c3e55b7f61376a652b8ee315c34f0f9ccb3b20001a6f82cf8f0cb8ad4'
ui='a6ea0036a83f2041339e6918a5338a0d08ca89d46829449e1434ab4f6a98628a'
files={p:(ROOT/p).read_bytes() for p in ['CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua']}
assert hashlib.sha256(files['shared/ES2TrainerUI/ES2TrainerUI.lua']).hexdigest()==ui
files['README_NATIVE_CATALYST_COSTS.md']=(ROOT/'docs/NATIVE_CATALYST_COSTS.md').read_bytes()
files['BASELINE_SHA256.txt']=(old+'  CheatMenu/Scripts/main.lua\n'+ui+'  shared/ES2TrainerUI/ES2TrainerUI.lua\n').encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in sorted(files.items())).encode()
name='ES2_Control_Deck_Catalyst_Costs_QUERY_r4.zip'
destination=ROOT/'deliverables'/name;destination.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(destination,'w',zipfile.ZIP_DEFLATED) as z:
    for key,value in sorted(files.items()):
        info=zipfile.ZipInfo(key,date_time=(2026,10,21,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED
        z.writestr(info,value)
report,_=verify(destination)
report['members']={k:hashlib.sha256(v).hexdigest() for k,v in files.items()}
report['installed']=False
(ROOT/'validation').mkdir(exist_ok=True)
(ROOT/'validation/STAGED.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
# Retain the previously reviewed exclusive-DLL, exact-baseline, backup/readback,
# save-source checks and rollback installer. Change only its fixed artifact IDs.
installer=(BASE/'tools/install_unified_editor.py').read_text(encoding='utf-8')
new=hashlib.sha256(files['CheatMenu/Scripts/main.lua']).hexdigest()
installer=installer.replace('459aa9d54b9fe4e8d1796471d603a92cfea11e84c99cf42d6947ae7234f5247a',new).replace('2d83022b218094843cb54cc2601d1d8f123c1470bde2bf87e6528b6ce2f7c6f4',old)
installer=installer.replace('ES2_Control_Deck_Unified_Item_Editor_CANDIDATE_r2.zip',name)
installer=installer.replace('ee783bf737d8e3d790d3cc62aee5ae03eddb1b8dceeaabce917b561df110a226',report['sha256'])
installer=installer.replace('unified_item_editor_r2_audit','catalyst_costs_query_r4').replace('INSTALLED_R2.json','INSTALLED_QUERY_R4.json')
installer=installer.replace('_before_unified_editor','_before_catalyst_cost_query_r4').replace('Install reviewed unified-editor r1','Install reviewed catalyst-cost query r4')
(ROOT/'tools/install_crafting_candidate.py').write_text(installer,encoding='utf-8',newline='\n')
print(json.dumps({'archive_sha256':report['sha256'],'main_sha256':new,'shared_ui_sha256':ui,'installed':False}))
