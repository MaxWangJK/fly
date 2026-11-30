param(
  [string]$FlutterRoot = 'D:/ProgramData/flutter',
  [string]$Output = 'build/fly_service',
  [string]$DesktopOutput = 'build/windows/x64/runner/Release',
  [switch]$SkipBuild
)
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
# dart build cli replaces its output tree. Never let a typo select the project,
# a business-data folder, or a junction leading outside the build workspace.
$resolvedOutput = if ([IO.Path]::IsPathRooted($Output)) { [IO.Path]::GetFullPath($Output) } else { [IO.Path]::GetFullPath((Join-Path $projectRoot $Output)) }
$allowedOutput = $false
foreach ($parent in @('build', 'artifacts')) {
  $prefix = (Join-Path $projectRoot $parent) + [IO.Path]::DirectorySeparatorChar
  if ($resolvedOutput.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { $allowedOutput = $true }
}
if (-not $allowedOutput) { throw 'Service output must be a child of the project build or artifacts directory.' }
$cursor = $resolvedOutput
while ($cursor -and $cursor.Length -gt $projectRoot.Length) {
  if ((Test-Path -LiteralPath $cursor) -and ((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { throw 'Service build output must not traverse a link or junction.' }
  $cursor = Split-Path -Parent $cursor
}
if (Test-Path -LiteralPath $resolvedOutput) {
  if (Get-ChildItem -LiteralPath $resolvedOutput -Force | Where-Object Name -notin @('bundle', '.fly-service-build-output')) { throw 'Refusing to replace a directory containing non-build files.' }
}
$Output = $resolvedOutput
Push-Location $projectRoot
try {
  if (-not $SkipBuild) {
    & "$FlutterRoot/bin/cache/dart-sdk/bin/dart.exe" build cli --target bin/fly_service.dart --output $Output
    if ($LASTEXITCODE -ne 0) { throw 'Fly Service build failed.' }
  }
  $bundle = Join-Path $Output 'bundle'
  if (-not (Test-Path -LiteralPath (Join-Path $bundle 'bin/fly_service.exe'))) { throw 'Fly Service bundle is missing.' }
  # Dart CLI emits a console image. A Run login entry would allocate a console
  # even though normal desktop launches use DETACHED_PROCESS. Retain the existing
  # entrypoint and mark our own unsigned image as WINDOWS before signing/hashing.
  # Only this generated unsigned image is changed; installed files are untouched.
  $serviceImage = Join-Path $bundle 'bin/fly_service.exe'
  $imageBytes = [IO.File]::ReadAllBytes($serviceImage)
  $peOffset = [BitConverter]::ToInt32($imageBytes, 0x3c)
  if ($peOffset -lt 64 -or ($peOffset + 94) -gt $imageBytes.Length -or [BitConverter]::ToUInt32($imageBytes, $peOffset) -ne 0x4550) { throw 'Invalid Service PE image.' }
  if ([BitConverter]::ToUInt16($imageBytes, $peOffset + 92) -ne 2) {
    # This is our own unsigned, just-built PE image under the checked build
    # directory. Patch only its validated subsystem field in place. EDITBIN's
    # temporary rename/backup can lose the output during an OS file-share race.
    # Never disable scanning, edit an installed binary or stop another process.
    $patched = $false
    for ($imageAttempt = 0; $imageAttempt -lt 5; $imageAttempt++) {
      $serviceImageStream = $null
      try {
        $serviceImageStream = [IO.FileStream]::new($serviceImage,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::Read)
        $serviceImageStream.Position = $peOffset + 92
        $serviceImageStream.Write([byte[]](2,0),0,2)
        $serviceImageStream.Flush($true)
        $patched = $true
        break
      } catch {
        if (-not ($_.Exception -is [IO.IOException]) -and -not ($_.Exception.InnerException -is [IO.IOException])) { throw }
        if ($imageAttempt -eq 4) { throw }
      } finally {
        if ($serviceImageStream) { $serviceImageStream.Dispose() }
      }
      Start-Sleep -Milliseconds (250 * [math]::Pow(2, $imageAttempt))
    }
    if (-not $patched) { throw 'Could not build the console-free background image.' }
    $imageBytes = [IO.File]::ReadAllBytes($serviceImage)
    if ([BitConverter]::ToUInt16($imageBytes, $peOffset + 92) -ne 2) { throw 'Service still has a console subsystem.' }
  }
  Set-Content -LiteralPath (Join-Path $Output '.fly-service-build-output') -Encoding ascii -Value 'Fly Service generated build output'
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
