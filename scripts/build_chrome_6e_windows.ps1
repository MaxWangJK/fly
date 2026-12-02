param([string]$FlutterRoot = 'D:/ProgramData/flutter')
$ErrorActionPreference='Stop'
$projectRoot=Split-Path -Parent $PSScriptRoot
$buildRoot=Join-Path $projectRoot 'build/chrome-6e'
$release=Join-Path $projectRoot 'build/windows/x64/runner/Release'
$target=Join-Path $buildRoot 'Windows-Dev'
$service=Join-Path $buildRoot 'service-final/bundle'
$hostBundle=Join-Path $buildRoot 'host-final/bundle'
$version='2.0.37+73'
if (-not ([IO.File]::ReadAllText((Join-Path $projectRoot 'pubspec.yaml')) -match 'version: 2\.0\.37\+73')) { throw 'Unexpected source version.' }
foreach($binary in @((Join-Path $service 'bin/fly_service.exe'),(Join-Path $hostBundle 'bin/fly_chrome_host.exe'))) {
  if(-not(Test-Path -LiteralPath $binary -PathType Leaf)){throw 'Build the matching complete Service and Host first.'}
}
if(Test-Path -LiteralPath $target) {
  if(-not(Test-Path -LiteralPath (Join-Path $target '.fly-chrome-dev-output'))){throw 'Refusing to overwrite an unmarked directory.'}
  if((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Output must not be a link.'}
}
$sourceTime=(Get-ChildItem (Join-Path $projectRoot 'lib') -Recurse -Filter '*.dart' | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1).LastWriteTimeUtc
if((Get-Item (Join-Path $service 'bin/fly_service.exe')).LastWriteTimeUtc -lt $sourceTime){throw 'Service source is newer than its binary; rebuild it.'}
if((Get-Item (Join-Path $hostBundle 'bin/fly_chrome_host.exe')).LastWriteTimeUtc -lt (Get-Item (Join-Path $projectRoot 'bin/fly_chrome_host.dart')).LastWriteTimeUtc){throw 'Host source is newer than its binary.'}
Push-Location $projectRoot
try {
  $publicKey=[IO.File]::ReadAllText((Join-Path $projectRoot 'license_tools/public_key.txt')).Trim()
  $bookDefines=Join-Path $projectRoot 'license_tools/private/book_build_defines.json'
  & "$FlutterRoot/bin/flutter.bat" build windows --release --no-pub --build-name=2.0.37 --build-number=73 '--dart-define=FLY_APP_VERSION=2.0.37+73' '--dart-define=ENABLE_LOCAL_LICENSE=false' "--dart-define=LOCAL_LICENSE_PUBLIC_KEY=$publicKey" '--dart-define=ENABLE_KNOWLEDGE_HUB=true' "--dart-define-from-file=$bookDefines" --obfuscate '--split-debug-info=private_symbols/chrome6e/windows'
  if($LASTEXITCODE -ne 0){throw 'Desktop build failed.'}
  & (Join-Path $PSScriptRoot 'build_local_service.ps1') -FlutterRoot $FlutterRoot -Output 'build/chrome-6e/service-final' -SkipBuild
  if($LASTEXITCODE -ne 0){throw 'Service assembly failed.'}
  New-Item -ItemType Directory -Force -Path $target | Out-Null
  Set-Content -LiteralPath (Join-Path $target '.fly-chrome-dev-output') -Value 'Fly generated complete Windows development bundle' -Encoding ascii
  Get-ChildItem -LiteralPath $release -Force | Copy-Item -Destination $target -Recurse -Force
  $hostTarget=Join-Path $target 'native-host';New-Item -ItemType Directory -Force -Path $hostTarget | Out-Null
  Get-ChildItem -LiteralPath $hostBundle | Copy-Item -Destination $hostTarget -Recurse -Force
  & (Join-Path $PSScriptRoot 'copy_service_licenses.ps1') -FlutterRoot $FlutterRoot -Destination (Join-Path $hostTarget 'licenses')
  $extensionTarget=Join-Path $target 'chrome-extension';New-Item -ItemType Directory -Force -Path $extensionTarget | Out-Null
  Get-ChildItem -LiteralPath (Join-Path $projectRoot 'extensions/fly-chrome') -File | Copy-Item -Destination $extensionTarget -Force
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'chrome_native_host.ps1') -Destination $target -Force
  Copy-Item -LiteralPath (Join-Path $projectRoot 'docs/chrome/INSTALLATION.md') -Destination $target -Force
  foreach($script in @('upgrade_chrome_components.ps1','Upgrade-Fly-Browser.cmd')){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $script) -Destination $target -Force}
  foreach($doc in @('UPGRADE_AND_RECOVERY.md','DESKTOP_FILE_LIBRARY.md')){Copy-Item -LiteralPath (Join-Path $projectRoot "docs/chrome/$doc") -Destination $target -Force}
  Set-Content -LiteralPath (Join-Path $target 'fly-release-version.txt') -Value $version -Encoding ascii
  foreach($part in @('fly.exe','flutter_windows.dll','data/app.so','data/icudtl.dat','fly_service/bin/fly_service.exe','native-host/bin/fly_chrome_host.exe','chrome-extension/manifest.json')) {
    if(-not(Test-Path -LiteralPath (Join-Path $target $part) -PathType Leaf)){throw "Missing required package file: $part"}
  }
  # Flutter's successful build above validates its actual dependency graph.
  # Service-only Dart changes need not relink the Desktop AOT; comparing its
  # timestamp to every file under lib would reject a valid incremental build.
  if((Get-Item (Join-Path $target 'data/app.so')).Length -lt 1MB){throw 'Invalid Desktop AOT.'}
  $manifest=@{desktop=$version;extension='0.5.1';service='1.8.0';nativeHostVersion='1.1.0';trustedPreset=3;fileLibrary='desktop-native-drag';schema=26;nativeProtocol=1;extensionId='aedkbfkpaakddjnknbdaehlnlcbfkeia';host='com.flyproduct.workspace.dev'}
  [IO.File]::WriteAllText((Join-Path $target 'VERSION_MANIFEST.json'),($manifest | ConvertTo-Json))
  $info=@{builtAt=[DateTime]::UtcNow.ToString('o');sourceCommit=(& git rev-parse HEAD);build='formal Flutter Windows release, obfuscated';signed=$false;systemRegistrationChanged=$false;dataIncluded=$false}
  [IO.File]::WriteAllText((Join-Path $target 'BUILD_INFO.json'),($info | ConvertTo-Json))
  $hashes=@(Get-ChildItem -LiteralPath $target -Recurse -File | Where-Object FullName -ne (Join-Path $target 'FILES.sha256.txt') | ForEach-Object {"$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash)  $([IO.Path]::GetRelativePath($target,$_.FullName))"})
  Set-Content -LiteralPath (Join-Path $target 'FILES.sha256.txt') -Value $hashes -Encoding utf8
  $zip=Join-Path $buildRoot 'Fly-Chrome-6E-Windows-x64-2.0.37-build73.zip'
  Compress-Archive -LiteralPath $target -DestinationPath $zip -Force
  $evidence=@{version=$manifest;build=$info;directory=$target;zip=$zip;zipBytes=(Get-Item $zip).Length;zipSha256=(Get-FileHash $zip -Algorithm SHA256).Hash;fileCount=@(Get-ChildItem $target -Recurse -File).Count;exeSha256=(Get-FileHash (Join-Path $target 'fly.exe') -Algorithm SHA256).Hash;appSha256=(Get-FileHash (Join-Path $target 'data/app.so') -Algorithm SHA256).Hash}
  [IO.File]::WriteAllText((Join-Path $projectRoot 'docs/verification/chrome6e_builds.json'),($evidence | ConvertTo-Json -Depth 8))
  Write-Output "Complete Windows development bundle: $zip"
} finally {Pop-Location}
