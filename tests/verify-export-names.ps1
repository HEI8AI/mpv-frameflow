param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('frameflow-export-names-'+[guid]::NewGuid().ToString('N'))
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
local naming=dofile(mp.command_native({'expand-path','~~/brocin_export_names.lua'}))
local function ok(name,cond)
 msg.info('NAME_TEST '..name..' pass='..tostring(cond))
 if not cond then failed=true;mp.commandv('quit','3')end
end
local steps={
 function()
  ok('SINGLE_LABEL_REUSED_SOURCE',naming.stem('【已静音】【1.5倍速】【分段2】sample.mp4')=='sample')
  ok('MULTIFILE_MERGE_LABEL',naming.label('join',2,1,2,true,true)=='【合并】')
  key('1')
 end,
 function()mp.set_property_number('speed',1.5);key('2')end,
 function()mp.set_property_bool('mute',true);key('1')end,
 function()key('1')end,
 function()mp.set_property_number('speed',1);mp.set_property_bool('mute',false);seek(3)end,
 function()key('q')end,
 function()seek(6)end,
 function()key('e')end,
 function()key('2')end,
 function()seek(8)end,
 function()key('q')end,
 function()mp.set_property_number('speed',1.5);mp.set_property_bool('mute',true);mp.set_property_bool('pause',true);key('2')end,
 function()key('1')end,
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
$l|Where-Object{$_ -match 'NAME_TEST|FIXED_RANGE_TEST|BROCIN_MULTI (EXPORT_SCOPE|VERIFIED|COMPLETE)|Lua error|Error loading script|error while running'}|ForEach-Object{Write-Output $_}
if(($l -match '\[[ef]\]\[')){ $l | Where-Object{$_ -match '\[[ef]\]\['} | ForEach-Object{Write-Output $_};throw 'PLAYER_ERROR_LOG'}
if($p.ExitCode -ne 0 -or ($l -match 'FIXED_RANGE_TEST .*pass=false')){throw ('PLAYER_EXIT='+$p.ExitCode)}
$out=@(Get-ChildItem -LiteralPath $root -File -Filter "*.mp4"|Where-Object{$_.FullName -ne $src})
if($out.Count -ne 8){throw ('OUTPUT_COUNT='+$out.Count)}
$expected=@('【已导出】sample.mp4','【1.5倍速】sample.mp4','【已静音】sample.mp4','【已静音】sample (2).mp4','【已裁剪】sample.mp4','【分段1】sample.mp4','【分段2】sample.mp4','【合并】sample.mp4')
foreach($name in $expected){
 if(-not (Test-Path -LiteralPath (Join-Path $root $name))){throw ('MISSING_NAME '+$name)}
 Write-Output ('NAME_VERIFIED='+$name)
}
if($l -match 'NAME_TEST .*pass=false'){throw 'NAME_TEST_FAILED'}
if((Get-FileHash $src).Hash -ne $hash){throw 'SOURCE_CHANGED'}
Write-Output 'ALL_EXPORT_NAME_TESTS_PASS=True'
} finally {
 $files=@(Get-ChildItem -LiteralPath $root -File -Filter '*.mp4' -ErrorAction SilentlyContinue)
 $bytes=($files|Measure-Object Length -Sum).Sum
 foreach($file in $files){Remove-Item -LiteralPath $file.FullName -Force}
 $left=@(Get-ChildItem -LiteralPath $root -File -Filter '*.mp4')
 Write-Output "TEST_CLEANED=$($files.Count) BYTES=$bytes REMAINING_MP4=$($left.Count)"
}
