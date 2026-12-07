"""Inspect the final signed APK without modifying or re-signing it."""
from pathlib import Path
import zipfile, subprocess, json
root=Path(__file__).resolve().parents[1]
apk=root/'dist/Fly-Android-2.0.37-build73-20261207-feedback.apk'
reader=Path('D:/soft/sdk/ndk/28.2.13676358/toolchains/llvm/prebuilt/windows-x86_64/bin/llvm-readelf.exe')
work=root/'build/completion-feedback-20261207/apk-inspection'
results=[]
with zipfile.ZipFile(apk) as archive:
    assert archive.testzip() is None
    entries=[n for n in archive.namelist() if n.startswith('lib/') and n.endswith('/libapp.so')]
    assert len(entries)==3, entries
    for name in entries:
        target=work/name
        target.parent.mkdir(parents=True,exist_ok=True)
        target.write_bytes(archive.read(name))
        result=subprocess.run([str(reader),'--sections','--wide',str(target)],capture_output=True,text=True,check=True)
        assert '.debug_' not in result.stdout, 'Unstripped final app ELF: '+name
        results.append({'entry':name,'debugSectionsAbsent':True})
(root/'docs/verification/completion_feedback_20261207_apk.json').write_text(json.dumps({'apkCrcVerified':True,'appElf':results},indent=2),encoding='utf-8')
print('APK CRC verified; all three packaged application ELFs have no debug sections.')
