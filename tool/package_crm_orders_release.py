"""Build a complete installer payload with newly compiled Service 1.8.2."""
from pathlib import Path
import hashlib,json,shutil
root=Path(__file__).resolve().parents[1]
base=root/'build/completion-feedback-20261207/Windows-Installer-Source'
release=root/'build/windows/x64/runner/Release'
service=root/'build/crm-orders-release-20261207/service-overlay/fly_service'
out=root/'build/crm-orders-release-20261207/Windows-Installer-Source'
assert not out.exists(), 'Use a fresh payload directory'
assert (release/'data/app.so').is_file() and (service/'bin/fly_service.exe').is_file()
skip={'FILES.sha256.txt','BUILD_INFO.json','VERSION_MANIFEST.json','README-20261207.txt','README-TESTING.md','fly-release-version.txt','INSTALLATION.md','UPGRADE_AND_RECOVERY.md'}
for source in base.rglob('*'):
 if not source.is_file():continue
 rel=source.relative_to(base)
 if rel.parts[0]=='fly_service' or (len(rel.parts)==1 and source.name in skip):continue
 target=out/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
for source in release.rglob('*'):
 if not source.is_file():continue
 rel=source.relative_to(release)
 if rel.parts[0]=='fly_service':continue
 target=out/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
shutil.copytree(service,out/'fly_service')
host=root/'build/crm-orders-release-20261207/host-build/bundle'
for file in host.rglob('*'):
 if file.is_file():
  target=out/'native-host'/file.relative_to(host);target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(file,target)

for part,origin in [('native-host',host),('chrome-extension',base/'chrome-extension'),('fly_service',service)]:
 for source in origin.rglob('*'):
  if source.is_file():assert source.read_bytes()==(out/part/source.relative_to(origin)).read_bytes()
version=json.loads((base/'VERSION_MANIFEST.json').read_text(encoding='utf-8-sig'))
version.update(schema=27,service='1.8.2',desktop='2.0.38+74',uiPreview='crm-orders-release-20261207',nativeHostRevision='schema26-27-compatible')
(out/'VERSION_MANIFEST.json').write_text(json.dumps(version,indent=2),encoding='utf-8')
source=json.loads((root/'docs/verification/crm_order_20261207.json').read_text(encoding='utf-8'))['sourceSha256']
assert all(hashlib.sha256((root/p).read_bytes()).hexdigest()==digest for p,digest in source.items())
(out/'BUILD_INFO.json').write_text(json.dumps(dict(baseline='56989e6',desktop='2.0.38+74',service='1.8.2',schema=27,sourceSha256=source,hostSourceSha256=hashlib.sha256((root/'bin/fly_chrome_host.dart').read_bytes()).hexdigest(),businessDataIncluded=False,installedByBuild=False),indent=2),encoding='utf-8')
(out/'fly-release-version.txt').write_text('2.0.38+74\n',encoding='utf-8')
readme='''Fly 2.0.38+74 / Service 1.8.2 / Schema27
Customer navigation and follow-up, centered completion feedback, order status and monthly profit recognition.
Before installation: save work, close Fly, and stop the old background service in Settings.
Keep a complete business-data backup. The new service automatically takes a consistent database snapshot before schema upgrades.
The installer contains the complete desktop, new service, schema-compatible host and existing extension, native libraries and licenses.
No user database, credentials or API keys are included. Installation was not automatically executed.
Do not open a Schema27 database with an old application. Restore the complete pre-upgrade backup before reverting to Schema26.
'''
for name in ['README-20261207.txt','README-TESTING.md','INSTALLATION.md','UPGRADE_AND_RECOVERY.md']:(out/name).write_text(readme,encoding='utf-8')
files=sorted(p for p in out.rglob('*') if p.is_file() and p.name!='FILES.sha256.txt')
assert not any(p.suffix.lower() in {'.db','.sqlite','.sqlite3','.jks','.p12','.pfx'} for p in files)
checks={p.relative_to(out).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
(out/'FILES.sha256.txt').write_text(''.join(f'{v}  {k}\n' for k,v in checks.items()),encoding='utf-8')
(root/'docs/verification/crm_orders_release_20261207_payload.json').write_text(json.dumps(dict(files=len(checks)+1,extensionMatchesPriorVerified=True,hostMatchesSchema27Build=True,serviceMatchesNewBuild=True,filesSha256=checks),indent=2),encoding='utf-8')
print(f'Complete payload verified: {len(checks)+1} files; new Service 1.8.2; rebuilt schema-compatible Host; prior extension retained.')
