$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$env:JAVA_HOME = 'D:/soft/andro/jbr'
$env:PATH = "$env:JAVA_HOME/bin;" + $env:PATH
$installer = Join-Path $projectRoot 'dist/Fly-Setup-2.0.37-build73-20261207-feedback.exe'
$apk = Join-Path $projectRoot 'build/app/outputs/flutter-apk/app-release.apk'
$deliveryApk = Join-Path $projectRoot 'dist/Fly-Android-2.0.37-build73-20261207-feedback.apk'
$payload = [IO.Path]::GetFullPath((Join-Path $projectRoot 'build/completion-feedback-20261207/Windows-Installer-Source'))
$signer = 'D:/soft/sdk/build-tools/36.0.0/apksigner.bat'
$sourceEvidence = Get-Content -LiteralPath (Join-Path $projectRoot 'docs/verification/completion_feedback_20261207_tests.json') -Raw | ConvertFrom-Json
$sourceTime = ($sourceEvidence.sourceSha256.PSObject.Properties | ForEach-Object {
  $sourceFile = Join-Path $projectRoot $_.Name
  if ((Get-FileHash -LiteralPath $sourceFile -Algorithm SHA256).Hash -ne $_.Value) { throw 'Source changed after verification' }
  (Get-Item -LiteralPath $sourceFile).LastWriteTimeUtc
} | Sort-Object -Descending | Select-Object -First 1)
foreach ($artifact in @($apk, $installer, (Join-Path $payload 'data/app.so'))) {
  if ((Get-Item -LiteralPath $artifact).LastWriteTimeUtc -lt $sourceTime) { throw 'Delivery artifact predates the feedback change' }
}
$cert = & $signer verify --verbose --print-certs $apk 2>&1
if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed' }
$line = $cert | Select-String 'Signer #1 certificate SHA-256 digest: ([a-fA-F0-9]+)' | Select-Object -First 1
if (-not $line) { throw 'Missing APK certificate' }
$fingerprint = $line.Matches[0].Groups[1].Value.ToUpperInvariant()
$expected = [IO.File]::ReadAllText((Join-Path $projectRoot 'android/release-certificate.sha256')).Trim().ToUpperInvariant()
if ($fingerprint -ne $expected) { throw 'Android signing identity changed' }
$badging = & 'D:/soft/sdk/build-tools/36.0.0/aapt2.exe' dump badging $apk 2>&1
if ($LASTEXITCODE -ne 0) { throw 'APK manifest unreadable' }
$package = $badging | Select-String "^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'" | Select-Object -First 1
if (-not $package -or $package.Matches[0].Groups[1].Value -ne 'com.flyproduct.fly' -or $package.Matches[0].Groups[2].Value -ne '73' -or $package.Matches[0].Groups[3].Value -ne '2.0.37') { throw 'APK package/version mismatch' }
$verified = 0
foreach ($row in Get-Content -LiteralPath (Join-Path $payload 'FILES.sha256.txt')) {
  if ($row -notmatch '^([a-fA-F0-9]{64})  (.+)$') { throw 'Invalid payload manifest' }
  $expectedHash = $Matches[1]
  $file = [IO.Path]::GetFullPath((Join-Path $payload $Matches[2]))
  if (-not $file.StartsWith($payload + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe payload manifest path' }
  if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $expectedHash) { throw 'Payload checksum mismatch' }
  $verified++
}
$exe = Get-Item -LiteralPath $installer
if ($exe.Length -lt 1MB -or $exe.VersionInfo.ProductVersion.Trim() -ne '2.0.37') { throw 'Installer version/size invalid' }
$log = [IO.File]::ReadAllText((Join-Path $projectRoot 'build/completion-feedback-20261207/installer.log'))
if ($log -notmatch 'Successful compile') { throw 'Installer compiler did not report success' }
foreach ($payloadFile in Get-ChildItem -LiteralPath $payload -Recurse -File) {
  if ($log.IndexOf($payloadFile.FullName, [StringComparison]::OrdinalIgnoreCase) -lt 0) { throw "Installer source entry missing from compiler log: $($payloadFile.Name)" }
}
$hash = (Get-FileHash -LiteralPath $apk -Algorithm SHA256).Hash
Copy-Item -LiteralPath $apk -Destination $deliveryApk -Force
if ((Get-FileHash -LiteralPath $deliveryApk -Algorithm SHA256).Hash -ne $hash) { throw 'Delivery APK copy changed' }
$evidence = [ordered]@{
 date='2026-12-07'; baseline='6be1a5f'; appVersion='2.0.37+73'; schema=26; service='1.8.1'
 installer=$installer; installerBytes=$exe.Length; installerSha256=(Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash
 installerSignatureStatus=(Get-AuthenticodeSignature -LiteralPath $installer).Status.ToString(); installerExecuted=$false
 installerMinWindowsVersion='10.0'; payloadFilesVerified=$verified+1
 apk=$deliveryApk; apkBytes=(Get-Item -LiteralPath $deliveryApk).Length; apkSha256=$hash
 apkPackage='com.flyproduct.fly'; apkCertificateMatchesOriginal=$true; apkCertificateSha256=$fingerprint
 androidDeviceVerified=$false; cleanWin10InstallVerified=$false; zipProduced=$false
 businessDataIncluded=$false; paidApiCalls=0
}
$evidence | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $projectRoot 'docs/verification/completion_feedback_20261207_builds.json') -Encoding utf8
Write-Output "Windows installer built; payload $($verified+1) files verified. APK original signature and package verified. No installation executed."
