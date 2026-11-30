param(
 [Parameter(Mandatory=$true)][string]$InputPath,
 [Parameter(Mandatory=$true)][string]$ResultPath,
 [ValidateSet('','join','separate','save')][string]$SelfTestMode=''
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$data=ConvertFrom-Json ([IO.File]::ReadAllText($InputPath,[Text.Encoding]::UTF8))
$form=New-Object Windows.Forms.Form
$form.Text='BROCIN 单视频多段裁剪'
$form.ClientSize=[Drawing.Size]::new(720,455)
$form.MinimumSize=[Drawing.Size]::new(736,445)
$form.StartPosition='CenterScreen'
$form.Font=[Drawing.Font]::new('Microsoft YaHei UI',10)
$form.TopMost=$true
$header=New-Object Windows.Forms.Label
$header.Text='选择导出方式 · 拖动片段改变播放顺序'
$header.Font=[Drawing.Font]::new('Microsoft YaHei UI',13,[Drawing.FontStyle]::Bold)
$header.Location=[Drawing.Point]::new(15,12)
$header.Size=[Drawing.Size]::new(688,32)
$header.Anchor='Top,Left,Right'
$form.Controls.Add($header)
$hint=New-Object Windows.Forms.Label
$hint.Text=([IO.Path]::GetFileName([string]$data.source))+' | 倍速 '+$data.speed+'× | '+$(if($data.muted){'静音导出'}else{'保留音轨'})
$hint.Location=[Drawing.Point]::new(15,48)
$hint.Size=[Drawing.Size]::new(690,27)
$hint.Anchor='Top,Left,Right'
$form.Controls.Add($hint)
$list=New-Object Windows.Forms.ListBox
$list.Location=[Drawing.Point]::new(15,82)
$list.Size=[Drawing.Size]::new(690,264)
$list.Anchor='Top,Bottom,Left,Right'
$list.AllowDrop=$true
$list.IntegralHeight=$false
$list.ItemHeight=28
$list.DrawMode='OwnerDrawFixed'
$form.Controls.Add($list)
$script:lookup=@{}
$script:dragStart=$null
$script:dragItem=$null
$script:dragType='BROCIN_MULTI_RANGE'
foreach($r in $data.ranges){
 $id=[guid]::NewGuid().ToString('N')
 $script:lookup[$id]=$r
 [void]$list.Items.Add($id)
}
if($list.Items.Count -gt 0){$list.SelectedIndex=0}
$status=New-Object Windows.Forms.Label
$status.Location=[Drawing.Point]::new(15,350)
$status.Size=[Drawing.Size]::new(690,29)
$status.Anchor='Bottom,Left,Right'
$form.Controls.Add($status)
function Button([string]$label,[int]$x,[int]$w,[int]$y){
 $b=New-Object Windows.Forms.Button
 $b.Text=$label
 $b.Location=[Drawing.Point]::new($x,$y)
 $b.Size=[Drawing.Size]::new($w,31)
 $b.Anchor='Bottom,Left'
 $form.Controls.Add($b)
 return $b
}
$up=Button '上移' 15 64 382
$down=Button '下移' 86 64 382
$del=Button '删除' 157 64 382
$chron=Button '时间顺序' 228 98 382
$clear=Button '清空' 333 65 382
$cancel=Button '取消' 15 100 418
$save=Button '保存列表' 123 115 418
$separate=Button '按序逐段导出' 251 170 418
$join=Button '按序合并导出' 435 270 418
$join.Anchor='Bottom,Left,Right'
$form.CancelButton=$cancel
function Refresh-Status([string]$note=''){
 $n=$list.Items.Count
 $total=0.0
 foreach($id in $list.Items){$r=$script:lookup[[string]$id];$total+=[double]$r.end_at-[double]$r.start_at}
 $status.Text=('片段 {0} 段 | 保留 {1:F3}s | 预计输出 {2:F3}s' -f $n,$total,($total/[double]$data.speed))
 if($note){$status.Text+=' | '+$note}
 $up.Enabled=$list.SelectedIndex -gt 0
 $down.Enabled=$list.SelectedIndex -ge 0 -and $list.SelectedIndex -lt $n-1
 $del.Enabled=$list.SelectedIndex -ge 0
 $clear.Enabled=$n -gt 0
 $chron.Enabled=$n -gt 1
 $separate.Enabled=$n -gt 0
 $join.Enabled=$n -gt 0
 $list.Invalidate()
}
$list.Add_DrawItem({
 param($s,$e)
 if($e.Index -lt 0 -or $e.Index -ge $list.Items.Count){return}
 $e.DrawBackground()
 $r=$script:lookup[[string]$list.Items[$e.Index]]
 $label=('{0:D2}   {1:F3}s  →  {2:F3}s       保留 {3:F3}s' -f ($e.Index+1),$r.start_at,$r.end_at,($r.end_at-$r.start_at))
 $rect=[Drawing.Rectangle]::new($e.Bounds.X+8,$e.Bounds.Y,$e.Bounds.Width-16,$e.Bounds.Height)
 $flags=[Windows.Forms.TextFormatFlags]'VerticalCenter,SingleLine,NoPrefix,EndEllipsis'
 [Windows.Forms.TextRenderer]::DrawText($e.Graphics,$label,$list.Font,$rect,$e.ForeColor,$flags)
 $e.DrawFocusRectangle()
})
function Move-Range([string]$id,[int]$boundary){
 $from=$list.Items.IndexOf($id)
 if($from -lt 0){return}
 $to=[Math]::Max(0,[Math]::Min($boundary,$list.Items.Count))
 if($from -lt $to){$to--}
 if($from -ne $to){
  $list.Items.RemoveAt($from)
  $list.Items.Insert($to,$id)
  $list.SelectedIndex=$to
 }
 Refresh-Status
}
function Drop-Boundary([int]$x,[int]$y){
 $pt=$list.PointToClient([Drawing.Point]::new($x,$y))
 if($pt.Y -le 0){return 0}
 $i=$list.IndexFromPoint($pt)
 if($i -lt 0){return $list.Items.Count}
 $r=$list.GetItemRectangle($i)
 if($pt.Y -ge $r.Top+$r.Height/2){return ($i+1)}
 return $i
}
$list.Add_MouseDown({
 param($s,$e)
 $script:dragStart=$null;$script:dragItem=$null
 if($e.Button -eq [Windows.Forms.MouseButtons]::Left){
  $i=$list.IndexFromPoint($e.Location)
  if($i -ge 0){$list.SelectedIndex=$i;$script:dragStart=$e.Location;$script:dragItem=[string]$list.Items[$i]}
 }
})
$list.Add_MouseMove({
 param($s,$e)
 if($e.Button -ne [Windows.Forms.MouseButtons]::Left -or $null -eq $script:dragStart -or -not $script:dragItem){return}
 $sz=[Windows.Forms.SystemInformation]::DragSize
 if([Math]::Abs($e.X-$script:dragStart.X) -lt $sz.Width/2 -and [Math]::Abs($e.Y-$script:dragStart.Y) -lt $sz.Height/2){return}
 $obj=New-Object Windows.Forms.DataObject
 $obj.SetData($script:dragType,$script:dragItem)
 $script:dragStart=$null;$script:dragItem=$null
 try{[void]$list.DoDragDrop($obj,[Windows.Forms.DragDropEffects]::Move)}finally{Refresh-Status}
})
$list.Add_MouseUp({$script:dragStart=$null;$script:dragItem=$null})
$list.Add_DragEnter({param($s,$e)if($e.Data.GetDataPresent($script:dragType)){$e.Effect=[Windows.Forms.DragDropEffects]::Move}})
$list.Add_DragOver({
 param($s,$e)
 if($e.Data.GetDataPresent($script:dragType)){
  $e.Effect=[Windows.Forms.DragDropEffects]::Move
  $p=Drop-Boundary $e.X $e.Y
  $status.Text=('拖到第 {0} 项之前' -f ($p+1))
 }
})
$list.Add_DragDrop({
 param($s,$e)
 if($e.Data.GetDataPresent($script:dragType)){Move-Range ([string]$e.Data.GetData($script:dragType)) (Drop-Boundary $e.X $e.Y)}
})
$list.Add_SelectedIndexChanged({Refresh-Status})
$up.Add_Click({if($list.SelectedIndex -gt 0){Move-Range ([string]$list.SelectedItem) ($list.SelectedIndex-1)}})
$down.Add_Click({if($list.SelectedIndex -ge 0 -and $list.SelectedIndex -lt $list.Items.Count-1){Move-Range ([string]$list.SelectedItem) ($list.SelectedIndex+2)}})
$del.Add_Click({if($list.SelectedIndex -ge 0){$list.Items.RemoveAt($list.SelectedIndex);Refresh-Status}})
$clear.Add_Click({$list.Items.Clear();Refresh-Status})
$chron.Add_Click({
 $ids=@($list.Items|Sort-Object -Property @{Expression={[double]$script:lookup[[string]$_].start_at}},@{Expression={[double]$script:lookup[[string]$_].end_at}})
 $list.Items.Clear()
 foreach($id in $ids){[void]$list.Items.Add($id)}
 if($list.Items.Count -gt 0){$list.SelectedIndex=0}
 Refresh-Status
})
function Save-Choice([string]$mode){
 $ordered=@(foreach($id in $list.Items){$r=$script:lookup[[string]$id];@{start_at=[double]$r.start_at;end_at=[double]$r.end_at}})
 $json=ConvertTo-Json -InputObject @{mode=$mode;ranges=$ordered} -Compress -Depth 5
 [IO.File]::WriteAllText($ResultPath,$json,[Text.UTF8Encoding]::new($false))
}
function Finish-Choice([string]$mode){
 try{Save-Choice $mode;$form.DialogResult=[Windows.Forms.DialogResult]::OK;$form.Close()}
 catch{[void][Windows.Forms.MessageBox]::Show($form,$_.Exception.Message,'保存失败','OK','Error')}
}
$cancel.Add_Click({$form.DialogResult=[Windows.Forms.DialogResult]::Cancel;$form.Close()})
$save.Add_Click({Finish-Choice 'save'})
$separate.Add_Click({Finish-Choice 'separate'})
$join.Add_Click({Finish-Choice 'join'})
Refresh-Status
if($SelfTestMode){
 try{
  if($list.Items.Count -gt 1){
   $second=[string]$list.Items[1]
   $obj=New-Object Windows.Forms.DataObject
   $obj.SetData($script:dragType,$second)
   $pt=$list.PointToScreen([Drawing.Point]::new(1,0))
   $args=[Windows.Forms.DragEventArgs]::new($obj,0,$pt.X,$pt.Y,[Windows.Forms.DragDropEffects]::Move,[Windows.Forms.DragDropEffects]::Move)
   $method=$list.GetType().GetMethod('OnDragDrop',[Reflection.BindingFlags]'Instance,NonPublic')
   [void]$method.Invoke($list,@($args))
   if([string]$list.Items[0] -ne $second){throw 'Drag reorder failed'}
  }
  Save-Choice $SelfTestMode
  Write-Output ('MULTI_PICKER_TEST_PASS mode='+$SelfTestMode)
 }finally{$form.Dispose()}
 exit 0
}
try{[void]$form.ShowDialog()}finally{$form.Dispose()}
