param([string]$CacheDir='')
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
[Console]::OutputEncoding=[Text.UTF8Encoding]::new($false)
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
if(-not [Environment]::Is64BitOperatingSystem){throw 'FrameFlow 仅支持 64 位 Windows 10/11。'}
$local=[Environment]::GetFolderPath('LocalApplicationData')
if([string]::IsNullOrWhiteSpace($local)){throw '无法定位用户安装目录。'}
$root=Join-Path $local 'Programs\FrameFlow'
$parent=Split-Path $root
$next=Join-Path $parent ('FrameFlow.install-'+[guid]::NewGuid().ToString('N'))
$backup=$null
$installed=$false
$downloads=Join-Path ([IO.Path]::GetTempPath()) ('FrameFlow-download-'+[guid]::NewGuid().ToString('N'))
$extensions=@('.mp4','.mkv','.mov','.avi','.webm','.m4v','.ts','.m2ts','.wmv','.flv','.mpg','.mpeg','.mp3','.wav','.m4a','.flac','.aac','.ogg','.opus','.3gp')
$tar=Join-Path $env:SystemRoot 'System32\tar.exe'
if(-not (Test-Path -LiteralPath $tar)){throw '系统缺少 tar.exe，请更新 Windows。'}
if(Test-Path -LiteralPath $root){
 if(-not (Test-Path -LiteralPath (Join-Path $root '.frameflow-install'))){throw '目标目录已存在且不是 FrameFlow 安装目录。'}
 $active=Get-Process mpv,FrameFlow -ErrorAction SilentlyContinue|Where-Object{try{$_.Path.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)}catch{$false}}
 if($active){throw '请先关闭 FrameFlow 播放器，再重新安装。'}
}
function Step([string]$message){Write-Output $message}
function Set-Value([string]$path,[string]$name,[string]$value){
 $k=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($path)
 try{$k.SetValue($name,$value,[Microsoft.Win32.RegistryValueKind]::String)}finally{$k.Close()}
}
try {
 New-Item -ItemType Directory -Force -Path $next,$downloads|Out-Null
 $deps=Get-Content -LiteralPath (Join-Path $PSScriptRoot 'dependencies.json') -Raw -Encoding UTF8|ConvertFrom-Json
 foreach($dep in $deps){
  $file=Join-Path $downloads $dep.name
  $cache=$null
  if($CacheDir){$cache=Join-Path $CacheDir $dep.name}
  if($cache -and (Test-Path -LiteralPath $cache) -and (Get-FileHash -LiteralPath $cache -Algorithm SHA256).Hash.ToLowerInvariant() -eq $dep.sha256){
   Step ('使用已校验的安装文件：'+$dep.name)
   Copy-Item -LiteralPath $cache -Destination $file
  }else{
   Step ('正在下载：'+$dep.name)
   $ok=$false
   for($i=0;$i -lt 2;$i++){
    try{Invoke-WebRequest -UseBasicParsing -Uri $dep.url -OutFile $file -TimeoutSec 180; $ok=$true;break}catch{if(Test-Path -LiteralPath $file){Remove-Item -LiteralPath $file -Force};if($i -eq 1){throw}}
   }
   if(-not $ok){throw ('下载失败：'+$dep.name)}
  }
  if((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant() -ne $dep.sha256){throw ('文件校验失败：'+$dep.name)}
  Step ('正在解压：'+$dep.name)
  $out=Join-Path $next $dep.folder
  New-Item -ItemType Directory -Force -Path $out|Out-Null
  & $tar -xf $file -C $out
  if($LASTEXITCODE -ne 0){throw ('解压失败：'+$dep.name)}
  if($dep.folder -eq 'ffmpeg'){
   $inner=Get-ChildItem -LiteralPath $out -Directory|Where-Object{$_.Name -like 'ffmpeg-*'}|Select-Object -First 1
   if(-not $inner){throw 'FFmpeg 文件结构不正确。'}
   Get-ChildItem -LiteralPath $inner.FullName -Force|ForEach-Object{Move-Item -LiteralPath $_.FullName -Destination $out}
   Remove-Item -LiteralPath $inner.FullName
  }
  Remove-Item -LiteralPath $file -Force
 }
 Step '正在安装剪辑功能...'
 $profile=Join-Path $next 'profile'
 Copy-Item -Path (Join-Path $PSScriptRoot 'profile\*') -Destination $profile -Recurse -Force
 foreach($name in @('FrameFlow.exe','uninstall-app.ps1','LICENSE','THIRD_PARTY_NOTICES.md')){
  Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $next $name) -Force
 }
 # Verify dependencies and prevent accidental replacement of another app.
 if(-not (Test-Path -LiteralPath (Join-Path $next 'player\mpv.exe')) -or -not (Test-Path -LiteralPath (Join-Path $profile 'scripts\uosc\main.lua'))){throw '播放器文件不完整。'}
 $ff=Join-Path $next 'ffmpeg\bin\ffmpeg.exe'
 if(-not (Test-Path -LiteralPath $ff) -or -not (Test-Path -LiteralPath (Join-Path $next 'ffmpeg\bin\ffprobe.exe'))){throw 'FFmpeg 文件不完整。'}
 if(-not ((& $ff -hide_banner -encoders 2>$null) -match '\blibx264\b')){throw 'FFmpeg 缺少编码器。'}
 [IO.File]::WriteAllText((Join-Path $next '.frameflow-install'),'0.2.1',[Text.UTF8Encoding]::new($false))
 if(Test-Path -LiteralPath $root){$backup=$root+'.previous-'+[guid]::NewGuid().ToString('N');Move-Item -LiteralPath $root -Destination $backup}
 Move-Item -LiteralPath $next -Destination $root
 $installed=$true
 Step '正在添加到 Windows 打开方式...'
 $exe=Join-Path $root 'FrameFlow.exe'
 $command='"'+$exe+'" "%1"'
 $classes='Software\Classes\'
 $app=$classes+'Applications\FrameFlow.exe'
 $prog=$classes+'FrameFlow.Media'
 Set-Value $app 'FriendlyAppName' 'FrameFlow'
 Set-Value ($app+'\shell\open\command') '' $command
 Set-Value $prog '' 'FrameFlow 媒体文件'
 Set-Value ($prog+'\DefaultIcon') '' ($exe+',0')
 Set-Value ($prog+'\shell\open\command') '' $command
 $cap='Software\FrameFlow\Capabilities'
 Set-Value $cap 'ApplicationName' 'FrameFlow'
 Set-Value $cap 'ApplicationDescription' '视频播放和快速剪辑'
 Set-Value 'Software\RegisteredApplications' 'FrameFlow' $cap
 foreach($ext in $extensions){
  Set-Value ($app+'\SupportedTypes') $ext ''
  Set-Value ($cap+'\FileAssociations') $ext 'FrameFlow.Media'
  $k=[Microsoft.Win32.Registry]::CurrentUser.CreateSubKey($classes+$ext+'\OpenWithProgids')
  try{$k.SetValue('FrameFlow.Media',[byte[]]@(),[Microsoft.Win32.RegistryValueKind]::None)}finally{$k.Close()}
 }
 $un='Software\Microsoft\Windows\CurrentVersion\Uninstall\FrameFlow'
 Set-Value $un 'DisplayName' 'FrameFlow'
 Set-Value $un 'DisplayVersion' '0.2.1'
 Set-Value $un 'Publisher' 'FrameFlow'
 Set-Value $un 'InstallLocation' $root
 Set-Value $un 'DisplayIcon' ($exe+',0')
 Set-Value $un 'UninstallString' ('"'+$exe+'" --uninstall')
 $start=[Environment]::GetFolderPath('Programs')
 if($start){
  $shell=New-Object -ComObject WScript.Shell
  $link=$shell.CreateShortcut((Join-Path $start 'FrameFlow.lnk'))
  $link.TargetPath=$exe;$link.WorkingDirectory=$root;$link.Save()
 }
 try{
  Add-Type -Namespace FrameFlow -Name ShellNotify -MemberDefinition '[System.Runtime.InteropServices.DllImport("shell32.dll")] public static extern void SHChangeNotify(uint e,uint f,System.IntPtr i1,System.IntPtr i2);'
  [FrameFlow.ShellNotify]::SHChangeNotify(0x08000000,0,[IntPtr]::Zero,[IntPtr]::Zero)
 }catch{}
 if($backup -and (Test-Path -LiteralPath $backup)){Remove-Item -LiteralPath $backup -Recurse -Force}
 Step '安装完成。右键视频，选择打开方式 → FrameFlow。'
 exit 0
}catch{
 Write-Output ('安装失败：'+$_.Exception.Message)
 if(-not $installed -and $backup -and (Test-Path -LiteralPath $backup) -and -not (Test-Path -LiteralPath $root)){Move-Item -LiteralPath $backup -Destination $root}
 exit 1
}finally{
 foreach($p in @($next,$downloads)){if($p -and (Test-Path -LiteralPath $p)){Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue}}
}