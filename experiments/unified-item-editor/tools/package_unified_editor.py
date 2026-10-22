"""Package only the two changed Lua files and review documentation."""
from pathlib import Path
import hashlib,json,sys,zipfile
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
files={p:(ROOT/p).read_bytes() for p in [
    'CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua']}
files['README_UNIFIED_ITEM_EDITOR.md']=(ROOT/'docs/UNIFIED_ITEM_EDITOR.md').read_bytes()
files['BASELINE_SHA256.txt']=(
    '2D83022B218094843CB54CC2601D1D8F123C1470BDE2BF87E6528B6CE2F7C6F4  CheatMenu/Scripts/main.lua\n'
    'A6EA0036A83F2041339E6918A5338A0D08CA89D46829449E1434AB4F6A98628A  shared/ES2TrainerUI/ES2TrainerUI.lua\n').encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in sorted(files.items())).encode()
destination=ROOT/'deliverables/ES2_Control_Deck_Unified_Item_Editor_CANDIDATE_r2.zip'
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
