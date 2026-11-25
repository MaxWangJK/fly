param(
  [string]$FlutterRoot = 'D:/ProgramData/flutter',
  [string]$Output = 'build/fly_service',
  [string]$DesktopOutput = 'build/windows/x64/runner/Release',
  [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
Push-Location $projectRoot
try {
  if (-not $SkipBuild) {
    & "$FlutterRoot/bin/cache/dart-sdk/bin/dart.exe" build cli --target bin/fly_service.dart --output $Output
    if ($LASTEXITCODE -ne 0) { throw 'Fly Service build failed.' }
  }
  $bundle = Join-Path $Output 'bundle'
  if (-not (Test-Path -LiteralPath (Join-Path $bundle 'bin/fly_service.exe'))) { throw 'Fly Service bundle is missing.' }
  $target = Join-Path $DesktopOutput 'fly_service'
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  foreach ($part in @('bin', 'lib')) {
    $partTarget = Join-Path $target $part
    New-Item -ItemType Directory -Force -Path $partTarget | Out-Null
    Get-ChildItem -LiteralPath (Join-Path $bundle $part) | Copy-Item -Destination $partTarget -Recurse -Force
  }
  & (Join-Path $PSScriptRoot 'copy_service_licenses.ps1') -FlutterRoot $FlutterRoot -Destination (Join-Path $target 'licenses')
  $resolvedTarget = (Resolve-Path -LiteralPath $target).ProviderPath
  $bundleHashes = Get-ChildItem -LiteralPath $resolvedTarget -Recurse -File | Where-Object Name -ne 'files.sha256.txt' | ForEach-Object {
    "$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)  $([IO.Path]::GetRelativePath($resolvedTarget,$_.FullName))"
  }
  Set-Content -LiteralPath (Join-Path $resolvedTarget 'files.sha256.txt') -Encoding ascii -Value $bundleHashes
  Write-Output "Fly Service bundled at $target"
} finally { Pop-Location }
