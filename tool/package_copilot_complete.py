from pathlib import Path
import hashlib,json,shutil,zipfile
root=Path(__file__).resolve().parents[1]
stage=root/'build/copilot-complete'
base=root/'build/crm-orders-release-20261207/Windows-Installer-Source'
release=root/'build/windows/x64/runner/Release'
service=stage/'service-final-overlay/fly_service'
host=stage/'host-build/bundle'
extension=root/'extensions/fly-copilot'
out=stage/'Windows-Installer-Source'
assert not out.exists(),'Use a fresh output directory'
for source in base.rglob('*'):
 if not source.is_file():continue
 rel=source.relative_to(base)
 if rel.parts[0] in {'fly_service','chrome-extension','native-host'} or (len(rel.parts)==1 and source.suffix.lower() in {'.json','.txt','.md'}):continue
 target=out/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
for origin,part in [(release,''),(service,'fly_service'),(host,'native-host')]:
 for source in origin.rglob('*'):
  if not source.is_file():continue
  rel=source.relative_to(origin)
  if part=='' and rel.parts[0] in {'fly_service','chrome-extension','native-host'}:continue
  target=out/part/rel;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
# Keep explicit redistribution notices with the Native Host too.
shutil.copytree(service/'licenses',out/'native-host/licenses')
for source in extension.iterdir():
 if source.is_file() and source.suffix in {'.js','.json','.css','.html'}:
  target=out/'chrome-extension'/source.name;target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
version=dict(desktop='2.0.39+75',service='1.10.0',extension='0.7.0',schema=28,nativeHost='1.1.0',nativeHostSchemas=[26,27,28])
(out/'VERSION_MANIFEST.json').write_text(json.dumps(version,indent=2),encoding='utf-8')
(out/'fly-release-version.txt').write_text('2.0.39+75\n',encoding='utf-8')
sources={}
for origin in ['lib','bin','extensions/fly-copilot','resources/ai/copilot']:
 for source in root.joinpath(origin).rglob('*'):
  if source.is_file():sources[source.relative_to(root).as_posix()]=hashlib.sha256(source.read_bytes()).hexdigest()
(out/'BUILD_INFO.json').write_text(json.dumps(dict(**version,baseline='86c2fd5',sourceSha256=sources,businessDataIncluded=False,credentialsIncluded=False,installed=False,nativeHostLicensesIncluded=True),indent=2),encoding='utf-8')
readme="""Fly 2.0.39+75 / Service 1.10.0 / Extension 0.7.0 / Schema28
Save work and stop the OLD Fly Service in Settings before installation. Close Desktop.
Keep a complete business backup. Upgrade takes an SQLite consistent pre-upgrade snapshot.
Use the COMPLETE installed directory; do not copy one EXE into an older installation.
Enable the trusted browser connection in Desktop explicitly and load chrome-extension in Chrome developer mode; disable the previous variant (same extension ID).
No Key, user database, chat, registration or production data is bundled. Configure your own Key in Fly AI settings.
WhatsApp matching uses exact public phone, never names; LID-only chats require the explicit Get latest messages contact-info action or manual confirmation. Your own account number is not guessed.
Facebook thread identifiers and person profile identifiers are distinct. Ambiguous CRM matches require duplicate cleanup in Desktop.
Only selected/currently loaded text is captured; no automatic historical scrolling or sending. Page selectors still need user testing on the real website.
Local test results are not proof of all third-party page versions. See docs/chrome/COPILOT_COMPLETE_TESTING.md.
Schema28 rollback requires the PRE-upgrade database/full business backup and previous COMPLETE application. Never open Schema28 with an older program.
"""
for name in ['README-TESTING.md','INSTALLATION.md','UPGRADE_AND_RECOVERY.md']:(out/name).write_text(readme,encoding='utf-8')
files=sorted(p for p in out.rglob('*') if p.is_file())
assert not any(p.suffix.lower() in {'.db','.sqlite','.sqlite3','.jks','.p12','.pfx'} for p in files)
checks={p.relative_to(out).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
(out/'FILES.sha256.txt').write_text(''.join(f'{v}  {k}\n' for k,v in checks.items()),encoding='utf-8')
for name,digest in checks.items():assert hashlib.sha256((out/name).read_bytes()).hexdigest()==digest
zipout=root/'dist/Fly-Copilot-0.7.0-20261207.zip';zipout.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(zipout,'w',zipfile.ZIP_DEFLATED) as z:
 for source in sorted((out/'chrome-extension').iterdir()):z.write(source,source.name)
with zipfile.ZipFile(zipout) as z:
 assert z.testzip() is None
 for name in z.namelist():assert z.read(name)==(out/'chrome-extension'/name).read_bytes()
(root/'docs/verification/copilot_complete_payload.json').write_text(json.dumps(dict(**version,files=len(checks)+1,extensionFiles=len(list((out/'chrome-extension').iterdir())),filesSha256=checks),indent=2),encoding='utf-8')
print(f'Verified complete payload: {len(checks)+1} files; independent extension ZIP CRC and byte comparison passed.')
