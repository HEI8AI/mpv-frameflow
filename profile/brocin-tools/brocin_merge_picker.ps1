param(
 [Parameter(Mandatory=$true)][string]$ResultPath,
 [string]$InitialFile='',
 [string]$InitialDir='',
 [switch]$SelfTest,
 [string]$SelfTestFilesPath='',
 [switch]$SelfTestTrim
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$script:dragAnchor=$null
$script:dragEntry=$null
$script:dragFormat='BROCIN_MERGE_LIST_ENTRY'
$script:trimRanges=@{}
$script:extensions=@('.mp4','.mov','.mkv','.webm','.avi','.m4v','.ts','.mts','.m2ts','.flv','.wmv','.mpg','.mpeg','.3gp','.vob','.mxf')
$form=New-Object Windows.Forms.Form
$form.Text='BROCIN 视频合并器'
$form.ClientSize=[Drawing.Size]::new(780,510)
$form.MinimumSize=[Drawing.Size]::new(796,440)
$form.StartPosition='CenterScreen'
$form.Font=[Drawing.Font]::new('Microsoft YaHei UI',10)
$form.TopMost=$true
$form.ShowInTaskbar=$true
$form.AllowDrop=$true

$header=New-Object Windows.Forms.Label
$header.Text='拖入视频 · 拖动排序 · 独立裁剪'
$header.Font=[Drawing.Font]::new('Microsoft YaHei UI',14,[Drawing.FontStyle]::Bold)
$header.Location=[Drawing.Point]::new(16,14)
$header.Size=[Drawing.Size]::new(745,34)
$header.Anchor='Top,Left,Right'
$form.Controls.Add($header)
$hint=New-Object Windows.Forms.Label
$hint.Text='当前视频默认加入。双击某条视频或点击「裁剪选中」设置保留范围；未裁剪的整段合并。'
$hint.Location=[Drawing.Point]::new(16,51)
$hint.Size=[Drawing.Size]::new(745,34)
$hint.Anchor='Top,Left,Right'
$form.Controls.Add($hint)
$list=New-Object Windows.Forms.ListBox
$list.SelectionMode='One'
$list.Location=[Drawing.Point]::new(16,91)
$list.Size=[Drawing.Size]::new(748,303)
$list.Anchor='Top,Bottom,Left,Right'
$list.HorizontalScrollbar=$true
$list.IntegralHeight=$false
$list.AllowDrop=$true
$list.DrawMode='OwnerDrawFixed'
$list.ItemHeight=44
$form.Controls.Add($list)

$status=New-Object Windows.Forms.Label
$status.Location=[Drawing.Point]::new(16,402)
$status.Size=[Drawing.Size]::new(748,29)
$status.Anchor='Bottom,Left,Right'
$form.Controls.Add($status)
function New-Button([string]$name,[int]$x,[int]$w){
 $b=New-Object Windows.Forms.Button
 $b.Text=$name
 $b.Location=[Drawing.Point]::new($x,443)
 $b.Size=[Drawing.Size]::new($w,40)
 $b.Anchor='Bottom,Left'
 $form.Controls.Add($b)
 return $b
}
$add=New-Button '添加文件' 16 100
$del=New-Button '移除选中' 124 100
$clear=New-Button '清空' 232 64
$trim=New-Button '裁剪选中' 304 108
$reset=New-Button '恢复整段' 420 88
$go=New-Button '开始合并' 518 130
$cancel=New-Button '取消' 656 108
$go.Anchor='Bottom,Right'
$cancel.Anchor='Bottom,Right'
$form.AcceptButton=$go
$form.CancelButton=$cancel
function Update-Status([string]$note=''){
 $status.Text=('已添加 {0}/25 条 | 最少 2 条 | 输出到第一条视频的目录' -f $list.Items.Count)
 if($note){$status.Text+=' | '+$note}
 $go.Enabled=($list.Items.Count -ge 2)
 $del.Enabled=($list.SelectedIndex -ge 0)
 $clear.Enabled=($list.Items.Count -gt 0)
 $trim.Enabled=($list.SelectedIndex -ge 0)
 $reset.Enabled=($list.SelectedIndex -ge 0 -and $script:trimRanges.ContainsKey([string]$list.SelectedItem))
 $list.Invalidate()
}
function Add-Media([string[]]$paths){
 $added=0
 $skipped=0
 foreach($p in $paths){
  if([string]::IsNullOrWhiteSpace($p) -or $list.Items.Count -ge 25){$skipped++;continue}
  try{
   if(-not(Test-Path -LiteralPath $p -PathType Leaf)){$skipped++;continue}
   $full=(Get-Item -LiteralPath $p -ErrorAction Stop).FullName
   if($script:extensions -notcontains [IO.Path]::GetExtension($full)){$skipped++;continue}
   $duplicate=$false
   foreach($item in $list.Items){if([string]::Equals([string]$item,$full,[StringComparison]::OrdinalIgnoreCase)){$duplicate=$true;break}}
   if($duplicate){$skipped++;continue}
   [void]$list.Items.Add($full)
   $added++
  }catch{$skipped++}
 }
 if($added -gt 0){$list.SelectedIndex=$list.Items.Count-1}
 Update-Status ('新增 {0} 条，跳过 {1} 条' -f $added,$skipped)
}
function Get-DropBoundary([int]$screenX,[int]$screenY){
 $p=$list.PointToClient([Drawing.Point]::new($screenX,$screenY))
 if($p.Y -le 0){return 0}
 $index=$list.IndexFromPoint($p)
 if($index -lt 0){return $list.Items.Count}
 $r=$list.GetItemRectangle($index)
 if($p.Y -ge ($r.Top+$r.Height/2)){return ($index+1)}
 return $index
}
function Move-Entry([string]$entry,[int]$boundary){
 $from=$list.Items.IndexOf($entry)
 if($from -lt 0){return}
 $boundary=[Math]::Max(0,[Math]::Min($list.Items.Count,$boundary))
 $to=$boundary
 if($from -lt $boundary){$to--}
 if($to -eq $from){Update-Status;return}
 $list.Items.RemoveAt($from)
 $list.Items.Insert($to,$entry)
 $list.SelectedIndex=$to
 Update-Status ('已移动到第 {0} 项' -f ($to+1))
}
function On-DragOver($sender,$e){
 if($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)){
  $e.Effect=[Windows.Forms.DragDropEffects]::Copy
  $status.Text='松开鼠标，将视频加入合并列表'
 }elseif($sender -eq $list -and $e.Data.GetDataPresent($script:dragFormat)){
  $e.Effect=[Windows.Forms.DragDropEffects]::Move
  $pos=Get-DropBoundary $e.X $e.Y
  $status.Text=('松开鼠标，插入位置：第 {0} 项之前' -f ($pos+1))
  if($pos -lt $list.TopIndex){$list.TopIndex=[Math]::Max(0,$list.TopIndex-1)}
  elseif($pos -ge ($list.TopIndex+[Math]::Max(1,[int]($list.ClientSize.Height/[Math]::Max(1,$list.ItemHeight)))-1) -and $list.TopIndex -lt $list.Items.Count-1){
   $list.TopIndex=[Math]::Min($list.Items.Count-1,$list.TopIndex+1)
  }
 }else{$e.Effect=[Windows.Forms.DragDropEffects]::None}
}
function On-DragDrop($sender,$e){
 try{
  if($e.Data.GetDataPresent([Windows.Forms.DataFormats]::FileDrop)){
   Add-Media ([string[]]$e.Data.GetData([Windows.Forms.DataFormats]::FileDrop))
  }elseif($sender -eq $list -and $e.Data.GetDataPresent($script:dragFormat)){
   $entry=[string]$e.Data.GetData($script:dragFormat)
   Move-Entry $entry (Get-DropBoundary $e.X $e.Y)
  }
 }catch{Update-Status ('拖放失败：'+$_.Exception.Message)}
}
foreach($c in @($form,$list,$header,$hint,$status)){
 $c.AllowDrop=$true
 $c.Add_DragEnter({param($s,$e) On-DragOver $s $e})
 $c.Add_DragOver({param($s,$e) On-DragOver $s $e})
 $c.Add_DragDrop({param($s,$e) On-DragDrop $s $e})
 $c.Add_DragLeave({Update-Status})
}
$list.Add_MouseDown({
 param($s,$e)
 $script:dragAnchor=$null
 $script:dragEntry=$null
 if($e.Button -ne [Windows.Forms.MouseButtons]::Left){return}
 $idx=$list.IndexFromPoint($e.Location)
 if($idx -ge 0){
  $list.SelectedIndex=$idx
  $script:dragAnchor=$e.Location
  $script:dragEntry=[string]$list.Items[$idx]
 }
})
$list.Add_MouseMove({
 param($s,$e)
 if($e.Button -ne [Windows.Forms.MouseButtons]::Left -or $null -eq $script:dragAnchor -or -not $script:dragEntry){return}
 $size=[Windows.Forms.SystemInformation]::DragSize
 if([Math]::Abs($e.X-$script:dragAnchor.X) -lt ($size.Width/2) -and [Math]::Abs($e.Y-$script:dragAnchor.Y) -lt ($size.Height/2)){return}
 $entry=$script:dragEntry
 $script:dragAnchor=$null
 $script:dragEntry=$null
 $data=New-Object Windows.Forms.DataObject
 $data.SetData($script:dragFormat,$entry)
 try{[void]$list.DoDragDrop($data,[Windows.Forms.DragDropEffects]::Move)}finally{Update-Status}
})
$list.Add_MouseUp({$script:dragAnchor=$null;$script:dragEntry=$null})
$list.Add_SelectedIndexChanged({Update-Status})
$add.Add_Click({
 $picker=New-Object Windows.Forms.OpenFileDialog
 $picker.Title='选择需要合并的视频'
 $picker.Filter='视频文件|*.mp4;*.mov;*.mkv;*.webm;*.avi;*.m4v;*.ts;*.mts;*.m2ts;*.flv;*.wmv;*.mpg;*.mpeg;*.3gp;*.vob;*.mxf|所有文件|*.*'
 $picker.Multiselect=$true
 $picker.CheckFileExists=$true
 $dir=$InitialDir
 if($InitialFile -and (Test-Path -LiteralPath $InitialFile -PathType Leaf)){$dir=[IO.Path]::GetDirectoryName($InitialFile)}
 if($dir -and (Test-Path -LiteralPath $dir -PathType Container)){$picker.InitialDirectory=$dir}
 try{if($picker.ShowDialog($form) -eq [Windows.Forms.DialogResult]::OK){Add-Media $picker.FileNames}}finally{$picker.Dispose()}
})
function Remove-Selected {
 if($list.SelectedIndex -ge 0){
  $script:trimRanges.Remove([string]$list.SelectedItem)
  $list.Items.RemoveAt($list.SelectedIndex)
  Update-Status
 }
}
$del.Add_Click({Remove-Selected})
$list.Add_KeyDown({
 param($s,$e)
 if($e.KeyCode -eq [Windows.Forms.Keys]::Delete -and $list.SelectedIndex -ge 0){
  Remove-Selected
  $e.SuppressKeyPress=$true
 }
})
$clear.Add_Click({$script:trimRanges.Clear();$list.Items.Clear();Update-Status})
function Set-TrimRange([string]$path,[double]$a,[double]$b){
 if([double]::IsNaN($a) -or [double]::IsNaN($b) -or [double]::IsInfinity($b) -or $a -lt 0 -or ($b-$a) -lt 0.079){throw 'Invalid trim range'}
 $script:trimRanges[$path]=@{start_at=$a;end_at=$b}
 Update-Status '已保存裁剪范围'
}
$list.Add_DrawItem({
 param($s,$e)
 if($e.Index -lt 0 -or $e.Index -ge $list.Items.Count){return}
 $e.DrawBackground()
 $path=[string]$list.Items[$e.Index]
 $selected=($e.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
 $fg=if($selected){[Drawing.SystemColors]::HighlightText}else{[Drawing.SystemColors]::WindowText}
 $sub=if($selected){$fg}else{[Drawing.Color]::FromArgb(90,100,115)}
 $r=$e.Bounds
 $flags=[Windows.Forms.TextFormatFlags]'SingleLine,EndEllipsis,NoPrefix,VerticalCenter'
 $name=('{0:D2}  {1}' -f ($e.Index+1),[IO.Path]::GetFileName($path))
 $desc='整段保留'
 if($script:trimRanges.ContainsKey($path)){
  $range=$script:trimRanges[$path]
  $desc=('裁剪 {0:F3}s → {1:F3}s  |  保留 {2:F3}s' -f $range.start_at,$range.end_at,($range.end_at-$range.start_at))
  if(-not $selected){$sub=[Drawing.Color]::FromArgb(24,103,186)}
 }
 [Windows.Forms.TextRenderer]::DrawText($e.Graphics,$name,$list.Font,[Drawing.Rectangle]::new($r.X+9,$r.Y+2,$r.Width-18,21),$fg,$flags)
 [Windows.Forms.TextRenderer]::DrawText($e.Graphics,($desc+'  ·  '+$path),$list.Font,[Drawing.Rectangle]::new($r.X+9,$r.Y+22,$r.Width-18,20),$sub,$flags)
 $e.DrawFocusRectangle()
})
function Edit-SelectedTrim {
 if($list.SelectedIndex -lt 0){return}
 $path=[string]$list.SelectedItem
 $preview=Join-Path (Split-Path -Parent $PSScriptRoot) 'brocin_merge_trim_preview.lua'
 $exe='C:\Program Files\MPV Player\mpv.exe'
 if(-not(Test-Path -LiteralPath $preview) -or -not(Test-Path -LiteralPath $exe)){
  [void][Windows.Forms.MessageBox]::Show($form,'裁剪预览组件未安装。','提示','OK','Warning')
  return
 }
 $result=Join-Path ([IO.Path]::GetTempPath()) ('brocin-merge-trim-'+[guid]::NewGuid().ToString('N')+'.json')
 $psi=New-Object Diagnostics.ProcessStartInfo
 $psi.FileName=$exe
 $psi.UseShellExecute=$false
 $psi.Arguments='--no-config --load-scripts=no --osc=yes --input-ime=no --pause=yes --keep-open=yes --keep-open-pause=yes --ontop=yes --autofit=75%x85% --title="BROCIN - Trim preview (Q/E/Enter)" --script="'+$preview+'" -- "'+$path+'"'
 $psi.EnvironmentVariables['BROCIN_MERGE_TRIM_RESULT']=$result
 $psi.EnvironmentVariables['BROCIN_MERGE_TRIM_START']='0'
 $psi.EnvironmentVariables['BROCIN_MERGE_TRIM_END']=''
 if($script:trimRanges.ContainsKey($path)){
  $old=$script:trimRanges[$path]
  $psi.EnvironmentVariables['BROCIN_MERGE_TRIM_START']=([double]$old.start_at).ToString('R',[Globalization.CultureInfo]::InvariantCulture)
  $psi.EnvironmentVariables['BROCIN_MERGE_TRIM_END']=([double]$old.end_at).ToString('R',[Globalization.CultureInfo]::InvariantCulture)
 }
 $proc=$null
 $oldTop=$form.TopMost
 $form.TopMost=$false
 $form.Enabled=$false
 try{
  $proc=[Diagnostics.Process]::Start($psi)
  while(-not $proc.HasExited){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 90}
  if(Test-Path -LiteralPath $result){
   $range=ConvertFrom-Json ([IO.File]::ReadAllText($result,[Text.Encoding]::UTF8))
   Set-TrimRange $path ([double]$range.start_at) ([double]$range.end_at)
  }elseif($proc.ExitCode -ne 0){
   throw ('预览播放器退出代码：'+$proc.ExitCode)
  }
 }catch{[void][Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'裁剪失败','OK','Error')}
 finally{
  if($proc){$proc.Dispose()}
  Remove-Item -LiteralPath $result -Force -ErrorAction SilentlyContinue
  $form.Enabled=$true
  $form.TopMost=$oldTop
  $form.Activate()
  Update-Status
 }
}
$trim.Add_Click({Edit-SelectedTrim})
$list.Add_DoubleClick({Edit-SelectedTrim})
$reset.Add_Click({
 if($list.SelectedIndex -ge 0){$script:trimRanges.Remove([string]$list.SelectedItem);Update-Status '已恢复整段'}
})
function Save-Selection {
 if($list.Items.Count -lt 2 -or $list.Items.Count -gt 25){throw 'Selection must contain 2-25 media files'}
 $ordered=@(foreach($item in $list.Items){
  $path=[string]$item
  if($script:trimRanges.ContainsKey($path)){
   $range=$script:trimRanges[$path]
   @{path=$path;start_at=[double]$range.start_at;end_at=[double]$range.end_at}
  }else{$path}
 })
 $json=ConvertTo-Json -InputObject $ordered -Compress -Depth 5
 [IO.File]::WriteAllText($ResultPath,$json,[Text.UTF8Encoding]::new($false))
 Write-Output ('MERGE_SELECTION_OK count='+$ordered.Count)
}
$go.Add_Click({
 try{
  Save-Selection
  $form.DialogResult=[Windows.Forms.DialogResult]::OK
  $form.Close()
 }catch{[void][Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'合并器错误','OK','Error')}
})
$cancel.Add_Click({$form.DialogResult=[Windows.Forms.DialogResult]::Cancel;$form.Close()})
if($InitialFile){Add-Media @($InitialFile)}
else{Update-Status}
if($SelfTest){
 try{
  if(-not $form.AllowDrop -or -not $list.AllowDrop){throw 'Drag/drop is not enabled'}
  if($SelfTestFilesPath){
   if($list.Items.Count -ne 1){throw 'Current media not seeded'}
   $initial=[string]$list.Items[0]
   $incoming=[string[]](ConvertFrom-Json ([IO.File]::ReadAllText($SelfTestFilesPath,[Text.Encoding]::UTF8)))
   $data=New-Object Windows.Forms.DataObject
   $dropList=New-Object Collections.Specialized.StringCollection
   $dropList.AddRange($incoming)
   $data.SetFileDropList($dropList)
   $dropArgs=[Windows.Forms.DragEventArgs]::new($data,0,0,0,[Windows.Forms.DragDropEffects]::Copy,[Windows.Forms.DragDropEffects]::Copy)
   $method=$list.GetType().GetMethod('OnDragDrop',[Reflection.BindingFlags]'Instance,NonPublic')
   [void]$method.Invoke($list,@($dropArgs))
   if($list.Items.Count -ne 2){throw ('External drop/dedupe failed: '+$list.Items.Count+'; status='+$status.Text+'; data='+($data.GetFileDropList() -join ';'))}
   $second=[string]$list.Items[1]
   if($SelfTestTrim){Set-TrimRange $initial 1.0 2.0;Set-TrimRange $second 0.5 1.5}
   $reorder=New-Object Windows.Forms.DataObject
   $reorder.SetData($script:dragFormat,$second)
   $point=$list.PointToScreen([Drawing.Point]::new(1,0))
   $reorderArgs=[Windows.Forms.DragEventArgs]::new($reorder,0,$point.X,$point.Y,[Windows.Forms.DragDropEffects]::Move,[Windows.Forms.DragDropEffects]::Move)
   [void]$method.Invoke($list,@($reorderArgs))
   if([string]$list.Items[0] -ne $second -or [string]$list.Items[1] -ne $initial){throw 'Drag reorder failed'}
   Save-Selection
   Write-Output 'PICKER_TEST initial=PASS external_drop=PASS dedupe=PASS reorder=PASS'
  }else{Write-Output ('PICKER_UI_READY count='+$list.Items.Count)}
 }finally{$form.Dispose()}
 exit 0
}
try{
 $result=$form.ShowDialog()
 if($result -ne [Windows.Forms.DialogResult]::OK){Write-Output 'MERGE_SELECTION_CANCELLED'}
}finally{$form.Dispose()}
