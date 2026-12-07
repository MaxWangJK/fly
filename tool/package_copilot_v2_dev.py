"""Build a separate, inspectable development directory; never install/register."""
import hashlib
import json
import shutil
from pathlib import Path

root = Path(__file__).resolve().parents[1]
base = root / 'build/crm-orders-release-20261207/Windows-Installer-Source'
service = root / 'build/copilot-v2/service-overlay/fly_service'
extension = root / 'extensions/fly-copilot'
out = root / 'build/copilot-v2/Windows-Dev'
assert not out.exists(), 'Use a new development output directory'
assert (service / 'bin/fly_service.exe').is_file()
for line in (base / 'FILES.sha256.txt').read_text(encoding='utf-8-sig').splitlines():
    digest, name = line.split('  ', 1)
    assert hashlib.sha256((base / name).read_bytes()).hexdigest().lower() == digest.lower()
for item in base.rglob('*'):
    if not item.is_file():
        continue
    relative = item.relative_to(base)
    if relative.parts[0] in {'fly_service', 'chrome-extension'} or item.name == 'FILES.sha256.txt':
        continue
    target = out / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(item, target)
shutil.copytree(service, out / 'fly_service')
for item in extension.iterdir():
    if item.is_file() and item.suffix in {'.js', '.css', '.html', '.json'}:
        target = out / 'chrome-extension' / item.name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(item, target)
manifest = json.loads((base / 'VERSION_MANIFEST.json').read_text(encoding='utf-8-sig'))
manifest.update(service='1.9.0', extension='0.6.0', uiPreview='copilot-v2-first-module')
(out / 'VERSION_MANIFEST.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
sources = {}
for item in [*extension.rglob('*'), *root.joinpath('resources/ai/copilot').rglob('*'),
             *root.joinpath('lib/core/chat').glob('*.dart'),
             root/'lib/core/local_service/browser_chat_service.dart',
             root/'lib/core/local_service/local_business_server.dart']:
    if item.is_file():
        sources[item.relative_to(root).as_posix()] = hashlib.sha256(item.read_bytes()).hexdigest()
(out / 'BUILD_INFO.json').write_text(json.dumps({
    'baseline': '821ee8b', 'desktopReusedVerifiedBuild': '2.0.38+74',
    'serviceRebuilt': '1.9.0', 'extension': '0.6.0', 'schema': 27,
    'originalDataOrProfileChanged': False, 'sourceSha256': sources,
}, indent=2), encoding='utf-8')
(out / 'README-COPILOT-V2.md').write_text('''# Fly Copilot V2 — first module development build

This is a separate development directory, not an installed upgrade.
Desktop reuses verified 2.0.38+74; the companion Service is newly compiled 1.9.0.
The Native Host remains schema26/27-compatible 1.1.0; extension is 0.6.0.
No new database migration (Schema27). No AI Key, business data or registration included.

Before trying this directory, save work, stop the old Service in Fly settings,
and close the old Desktop. Use a separate empty data directory for synthetic tests.
Launch fly.exe from this COMPLETE directory. Never copy only one executable.
Browser registration/trusted client changes must be explicitly performed by you
through existing Fly setup; this build does not change them automatically.
Load chrome-extension in Chrome developer mode after disabling the old variant.
Existing site/business/Provider permissions and identity confirmation still apply.
The extension shows an upgrade hint if an older Service is still running.

New: four task policies, bounded contexts, typed bilingual results, local background,
history and cache reuse, capture counts and glass shortcut styling.
Not finished: automatic identity matching/unregistered-contact persistence,
full snapshot version/rebuild API, 80 strategy cards and desktop strategy manager,
phrase hierarchy and remote JSON adapter management. Live site/model not verified.

The original dist installers remain unchanged. No install, push or paid API call ran.
''', encoding='utf-8')
rows = []
for item in sorted(out.rglob('*')):
    if item.is_file():
        rows.append(f'{hashlib.sha256(item.read_bytes()).hexdigest()}  {item.relative_to(out).as_posix()}')
(out / 'FILES.sha256.txt').write_text('\n'.join(rows)+'\n', encoding='utf-8')
for line in rows:
    digest, name = line.split('  ', 1)
    assert hashlib.sha256((out / name).read_bytes()).hexdigest() == digest
evidence = {'directory': str(out), 'filesVerified': len(rows)+1,
            'desktopRecompiled': False, 'service': '1.9.0', 'schema': 27,
            'extension': '0.6.0', 'installed': False, 'paidApiCalls': 0,
            'sourceSha256': sources}
(root/'docs/verification/copilot_v2_build.json').write_text(json.dumps(evidence, indent=2), encoding='utf-8')
print(f'Independent development directory verified: {len(rows)+1} files')
