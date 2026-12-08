from pathlib import Path
import hashlib,json,subprocess,zipfile

root=Path(__file__).resolve().parents[1]; stage=root/'build/navigation-mobile-20261208'
payload=stage/'Windows-Installer-Source-final'
proof=json.loads((stage/'payload-verification.json').read_text())
for name,digest in proof['hashes'].items():
    p=payload/name
    assert p.resolve().is_relative_to(payload.resolve())
    assert hashlib.sha256(p.read_bytes()).hexdigest()==digest,name
info=json.loads((payload/'BUILD_INFO.json').read_text())
for name,digest in info['sourceSha256'].items():
    assert hashlib.sha256((root/name).read_bytes()).hexdigest()==digest,'Source changed after packaging: '+name
apk=root/'dist/Fly-Android-2.0.40-build76-20261208.apk'
reader=Path('D:/soft/sdk/ndk/28.2.13676358/toolchains/llvm/prebuilt/windows-x86_64/bin/llvm-readelf.exe')
abis=[]
with zipfile.ZipFile(apk) as z:
    assert z.testzip() is None
    for name in z.namelist():
        if name.startswith('lib/') and name.endswith('/libapp.so'):
            p=stage/'apk-inspection'/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_bytes(z.read(name))
            output=subprocess.run([str(reader),'--sections','--wide',str(p)],capture_output=True,text=True,check=True).stdout
            assert '.debug_' not in output,name
            abis.append(name.split('/')[1])
    assert set(abis)=={'armeabi-v7a','arm64-v8a','x86_64'},abis
files=[]
for name in ['Fly-Setup-2.0.40-build76-20261208.exe','Fly-Android-2.0.40-build76-20261208.apk']:
    p=root/'dist'/name;files.append(dict(name=name,bytes=p.stat().st_size,sha256=hashlib.sha256(p.read_bytes()).hexdigest()))
report=dict(version='2.0.40+76',service='1.10.0',schema=28,payloadFiles=proof['files'],sourceFingerprintVerified=True,apkCrcVerified=True,appElfDebugSectionsAbsent=True,abis=abis,files=files,installed=False,appleValidated=False)
(stage/'final-artifact-verification.json').write_text(json.dumps(report,indent=2))
print(json.dumps(report,indent=2))
