"""Assemble the complete existing Windows bundle for an Inno installer (no ZIP)."""
from pathlib import Path
import hashlib, json, shutil
root = Path(__file__).resolve().parents[1]
base = root / 'build/ui-workflow-20261206/Windows-UI-Preview'
release = root / 'build/windows/x64/runner/Release'
out = root / 'build/completion-feedback-20261207/Windows-Installer-Source'
assert (base / 'fly_service/bin/fly_service.exe').is_file()
assert (release / 'data/app.so').is_file()
skip = {'FILES.sha256.txt', 'UI_SOURCE_FILES.sha256.txt', 'BUILD_INFO.json', 'README-WORKFLOW-20261206.txt'}
for source in base.rglob('*'):
    if source.is_file() and source.name not in skip:
        target = out / source.relative_to(base)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
for source in release.rglob('*'):
    if source.is_file():
        target = out / source.relative_to(release)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
# Every unchanged helper must still match the previously tested complete bundle.
for part in ['fly_service', 'native-host', 'chrome-extension']:
    for source in (base / part).rglob('*'):
        if source.is_file():
            assert source.read_bytes() == (out / source.relative_to(base)).read_bytes(), str(source)
version = json.loads((base / 'VERSION_MANIFEST.json').read_text(encoding='utf-8-sig'))
version['uiPreview'] = 'completion-feedback-20261207'
(out / 'VERSION_MANIFEST.json').write_text(json.dumps(version, indent=2), encoding='utf-8')
(out / 'BUILD_INFO.json').write_text(json.dumps({'date': '2026-12-07', 'baseline': '6be1a5f', 'desktop': '2.0.37+73', 'service': '1.8.1', 'schema': 26, 'feedbackSourceSha256': hashlib.sha256((root / 'lib/shared/design_system/success_feedback.dart').read_bytes()).hexdigest(), 'businessDataIncluded': False, 'installedByBuild': False}, indent=2), encoding='utf-8')
(out / 'README-20261207.txt').write_text('Fly 2.0.37+73 / Service 1.8.1 / Schema26\n2026-12-07: anchor completion feedback at controls; reconcile task selection; hide review AI entry.\nSave work and stop the old background service before installing this version.\nNo user database or credentials are included.\n', encoding='utf-8')
(out / 'README-TESTING.md').write_text((out / 'README-20261207.txt').read_text(encoding='utf-8'), encoding='utf-8')
files = sorted(p for p in out.rglob('*') if p.is_file() and p.name != 'FILES.sha256.txt')
assert not any(p.suffix.lower() in {'.db', '.sqlite', '.sqlite3', '.p12', '.jks', '.pfx'} for p in files)
checks = {p.relative_to(out).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
(out / 'FILES.sha256.txt').write_text(''.join(f'{digest}  {name}\n' for name, digest in checks.items()), encoding='utf-8')
(root / 'docs/verification/completion_feedback_20261207_payload.json').write_text(json.dumps({'files':len(checks)+1,'serviceAndHostAndExtensionMatchBaseline':True,'filesSha256':checks}, indent=2), encoding='utf-8')
print(f'Complete installer source: {len(checks)+1} files; unchanged helpers verified.')
