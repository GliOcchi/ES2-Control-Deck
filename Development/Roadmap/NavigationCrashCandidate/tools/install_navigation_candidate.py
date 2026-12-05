"""Install navigation hardening main/UI pair after user-confirmed game exit; pass reviewed source commit."""
from pathlib import Path
from datetime import datetime,timezone
import ctypes,hashlib,json,shutil,sys

ROOT=Path(__file__).resolve().parents[1]
MODS=Path('E:/Programas/Steam/steamapps/common/EVERSPACE™ 2/ES2/Binaries/Win64/ue4ss/Mods')
SAVES=Path('C:/Users/Occhi/AppData/Local/ES2/Saved/SaveGames')
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
require_commit=sys.argv[1] if len(sys.argv)==2 else ''
if len(require_commit)!=40 or any(c not in '0123456789abcdef' for c in require_commit):
    raise SystemExit('Usage: install_navigation_candidate.py REVIEWED_SOURCE_COMMIT_SHA')

def digest(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def snapshot(root,exclude=None):return {p.relative_to(root).as_posix():digest(p) for p in sorted(root.rglob('*')) if p.is_file() and p!=exclude}
def require(condition,message):
    if not condition:raise RuntimeError(message)

baseline={'CheatMenu/Scripts/main.lua': '23114ea9dd944c95ccad5a02bdf7f1dec1e46979000c240f39900408f25c533e', 'shared/ES2TrainerUI/ES2TrainerUI.lua': 'a6ea0036a83f2041339e6918a5338a0d08ca89d46829449e1434ab4f6a98628a'}
expected={'CheatMenu/Scripts/main.lua': 'e2ea944c3d40b8f7b9950e93022cc3aea4aca176a9258d70936092839eb3d008', 'shared/ES2TrainerUI/ES2TrainerUI.lua': '62c6ac7e74c9b2ee41b66e012660df12cd2e517926e526d7a0383ef9403d4af5'}
archive,files=verify(ROOT/'deliverables/ES2_Control_Deck_Navigation_CANDIDATE_r1.zip',
 'a5745dad1c008e386abb4c4590f02d3d29d9e215addcc93806f0d69e8f97cf2f')
for name,sha in baseline.items():
    require(digest(MODS/name)==sha,'Installed baseline changed: '+name)
    require(hashlib.sha256(files[name]).hexdigest()==expected[name],'Candidate changed: '+name)
require(SAVES.is_dir(),'Explicit save directory missing')
save_before=snapshot(SAVES)
require(bool(save_before),'No saves found for verified backup')
def mod_snapshot(skip_locked_dll=False):
    result={}
    for directory in ['CheatMenu','ES2RewardsNative','shared/ES2TrainerUI']:
        excluded=MODS/'ES2RewardsNative/dlls/main.dll' if skip_locked_dll else None
        result.update({directory+'/'+k:v for k,v in snapshot(MODS/directory,excluded).items()})
    return result
before=mod_snapshot()
require(before['ES2RewardsNative/dlls/main.dll']=='11315bd426b4942a07d3039daa6237ba6d41037bd6e457054c4c1658f6dbcdc2','Native DLL changed')

kernel=ctypes.WinDLL('kernel32',use_last_error=True)
kernel.CreateFileW.argtypes=[ctypes.c_wchar_p,ctypes.c_uint32,ctypes.c_uint32,ctypes.c_void_p,ctypes.c_uint32,ctypes.c_uint32,ctypes.c_void_p]
kernel.CreateFileW.restype=ctypes.c_void_p
kernel.CloseHandle.argtypes=[ctypes.c_void_p]
handle=kernel.CreateFileW(str(MODS/'ES2RewardsNative/dlls/main.dll'),0xC0000000,0,None,3,0,None)
require(handle!=ctypes.c_void_p(-1).value,'Exclusive native DLL check failed: '+str(ctypes.get_last_error()))
backup=ROOT/'backups'/(datetime.now(timezone.utc).strftime('%Y-%m-%d_%H%M%S')+'_before_navigation_r1')
written=[]
try:
    backup.mkdir(parents=True,exist_ok=False)
    for name in baseline:
        target=backup/'Mods'/name;target.parent.mkdir(parents=True,exist_ok=True)
        shutil.copy2(MODS/name,target)
        require(digest(target)==baseline[name],'Lua backup mismatch: '+name)
    shutil.copytree(SAVES,backup/'SaveGames')
    require(snapshot(backup/'SaveGames')==save_before,'Save backup mismatch')
    require(snapshot(SAVES)==save_before,'Save source changed during backup')
    require(mod_snapshot(True)=={k:v for k,v in before.items() if k!='ES2RewardsNative/dlls/main.dll'},'Installed source changed during backup')
    (backup/'BEFORE.json').write_text(json.dumps({'mods':before,'saves':save_before},indent=2)+'\n',encoding='utf-8')
    for name in baseline:
        if baseline[name]==expected[name]:continue
        written.append(name)
        (MODS/name).write_bytes(files[name])
        require(digest(MODS/name)==expected[name],'Installed readback mismatch: '+name)
    kernel.CloseHandle(handle);handle=None
    after=mod_snapshot()
    wanted=dict(before);wanted.update(expected)
    require(after==wanted,'Unexpected change to preserved mod files')
    require(snapshot(SAVES)==save_before,'Save source changed during installation')
    record={'status':'INSTALLED_VERIFIED','revision':'navigation_r1','backup':str(backup),'source_commit':require_commit,
        'archive_sha256':archive['sha256'],'installed':expected,'save_count':len(save_before),
        'preserved_mod_files':len(before)-len(written),'save_sources_unchanged':True,'exclusive_dll_check':True}
    (ROOT/'validation/INSTALLED.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    (ROOT/'validation/INSTALLED_NAVIGATION_R1.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    (backup/'INSTALLED.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(record,indent=2))
except BaseException:
    for name in written:
        shutil.copy2(backup/'Mods'/name,MODS/name)
        require(digest(MODS/name)==baseline[name],'Rollback mismatch: '+name)
    raise
finally:
    if handle is not None:kernel.CloseHandle(handle)
