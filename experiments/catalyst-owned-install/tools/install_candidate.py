"""Install only after explicit closed-game confirmation and guarded source checks."""
from pathlib import Path
from datetime import datetime,timezone
import ctypes,hashlib,json,shutil,sys
ROOT=Path(__file__).resolve().parents[1]
MODS=Path('E:/Programas/Steam/steamapps/common/EVERSPACE\u2122 2/ES2/Binaries/Win64/ue4ss/Mods')
EXE=MODS.parents[1]/'ES2-Win64-Shipping.exe'
SAVES=Path('C:/Users/Occhi/AppData/Local/ES2/Saved/SaveGames')
NATIVE_REWARDS='11315bd426b4942a07d3039daa6237ba6d41037bd6e457054c4c1658f6dbcdc2'
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
def digest(p):return hashlib.sha256(p.read_bytes()).hexdigest()
def require(ok,message):
 if not ok:raise RuntimeError(message)
def snapshot(root,exclude=None):return {p.relative_to(root).as_posix():digest(p) for p in sorted(root.rglob('*')) if p.is_file() and p not in (exclude or set())}
def main(commit):
 stage=json.loads((ROOT/'validation/STAGED.json').read_text(encoding='utf-8'))
 require(commit==stage['ui_source_commit'] and len(commit)==40,'Wrong reviewed UI source commit')
 archive,files=verify(Path(stage['archive']),stage['sha256'],commit=commit)
 baseline=stage['baseline'];expected=stage['expected']
 require(set(baseline)=={'CheatMenu/Scripts/main.lua', 'ES2CatalystCostsNative/enabled.txt', 'shared/ES2TrainerUI/ES2TrainerUI.lua', 'ES2CatalystCostsNative/dlls/main.dll', 'ES2CatalystCostsNative/BUILD_SOURCE.txt'},'Unexpected baseline')
 require(set(expected)==set(baseline)|{'ES2CatalystCostsNative/dlls/main.dll','ES2CatalystCostsNative/enabled.txt','ES2CatalystCostsNative/BUILD_SOURCE.txt'},'Unexpected install targets')
 require(files['ES2CatalystCostsNative/BUILD_SOURCE.txt'].decode('utf-8-sig').strip()==stage['native_source_commit'],'Wrong native source')
 require((MODS/'ES2CatalystCostsNative').is_dir(),'Expected installed free application module missing')
 for name,sha in baseline.items():require(digest(MODS/name)==sha,'Installed baseline changed: '+name)
 for name,sha in expected.items():require(hashlib.sha256(files[name]).hexdigest()==sha,'Candidate changed: '+name)
 require(digest(EXE)=='a1a9fddc28be71d2564755f64d34eff93c41af0367ef78071a7f0b19546e3815','Wrong executable')
 rewards=MODS/'ES2RewardsNative/dlls/main.dll'
 require(digest(rewards)==NATIVE_REWARDS,'Existing rewards DLL changed')
 save_before=snapshot(SAVES);require(bool(save_before),'No source saves for backup')
 directories=['CheatMenu','shared/ES2TrainerUI','ES2RewardsNative','ES2CatalystCostsNative']
 def mods_snapshot(exclude=None):
  return {directory+'/'+name:sha for directory in directories for name,sha in snapshot(MODS/directory,exclude).items()}
 before=mods_snapshot()
 kernel=ctypes.WinDLL('kernel32',use_last_error=True)
 kernel.CreateFileW.argtypes=[ctypes.c_wchar_p,ctypes.c_uint32,ctypes.c_uint32,ctypes.c_void_p,ctypes.c_uint32,ctypes.c_uint32,ctypes.c_void_p]
 kernel.CreateFileW.restype=ctypes.c_void_p;kernel.CloseHandle.argtypes=[ctypes.c_void_p]
 handles=[];written=[]
 backup=ROOT/'backups'/(datetime.now(timezone.utc).strftime('%Y-%m-%d_%H%M%S')+'_before_catalyst_owned_install_r1')
 try:
  for path in [EXE,rewards]:
   handle=kernel.CreateFileW(str(path),0xC0000000,0,None,3,0,None)
   require(handle!=ctypes.c_void_p(-1).value,'Exclusive closed-game check failed: '+str(ctypes.get_last_error()))
   handles.append(handle)
  backup.mkdir(parents=True,exist_ok=False)
  for name,sha in baseline.items():
   target=backup/'Mods'/name;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(MODS/name,target)
   require(digest(target)==sha,'Baseline backup mismatch: '+name)
  shutil.copytree(SAVES,backup/'SaveGames')
  require(snapshot(backup/'SaveGames')==save_before and snapshot(SAVES)==save_before,'Save backup/source mismatch')
  require(mods_snapshot({rewards})=={k:v for k,v in before.items() if k!='ES2RewardsNative/dlls/main.dll'},'Mod source changed during backup')
  (backup/'BEFORE.json').write_text(json.dumps({'mods':before,'saves':save_before},indent=2)+'\n',encoding='utf-8')
  for name,sha in expected.items():
   if baseline.get(name)==sha:continue
   target=MODS/name;target.resolve().relative_to(MODS.resolve())
   target.parent.mkdir(parents=True,exist_ok=True);written.append(name);target.write_bytes(files[name])
   require(digest(target)==sha,'Installed readback mismatch: '+name)
  require(mods_snapshot({rewards})=={**{k:v for k,v in before.items() if k!='ES2RewardsNative/dlls/main.dll'},
    **{k:v for k,v in expected.items() if k in baseline}},'Unexpected change to stable mods')
  new=snapshot(MODS/'ES2CatalystCostsNative')
  require(new=={k.split('/',1)[1]:v for k,v in expected.items() if k.startswith('ES2CatalystCostsNative/')},'Unexpected new module contents')
  require(snapshot(SAVES)==save_before,'Save source changed')
  for handle in handles:kernel.CloseHandle(handle)
  handles.clear()
  require(digest(rewards)==NATIVE_REWARDS,'Rewards DLL changed')
  record={'status':'INSTALLED_VERIFIED','revision':'catalyst_owned_install_r1','source_commit':commit,
   'native_source_commit':stage['native_source_commit'],'archive_sha256':archive['sha256'],'installed':expected,
   'backup':str(backup),'save_count':len(save_before),'save_sources_unchanged':True,'exclusive_exe_and_rewards_dll_check':True,
   'stable_rewards_unchanged':True,'preserved_mod_files':len(before)-sum(k in baseline for k in written)}
  for p in [ROOT/'validation/INSTALLED.json',backup/'INSTALLED.json']:
   p.write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
  print(json.dumps(record,indent=2))
 except BaseException:
  for name in reversed(written):
   target=MODS/name
   if name in baseline:
    shutil.copy2(backup/'Mods'/name,target);require(digest(target)==baseline[name],'Rollback mismatch: '+name)
   elif target.exists():target.unlink()
  # Only the new, explicitly named module's now-empty directories are removed.
  for path in [MODS/'ES2CatalystCostsNative/dlls',MODS/'ES2CatalystCostsNative']:
   path.resolve().relative_to(MODS.resolve())
   if path.exists() and not any(path.iterdir()):path.rmdir()
  raise
 finally:
  for handle in handles:kernel.CloseHandle(handle)
if __name__=='__main__':
 if len(sys.argv)!=2:raise SystemExit('Usage: install_candidate.py REVIEWED_UI_COMMIT')
 main(sys.argv[1])
