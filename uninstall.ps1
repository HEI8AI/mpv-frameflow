param([Parameter(Mandatory=$true)][string]$BackupDir,[switch]$Force)
$ErrorActionPreference='Stop'
if(Get-Process mpv -ErrorAction SilentlyContinue){throw 'Close mpv before restoring configuration.'}
$BackupDir=[IO.Path]::GetFullPath($BackupDir)
$manifest=Get-Content -LiteralPath (Join-Path $BackupDir 'manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if($manifest.version -ne 1){throw 'Unsupported backup manifest.'}
$root=[IO.Path]::GetFullPath([string]$manifest.config_dir)
$prefix=$root.TrimEnd('\')+'\'
# Preflight all files before any changes.
foreach($item in $manifest.files){
 $target=[IO.Path]::GetFullPath((Join-Path $root $item.path))
 if(-not $target.StartsWith($prefix,[StringComparison]::OrdinalIgnoreCase)){throw 'Unsafe path in manifest.'}
 $old=Join-Path $BackupDir $item.path
 if($item.existed -and -not (Test-Path -LiteralPath $old -PathType Leaf)){throw ('Backup missing: '+$item.path)}
 if(Test-Path -LiteralPath $target -PathType Leaf){
  $hash=(Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash
  if(-not $Force -and ($item.removed -or $hash -ne $item.installed_sha256)){throw ('File changed since install; restore manually or use -Force: '+$item.path)}
 }
}
foreach($item in $manifest.files){
 $target=Join-Path $root $item.path
 if($item.existed){
  New-Item -ItemType Directory -Force -Path (Split-Path $target)|Out-Null
  Copy-Item -LiteralPath (Join-Path $BackupDir $item.path) -Destination $target -Force
 }elseif(Test-Path -LiteralPath $target -PathType Leaf){Remove-Item -LiteralPath $target -Force}
}
Write-Output "Previous configuration restored. Backup retained: $BackupDir"