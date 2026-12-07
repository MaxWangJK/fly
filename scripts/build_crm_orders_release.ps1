$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$stage = Join-Path $root 'build/crm-orders-release-20261207'
New-Item -ItemType Directory -Path $stage -Force | Out-Null
$dart = 'D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe'
$flutter = 'D:/ProgramData/flutter/bin/cache/flutter_tools.snapshot'
$taskPublicKey = [IO.File]::ReadAllText((Join-Path $root 'license_tools/public_key.txt')).Trim()
$common = @('--release','--no-pub','--build-name=2.0.38','--build-number=74','--dart-define=FLY_APP_VERSION=2.0.38+74','--dart-define=ENABLE_LOCAL_LICENSE=false',"--dart-define=LOCAL_LICENSE_PUBLIC_KEY=$taskPublicKey",'--dart-define=ENABLE_KNOWLEDGE_HUB=true',"--dart-define-from-file=$root/license_tools/private/book_build_defines.json",'--obfuscate')
& (Join-Path $root 'scripts/build_local_service.ps1') -Output "$stage/service-build" -DesktopOutput "$stage/service-overlay" *> (Join-Path $stage 'service-build.log')
Write-Output 'Service 1.8.2 built with native dependencies.'
& $dart build cli --target bin/fly_chrome_host.dart --output "$stage/host-build" *> (Join-Path $stage 'host-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Native Host build failed' }
& $dart run tool/chrome_chat_native_smoke.dart "$stage/host-build/bundle/bin/fly_chrome_host.exe" 'docs/verification/crm_orders_release_20261207_host.json' *> (Join-Path $stage 'host-smoke.log')
if ($LASTEXITCODE -ne 0) { throw 'Native Host schema compatibility failed' }

& $dart $flutter build windows @common "--split-debug-info=$stage/symbols/windows" *> (Join-Path $stage 'windows-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows build failed; see private build log' }
Write-Output 'Windows release built.'
python tool/package_crm_orders_release.py
if ($LASTEXITCODE -ne 0) { throw 'Windows payload verification failed' }
& $dart run tool/p0_service_smoke.dart "$stage/Windows-Installer-Source/fly_service/bin/fly_service.exe" 'docs/verification/crm_orders_release_20261207_native.json' *> (Join-Path $stage 'native-smoke.log')
if ($LASTEXITCODE -ne 0) { throw 'Isolated release service verification failed' }
Write-Output 'Packaged Service 1.8.2 isolated native lifecycle verified.'
& 'C:/Users/Administrator/AppData/Local/Programs/Inno Setup 7/ISCC.exe' '/DAppVersion=2.0.38' '/DPackageName=Fly-Setup-2.0.38-build74-20261207' "/DAppSourceDir=$stage/Windows-Installer-Source" installer/Fly.iss *> (Join-Path $stage 'installer.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows installer compile failed' }
Write-Output 'Windows installer built.'
$env:JAVA_HOME = 'D:/soft/andro/jbr'
$env:ANDROID_SDK_ROOT = 'D:/soft/sdk'
& $dart $flutter build apk @common "--split-debug-info=$stage/symbols/android" *> (Join-Path $stage 'android-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Android build failed; see private build log' }
Write-Output 'Android release built.'
& (Join-Path $root 'scripts/verify_crm_orders_release.ps1')
python tool/verify_crm_orders_apk.py
if ($LASTEXITCODE -ne 0) { throw 'APK content inspection failed' }
