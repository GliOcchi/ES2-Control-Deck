"""Preserve local crash evidence and restore the exact tested Unified r2 main."""
from pathlib import Path
from datetime import datetime,timezone
import ctypes,hashlib,json,shutil

ROOT=Path(__file__).resolve().parents[1]
MODS=Path('E:/Programas/Steam/steamapps/common/EVERSPACE™ 2/ES2/Binaries/Win64/ue4ss/Mods')
SAVES=Path('C:/Users/Occhi/AppData/Local/ES2/Saved/SaveGames')
CRASH=Path('C:/Users/Occhi/AppData/Local/ES2/Saved/Crashes/UECC-Windows-29F050E54764230B0C1F9EBA42729584_0000')
BAD='1ede30c7443145697fa373633200ae5d6c86e0283204ecf25bce16a1455c785a'
GOOD='459aa9d54b9fe4e8d1796471d603a92cfea11e84c99cf42d6947ae7234f5247a'
MAIN='CheatMenu/Scripts/main.lua'
SOURCE=ROOT/'backups/2026-10-22_022134_before_catalyst_cost_query/Mods'/MAIN
def sha(path):return hashlib.sha256(path.read_bytes()).hexdigest()
def snapshot(root):return {p.relative_to(root).as_posix():sha(p) for p in sorted(root.rglob('*')) if p.is_file()}
assert sha(MODS/MAIN)==BAD,'Installed main changed; review before restoring'
assert sha(SOURCE)==GOOD,'Backup does not match the reviewed r2 main'
native=MODS/'ES2RewardsNative/dlls/main.dll'
assert sha(native)=='11315bd426b4942a07d3039daa6237ba6d41037bd6e457054c4c1658f6dbcdc2'
before={}
for name in ['CheatMenu','shared/ES2TrainerUI','ES2RewardsNative']:
    before.update({name+'/'+k:v for k,v in snapshot(MODS/name).items()})
save_before=snapshot(SAVES)
assert save_before and CRASH.is_dir()
evidence=ROOT/'validation'/('crash_'+datetime.now(timezone.utc).strftime('%Y-%m-%d_%H%M%S'))
evidence.mkdir(parents=True,exist_ok=False)
shutil.copy2(MODS/MAIN,evidence/'crashing_main.lua')
shutil.copy2(MODS.parent/'UE4SS.log',evidence/'UE4SS.log')
shutil.copytree(CRASH,evidence/'Crash')
shutil.copytree(ROOT/'tools',evidence/'tools')
shutil.copy2(ROOT/'validation/INSTALLED_QUERY_R1.json',evidence/'INSTALLED_QUERY_R1.json')
shutil.copytree(SAVES,evidence/'SaveGames')
assert snapshot(evidence/'SaveGames')==save_before
assert snapshot(SAVES)==save_before
kernel=ctypes.WinDLL('kernel32',use_last_error=True)
kernel.CreateFileW.argtypes=[ctypes.c_wchar_p,ctypes.c_uint32,ctypes.c_uint32,ctypes.c_void_p,ctypes.c_uint32,ctypes.c_uint32,ctypes.c_void_p]
kernel.CreateFileW.restype=ctypes.c_void_p
kernel.CloseHandle.argtypes=[ctypes.c_void_p]
handle=kernel.CreateFileW(str(native),0xC0000000,0,None,3,0,None)
assert handle!=ctypes.c_void_p(-1).value,'Native DLL unavailable; no installed main changed'
try:
    assert sha(MODS/MAIN)==BAD
    (MODS/MAIN).write_bytes(SOURCE.read_bytes())
    assert sha(MODS/MAIN)==GOOD
finally:
    kernel.CloseHandle(handle)
after={}
for name in ['CheatMenu','shared/ES2TrainerUI','ES2RewardsNative']:
    after.update({name+'/'+k:v for k,v in snapshot(MODS/name).items()})
expected=dict(before);expected[MAIN]=GOOD
assert after==expected,'Unexpected preserved-file change; inspect evidence'
assert snapshot(SAVES)==save_before,'Save source changed during recovery'
record={'status':'ROLLED_BACK_VERIFIED','restored':'unified_item_editor_r2_audit',
        'restored_main_sha256':GOOD,'withdrawn_main_sha256':BAD,'evidence':str(evidence),
        'save_count':len(save_before),'save_sources_unchanged':True,
        'preserved_mod_files':len(before)-1,'native_dll_unchanged':True}
(ROOT/'validation/ROLLED_BACK.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
(evidence/'RECOVERY.json').write_text(json.dumps(record,indent=2)+'\n',encoding='utf-8')
print(json.dumps(record,indent=2))
