param([string]$AndroidSdk = 'D:/soft/sdk', [string]$JavaHome = $env:JAVA_HOME)
$ErrorActionPreference = 'Stop'
if ($JavaHome) {
  if (-not (Test-Path -LiteralPath (Join-Path $JavaHome 'bin/java.exe'))) { throw 'JavaHome must identify an existing JDK.' }
  $env:JAVA_HOME = $JavaHome
  $env:PATH = (Join-Path $JavaHome 'bin') + ';' + $env:PATH
} elseif (-not (Get-Command java.exe -ErrorAction SilentlyContinue)) {
  throw 'APK verification requires the existing Android JDK. Pass -JavaHome; this script does not install or replace Java.'
}
$projectRoot = Split-Path -Parent $PSScriptRoot
$versionLine = Select-String -LiteralPath (Join-Path $projectRoot 'pubspec.yaml') -Pattern '^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$' | Select-Object -First 1
if (-not $versionLine) { throw 'Application version is missing.' }
$version = $versionLine.Matches[0].Groups[1].Value
$buildNumber = $versionLine.Matches[0].Groups[2].Value
$release = Join-Path $projectRoot 'build/windows/x64/runner/Release'
$apk = Join-Path $projectRoot 'build/app/outputs/flutter-apk/app-release.apk'
$iscc = @(
  (Join-Path $env:LOCALAPPDATA 'Programs/Inno Setup 7/ISCC.exe'),
  (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 7/ISCC.exe'),
  (Join-Path $env:LOCALAPPDATA 'Programs/Inno Setup 6/ISCC.exe'),
  (Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6/ISCC.exe')
) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $iscc) { throw 'Existing Inno Setup compiler is required for the Windows EXE package.' }
foreach ($file in @('fly.exe', 'flutter_windows.dll', 'data/app.so', 'fly_service/bin/fly_service.exe', 'fly_service/files.sha256.txt')) {
  if (-not (Test-Path -LiteralPath (Join-Path $release $file))) { throw "Missing Windows artifact: $file" }
}
$latestSource = Get-ChildItem -LiteralPath (Join-Path $projectRoot 'lib') -Recurse -File -Filter '*.dart' |
  Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
foreach ($artifact in @((Join-Path $release 'data/app.so'), $apk)) {
  if ((Get-Item -LiteralPath $artifact).LastWriteTimeUtc -lt $latestSource.LastWriteTimeUtc) { throw 'Artifact predates the current application source. Rebuild before packaging.' }
}
$bundle = Join-Path $release 'fly_service'
$bundleVerified = 0
foreach ($line in Get-Content -LiteralPath (Join-Path $bundle 'files.sha256.txt')) {
  if ($line -notmatch '^([A-Fa-f0-9]{64})  (.+)$') { throw 'Invalid bundle manifest.' }
  $expectedHash = $Matches[1]
  $entry = [IO.Path]::GetFullPath((Join-Path $bundle $Matches[2]))
  if (-not $entry.StartsWith($bundle + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Invalid manifest path.' }
  if ((Get-FileHash -LiteralPath $entry -Algorithm SHA256).Hash -ne $expectedHash) { throw 'Service bundle checksum mismatch.' }
  $bundleVerified++
}
$signer = Get-ChildItem -LiteralPath (Join-Path $AndroidSdk 'build-tools') -Directory |
  Sort-Object { [Version]$_.Name } -Descending |
  ForEach-Object { Join-Path $_.FullName 'apksigner.bat' } |
  Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $signer) { throw 'APK verifier is missing.' }
$cert = & $signer verify --verbose --print-certs $apk 2>&1
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
$certLine = $cert | Select-String 'Signer #1 certificate SHA-256 digest: ([a-fA-F0-9]+)' | Select-Object -First 1
if (-not $certLine) { throw 'APK certificate fingerprint is missing.' }
$fingerprint = $certLine.Matches[0].Groups[1].Value.ToUpperInvariant()
$expectedCert = (Get-Content -LiteralPath (Join-Path $projectRoot 'android/release-certificate.sha256') -Raw).Trim().ToUpperInvariant()
if ($fingerprint -ne $expectedCert) { throw 'APK signing identity changed.' }
$aapt = Join-Path (Split-Path -Parent $signer) 'aapt2.exe'
$badging = & $aapt dump badging $apk 2>&1
if ($LASTEXITCODE -ne 0) { throw 'Cannot read the APK manifest.' }
$package = $badging | Select-String "^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'" | Select-Object -First 1
if (-not $package -or $package.Matches[0].Groups[1].Value -ne 'com.flyproduct.fly' -or $package.Matches[0].Groups[2].Value -ne $buildNumber -or $package.Matches[0].Groups[3].Value -ne $version) { throw 'APK identity/version mismatch.' }
$archive = Join-Path $projectRoot 'build/windows/Fly-UI2-Jade-Ink-Windows-x64.zip'
Compress-Archive -LiteralPath $release -DestinationPath $archive -CompressionLevel Optimal -Force
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($archive)
$zipVerified = 0
try {
  foreach ($file in Get-ChildItem -LiteralPath $release -Recurse -File) {
    $relative = [IO.Path]::GetRelativePath($release, $file.FullName).Replace('\', '/')
    $entry = $zip.GetEntry('Release/' + $relative)
    if (-not $entry -or $entry.Length -ne $file.Length) { throw "ZIP entry missing: $relative" }
    $stream = $entry.Open()
    $sha = [Security.Cryptography.SHA256]::Create()
    try { $hash = [Convert]::ToHexString($sha.ComputeHash($stream)) } finally { $sha.Dispose(); $stream.Dispose() }
    if ($hash -ne (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash) { throw "ZIP entry mismatch: $relative" }
    $zipVerified++
  }
} finally { $zip.Dispose() }
$packageName = "Fly-UI2-Jade-Ink-Setup-$version-build$buildNumber"
& $iscc "/DAppVersion=$version" "/DPackageName=$packageName" (Join-Path $projectRoot 'installer/Fly.iss') *> (Join-Path $projectRoot '.buildlog/ui2_installer.log')
if ($LASTEXITCODE -ne 0) { throw 'Windows installer compilation failed.' }
$installer = Join-Path $projectRoot "dist/$packageName.exe"
if (-not (Test-Path -LiteralPath $installer)) { throw 'Windows installer output is missing.' }
$apkName = "Fly-UI2-Jade-Ink-Android-$version-build$buildNumber.apk"
$deliveryApk = Join-Path $projectRoot "dist/$apkName"
Copy-Item -LiteralPath $apk -Destination $deliveryApk -Force
if ((Get-FileHash -LiteralPath $deliveryApk -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash) { throw 'Delivery APK mismatch.' }
$evidence = [ordered]@{
  date = [DateTime]::UtcNow.ToString('o')
  sourceCheckpoint = (& git -C $projectRoot rev-parse HEAD).Trim()
  appVersion = "$version+$buildNumber"
  schema = 25
  serviceVersion = '1.3.0'
  validationBuildOnly = $true
  installerBuilt = $true
  installer = "dist/$packageName.exe"
  installerBytes = (Get-Item -LiteralPath $installer).Length
  installerSha256 = (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash
  installerExecuted = $false
  fullDirectoryRequired = $true
  windowsDirectory = 'build/windows/x64/runner/Release'
  appSha256 = (Get-FileHash -LiteralPath (Join-Path $release 'fly.exe') -Algorithm SHA256).Hash
  dartAotSha256 = (Get-FileHash -LiteralPath (Join-Path $release 'data/app.so') -Algorithm SHA256).Hash
  serviceSha256 = (Get-FileHash -LiteralPath (Join-Path $bundle 'bin/fly_service.exe') -Algorithm SHA256).Hash
  bundleFilesVerified = $bundleVerified
  portableArchive = 'build/windows/Fly-UI2-Jade-Ink-Windows-x64.zip'
  portableArchiveBytes = (Get-Item -LiteralPath $archive).Length
  portableArchiveSha256 = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
  portableArchiveFilesVerified = $zipVerified
  apk = 'build/app/outputs/flutter-apk/app-release.apk'
  deliveryApk = "dist/$apkName"
  apkPackage = 'com.flyproduct.fly'
  apkVersionCode = $buildNumber
  apkVersionName = $version
  apkBytes = (Get-Item -LiteralPath $apk).Length
  apkSha256 = (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash
  apkSignatureVerified = $true
  apkCertificateMatchesOriginal = $true
  apkCertificateSha256 = $fingerprint
  androidDeviceVerified = $false
  independentWin10InstallVerified = $false
  windowsDistributionSigningVerified = $false
  macOSVerified = $false
  iOSVerified = $false
}
$evidence | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath (Join-Path $projectRoot 'docs/verification/ui2_builds.json') -Encoding utf8
Write-Output "Complete Windows ZIP: $zipVerified files; Service: $bundleVerified verified files."
Write-Output 'APK signature verified against the original identity. No native device acceptance is implied.'
