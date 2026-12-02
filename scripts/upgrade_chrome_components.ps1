[CmdletBinding(SupportsShouldProcess, ConfirmImpact='High')]
param(
  [ValidateSet('Check','Upgrade','Rollback')][string]$Action='Check',
  [string]$BundleDirectory=$PSScriptRoot
)
$ErrorActionPreference='Stop'
$name='com.flyproduct.workspace.dev'
$origin='chrome-extension://aedkbfkpaakddjnknbdaehlnlcbfkeia/'
$registry="HKCU:\Software\Google\Chrome\NativeMessagingHosts\$name"
$bundle=(Get-Item -LiteralPath $BundleDirectory).FullName
function Assert-NoLinks([string]$path) {
  $current=$path
  while($current) {
    if(Test-Path -LiteralPath $current) {
      if((Get-Item -LiteralPath $current -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked installation paths are not accepted.'}
    }
    $parent=Split-Path -Parent $current
    if($parent -eq $current){break};$current=$parent
  }
}
function Read-Registration {
  if(Test-Path -LiteralPath $registry){return (Get-Item -LiteralPath $registry).GetValue('')}
  return $null
}
function Read-Manifest([string]$path) {
  Assert-NoLinks $path
  $value=Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
  if($value.name -ne $name -or $value.type -ne 'stdio' -or $value.allowed_origins.Count -ne 1 -or $value.allowed_origins[0] -ne $origin){throw 'Unexpected Native Host identity.'}
  if(-not(Test-Path -LiteralPath $value.path -PathType Leaf)){throw 'Registered Host executable is missing.'}
  Assert-NoLinks $value.path
  return $value
}
$previous=Read-Registration
$registered=if($previous){Read-Manifest $previous}else{$null}
if($Action -eq 'Check') {
  [pscustomobject]@{
    RegisteredManifest=$previous
    RegisteredHost=$registered.path
    RegisteredHostSha256=if($registered){(Get-FileHash -LiteralPath $registered.path -Algorithm SHA256).Hash}else{$null}
    RunningComponents=@(Get-CimInstance Win32_Process -Filter "Name='fly.exe' OR Name='fly_service.exe' OR Name='fly_chrome_host.exe'" | Select-Object Name,ProcessId,ExecutablePath)
    ChangesMade=$false
  } | ConvertTo-Json -Depth 4
  return
}
if(-not $WhatIfPreference -and (Get-Process -Name chrome -ErrorAction SilentlyContinue)){throw '请先保存浏览器工作并关闭 Chrome，再运行此升级入口。Save browser work and close Chrome first. No process was stopped.'}
$stable=Join-Path $env:LOCALAPPDATA 'Fly/BrowserBridge'
Assert-NoLinks $stable
$statePath=Join-Path $stable 'last-upgrade.json'
if($Action -eq 'Rollback') {
  $state=Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
  if($previous -ne $state.installedManifest){throw 'Registration changed since this upgrade. Refusing to overwrite another installation.'}
  if($state.previousManifest){$null=Read-Manifest $state.previousManifest}
  if($PSCmdlet.ShouldProcess($registry,'Restore previous Fly Host registration (preserve data and credentials)')) {
    if($state.previousManifest){Set-Item -LiteralPath $registry -Value $state.previousManifest}
    else{Remove-Item -LiteralPath $registry}
  }
  return
}
Assert-NoLinks $bundle
$manifestFile=Join-Path $bundle 'VERSION_MANIFEST.json'
$versions=Get-Content -LiteralPath $manifestFile -Raw | ConvertFrom-Json
if($versions.host -ne $name -or $versions.extensionId -ne 'aedkbfkpaakddjnknbdaehlnlcbfkeia' -or $versions.nativeProtocol -ne 1){throw 'This is not a compatible complete Fly bundle.'}
$verified=@{}
foreach($line in Get-Content -LiteralPath (Join-Path $bundle 'FILES.sha256.txt')) {
  if($line -notmatch '^([A-Fa-f0-9]{64})  (.+)$'){throw 'Invalid bundle checksum manifest.'}
  $hash=$Matches[1];$relative=$Matches[2]
  if([IO.Path]::IsPathRooted($relative) -or $relative.Contains(':') -or $relative -match '(^|[\\/])\.\.?([\\/]|$)'){throw 'Unsafe relative bundle path.'}
  $file=[IO.Path]::GetFullPath((Join-Path $bundle $relative))
  if(-not $file.StartsWith($bundle.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe bundle path.'}
  Assert-NoLinks $file
  if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $hash){throw "Bundle checksum mismatch: $relative"}
  $verified[$relative.Replace('\','/')]=@{path=$file;hash=$hash}
}
$hostRelative='native-host/bin/fly_chrome_host.exe'
if(-not $verified.ContainsKey($hostRelative)){throw 'Verified matching Host is missing.'}
$hostHash=$verified[$hostRelative].hash.ToLowerInvariant()
$destination=Join-Path $stable $hostHash.Substring(0,16)
Assert-NoLinks $destination
$installedManifest=Join-Path $destination "bin/$name.json"
if(-not $PSCmdlet.ShouldProcess($destination,'Install verified versioned Host and switch current-user Chrome registration; do not touch Service, Profile or credentials')){return}
New-Item -ItemType Directory -Path $destination -Force | Out-Null
foreach($entry in $verified.GetEnumerator() | Where-Object {$_.Key.StartsWith('native-host/')}) {
  $relative=$entry.Key.Substring('native-host/'.Length)
  $target=[IO.Path]::GetFullPath((Join-Path $destination $relative))
  if(-not $target.StartsWith($destination.TrimEnd('\','/')+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe Host destination.'}
  Assert-NoLinks $target
  if(Test-Path -LiteralPath $target) {
    if((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $entry.Value.hash){throw 'An existing versioned Host file differs. Preserve it and investigate.'}
  }else{
    New-Item -ItemType Directory -Path (Split-Path -Parent $target) -Force | Out-Null
    Copy-Item -LiteralPath $entry.Value.path -Destination $target
  }
  if((Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash -ne $entry.Value.hash){throw 'Installed Host verification failed.'}
}
Assert-NoLinks $statePath
$rollbackManifest=$previous
if($previous -eq $installedManifest -and (Test-Path -LiteralPath $statePath)) {
  $saved=Get-Content -LiteralPath $statePath -Raw | ConvertFrom-Json
  if($saved.installedManifest -ne $installedManifest){throw 'Existing rollback state does not match this installation. Preserve it and investigate.'}
  # Re-running the same verified upgrade must not replace the original rollback
  # target with the newly installed Host itself.
  $rollbackManifest=$saved.previousManifest
}
$state=@{previousManifest=$rollbackManifest;installedManifest=$installedManifest;hostSha256=$hostHash;bundle=$bundle}
$temporary="$statePath.pending"
Assert-NoLinks $temporary
[IO.File]::WriteAllText($temporary,($state|ConvertTo-Json))
Move-Item -LiteralPath $temporary -Destination $statePath -Force
try {
  & (Join-Path $bundle 'chrome_native_host.ps1') -Action Install -Executable (Join-Path $destination 'bin/fly_chrome_host.exe') -ReplaceExisting
  if((Read-Registration) -ne $installedManifest){throw 'Registration did not switch to the verified Host.'}
}catch{
  if($previous){Set-Item -LiteralPath $registry -Value $previous}
  elseif(Test-Path -LiteralPath $registry){Remove-Item -LiteralPath $registry}
  throw
}
Write-Output 'Host升级完成。重新打开Chrome并重新加载原Fly扩展；保留Profile和配对。Host upgraded. Reopen Chrome and reload the existing Fly extension.'
