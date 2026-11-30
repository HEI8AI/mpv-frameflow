param([string]$ConfigDir=(Join-Path $env:APPDATA 'mpv'))
$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot 'profile'
$required=Join-Path $ConfigDir 'scripts\uosc\main.lua'
if(-not (Test-Path -LiteralPath $required)){throw 'Install compatible uosc first.'}
if(Get-Process mpv -ErrorAction SilentlyContinue){throw 'Close mpv before installation.'}
$backup=Join-Path $ConfigDir ('_backups\quick-edit-'+(Get-Date -Format 'yyyyMMdd-HHmmss'))
New-Item -ItemType Directory -Force -Path $backup|Out-Null
foreach($file in Get-ChildItem -LiteralPath $source -Recurse -File){
 $relative=$file.FullName.Substring($source.Length+1)
 $target=Join-Path $ConfigDir $relative
 if(Test-Path -LiteralPath $target){
  $save=Join-Path $backup $relative
  New-Item -ItemType Directory -Force -Path (Split-Path $save)|Out-Null
  Copy-Item -LiteralPath $target -Destination $save -Force
 }
 New-Item -ItemType Directory -Force -Path (Split-Path $target)|Out-Null
 Copy-Item -LiteralPath $file.FullName -Destination $target -Force
}
foreach($name in @('brocin_merge_picker.ps1','brocin_multi_clip_picker.ps1')){
 $old=Join-Path $ConfigDir ('scripts\'+$name)
 if(Test-Path -LiteralPath $old){
  $save=Join-Path $backup ('scripts\'+$name)
  New-Item -ItemType Directory -Force -Path (Split-Path $save)|Out-Null
  Move-Item -LiteralPath $old -Destination $save -Force
 }
}
Write-Output "Installed. Backup: $backup"