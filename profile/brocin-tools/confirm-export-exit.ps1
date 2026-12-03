Add-Type -AssemblyName System.Windows.Forms
$owner=New-Object Windows.Forms.Form
$owner.TopMost=$true
$owner.ShowInTaskbar=$false
$owner.StartPosition='CenterScreen'
$owner.Opacity=0
try{
 $owner.Show()
 $answer=[Windows.Forms.MessageBox]::Show($owner,"视频还在导出，直接关闭可能导致文件不完整。"+[Environment]::NewLine+[Environment]::NewLine+"是否在导出完成后自动退出？"+[Environment]::NewLine+"是：完成后退出    否：继续留在播放器",'FrameFlow · 导出未完成',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Warning,[Windows.Forms.MessageBoxDefaultButton]::Button2)
 if($answer -eq [Windows.Forms.DialogResult]::Yes){Write-Output 'WAIT_EXIT'}else{Write-Output 'STAY'}
}finally{$owner.Close();$owner.Dispose()}