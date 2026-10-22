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
baseline={'CheatMenu/Scripts/main.lua': '1e4dd217d5d375c51d4e17d60c4c5152cc2b382ed1da4134614c5f8c012a54a5', 'shared/ES2TrainerUI/ES2TrainerUI.lua': '227a3c0c25bbc2d4f999d5fb85c79367752228d40bc5595a76c567be5be2cda0', 'ES2CatalystCostsNative/dlls/main.dll': '0132b27187d1c3cfd21b44f016f0e0d75bac32db89afb2f2846861180a7bc192', 'ES2CatalystCostsNative/enabled.txt': 'f1b2f662800122bed0ff255693df89c4487fbdcf453d3524a42d4ec20c3d9c04', 'ES2CatalystCostsNative/BUILD_SOURCE.txt': 'b2d7bc5bed4b76ef6bf24a73348f4aba1a39c3db57ed8e69d98583b87aeced74'}
files={name:(ROOT/name).read_bytes() for name in ['CheatMenu/Scripts/main.lua','shared/ES2TrainerUI/ES2TrainerUI.lua']}
files['ES2CatalystCostsNative/dlls/main.dll']=dll
files['ES2CatalystCostsNative/enabled.txt']=contents['ES2CatalystCostsNative/enabled.txt']
assert files['ES2CatalystCostsNative/enabled.txt'].decode('utf-8-sig').strip()=='1'
files['ES2CatalystCostsNative/BUILD_SOURCE.txt']=contents['BUILD_SOURCE.txt']
expected={name:hashlib.sha256(data).hexdigest() for name,data in files.items()}
assert expected['shared/ES2TrainerUI/ES2TrainerUI.lua']=='227a3c0c25bbc2d4f999d5fb85c79367752228d40bc5595a76c567be5be2cda0'
assert expected['CheatMenu/Scripts/main.lua']=='ab19fb40177fa61c4541fc254c7a36c013831c0b6e717817d41f11505a8ae771'
files['README.md']=(ROOT/'docs/ZERO_REQUIREMENTS_AND_INSTALLATION.md').read_bytes()
files['BUILD_SOURCE.txt']=(ui_commit+'\n').encode()
files['SHA256_MANIFEST.txt']=''.join(hashlib.sha256(v).hexdigest()+'  '+k+'\n' for k,v in sorted(files.items())).encode()
out=ROOT/'deliverables/ES2_Control_Deck_Native_Catalyst_Costs_QUERY_r4.zip';out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED) as z:
 for name,data in sorted(files.items()):
  info=zipfile.ZipInfo(name,date_time=(2026,10,22,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;z.writestr(info,data)
report,_=verify(out,commit=ui_commit)
report.update({'native_source_commit':native_commit,'ui_source_commit':ui_commit,
 'ci_artifact_sha256':native_report['sha256'],'baseline':baseline,'expected':expected,'installed':False})
(ROOT/'validation/STAGED.json').write_text(json.dumps(report,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,indent=2))
