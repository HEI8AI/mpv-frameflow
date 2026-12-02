param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('brocin-play-edit-real-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try {
$src=Join-Path $root 'sample.mp4'
& ffmpeg.exe -hide_banner -loglevel error -y -f lavfi -i 'testsrc2=size=320x180:r=30:d=12' -c:v libx264 -preset ultrafast -pix_fmt yuv420p $src
if($LASTEXITCODE -ne 0){throw 'SAMPLE_FAILED'}
$hash=(Get-FileHash $src).Hash
$lua=@'
local mp=require('mp')
local msg=require('mp.msg')
local failed=false
local function key(k)mp.commandv('keypress',k)end
local function seek(t)
 mp.set_property_bool('pause',true)
 mp.set_property_bool('user-data/brocin_precise_position',true)
 mp.commandv('seek',tostring(t),'absolute+exact')
end
local function check(name,expected)
 local r=mp.get_property_native('user-data/brocin_multi_ranges',{})
 local ok=#r==#expected
 local parts={}
 for i,v in ipairs(r) do
  parts[#parts+1]=string.format('%.3f-%.3f',v.start_at,v.end_at)
  if expected[i] then ok=ok and math.abs(v.start_at-expected[i][1])<0.04 and math.abs(v.end_at-expected[i][2])<0.04 end
  for j=i+1,#r do if v.start_at<r[j].end_at-0.000001 and r[j].start_at<v.end_at-0.000001 then ok=false end end
 end
 msg.info('FIXED_RANGE_TEST '..name..' pass='..tostring(ok)..' ranges='..table.concat(parts,','))
 if not ok then failed=true;mp.commandv('quit','3')end
end
local function mode(name,edit,pause)
 local e=mp.get_property_bool('user-data/brocin_edit_mode',false)
 local p=mp.get_property_bool('pause',false)
 local ok=e==edit and (pause==nil or p==pause)
 msg.info('FIXED_RANGE_TEST '..name..' pass='..tostring(ok)..' edit='..tostring(e)..' pause='..tostring(p))
 if not ok then failed=true;mp.commandv('quit','3')end
end
local steps={
 function()mode('FILE_PLAY_MODE',false,true);seek(4)end,
 function()key('q')end,
 function()check('FIRST_Q_CURRENT_TO_TAIL',{{4,12}});mode('Q_EDIT_AUTOPLAY',true,false);seek(8)end,
 function()key('e')end,
 function()check('E_TRIM_CURRENT',{{4,8}});mode('E_EDIT_PAUSED',true,true);seek(2)end,
 function()key('e')end,
 function()check('E_GAP_FROM_HEAD',{{0,2},{4,8}});seek(3)end,
 function()key('q')end,
 function()check('Q_GAP_TO_NEXT',{{0,2},{3,4},{4,8}});seek(10)end,
 function()key('e')end,
 function()check('E_GAP_FROM_PREVIOUS',{{0,2},{3,4},{4,8},{8,10}});seek(7)end,
 function()key('w')end,
 function()check('W_SPLIT',{{0,2},{3,4},{4,7},{7,8},{8,10}});mode('W_EDIT_PAUSED',true,true);key('SPACE')end,
 function()mode('SPACE_PLAY',false,false);key('Ctrl+SPACE')end,
 function()mode('CTRL_SPACE_EDIT',true,true);key('Ctrl+SPACE')end,
 function()mode('CTRL_SPACE_PLAY_PAUSED',false,true);key('SPACE')end,
 function()mode('SPACE_RESUME',false,false);key('SPACE')end,
 function()mode('SPACE_PAUSE_EDIT',true,true);key('1')end,
 function()end,
 function()key('2')end,
 function()end,
 function()mp.commandv('quit','0')end
}
mp.register_event('file-loaded',function()
 mp.set_property_bool('pause',true)
 local i=1
 mp.add_timeout(0.6,function()
  local timer
  timer=mp.add_periodic_timer(0.34,function()
   if failed then timer:kill();return end
   if mp.get_property_bool('user-data/brocin_multi_busy',false) then return end
   if steps[i] then steps[i]();i=i+1 else timer:kill()end
  end)
 end)
end)
mp.add_timeout(25,function()mp.commandv('quit','1')end)
'@
$driver=Join-Path $root 'driver.lua'
[IO.File]::WriteAllText($driver,$lua,[Text.UTF8Encoding]::new($false))
$log=Join-Path $root 'test.log'
$psi=New-Object Diagnostics.ProcessStartInfo
$psi.FileName=$MpvPath
$psi.UseShellExecute=$false
$psi.CreateNoWindow=$true
$psi.Arguments='--config-dir="'+$ConfigDir+'" --vo=null --ao=null --pause=yes --keep-open=yes --script="'+$driver+'" --log-file="'+$log+'" -- "'+$src+'"'
$p=[Diagnostics.Process]::Start($psi)
if(-not $p.WaitForExit(29000)){$p.Kill();$p.WaitForExit();throw 'TIMEOUT'}
$l=[IO.File]::ReadAllLines($log)
$l|Where-Object{$_ -match 'FIXED_RANGE_TEST|BROCIN_MULTI (EXPORT_SCOPE|VERIFIED|COMPLETE)|Lua error|Error loading script|error while running'}|ForEach-Object{Write-Output $_}
if(($l -match '\[[ef]\]\[')){ $l | Where-Object{$_ -match '\[[ef]\]\['} | ForEach-Object{Write-Output $_};throw 'PLAYER_ERROR_LOG'}
if($p.ExitCode -ne 0 -or ($l -match 'FIXED_RANGE_TEST .*pass=false')){throw ('PLAYER_EXIT='+$p.ExitCode)}
$out=@(Get-ChildItem -LiteralPath $root -File -Filter "*.mp4"|Where-Object{$_.FullName -ne $src})
if($out.Count -ne 6){throw ('OUTPUT_COUNT='+$out.Count)}
$joined=@($out|Where-Object{$_.Name -eq '【合并】sample.mp4'})
$d=[double]((& ffprobe.exe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 $joined[0].FullName|Select-Object -First 1))
if([Math]::Abs($d-9) -gt 0.12){throw ('DURATION='+$d)}
if((Get-FileHash $src).Hash -ne $hash){throw 'SOURCE_CHANGED'}
Write-Output "PLAYER_FULL_PROFILE_ZERO_ERRORS=True merged_duration=$d"
} finally {
 $files=@(Get-ChildItem -LiteralPath $root -File -Filter '*.mp4' -ErrorAction SilentlyContinue)
 $bytes=($files|Measure-Object Length -Sum).Sum
 foreach($file in $files){Remove-Item -LiteralPath $file.FullName -Force}
 $left=@(Get-ChildItem -LiteralPath $root -File -Filter '*.mp4')
 Write-Output "TEST_CLEANED=$($files.Count) BYTES=$bytes REMAINING_MP4=$($left.Count)"
}
