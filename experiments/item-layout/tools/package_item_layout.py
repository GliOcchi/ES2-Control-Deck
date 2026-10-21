"""Package only the two changed Lua files and review documentation."""
from pathlib import Path
import hashlib,json,sys,zipfile
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
files={p:(ROOT/p).read_bytes() for p in [
    'CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua']}
files['README_ITEM_LAYOUT_CANDIDATE.md']=(ROOT/'docs/ITEM_LAYOUT_CANDIDATE.md').read_bytes()
files['BASELINE_SHA256.txt']=(
    '2368DFB01BE3593891F4CF9380CD959CB58F703F287849B6CEE3440291F5DA80  CheatMenu/Scripts/main.lua\n'
    '14AD280B7D73909BCED2C40EB20C40D7DE0613FCB06D865864EBC2B107177976  shared/ES2TrainerUI/ES2TrainerUI.lua\n').encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in sorted(files.items())).encode()
destination=ROOT/'deliverables/ES2_Control_Deck_Item_Layout_CANDIDATE_r4.zip'
destination.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(destination,'w',zipfile.ZIP_DEFLATED) as z:
    for name,data in sorted(files.items()):
        info=zipfile.ZipInfo(name,date_time=(2026,10,21,0,0,0))
        info.compress_type=zipfile.ZIP_DEFLATED
        z.writestr(info,data)
report,_=verify(destination)
report['members']={k:hashlib.sha256(v).hexdigest() for k,v in files.items()}
report['installed']=False
(ROOT/'validation/STAGED.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,indent=2))
