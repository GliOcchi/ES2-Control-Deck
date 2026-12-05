"""Verify CI binary/source, then stage exact native query + tested Lua pair."""
from pathlib import Path
import hashlib,json,struct,sys,zipfile
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT.parents[1]/'LootCandidate/tools'))
from verify_staged_archive import verify
if len(sys.argv)!=4:raise SystemExit('Usage: package_candidate.py CI_ARTIFACT_ZIP NATIVE_COMMIT UI_COMMIT')
archive=Path(sys.argv[1]);native_commit,ui_commit=sys.argv[2:]
for sha in [native_commit,ui_commit]:
 assert len(sha)==40 and all(c in '0123456789abcdef' for c in sha)
native_report,contents=verify(archive,commit=native_commit)
dll=contents['ES2CatalystCostsNative/dlls/main.dll']
assert dll[:2]==b'MZ';pe=struct.unpack_from('<I',dll,0x3c)[0]
assert dll[pe:pe+4]==b'PE\0\0' and struct.unpack_from('<H',dll,pe+4)[0]==0x8664
assert struct.unpack_from('<H',dll,pe+22)[0]&0x2000
assert 10000<len(dll)<32*1024*1024
baseline={'CheatMenu/Scripts/main.lua':'e2ea944c3d40b8f7b9950e93022cc3aea4aca176a9258d70936092839eb3d008',
 'shared/ES2TrainerUI/ES2TrainerUI.lua':'62c6ac7e74c9b2ee41b66e012660df12cd2e517926e526d7a0383ef9403d4af5'}
files={name:(ROOT/name).read_bytes() for name in baseline}
files['ES2CatalystCostsNative/dlls/main.dll']=dll
files['ES2CatalystCostsNative/enabled.txt']=contents['ES2CatalystCostsNative/enabled.txt']
assert files['ES2CatalystCostsNative/enabled.txt'].decode('utf-8-sig').strip()=='1'
files['ES2CatalystCostsNative/BUILD_SOURCE.txt']=contents['BUILD_SOURCE.txt']
expected={name:hashlib.sha256(data).hexdigest() for name,data in files.items()}
assert expected['shared/ES2TrainerUI/ES2TrainerUI.lua']==baseline['shared/ES2TrainerUI/ES2TrainerUI.lua']
files['README.md']=(ROOT/'docs/READ_ONLY_QUERY.md').read_bytes()
files['BUILD_SOURCE.txt']=(ui_commit+'\n').encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in sorted(files.items())).encode()
out=ROOT/'deliverables/ES2_Control_Deck_Native_Catalyst_Costs_QUERY_r1.zip';out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED) as z:
 for name,data in sorted(files.items()):
  info=zipfile.ZipInfo(name,date_time=(2026,10,22,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,data)
report,_=verify(out,commit=ui_commit)
report.update({'native_source_commit':native_commit,'ui_source_commit':ui_commit,
 'ci_artifact_sha256':native_report['sha256'],'baseline':baseline,'expected':expected,'installed':False})
(ROOT/'validation/STAGED.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,indent=2))
