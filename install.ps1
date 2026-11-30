param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'))
$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot 'profile'
$ConfigDir=[IO.Path]::GetFullPath($ConfigDir)
$uosc=Join-Path $ConfigDir 'scripts\uosc\main.lua'
if(-not (Test-Path -LiteralPath $uosc)){throw 'Install uosc 5.13.0 first (see README).'}
if([IO.File]::ReadAllText($uosc) -notmatch "local uosc_version\s*=\s*['""]5\.13\.0['""]"){throw 'FrameFlow requires uosc 5.13.0. Install that exact version first.'}
if(Get-Process mpv -ErrorAction SilentlyContinue){throw 'Close mpv before installation.'}
$ffmpeg=(Get-Command ffmpeg.exe -ErrorAction Stop).Source
$null=Get-Command ffprobe.exe -ErrorAction Stop
if(-not ((& $ffmpeg -hide_banner -encoders 2>$null) -match '\blibx264\b')){throw 'FFmpeg must include libx264.'}
$backup=Join-Path $ConfigDir ('_backups\frameflow-'+(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+[guid]::NewGuid().ToString('N').Substring(0,8))
New-Item -ItemType Directory -Force -Path $backup|Out-Null
$records=@()
function Save-Previous($relative,$target){
 $exists=Test-Path -LiteralPath $target -PathType Leaf
 if($exists){
  $save=Join-Path $backup $relative
  New-Item -ItemType Directory -Force -Path (Split-Path $save)|Out-Null
  Copy-Item -LiteralPath $target -Destination $save -Force
 }
 return [bool]$exists
}
function Write-Manifest{
 $manifest=@{version=1;config_dir=$ConfigDir;files=@($script:records)}
 [IO.File]::WriteAllText((Join-Path $backup 'manifest.json'),($manifest|ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
}
foreach($file in Get-ChildItem -LiteralPath $source -Recurse -File){
 $relative=$file.FullName.Substring($source.Length+1)
 $target=Join-Path $ConfigDir $relative
 $existed=Save-Previous $relative $target
 $records+=@{path=$relative;existed=$existed;installed_sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash;removed=$false}
 Write-Manifest
 New-Item -ItemType Directory -Force -Path (Split-Path $target)|Out-Null
 Copy-Item -LiteralPath $file.FullName -Destination $target -Force
}
foreach($name in @('brocin_merge_picker.ps1','brocin_multi_clip_picker.ps1')){
 $relative='scripts\'+$name
 $old=Join-Path $ConfigDir $relative
 if(Test-Path -LiteralPath $old -PathType Leaf){
  $existed=Save-Previous $relative $old
  $records+=@{path=$relative;existed=$existed;installed_sha256=$null;removed=$true}
  Write-Manifest
  Remove-Item -LiteralPath $old -Force
 }
}
Write-Manifest
Write-Output "FrameFlow installed. Backup: $backup"