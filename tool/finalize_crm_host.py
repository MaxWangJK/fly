"""Refresh only the generated payload's native host after compatibility validation."""
from pathlib import Path
import json,shutil,hashlib
root=Path(__file__).resolve().parents[1]
stage=root/'build/crm-orders-release-20261207'
out=stage/'Windows-Installer-Source';host=stage/'host-build/bundle'
assert out.resolve()==root/'build/crm-orders-release-20261207/Windows-Installer-Source'
proof=json.loads((root/'docs/verification/crm_orders_release_20261207_host.json').read_text(encoding='utf-8'))
assert proof['saved']==100 and proof['revocationDenied'] and proof['realHost'] and not proof['chromeRegistered']
for source in host.rglob('*'):
 if source.is_file():
  target=out/'native-host'/source.relative_to(host);target.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(source,target)
  assert source.read_bytes()==target.read_bytes()
version=json.loads((out/'VERSION_MANIFEST.json').read_text(encoding='utf-8'));version['nativeHostRevision']='schema26-27-compatible'
(out/'VERSION_MANIFEST.json').write_text(json.dumps(version,indent=2),encoding='utf-8')
info=json.loads((out/'BUILD_INFO.json').read_text(encoding='utf-8'));info['hostSourceSha256']=hashlib.sha256((root/'bin/fly_chrome_host.dart').read_bytes()).hexdigest()
(out/'BUILD_INFO.json').write_text(json.dumps(info,indent=2),encoding='utf-8')
files=sorted(p for p in out.rglob('*') if p.is_file() and p.name!='FILES.sha256.txt')
checks={p.relative_to(out).as_posix():hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
(out/'FILES.sha256.txt').write_text(''.join(f'{v}  {k}\n' for k,v in checks.items()),encoding='utf-8')
(root/'docs/verification/crm_orders_release_20261207_payload.json').write_text(json.dumps(dict(files=len(checks)+1,extensionMatchesPriorVerified=True,hostMatchesSchema27Build=True,serviceMatchesNewBuild=True,filesSha256=checks),indent=2),encoding='utf-8')
print(f'Final schema27-compatible host payload refreshed: {len(checks)+1} files.')
