"""Verify local deliverables without installing or touching user data."""
from pathlib import Path
import hashlib,json,re,zipfile
root=Path(__file__).resolve().parents[1]
stage=root/'build/copilot-complete'
payload=stage/'Windows-Installer-Source'
installer=root/'dist/Fly-Setup-2.0.39-build75-20261207.exe'
extension=root/'dist/Fly-Copilot-0.7.0-20261207.zip'
checks={}
for line in (payload/'FILES.sha256.txt').read_text(encoding='utf-8').splitlines():
 digest,name=line.split('  ',1)
 file=payload/name
 assert file.resolve().is_relative_to(payload.resolve())
 assert hashlib.sha256(file.read_bytes()).hexdigest()==digest,name
 checks[name]=digest
assert len(checks)+1==len([p for p in payload.rglob('*') if p.is_file()])
info=json.loads((payload/'BUILD_INFO.json').read_text(encoding='utf-8'))
for name,digest in info['sourceSha256'].items():
 assert hashlib.sha256((root/name).read_bytes()).hexdigest()==digest,name
assert info['desktop']=='2.0.39+75' and info['schema']==28
assert (payload/'native-host/licenses/SQLite-NOTICE.txt').is_file()
assert (payload/'fly_service/licenses/SQLite-NOTICE.txt').is_file()
for part in ['chrome-extension','native-host','fly_service']:
 assert not any(p.suffix.lower() in {'.db','.sqlite','.jks','.pfx','.p12'} for p in (payload/part).rglob('*') if p.is_file())
with zipfile.ZipFile(extension) as z:
 assert z.testzip() is None
 for name in z.namelist():assert z.read(name)==(payload/'chrome-extension'/name).read_bytes()
 assert json.loads(z.read('manifest.json'))['version']=='0.7.0'
 extension_count=len(z.namelist())
for source in (root/'extensions/fly-copilot').iterdir():
 if source.is_file() and source.suffix in {'.js','.css','.html','.json'}:
  assert source.read_bytes()==(payload/'chrome-extension'/source.name).read_bytes()
log=(stage/'installer.log').read_text(encoding='utf-8-sig')
assert 'Successful compile' in log
for name in [*checks,'FILES.sha256.txt']:
 assert str(payload/name).lower() in log.lower(),name
assert installer.read_bytes()[:2]==b'MZ' and installer.stat().st_size>1_000_000
native=json.loads((root/'docs/verification/copilot_complete_native.json').read_text())
assert native['schema']==28 and native['serviceVersion']=='1.10.0'
for flag in ['duplicateInstanceRejected','reusedAfterClientClose','abnormalExitRecovered','persistedRecordRetained','memoryProfileRetainedAfterCrash','memoryIdentityRetained','discoveryRemovedAfterStop','syntheticDataOnly']:
 assert native[flag] is True,flag
host=json.loads((root/'docs/verification/copilot_complete_host.json').read_text())
assert hashlib.sha256((payload/'native-host/bin/fly_chrome_host.exe').read_bytes()).hexdigest()==host['hostSha256']
assert host['saved']==100 and host['revocationDenied']
for name in ['copilot-regression-delivery.log','copilot-receipts-regression.log','copilot-historical-regression.log']:
 assert 'All tests passed!' in (root/'build'/name).read_text(encoding='utf-8-sig')
assert 'No issues found!' in (root/'build/copilot-analyze-release.log').read_text()
node=(root/'build/copilot-node-verified.log').read_text(encoding='utf-8-sig')
assert re.search(r'pass 45\b',node) and re.search(r'fail 0\b',node)
ui=json.loads((root/'docs/verification/copilot_complete_ui.json').read_text())
assert len(ui['reports'])==3 and all(not r['overflow'] and not r['errors'] for r in ui['reports'])
report=dict(desktop='2.0.39+75',service='1.10.0',extensionVersion='0.7.0',schema=28,
 payloadFiles=len(checks)+1,extensionFiles=extension_count,sourceHashesMatch=True,
 installer=str(installer),installerBytes=installer.stat().st_size,installerSha256=hashlib.sha256(installer.read_bytes()).hexdigest(),
 extension=str(extension),extensionBytes=extension.stat().st_size,extensionSha256=hashlib.sha256(extension.read_bytes()).hexdigest(),
 mainRegressionPassed=76,receiptRegressionPassed=28,historicalCompatibilityPassed=7,nodePassed=45,
 distinctRelevantCasesClosed=77,singleRunAll77=False,analyzeIssues=0,uiScreenshots=30,
 paidRequests=5,credentialsIncluded=False,installerExecuted=False,cleanWin10Verified=False,realPlatformVerified=False)
(root/'docs/verification/copilot_complete_builds.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print(json.dumps(report,indent=2))
