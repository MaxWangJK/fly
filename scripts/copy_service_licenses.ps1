param(
  [string]$FlutterRoot = 'D:/ProgramData/flutter',
  [Parameter(Mandatory = $true)][string]$Destination
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$configPath = Join-Path $projectRoot '.dart_tool/package_config.json'
$config = Get-Content -LiteralPath $configPath -Raw | ConvertFrom-Json
New-Item -ItemType Directory -Force -Path $Destination | Out-Null
$manifest = @()
foreach ($package in $config.packages) {
  if ($package.name -in @('fly', 'fly_service')) { continue }
  if ($package.name -notmatch '^[a-z0-9_]+$') { throw 'Invalid package name in dependency metadata.' }
  $sourceRoot = if ($package.rootUri -match '^file:') {
    ([Uri]$package.rootUri).LocalPath
  } else { [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $configPath) $package.rootUri)) }
  foreach ($name in @('LICENSE', 'LICENSE.md', 'LICENSE.txt', 'NOTICE', 'NOTICE.md', 'NOTICE.txt')) {
    $source = Join-Path $sourceRoot $name
    if (Test-Path -LiteralPath $source -PathType Leaf) {
      $targetName = "$($package.name)-$name"
      $target = Join-Path $Destination $targetName
      Copy-Item -LiteralPath $source -Destination $target -Force
      $manifest += "$((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash)  $targetName"
    }
  }
}
$sdkLicense = Join-Path $FlutterRoot 'bin/cache/dart-sdk/LICENSE'
if (Test-Path -LiteralPath $sdkLicense) {
  Copy-Item -LiteralPath $sdkLicense -Destination (Join-Path $Destination 'Dart-SDK-LICENSE') -Force
}
Set-Content -LiteralPath (Join-Path $Destination 'SQLite-NOTICE.txt') -Encoding utf8 -Value 'SQLite is in the public domain: https://sqlite.org/copyright.html . The Dart sqlite3 wrapper license is included separately. These notices do not grant rights in Fly proprietary source.'
Set-Content -LiteralPath (Join-Path $Destination 'manifest.sha256') -Encoding ascii -Value $manifest
