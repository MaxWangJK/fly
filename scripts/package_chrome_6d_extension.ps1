param([string]$Phase='final')
$ErrorActionPreference='Stop'
if($Phase -notin @('M0','final')){throw 'Unknown package phase'}
$project=Split-Path -Parent $PSScriptRoot
$source=Join-Path $project 'extensions/fly-chrome'
$output=Join-Path $project $(if($Phase -eq 'M0'){'build/chrome-6d/m0-extension'}else{'build/chrome-6d/chrome-extension'})
if(Test-Path -LiteralPath $output){
 if((Get-Item -LiteralPath $output).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked output rejected'}
 if(-not(Test-Path -LiteralPath (Join-Path $output '.fly-extension-output'))){throw 'Unmarked output rejected'}
}
New-Item -ItemType Directory -Force -Path $output|Out-Null
Set-Content -LiteralPath (Join-Path $output '.fly-extension-output') -Value 'Fly generated extension package' -Encoding ascii
Get-ChildItem -LiteralPath $source -File|Copy-Item -Destination $output -Force
$version=(Get-Content -LiteralPath (Join-Path $output 'manifest.json') -Raw|ConvertFrom-Json).version
$zip=Join-Path $project "build/chrome-6d/Fly-Chrome-Extension-$version-$Phase.zip"
Compress-Archive -LiteralPath $output -DestinationPath $zip -Force
Write-Output $zip
