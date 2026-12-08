from pathlib import Path
import hashlib,json,shutil

root=Path(__file__).resolve().parents[1]
stage=root/'build/navigation-mobile-20261208'
base=root/'build/copilot-complete/Windows-Installer-Source'
release=root/'build/windows/x64/runner/Release'
service=stage/'service-overlay/fly_service'
out=stage/'Windows-Installer-Source-final'
if out.exists():
    proof=json.loads((stage/'payload-verification.json').read_text())
    for name,digest in proof['hashes'].items():
        assert hashlib.sha256((out/name).read_bytes()).hexdigest()==digest,name
    info=json.loads((out/'BUILD_INFO.json').read_text())
    for name,digest in info['sourceSha256'].items():
        assert hashlib.sha256((root/name).read_bytes()).hexdigest()==digest,name
    print('Existing immutable Windows payload verified; no files replaced.')
    raise SystemExit(0)
assert (release/'fly.exe').exists() and (service/'bin/fly_service.exe').exists()
metadata={'BUILD_INFO.json','FILES.sha256.txt','fly-release-version.txt','VERSION_MANIFEST.json','README-TESTING.md','INSTALLATION.md','UPGRADE_AND_RECOVERY.md','native_assets.json'}
# Retain the validated native runtime, Host and extension; replace Flutter data
# and Service from this build, never copy user directories or build caches.
for origin,skip in [(base,{'data','fly_service'}),(release,{'fly_service','native-host','chrome-extension'})]:
    for source in origin.rglob('*'):
        if not source.is_file():continue
        rel=source.relative_to(origin)
        if rel.parts[0] in skip:continue
        if len(rel.parts)==1 and source.name in metadata:continue
        target=out/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
shutil.copytree(service,out/'fly_service')
runtime=json.loads((out/'data/flutter_assets/NativeAssetsManifest.json').read_text())
assert runtime['native-assets']['windows_x64']['package:sqlite3/src/ffi/libsqlite3.g.dart']==['absolute','sqlite3.dll']
assert (out/'sqlite3.dll').exists() and (out/'THIRD-PARTY-MEDIA.txt').exists()
version=dict(desktop='2.0.40+76',service='1.10.0',schema=28,extension='0.7.0',nativeHost='1.1.0')
(out/'VERSION_MANIFEST.json').write_text(json.dumps(version,indent=2))
(out/'fly-release-version.txt').write_text('2.0.40+76\n')
sources={}
for part in ['lib','bin','resources','extensions/fly-copilot']:
    for p in (root/part).rglob('*'):
        if p.is_file():sources[p.relative_to(root).as_posix()]=hashlib.sha256(p.read_bytes()).hexdigest()
for name in ['pubspec.yaml','android/gradle.properties','android/app/build.gradle.kts']:
    sources[name]=hashlib.sha256((root/name).read_bytes()).hexdigest()
(out/'BUILD_INFO.json').write_text(json.dumps(dict(**version,baseline='3f1ab19',sourceSha256=sources,businessDataIncluded=False,credentialsIncluded=False,installed=False,dartObfuscated=True),indent=2))
(out/'README-TESTING.md').write_text('Fly 2.0.40+76\nSave edits, back up business data, stop the old background service in Settings and close Desktop before installing. Use the complete installed directory. Schema28 is unchanged. No user data or API credentials are included.\nDesktop: drag navigation or labels to reorder. Mobile: touch and hold labels. Rescheduling a client already shown today retains that client for the current local day; tomorrow is recalculated.\nApple targets remain unverified; read docs/MACBOOK_TRANSFER_AND_BUILD.md. Windows clean-system installation, Android hardware and real multi-device synchronization need user acceptance.\n',encoding='utf-8')
files=sorted(p for p in out.rglob('*') if p.is_file())
assert not any(p.suffix.lower() in {'.sqlite','.sqlite3','.db','.p12','.pfx','.jks'} for p in files)
for origin,part in [(release,''),(service,'fly_service')]:
    for p in origin.rglob('*'):
        if not p.is_file():continue
        rel=p.relative_to(origin)
        if not part and (rel.parts[0] in {'fly_service','native-host','chrome-extension'} or (len(rel.parts)==1 and p.name in metadata)):continue
        assert (out/part/rel).read_bytes()==p.read_bytes(),str(rel)
checks={p.relative_to(out).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
(out/'FILES.sha256.txt').write_text(''.join(f'{v}  {k}\n' for k,v in checks.items()))
(stage/'payload-verification.json').write_text(json.dumps(dict(**version,files=len(files)+1,hashes=checks),indent=2))
print('Verified complete installer payload:',len(files)+1,'files')
