# Executes the real upgrade/rollback flow in an owned fixture and random HKCU key.
# The only mocked guard is the no-Chrome check: no user's Chrome is touched.
param([string]$Bundle='build/chrome-6e/Windows-Dev')
$ErrorActionPreference='Stop'
$project=Split-Path -Parent $PSScriptRoot
$source=[IO.Path]::GetFullPath((Join-Path $project $Bundle))
if(-not(Test-Path -LiteralPath (Join-Path $source 'FILES.sha256.txt'))){throw 'Complete bundle required.'}
$id=[Guid]::NewGuid().ToString('N')
$fixture=Join-Path $project "build/chrome-6e/upgrade-test-$id"
$name="com.flyproduct.workspace.test6e$id"
$key="HKCU:\Software\Google\Chrome\NativeMessagingHosts\$name"
if(Test-Path -LiteralPath $key){throw 'Random test key already exists.'}
$oldLocal=$env:LOCALAPPDATA
$report=@{date=[DateTime]::UtcNow.ToString('o');complete=$false;originalRegistrationChanged=$false;fixture=$fixture;chromeGuardMocked=$true}
New-Item -ItemType Directory -Path $fixture | Out-Null
try {
 $env:LOCALAPPDATA=Join-Path $fixture 'local'
 $target=Join-Path $fixture 'bundle'
 Copy-Item -LiteralPath $source -Destination $target -Recurse
 # Test exactly the source upgrade script, adapting only the fixed identity so
 # no original registration or user-level stable Host directory can be changed.
 foreach($script in @('upgrade_chrome_components.ps1','chrome_native_host.ps1')){
  $text=[IO.File]::ReadAllText((Join-Path $project "scripts/$script")).Replace('com.flyproduct.workspace.dev',$name)
  [IO.File]::WriteAllText((Join-Path $target $script),$text,[Text.UTF8Encoding]::new($true))
 }
 $versions=Get-Content (Join-Path $target 'VERSION_MANIFEST.json') -Raw | ConvertFrom-Json
 $versions.host=$name
 [IO.File]::WriteAllText((Join-Path $target 'VERSION_MANIFEST.json'),($versions|ConvertTo-Json))
 $hashes=@(Get-ChildItem -LiteralPath $target -Recurse -File | Where-Object Name -ne 'FILES.sha256.txt' | ForEach-Object {"$((Get-FileHash -LiteralPath $_.FullName).Hash)  $([IO.Path]::GetRelativePath($target,$_.FullName))"})
 Set-Content -LiteralPath (Join-Path $target 'FILES.sha256.txt') -Value $hashes -Encoding utf8
 # Harmless synthetic old registration to prove actual rollback restoration.
 $old=Join-Path $fixture 'old.json'
 [IO.File]::WriteAllText($old,(@{name=$name;type='stdio';path=(Join-Path $target 'native-host/bin/fly_chrome_host.exe');allowed_origins=@('chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/')}|ConvertTo-Json))
 New-Item -Path $key -Force | Out-Null
 Set-Item -LiteralPath $key -Value $old
 function Get-Process {param([string]$Name) return $null}
 $upgrade=Join-Path $target 'upgrade_chrome_components.ps1'
 & $upgrade -Action Upgrade -BundleDirectory $target -Confirm:$false | Out-Null
 $installed=(Get-Item -LiteralPath $key).GetValue('')
 if($installed -eq $old -or -not(Test-Path -LiteralPath $installed)){throw 'Test upgrade did not switch registration.'}
 & $upgrade -Action Upgrade -BundleDirectory $target -Confirm:$false | Out-Null
 $state=Get-Content (Join-Path $env:LOCALAPPDATA 'Fly/BrowserBridge/last-upgrade.json') -Raw | ConvertFrom-Json
 if($state.previousManifest -ne $old){throw 'Repeated upgrade lost original rollback target.'}
 & $upgrade -Action Rollback -BundleDirectory $target -Confirm:$false | Out-Null
 if((Get-Item -LiteralPath $key).GetValue('') -ne $old){throw 'Rollback did not restore original test registration.'}
 $report.upgradePassed=$true;$report.repeatedUpgradePreservedRollback=$true;$report.rollbackPassed=$true
 Add-Content -LiteralPath (Join-Path $target 'chrome-extension/background.js') -Value '// corrupt test fixture'
 $rejected=$false
 try {& $upgrade -Action Upgrade -BundleDirectory $target -Confirm:$false | Out-Null}catch{$rejected=$_.Exception.Message -like '*checksum mismatch*'}
 if(-not $rejected -or (Get-Item -LiteralPath $key).GetValue('') -ne $old){throw 'Corrupt bundle was not rejected before registration changes.'}
 $report.corruptionRejected=$true;$report.complete=$true
}finally{
 Remove-Item Function:Get-Process -ErrorAction SilentlyContinue
 if(Test-Path -LiteralPath $key){Remove-Item -LiteralPath $key}
 $report.isolatedRegistrationRemoved=-not(Test-Path -LiteralPath $key)
 $env:LOCALAPPDATA=$oldLocal
 [IO.File]::WriteAllText((Join-Path $project 'docs/verification/chrome6e_upgrade.json'),($report|ConvertTo-Json -Depth 6))
}
Write-Output 'Isolated actual upgrade, repeated upgrade, rollback and corruption rejection passed.'
