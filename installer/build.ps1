$ErrorActionPreference='Stop'
$project=Split-Path $PSScriptRoot
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if(-not (Test-Path -LiteralPath $csc)){throw '.NET Framework C# compiler not found.'}
$out=Join-Path $project 'dist'
$build=Join-Path $project '.build-installer'
if(Test-Path -LiteralPath $build){Remove-Item -LiteralPath $build -Recurse -Force}
New-Item -ItemType Directory -Force -Path $out,$build|Out-Null
$payload=Join-Path $build 'payload'
New-Item -ItemType Directory -Force -Path $payload|Out-Null
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll ("/out:"+(Join-Path $payload 'FrameFlow.exe')) (Join-Path $PSScriptRoot 'Launcher.cs')
if($LASTEXITCODE -ne 0){throw 'Launcher compilation failed.'}
foreach($file in @('dependencies.json','install-app.ps1','uninstall-app.ps1')){Copy-Item -LiteralPath (Join-Path $PSScriptRoot $file) -Destination $payload}
foreach($file in @('LICENSE','THIRD_PARTY_NOTICES.md','profile')){Copy-Item -LiteralPath (Join-Path $project $file) -Destination $payload -Recurse}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=Join-Path $build 'payload.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($payload,$zip,[IO.Compression.CompressionLevel]::Optimal,$false)
$exe=Join-Path $out 'FrameFlow-Setup-x64.exe'
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 /reference:System.Windows.Forms.dll /reference:System.Drawing.dll /reference:System.IO.Compression.dll /reference:System.IO.Compression.FileSystem.dll ("/resource:"+$zip+",payload.zip") ("/out:"+$exe) (Join-Path $PSScriptRoot 'Setup.cs')
if($LASTEXITCODE -ne 0){throw 'Setup compilation failed.'}
$hash=(Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash.ToLowerInvariant()
[IO.File]::WriteAllText((Join-Path $out 'SHA256SUMS.txt'),($hash+'  FrameFlow-Setup-x64.exe'+[Environment]::NewLine),[Text.Encoding]::ASCII)
Write-Output ('SETUP='+$exe+' SIZE='+(Get-Item -LiteralPath $exe).Length+' SHA256='+$hash)