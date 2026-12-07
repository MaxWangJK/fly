$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$stage = Join-Path $root 'build/completion-feedback-20261207'
New-Item -ItemType Directory -Path $stage -Force | Out-Null
$dart = 'D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe'
$flutter = 'D:/ProgramData/flutter/bin/cache/flutter_tools.snapshot'
$taskPublicKey = [IO.File]::ReadAllText((Join-Path $root 'license_tools/public_key.txt')).Trim()
$common = @('--release','--no-pub','--build-name=2.0.37','--build-number=73','--dart-define=FLY_APP_VERSION=2.0.37+73','--dart-define=ENABLE_LOCAL_LICENSE=false',"--dart-define=LOCAL_LICENSE_PUBLIC_KEY=$taskPublicKey",'--dart-define=ENABLE_KNOWLEDGE_HUB=true',"--dart-define-from-file=$root/license_tools/private/book_build_defines.json",'--obfuscate')
& $dart $flutter build windows @common "--split-debug-info=$stage/symbols/windows" *> (Join-Path $stage 'windows-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows build failed; see private build log' }
Write-Output 'Windows release built.'
python tool/package_completion_feedback.py
if ($LASTEXITCODE -ne 0) { throw 'Windows payload verification failed' }
& 'C:/Users/Administrator/AppData/Local/Programs/Inno Setup 7/ISCC.exe' '/DAppVersion=2.0.37' '/DPackageName=Fly-Setup-2.0.37-build73-20261207-feedback' "/DAppSourceDir=$stage/Windows-Installer-Source" installer/Fly.iss *> (Join-Path $stage 'installer.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows installer compile failed' }
Write-Output 'Windows installer built.'
$env:JAVA_HOME = 'D:/soft/andro/jbr'
$env:ANDROID_SDK_ROOT = 'D:/soft/sdk'
& $dart $flutter build apk @common "--split-debug-info=$stage/symbols/android" *> (Join-Path $stage 'android-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Android build failed; see private build log' }
Write-Output 'Android release built.'
& (Join-Path $root 'scripts/verify_completion_feedback_20261207.ps1')
python tool/verify_completion_apk.py
if ($LASTEXITCODE -ne 0) { throw 'APK content inspection failed' }
