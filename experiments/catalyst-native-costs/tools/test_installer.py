"""Exercise actual installer success/rollback/locking against isolated temp files."""
from pathlib import Path
import hashlib,importlib.util,json,tempfile,zipfile
from unittest.mock import patch
ROOT=Path(__file__).resolve().parents[1]
spec=importlib.util.spec_from_file_location('cost_installer',ROOT/'tools/install_candidate.py')
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)
COMMIT='1'*40;NATIVE='2'*40
sha=lambda b:hashlib.sha256(b).hexdigest()
original_write=Path.write_bytes
class Call:
 def __init__(self,fn):self.fn=fn
 def __call__(self,*args):return self.fn(*args)
class Kernel:
 def __init__(self,fail=False):
  self.open=[];self.next=10;self.fail=fail
  self.CreateFileW=Call(self.create);self.CloseHandle=Call(self.close)
 def create(self,path,*args):
  if self.fail and path.endswith('main.dll'):return m.ctypes.c_void_p(-1).value
  self.next+=1;self.open.append(self.next);return self.next
 def close(self,handle):self.open.remove(handle);return True
def scenario(mode):
 with tempfile.TemporaryDirectory(prefix='es2_cost_installer_',dir=ROOT/'validation') as folder:
  root=Path(folder);mods=root/'Mods';saves=root/'SaveGames';cand=root/'candidate'
  root.resolve().relative_to((ROOT/'validation').resolve())
  (cand/'validation').mkdir(parents=True);saves.mkdir();mods.mkdir()
  old={'CheatMenu/Scripts/main.lua':b'old main','shared/ES2TrainerUI/ES2TrainerUI.lua':b'approved ui',
       'ES2RewardsNative/dlls/main.dll':b'stable rewards','ES2RewardsNative/enabled.txt':b'1',
       'ES2CatalystCostsNative/dlls/main.dll':b'old query dll',
       'ES2CatalystCostsNative/enabled.txt':b'old enabled',
       'ES2CatalystCostsNative/BUILD_SOURCE.txt':b'old native source'}
  for name,data in old.items():p=mods/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(data)
  (saves/'one.sav').write_bytes(b'save one');(saves/'two.sav').write_bytes(b'save two')
  exe=root/'game.exe';exe.write_bytes(b'fixture executable')
  baseline={n:sha(v) for n,v in old.items() if not n.startswith('ES2RewardsNative/')}
  contents={'CheatMenu/Scripts/main.lua':b'new query main','shared/ES2TrainerUI/ES2TrainerUI.lua':b'updated feedback ui',
   'ES2CatalystCostsNative/dlls/main.dll':b'fixture dll','ES2CatalystCostsNative/enabled.txt':b'1\n',
   'ES2CatalystCostsNative/BUILD_SOURCE.txt':(NATIVE+'\n').encode(),'BUILD_SOURCE.txt':(COMMIT+'\n').encode()}
  if mode=='native_only':
   for n in ['CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua','ES2CatalystCostsNative/enabled.txt']:contents[n]=old[n]
  expected={n:sha(v) for n,v in contents.items() if n!='BUILD_SOURCE.txt'}
  contents['SHA256_MANIFEST.txt']=''.join(sha(v)+'  '+n+'\n' for n,v in sorted(contents.items())).encode()
  archive=cand/'candidate.zip'
  with zipfile.ZipFile(archive,'w') as z:
   for n,v in contents.items():z.writestr(n,v)
  stage={'archive':str(archive),'sha256':sha(archive.read_bytes()),'ui_source_commit':COMMIT,
    'native_source_commit':NATIVE,'baseline':baseline,'expected':expected}
  (cand/'validation/STAGED.json').write_text(json.dumps(stage),encoding='utf-8')
  kernel=Kernel(mode=='locked')
  saves_before=m.snapshot(saves)
  def digest(path):
   if path==exe:return 'a1a9fddc28be71d2564755f64d34eff93c41af0367ef78071a7f0b19546e3815'
   if path==mods/'ES2RewardsNative/dlls/main.dll':return m.NATIVE_REWARDS
   return sha(path.read_bytes())
  def write(path,data):
   if mode=='write_failure' and path==mods/'ES2CatalystCostsNative/enabled.txt':raise OSError('injected write failure')
   return original_write(path,data)
  with patch.multiple(m,ROOT=cand,MODS=mods,SAVES=saves,EXE=exe,digest=digest),\
       patch.object(m.ctypes,'WinDLL',return_value=kernel),patch.object(Path,'write_bytes',write):
   if mode in ['success','native_only']:m.main(COMMIT)
   else:
    try:m.main(COMMIT)
    except (RuntimeError,OSError):pass
    else:raise AssertionError('Expected installer refusal/rollback')
  assert not kernel.open and m.snapshot(saves)==saves_before
  if mode in ['success','native_only']:
   assert (mods/'CheatMenu/Scripts/main.lua').read_bytes()==contents['CheatMenu/Scripts/main.lua']
   assert (mods/'shared/ES2TrainerUI/ES2TrainerUI.lua').read_bytes()==contents['shared/ES2TrainerUI/ES2TrainerUI.lua']
   assert (mods/'ES2CatalystCostsNative/dlls/main.dll').read_bytes()==b'fixture dll'
   assert json.loads((cand/'validation/INSTALLED.json').read_text())['save_sources_unchanged']
  else:
   for n,v in old.items():assert (mods/n).read_bytes()==v
   assert (mods/'ES2CatalystCostsNative/dlls/main.dll').read_bytes()==b'old query dll'
   assert not (cand/'validation/INSTALLED.json').exists()
  assert (mods/'ES2RewardsNative/dlls/main.dll').read_bytes()==b'stable rewards'
for mode in ['success','native_only','write_failure','locked']:scenario(mode)
print('PASS actual installer isolated upgrade and native-only unchanged Lua path, existing DLL/UI rollback, lock refusal, handle cleanup and untouched save/rewards bytes')
