param(
  [Parameter(Mandatory)]
  [ValidateSet('Install', 'Status', 'Check', 'Uninstall')]
  [string]$Action,
  [string]$Executable,
  [switch]$ReplaceExisting
)

$ErrorActionPreference = 'Stop'
if (-not [Environment]::OSVersion.Platform.Equals([PlatformID]::Win32NT)) {
  throw 'This Native Host script requires Windows.'
}

$name = 'com.flyproduct.workspace.dev'
$extensionId = 'aedkbfkpaakddjnknbdaehlnlcbfkeia'
$registry = "HKCU:\Software\Google\Chrome\NativeMessagingHosts\$name"

if ($Action -in @('Status', 'Check')) {
  if (-not (Test-Path -LiteralPath $registry)) {
    Write-Output 'Fly development Native Host is not registered.'
    return
  }
  $manifestPath = (Get-Item -LiteralPath $registry).GetValue('')
  if (-not $manifestPath -or -not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw 'Host manifest missing. Reinstall from the complete Fly Native Host bundle.'
  }
  $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
  if ($manifest.name -ne $name -or $manifest.type -ne 'stdio' -or
      $manifest.allowed_origins.Count -ne 1 -or
      $manifest.allowed_origins[0] -ne "chrome-extension://$extensionId/" -or
      -not (Test-Path -LiteralPath $manifest.path -PathType Leaf)) {
    throw 'Fly development Native Host registration is invalid.'
  }
  Write-Output 'Fly development Native Host is registered.'
  if (-not (Test-Path -LiteralPath (Join-Path $env:APPDATA 'FlyBrowserBridge/workspace-v1.txt') -PathType Leaf)) {
    Write-Output 'Open Fly Desktop > Local Service > Chrome browser access and enable browser discovery.'
  }
  return
}

if ($Action -eq 'Uninstall') {
  if (Test-Path -LiteralPath $registry) { Remove-Item -LiteralPath $registry }
  return
}

if (-not $Executable) { throw 'Pass the built Native Host executable with -Executable.' }
if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) { throw 'Native Host executable missing. Build the Native Host first.' }
$hostFile = Get-Item -LiteralPath $Executable
if ($hostFile.PSIsContainer -or $hostFile.Name -ne 'fly_chrome_host.exe') {
  throw 'Expected fly_chrome_host.exe from the Fly development host build.'
}
$manifestPath = Join-Path $hostFile.DirectoryName "$name.json"
if (Test-Path -LiteralPath $registry) {
  $previous = (Get-Item -LiteralPath $registry).GetValue('')
  if ($previous -ne $manifestPath -and -not $ReplaceExisting) {
    throw 'A different Fly development host is registered. Check the existing registration first. Only when you intend to switch complete bundles, pass -ReplaceExisting; keep the old bundle for rollback.'
  }
  if ($previous -ne $manifestPath -and $ReplaceExisting) {
    [IO.File]::WriteAllText((Join-Path $hostFile.DirectoryName 'previous-registration.txt'), $previous)
  }
}
$manifest = @{
  name = $name
  description = 'Fly Workspace development bridge'
  path = $hostFile.FullName
  type = 'stdio'
  allowed_origins = @("chrome-extension://$extensionId/")
}
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Compress))
try {
  if (-not (Test-Path -LiteralPath $registry)) { New-Item -Path $registry -Force | Out-Null }
  Set-Item -LiteralPath $registry -Value $manifestPath
} catch {
  throw "Cannot write the current-user Chrome Host registration. Run this command in the same Windows account as Chrome: reg.exe add `"HKCU\Software\Google\Chrome\NativeMessagingHosts\$name`" /ve /t REG_SZ /d `"$manifestPath`" /f"
}
Write-Output 'Fly development Native Host registered for this Windows user.'
