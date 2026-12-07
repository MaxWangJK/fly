param([switch]$Resume)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$stage = Join-Path $root 'build/copilot-complete'
New-Item -ItemType Directory -Path $stage -Force | Out-Null
$dart = 'D:/ProgramData/flutter/bin/cache/dart-sdk/bin/dart.exe'
$flutter = 'D:/ProgramData/flutter/bin/cache/flutter_tools.snapshot'
$taskPublicKey = [IO.File]::ReadAllText((Join-Path $root 'license_tools/public_key.txt')).Trim()
$common = @('--release','--no-pub','--build-name=2.0.39','--build-number=75','--dart-define=FLY_APP_VERSION=2.0.39+75','--dart-define=ENABLE_LOCAL_LICENSE=false',"--dart-define=LOCAL_LICENSE_PUBLIC_KEY=$taskPublicKey",'--dart-define=ENABLE_KNOWLEDGE_HUB=true',"--dart-define-from-file=$root/license_tools/private/book_build_defines.json",'--obfuscate')
if (-not $Resume) {
& (Join-Path $root 'scripts/build_local_service.ps1') -Output "$stage/service-build" -DesktopOutput "$stage/service-overlay" *> (Join-Path $stage 'service-build.log')
Write-Output 'Service 1.10.0 built with native dependencies.'
& $dart build cli --target bin/fly_chrome_host.dart --output "$stage/host-build" *> (Join-Path $stage 'host-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Native Host build failed' }
& $dart run tool/chrome_chat_native_smoke.dart "$stage/host-build/bundle/bin/fly_chrome_host.exe" 'docs/verification/copilot_complete_host.json' *> (Join-Path $stage 'host-smoke.log')
if ($LASTEXITCODE -ne 0) { throw 'Native Host schema compatibility failed' }

} else {
  $evidence = Get-Content (Join-Path $root 'docs/verification/copilot_complete_host.json') -Raw | ConvertFrom-Json
  $digest = (Get-FileHash -LiteralPath "$stage/host-build/bundle/bin/fly_chrome_host.exe" -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($evidence.hostSha256 -ne $digest -or -not $evidence.paired -or -not $evidence.revocationDenied) { throw 'Resume requires the exact independently verified Native Host.' }
}

& $dart $flutter build windows @common "--split-debug-info=$stage/symbols/windows" *> (Join-Path $stage 'windows-build.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows build failed; see private build log' }
Write-Output 'Windows release built.'
& (Join-Path $root 'scripts/package_copilot_complete.ps1')
