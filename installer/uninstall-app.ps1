param([Parameter(Mandatory=$true)][string]$InstallDir,[switch]$Quiet)
$ErrorActionPreference='Stop'
try{
 $root=Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs\FrameFlow'
 if([IO.Path]::GetFullPath($InstallDir.TrimEnd('\')) -ne [IO.Path]::GetFullPath($root) -or -not (Test-Path -LiteralPath (Join-Path $root '.frameflow-install'))){throw '安装目录不正确。'}
 Start-Sleep -Milliseconds 700
 $running=Get-Process mpv,FrameFlow -ErrorAction SilentlyContinue|Where-Object{try{$_.Path.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase)}catch{$false}}
 if($running){throw '请关闭 FrameFlow 后再卸载。'}
 foreach($ext in @('.mp4','.mkv','.mov','.avi','.webm','.m4v','.ts','.m2ts','.wmv','.flv','.mpg','.mpeg','.mp3','.wav','.m4a','.flac','.aac','.ogg','.opus','.3gp')){
  $key=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey(('Software\Classes\'+$ext+'\OpenWithProgids'),$true)
  if($key){try{$key.DeleteValue('FrameFlow.Media',$false)}finally{$key.Close()}}
 }
 foreach($key in @('Software\Classes\Applications\FrameFlow.exe','Software\Classes\FrameFlow.Media','Software\FrameFlow\Capabilities','Software\Microsoft\Windows\CurrentVersion\Uninstall\FrameFlow')){
  [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKeyTree($key,$false)
 }
 $key=[Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Software\RegisteredApplications',$true)
 if($key){try{$key.DeleteValue('FrameFlow',$false)}finally{$key.Close()}}
 $link=Join-Path ([Environment]::GetFolderPath('Programs')) 'FrameFlow.lnk'
 if(Test-Path -LiteralPath $link){Remove-Item -LiteralPath $link -Force}
 Remove-Item -LiteralPath $root -Recurse -Force
 if(-not $Quiet){Add-Type -AssemblyName System.Windows.Forms;[void][Windows.Forms.MessageBox]::Show('FrameFlow 已卸载。','FrameFlow')}
 exit 0
}catch{
 if(-not $Quiet){Add-Type -AssemblyName System.Windows.Forms;[void][Windows.Forms.MessageBox]::Show($_.Exception.Message,'FrameFlow')}
 else{Write-Output $_.Exception.Message}
 exit 1
}