param(
  [string]$FlutterRoot = 'D:/ProgramData/flutter',
  [string]$Output = 'build/fly_service',
  [string]$DesktopOutput = 'build/windows/x64/runner/Release'
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
  & "$FlutterRoot/bin/cache/dart-sdk/bin/dart.exe" build cli --target bin/fly_service.dart --output $Output
  if ($LASTEXITCODE -ne 0) { throw 'Fly Service build failed.' }
  $bundle = Join-Path $Output 'bundle'
  $target = Join-Path $DesktopOutput 'fly_service'
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  Copy-Item -LiteralPath (Join-Path $bundle 'bin') -Destination $target -Recurse -Force
  Copy-Item -LiteralPath (Join-Path $bundle 'lib') -Destination $target -Recurse -Force
  Write-Output "Fly Service bundled at $target"
} finally { Pop-Location }
