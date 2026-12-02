"""Verify every shipped file and matching native/extension sources. No app launch."""
import hashlib
import json
from pathlib import Path
import zipfile
from datetime import datetime, timezone

ROOT = Path(__file__).resolve().parents[1]
BASE = ROOT / 'build/chrome-6e'
TARGET = BASE / 'Windows-Dev'
ZIP = BASE / 'Fly-Chrome-6E-Windows-x64-2.0.37-build73.zip'


def digest(data):
    return hashlib.sha256(data).hexdigest().upper()


def main():
    actual = {p.relative_to(TARGET).as_posix(): p for p in TARGET.rglob('*') if p.is_file()}
    listed = {}
    for line in (TARGET / 'FILES.sha256.txt').read_text(encoding='utf-8-sig').splitlines():
        checksum, name = line.split('  ', 1)
        listed[name.replace('\\', '/')] = checksum
    assert set(listed) == set(actual) - {'FILES.sha256.txt'}
    for name, checksum in listed.items():
        assert digest(actual[name].read_bytes()) == checksum, name
    with zipfile.ZipFile(ZIP) as archive:
        members = {n: i for n, i in ((i.filename.replace('\\', '/'), i) for i in archive.infolist()) if not i.is_dir()}
        assert set(members) == {'Windows-Dev/' + n for n in actual}
        for name, file in actual.items():
            assert digest(archive.read(members['Windows-Dev/' + name])) == digest(file.read_bytes()), name
    assert not any(p.suffix.lower() in {'.db', '.sqlite', '.sqlite3', '.p12', '.jks'} for p in actual.values())
    extension_files = [p for p in (ROOT / 'extensions/fly-chrome').iterdir() if p.is_file()]
    for p in extension_files:
        assert p.read_bytes() == (TARGET / 'chrome-extension' / p.name).read_bytes(), p.name
    public_key = json.loads((TARGET / 'chrome-extension/manifest.json').read_text())['key']
    import base64
    extension_id = ''.join(chr(ord('a') + int(c, 16)) for c in hashlib.sha256(base64.b64decode(public_key)).hexdigest()[:32])
    assert extension_id == 'aedkbfkpaakddjnknbdaehlnlcbfkeia'
    native_count = 0
    for source, target in [('service-final/bundle', 'fly_service'), ('host-final/bundle', 'native-host')]:
        for p in (BASE / source).rglob('*'):
            if p.is_file():
                assert p.read_bytes() == (TARGET / target / p.relative_to(BASE / source)).read_bytes(), str(p)
                native_count += 1
    assert (TARGET / 'data/app.so').read_bytes() == (ROOT / 'build/windows/x64/runner/Release/data/app.so').read_bytes()
    source_manifest = json.loads((ROOT / 'extensions/fly-chrome/manifest.json').read_text())
    assert source_manifest['version'] == '0.5.1'
    assert 'chrome_url_overrides' not in source_manifest
    variant_evidence = []
    for variant in ('standard', 'newtab'):
        directory = BASE / f'extension-{variant}-0.5.1'
        package = BASE / f'Fly-Chrome-Extension-0.5.1-{variant}.zip'
        current = {p.name: p for p in directory.iterdir() if p.is_file()}
        assert set(current) == {p.name for p in extension_files}
        expected = dict(source_manifest)
        if variant == 'newtab':
            expected['chrome_url_overrides'] = {'newtab': 'workspace.html'}
        assert json.loads(current['manifest.json'].read_text()) == expected
        for p in extension_files:
            if p.name != 'manifest.json':
                assert p.read_bytes() == current[p.name].read_bytes()
        with zipfile.ZipFile(package) as archive:
            entries = [i for i in archive.infolist() if not i.is_dir()]
            assert len(entries) == len(current)
            assert {i.filename for i in entries} == set(current)
            for i in entries:
                assert archive.read(i) == current[i.filename].read_bytes()
        variant_evidence.append({'variant': variant, 'filesVerified': len(current), 'zipSha256': digest(package.read_bytes())})
    evidence = {'date': datetime.now(timezone.utc).isoformat(), 'allFilesHashVerified': len(actual), 'zipEntriesVerified': len(members),
                'nativeBundleFilesCompared': native_count, 'extensionFilesCompared': len(extension_files),
                'extensionId': extension_id, 'noDatabaseOrPrivateSigningKey': True,
                'zipSha256': digest(ZIP.read_bytes()), 'zipBytes': ZIP.stat().st_size,
                'extensionVariants': variant_evidence,
                'windowsLaunched': False, 'realAccountVerified': False}
    (ROOT / 'docs/verification/chrome6e_package_verification.json').write_text(json.dumps(evidence, indent=2), encoding='utf-8')
    print(json.dumps(evidence))


if __name__ == '__main__':
    main()
