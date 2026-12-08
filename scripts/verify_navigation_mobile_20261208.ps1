$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
Set-Location $root
$stage=Join-Path $root 'build/navigation-mobile-20261208'
$env:JAVA_HOME='D:/soft/andro/jbr'
$env:PATH="$env:JAVA_HOME/bin;"+$env:PATH
$apk=Join-Path $stage 'standard-release-2.0.40.apk'
$target=Join-Path $root 'dist/Fly-Android-2.0.40-build76-20261208.apk'
$cert=& 'D:/soft/sdk/build-tools/36.0.0/apksigner.bat' verify --verbose --print-certs $apk 2>&1
if($LASTEXITCODE -ne 0){throw 'APK signature failed'}
$line=$cert | Select-String 'Signer #1 certificate SHA-256 digest: ([a-fA-F0-9]+)' | Select-Object -First 1
if(-not $line){throw 'APK signer fingerprint missing'}
$digest=$line.Matches[0].Groups[1].Value.ToUpperInvariant()
if($digest -ne [IO.File]::ReadAllText((Join-Path $root 'android/release-certificate.sha256')).Trim().ToUpperInvariant()){throw 'Original signing identity changed'}
$badging=& 'D:/soft/sdk/build-tools/36.0.0/aapt.exe' dump badging $apk 2>&1
if($LASTEXITCODE -ne 0 -or "$badging" -notmatch "name='com.flyproduct.fly' versionCode='76' versionName='2.0.40'"){throw 'APK package/version mismatch'}
Copy-Item -LiteralPath $apk -Destination $target -Force
if((Get-FileHash -LiteralPath $apk).Hash -ne (Get-FileHash -LiteralPath $target).Hash){throw 'APK copy mismatch'}
$installer=Join-Path $root 'dist/Fly-Setup-2.0.40-build76-20261208.exe'
$item=Get-Item -LiteralPath $installer
if($item.Length -lt 1MB -or $item.VersionInfo.ProductVersion.Trim() -ne '2.0.40'){throw 'Installer version/size invalid'}
$payload=Join-Path $stage 'Windows-Installer-Source-final'
$log=[IO.File]::ReadAllText((Join-Path $stage 'installer.log'))
if($log -notmatch 'Successful compile'){throw 'Installer not compiled'}
foreach($file in Get-ChildItem -LiteralPath $payload -Recurse -File){
  if($log.IndexOf($file.FullName,[StringComparison]::OrdinalIgnoreCase) -lt 0){throw "Installer entry missing: $($file.Name)"}
}
foreach($file in @($installer,$target)){
  $hash=(Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
  Set-Content -LiteralPath "$file.sha256.txt" -Encoding ascii -Value "$hash  $([IO.Path]::GetFileName($file))"
}
& 'C:/Users/Administrator/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe' tool/verify_navigation_mobile_20261208.py
if($LASTEXITCODE -ne 0){throw 'Final artifact inspection failed'}
Write-Output 'Installation EXE payload, APK original signature/package/version, CRC and debug sections verified.'
