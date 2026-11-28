param([string]$FlutterRoot = 'D:/ProgramData/flutter')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$fixtureRoot = Join-Path $projectRoot ('build/ui-profile-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixtureRoot | Out-Null
# Never touch the production runner or bootstrap; this copy suppresses Show()
# and contains synthetic in-memory data only. Keep it for reproducibility.
foreach ($part in @('lib', 'assets', 'packages')) {
  Copy-Item -LiteralPath (Join-Path $projectRoot $part) -Destination $fixtureRoot -Recurse
}
foreach ($part in @('pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml')) {
  Copy-Item -LiteralPath (Join-Path $projectRoot $part) -Destination $fixtureRoot
}
New-Item -ItemType Directory -Path (Join-Path $fixtureRoot 'tool') | Out-Null
Copy-Item -LiteralPath (Join-Path $projectRoot 'tool/ui_profile_benchmark.dart') -Destination (Join-Path $fixtureRoot 'tool')
foreach ($part in (& git -C $projectRoot ls-files windows)) {
  $target = Join-Path $fixtureRoot $part
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $target) | Out-Null
  Copy-Item -LiteralPath (Join-Path $projectRoot $part) -Destination $target
}
$runner = Join-Path $fixtureRoot 'windows/runner/flutter_window.cpp'
$source = [IO.File]::ReadAllText($runner)
if (-not $source.Contains('this->Show();')) { throw 'Unexpected runner; review visibility instrumentation.' }
[IO.File]::WriteAllText($runner, $source.Replace('this->Show();', '// Hidden synthetic Profile fixture.'))
$main = Join-Path $fixtureRoot 'windows/runner/main.cpp'
[IO.File]::WriteAllText($main, [IO.File]::ReadAllText($main).Replace('size(1280, 720)', 'size(1440, 900)'))
$mediaArchive = Join-Path $projectRoot 'build/windows/x64/media-sdk/mdk-sdk-windows-x64.7z'
if ((Get-FileHash -LiteralPath $mediaArchive -Algorithm SHA256).Hash.ToLowerInvariant() -ne '68962cd889607417529f501c5ec169d07a87abdd7359c9ae9da7fd5689300a05') {
  throw 'Pinned media SDK cache is missing or invalid.'
}
$mediaCache = Join-Path $fixtureRoot 'build/windows/x64/media-sdk'
New-Item -ItemType Directory -Force -Path $mediaCache | Out-Null
Copy-Item -LiteralPath $mediaArchive -Destination $mediaCache
$nativeCache = Join-Path $fixtureRoot 'build/windows/x64'
Copy-Item -LiteralPath (Join-Path $projectRoot 'build/windows/x64/nuget.exe') -Destination $nativeCache
Copy-Item -LiteralPath (Join-Path $projectRoot 'build/windows/x64/packages') -Destination $nativeCache -Recurse
Push-Location $fixtureRoot
try {
  & "$FlutterRoot/bin/flutter.bat" pub get --offline
  if ($LASTEXITCODE -ne 0) { throw 'Offline fixture dependencies failed.' }
  & "$FlutterRoot/bin/flutter.bat" build windows --profile --no-pub -t tool/ui_profile_benchmark.dart
  if ($LASTEXITCODE -ne 0) { throw 'Native Profile build failed.' }
  Write-Output "PROFILE_FIXTURE=$fixtureRoot"
  Write-Output 'Build complete. Run this fixture alone after other checks finish.'
} finally { Pop-Location }
