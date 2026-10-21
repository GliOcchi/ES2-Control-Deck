"""Verify staged ZIP identity, complete manifest and safe Windows paths before extraction."""
from pathlib import Path, PurePosixPath
import argparse
import hashlib
import json
import re
import stat
import zipfile

def verify(archive, expected_zip=None, commit=None):
    digest=hashlib.sha256(archive.read_bytes()).hexdigest()
    if expected_zip and digest.lower()!=expected_zip.removeprefix('sha256:').lower():
        raise ValueError('Archive digest does not match expected source artifact')
    with zipfile.ZipFile(archive) as source:
        files={}
        names=set()
        total=0
        for info in source.infolist():
            name=info.filename.replace('\\','/')
            trimmed=name.rstrip('/')
            path=PurePosixPath(trimmed)
            if (not trimmed or name.startswith('/') or re.match(r'^[A-Za-z]:',name)
                or any(p in {'','..','.'} for p in trimmed.split('/'))
                or any(':' in p or p.endswith((' ','.')) for p in path.parts)
                or any(re.match(r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\.|$)',p,re.I) for p in path.parts)):
                raise ValueError('Unsafe Windows archive path: '+name)
            if stat.S_ISLNK(info.external_attr>>16):
                raise ValueError('Symlink archive entry: '+name)
            folded=trimmed.casefold()
            if folded in names:
                raise ValueError('Duplicate archive path: '+name)
            names.add(folded)
            if info.is_dir():
                continue
            total+=info.file_size
            if total>256*1024*1024:
                raise ValueError('Unexpected archive size')
            files[name]=source.read(info)
        manifest=files.get('SHA256_MANIFEST.txt')
        if manifest is None:
            raise ValueError('Package manifest missing')
        covered=set()
        for line in manifest.decode('utf-8-sig').splitlines():
            match=re.fullmatch(r'([0-9a-fA-F]{64})\s{2}(.+)',line)
            if not match:
                raise ValueError('Malformed package manifest')
            name=match[2].replace('\\','/')
            if name in covered or name not in files:
                raise ValueError('Duplicate/missing manifest entry: '+name)
            if hashlib.sha256(files[name]).hexdigest().lower()!=match[1].lower():
                raise ValueError('Package member digest mismatch: '+name)
            covered.add(name)
        if covered!=set(files)-{'SHA256_MANIFEST.txt'}:
            raise ValueError('Manifest does not cover the complete package')
        if commit and files.get('BUILD_SOURCE.txt',b'').decode('utf-8-sig').strip()!=commit:
            raise ValueError('Unexpected build source commit')
    return {'archive':str(archive.resolve()),'sha256':digest,'files':len(files),
            'uncompressed_bytes':total,'commit':commit,'status':'VERIFIED'},files

if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive',type=Path)
    parser.add_argument('--expected-zip')
    parser.add_argument('--commit')
    parser.add_argument('--extract-to',type=Path)
    parser.add_argument('--report',type=Path)
    args=parser.parse_args()
    result,files=verify(args.archive,args.expected_zip,args.commit)
    if args.extract_to:
        destination=args.extract_to.resolve()
        staging_root=Path(__file__).resolve().parents[1]/'deliverables'
        destination.relative_to(staging_root.resolve())
        if destination.exists():
            raise ValueError('Extraction destination must be new')
        destination.mkdir(parents=True)
        for name,data in files.items():
            target=(destination/name).resolve()
            target.relative_to(destination)
            target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes(data)
        result['extracted_to']=str(destination)
    if args.report:
        args.report.write_text(json.dumps(result,indent=2)+'\n',encoding='utf-8')
    print(json.dumps(result))
