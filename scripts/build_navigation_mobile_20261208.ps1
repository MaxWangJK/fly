param([ValidateSet('Windows','Android','Package')][string]$Phase = 'Windows')
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$stage = Join-Path $root 'build/navigation-mobile-20261208'
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$dart = 'D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe'
$flutter = 'D:/ProgramData/flutter/bin/cache/flutter_tools.snapshot'
$python = 'C:/Users/Administrator/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe'
if ($Phase -eq 'Windows') {
  $publicKey = [IO.File]::ReadAllText((Join-Path $root 'license_tools/public_key.txt')).Trim()
  & $dart $flutter build windows --release --no-pub --build-name=2.0.40 --build-number=76 `
    --dart-define=FLY_APP_VERSION=2.0.40+76 --dart-define=ENABLE_LOCAL_LICENSE=false `
    "--dart-define=LOCAL_LICENSE_PUBLIC_KEY=$publicKey" --dart-define=ENABLE_KNOWLEDGE_HUB=true `
    "--dart-define-from-file=$root/license_tools/private/book_build_defines.json" `
    --obfuscate "--split-debug-info=$stage/symbols/windows" *> "$stage/windows-build.log"
  if ($LASTEXITCODE -ne 0) { throw 'Windows build failed; see stage log.' }
  & (Join-Path $PSScriptRoot 'build_local_service.ps1') -Output "$stage/service-build" -DesktopOutput "$stage/service-overlay" *> "$stage/service-build.log"
  Write-Output 'Desktop and complete Service built, without installing or touching running data.'
} elseif ($Phase -eq 'Android') {
  & (Join-Path $PSScriptRoot 'build_android_release.ps1') *> "$stage/android-build.log"
  if ($LASTEXITCODE -ne 0) { throw 'Android build failed; see stage log.' }
  Write-Output 'Android APK built with the original release identity.'
} else {
  $reusePayload = Test-Path -LiteralPath "$stage/Windows-Installer-Source-final"
  & $python tool/package_navigation_mobile_20261208.py
  if ($LASTEXITCODE -ne 0) { throw 'Payload verification failed.' }
  if ($reusePayload) {
    $existingInstaller = Join-Path $root 'dist/Fly-Setup-2.0.40-build76-20261208.exe'
    if ((Test-Path -LiteralPath $existingInstaller) -and
        ([IO.File]::ReadAllText("$stage/installer.log") -match 'Successful compile')) {
      Write-Output 'Existing Windows installer retained; final verifier checks its full payload.'
      return
    }
    throw 'Existing payload retained. Wait for the original installer build and verify it before retrying.'
  }
  & 'C:/Users/Administrator/AppData/Local/Programs/Inno Setup 7/ISCC.exe' `
    '/DAppVersion=2.0.40' '/DPackageName=Fly-Setup-2.0.40-build76-20261208' `
    "/DAppSourceDir=$stage/Windows-Installer-Source-final" installer/Fly.iss *> "$stage/installer.log"
  if ($LASTEXITCODE -ne 0) { throw 'Installer compile failed.' }
  Write-Output 'Windows installation EXE built.'
}
