param([string]$Output='build/chrome-6e')
$ErrorActionPreference='Stop'
$project=Split-Path -Parent $PSScriptRoot
$source=Join-Path $project 'extensions/fly-chrome'
$manifest=Get-Content -LiteralPath (Join-Path $source 'manifest.json') -Raw | ConvertFrom-Json
if($manifest.version -ne '0.5.1'){throw 'Unexpected extension source version.'}
$root=[IO.Path]::GetFullPath((Join-Path $project $Output))
if(-not $root.StartsWith((Join-Path $project 'build')+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Extension output must stay inside project build.'}
$cursor=$root
while($cursor -and $cursor.Length -ge $project.Length){if((Test-Path -LiteralPath $cursor)-and((Get-Item -LiteralPath $cursor).Attributes -band [IO.FileAttributes]::ReparsePoint)){throw 'Output must not traverse links.'};$cursor=Split-Path -Parent $cursor}
New-Item -ItemType Directory -Force -Path $root | Out-Null
$evidence=@()
foreach($variant in @('standard','newtab')){
 $target=Join-Path $root "extension-$variant-0.5.1"
 New-Item -ItemType Directory -Force -Path $target | Out-Null
 if((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Linked extension output.'}
 $files=@(Get-ChildItem -LiteralPath $source -File)
 $expected=@($files | ForEach-Object Name)
 foreach($existing in Get-ChildItem -LiteralPath $target -Force){if($existing.PSIsContainer -or $existing.Name -notin $expected){throw 'Unexpected file in generated extension output; preserve and review it.'}}
 $files | Copy-Item -Destination $target -Force
 if($variant -eq 'newtab'){
  $value=Get-Content -LiteralPath (Join-Path $target 'manifest.json') -Raw | ConvertFrom-Json
  $value | Add-Member -NotePropertyName chrome_url_overrides -NotePropertyValue @{newtab='workspace.html'}
  [IO.File]::WriteAllText((Join-Path $target 'manifest.json'),($value | ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false))
 }
 $zip=Join-Path $root "Fly-Chrome-Extension-0.5.1-$variant.zip"
 Compress-Archive -Path (Join-Path $target '*') -DestinationPath $zip -Force
 $hashes=@(Get-ChildItem -LiteralPath $target -File | ForEach-Object {@{file=$_.Name;bytes=$_.Length;sha256=(Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash}})
 $evidence+=@{variant=$variant;version='0.5.1';directory=$target;zip=$zip;sha256=(Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash;bytes=(Get-Item -LiteralPath $zip).Length;files=$hashes;sourceCommit=(& git -C $project rev-parse HEAD)}
}
[IO.File]::WriteAllText((Join-Path $project 'docs/verification/chrome6e_extensions.json'),($evidence|ConvertTo-Json -Depth 10))
Write-Output 'Built standard extension and optional static New Tab variant. No browser registration/Profile changes.'
