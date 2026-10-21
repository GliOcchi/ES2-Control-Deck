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
    'DBDF4BE182D6B9E53A22764D087EF2ADE0F535704D989835654161DB55D31AD6  CheatMenu/Scripts/main.lua\n'
    '9D88414F14B69D2B4E5F21310E2493A419B199A2D9F8CC7EA11EB4D822DDE465  shared/ES2TrainerUI/ES2TrainerUI.lua\n').encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in sorted(files.items())).encode()
destination=ROOT/'deliverables/ES2_Control_Deck_Item_Layout_CANDIDATE_r3.zip'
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
