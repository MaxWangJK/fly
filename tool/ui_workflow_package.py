"""Package Desktop and the rebuilt 1.8.1 Service; preserve unrelated helpers."""
from pathlib import Path
import datetime
import hashlib
import json
import shutil
import subprocess
import zipfile

root = Path(__file__).resolve().parents[1]
work = root / 'build/ui-workflow-20261206'
base = root / 'build/ui-redesign-20261206/Windows-UI-Preview'
release = root / 'build/windows/x64/runner/Release'
out = work / 'Windows-UI-Preview'
assert (release / 'fly.exe').is_file()
skip = {'README-UI-20261206.txt', 'BUILD_INFO.json',
        'FILES.sha256.txt', 'UI_SOURCE_FILES.sha256.txt'}
for source in base.rglob('*'):
    if source.is_file() and source.name not in skip and source.relative_to(base).parts[0] != 'fly_service':
        target = out / source.relative_to(base)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
for source in release.rglob('*'):
    relative = source.relative_to(release)
    if source.is_file():
        target = out / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)

changed = subprocess.check_output(
    ['git', 'diff', '--name-only', '42c5a46', '--', 'lib'], cwd=root, text=True).splitlines()
added = subprocess.check_output(
    ['git', 'ls-files', '--others', '--exclude-standard', 'lib'],
    cwd=root, text=True).splitlines()
sources = sorted(set(changed + added))
source_hashes = {p: hashlib.sha256((root / p).read_bytes()).hexdigest()
                 for p in sources if (root / p).is_file()}
(out / 'UI_SOURCE_FILES.sha256.txt').write_text(
    ''.join(f'{digest}  {name}\n' for name, digest in source_hashes.items()),
    encoding='utf-8')
(out / 'README-WORKFLOW-20261206.txt').write_text('''Fly workflow preview · 2026-12-06

完整解压后运行 fly.exe；不要只复制 EXE。此包不自动安装、注册浏览器组件或替换正在运行的软件。
Desktop 2.0.37+73，Service 1.8.1 / Host 1.1.0 / Schema 26。Service已重建，完整配套使用。
本轮为客户/订单/任务详情与文件归类、单行表头和低干扰自动备份。自动备份需1.8.1后台；先保存工作，再在设置主动停止旧后台，关闭旧桌面后运行此完整目录。不会强制停止真实后台。
旧后台是否使用本轮 UI 包，仍由用户保存工作后手动选择；本包不会强制停止旧进程。

本轮相关自动化、布局、实际 Flutter 合成渲染和构建结果见仓库 docs/UI_WORKFLOW_20261206_REPORT.md。
本包未重新进行原生 DPI、多屏、干净系统安装验收；手机和 Apple 平台也未做真机验收。
不含客户数据库、API Key 或临时测试资料。FILES.sha256.txt 为完整文件校验清单。
''', encoding='utf-8')
manifest_path = out / 'VERSION_MANIFEST.json'
version = json.loads(manifest_path.read_text(encoding='utf-8-sig'))
version['uiPreview'] = 'workflow-2026-12-06'
version['service'] = '1.8.1'
manifest_path.write_text(json.dumps(version, ensure_ascii=False, indent=2), encoding='utf-8')
info = {'kind': 'Windows UI preview', 'version': '2.0.37+73',
        'baselineCommit': '42c5a46', 'date': '2026-12-06',
        'serviceReusedFromVerifiedPreview': False, 'serviceVersion': '1.8.1',
        'systemRegistrationChanged': False, 'productionDataIncluded': False,
        'paidModelCalls': 0, 'signed': False,
        'builtAt': datetime.datetime.now(datetime.timezone.utc).isoformat()}
(out / 'BUILD_INFO.json').write_text(json.dumps(info, indent=2), encoding='utf-8')
files = sorted(p for p in out.rglob('*') if p.is_file() and p.name != 'FILES.sha256.txt')
assert not any(p.suffix.lower() in {'.db', '.sqlite', '.sqlite3', '.jks', '.pfx'} for p in files)
checks = {p.relative_to(out).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
          for p in files}
for line in (out / 'fly_service/files.sha256.txt').read_text(encoding='utf-8-sig').splitlines():
    digest, name = line.split('  ', 1)
    assert hashlib.sha256((out / 'fly_service' / name).read_bytes()).hexdigest().lower() == digest.lower()
(out / 'FILES.sha256.txt').write_text(
    ''.join(f'{digest}  {name}\n' for name, digest in checks.items()), encoding='utf-8')
archive = work / 'Fly-Windows-Workflow-20261206.zip'
with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as z:
    for p in sorted(out.rglob('*')):
        if p.is_file():
            z.write(p, 'Fly-Windows-Workflow-20261206/' + p.relative_to(out).as_posix())
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert len(z.namelist()) == len(checks) + 1
    for name, digest in checks.items():
        assert hashlib.sha256(z.read('Fly-Windows-Workflow-20261206/' + name)).hexdigest() == digest
report = {'directory': str(out), 'zip': str(archive), 'files': len(checks) + 1,
          'zipBytes': archive.stat().st_size,
          'zipSha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
          'allZipContentsVerified': True, 'rebuiltServiceManifestVerified': True,
          'sourceFiles': source_hashes, 'businessDataIncluded': False}
(root / 'docs/verification/ui_workflow_20261206_package.json').write_text(
    json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({k: v for k, v in report.items() if k != 'sourceFiles'}, ensure_ascii=False))
