"""Package the UI preview with the unchanged, previously verified helpers."""
from pathlib import Path
import datetime
import hashlib
import json
import shutil
import subprocess
import zipfile

root = Path(__file__).resolve().parents[1]
work = root / 'build/ui-redesign-20261206'
base = root / 'build/ui-polish-20261205/Windows-UI-Preview'
release = root / 'build/windows/x64/runner/Release'
out = work / 'Windows-UI-Preview'
assert (release / 'fly.exe').is_file()
skip = {'README-UI-20261205.txt', 'BUILD_INFO.json',
        'FILES.sha256.txt', 'UI_SOURCE_FILES.sha256.txt'}
for source in base.rglob('*'):
    if source.is_file() and source.name not in skip:
        target = out / source.relative_to(base)
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
for source in release.rglob('*'):
    relative = source.relative_to(release)
    if source.is_file() and relative.parts[0] != 'fly_service':
        target = out / relative
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)

changed = subprocess.check_output(
    ['git', 'diff', '--name-only', 'c87ed41', '--', 'lib'], cwd=root, text=True).splitlines()
added = subprocess.check_output(
    ['git', 'ls-files', '--others', '--exclude-standard', 'lib'],
    cwd=root, text=True).splitlines()
sources = sorted(set(changed + added))
source_hashes = {p: hashlib.sha256((root / p).read_bytes()).hexdigest()
                 for p in sources if (root / p).is_file()}
(out / 'UI_SOURCE_FILES.sha256.txt').write_text(
    ''.join(f'{digest}  {name}\n' for name, digest in source_hashes.items()),
    encoding='utf-8')
(out / 'README-UI-20261206.txt').write_text('''Fly UI preview · 2026-12-06

完整解压后运行 fly.exe；不要只复制 EXE。此包不自动安装、注册浏览器组件或替换正在运行的软件。
版本沿用 2.0.37+73，Service 1.8.0 / Host 1.1.0 / Schema 26 不变。
本轮重做灰白/青绿视觉体系、业务列表和详情分区、手机导航、任务属性、文件操作及创建弹框。
旧后台是否使用本轮 UI 包，仍由用户保存工作后手动选择；本包不会强制停止旧进程。

本轮相关自动化、布局、实际 Flutter 合成渲染和构建结果见仓库 docs/UI_REDESIGN_20261206_REPORT.md。
本包未重新进行原生 DPI、多屏、干净系统安装验收；手机和 Apple 平台也未做真机验收。
不含客户数据库、API Key 或临时测试资料。FILES.sha256.txt 为完整文件校验清单。
''', encoding='utf-8')
manifest_path = out / 'VERSION_MANIFEST.json'
version = json.loads(manifest_path.read_text(encoding='utf-8-sig'))
version['uiPreview'] = '2026-12-06'
manifest_path.write_text(json.dumps(version, ensure_ascii=False, indent=2), encoding='utf-8')
info = {'kind': 'Windows UI preview', 'version': '2.0.37+73',
        'baselineCommit': 'c87ed41', 'date': '2026-12-06',
        'serviceReusedFromVerifiedPreview': True,
        'systemRegistrationChanged': False, 'productionDataIncluded': False,
        'paidModelCalls': 0, 'signed': False,
        'builtAt': datetime.datetime.now(datetime.timezone.utc).isoformat()}
(out / 'BUILD_INFO.json').write_text(json.dumps(info, indent=2), encoding='utf-8')
files = sorted(p for p in out.rglob('*') if p.is_file() and p.name != 'FILES.sha256.txt')
assert not any(p.suffix.lower() in {'.db', '.sqlite', '.sqlite3', '.jks', '.pfx'} for p in files)
checks = {p.relative_to(out).as_posix(): hashlib.sha256(p.read_bytes()).hexdigest()
          for p in files}
for p in (base / 'fly_service').rglob('*'):
    if p.is_file():
        assert p.read_bytes() == (out / p.relative_to(base)).read_bytes()
(out / 'FILES.sha256.txt').write_text(
    ''.join(f'{digest}  {name}\n' for name, digest in checks.items()), encoding='utf-8')
archive = work / 'Fly-Windows-UI-20261206.zip'
with zipfile.ZipFile(archive, 'w', zipfile.ZIP_DEFLATED) as z:
    for p in sorted(out.rglob('*')):
        if p.is_file():
            z.write(p, 'Fly-Windows-UI-20261206/' + p.relative_to(out).as_posix())
with zipfile.ZipFile(archive) as z:
    assert z.testzip() is None
    assert len(z.namelist()) == len(checks) + 1
    for name, digest in checks.items():
        assert hashlib.sha256(z.read('Fly-Windows-UI-20261206/' + name)).hexdigest() == digest
report = {'directory': str(out), 'zip': str(archive), 'files': len(checks) + 1,
          'zipBytes': archive.stat().st_size,
          'zipSha256': hashlib.sha256(archive.read_bytes()).hexdigest(),
          'allZipContentsVerified': True, 'unchangedServiceVerified': True,
          'sourceFiles': source_hashes, 'businessDataIncluded': False}
(root / 'docs/verification/ui_redesign_20261206_package.json').write_text(
    json.dumps(report, ensure_ascii=False, indent=2), encoding='utf-8')
print(json.dumps({k: v for k, v in report.items() if k != 'sourceFiles'}, ensure_ascii=False))
