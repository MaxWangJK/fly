$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$stage = Join-Path $root 'build/copilot-complete'
$dart = 'D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe'
& (Join-Path $root 'scripts/build_local_service.ps1') -Output "$stage/service-final-build" -DesktopOutput "$stage/service-final-overlay" *> (Join-Path $stage 'service-final.log')
python tool/package_copilot_complete.py
if ($LASTEXITCODE -ne 0) { throw 'Windows payload verification failed' }
& $dart run tool/p0_service_smoke.dart "$stage/Windows-Installer-Source/fly_service/bin/fly_service.exe" 'docs/verification/copilot_complete_native.json' *> (Join-Path $stage 'native-smoke.log')
if ($LASTEXITCODE -ne 0) { throw 'Isolated release service verification failed' }
Write-Output 'Packaged Service 1.10.0 isolated native lifecycle verified.'
& 'C:/Users/Administrator/AppData/Local/Programs/Inno Setup 7/ISCC.exe' '/DAppVersion=2.0.39' '/DPackageName=Fly-Setup-2.0.39-build75-20261207' "/DAppSourceDir=$stage/Windows-Installer-Source" installer/Fly.iss *> (Join-Path $stage 'installer.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows installer compile failed' }
Write-Output 'Windows installer built.'
python tool/verify_copilot_complete.py
if ($LASTEXITCODE -ne 0) { throw 'Final delivery verification failed' }
