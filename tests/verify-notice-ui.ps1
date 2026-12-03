param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('frameflow-notice-test-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
$env:FRAMEFLOW_TEST_PROFILE=[IO.Path]::GetFullPath($ConfigDir)
$env:FRAMEFLOW_TEST_ROOT=$root
try{
$lua=@'
local mp=require('mp')
local msg=require('mp.msg')
local root=os.getenv('FRAMEFLOW_TEST_ROOT'):gsub(string.char(92),'/')
local profile=os.getenv('FRAMEFLOW_TEST_PROFILE'):gsub(string.char(92),'/')
local W,H=1280,720
local t=100
local cb,show,tick,ended
local overlay={update=function(self)self.visible=true end,remove=function(self)self.visible=false end}
local env=setmetatable({},{__index=_G})
env.require=function(name)if name=='mp' then return env.mp end;return require(name)end
env.mp={
 create_osd_overlay=function()return overlay end,
 get_time=function()return t end,
 get_osd_size=function()return W,H end,
 observe_property=function(name,_,f)if name=='user-data/frameflow_export' then cb=f end end,
 add_periodic_timer=function(_,f)tick=f end,
 register_script_message=function(_,f)show=f end,
 register_event=function(_,f)ended=f end,
}
local chunk=assert(loadfile(profile..'/scripts/frameflow_notice_ui.lua'));setfenv(chunk,env);chunk()
local function check(name,ok)assert(ok,name);msg.info('NOTICE_TEST '..name..' pass=true')end
local function capture(name)
 local file=assert(io.open(root..'/'..name..'.ass','wb'))
 file:write('[Script Info]\nScriptType: v4.00+\nPlayResX: '..overlay.res_x..'\nPlayResY: '..overlay.res_y..'\nScaledBorderAndShadow: yes\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Default,Microsoft YaHei,20,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n')
 local j=0
 for line in overlay.data:gmatch('[^\n]+') do
  j=j+1;file:write('Dialogue: '..j..',0:00:00.00,0:00:03.00,Default,,0,0,0,,'..line..'\n')
 end
 file:close()
end
show('已创建片段 | 3.000 – 8.000 秒','3')
check('LARGE_TITLE_DETAIL',overlay.visible and overlay.data:find('\\fs32',1,true) and overlay.data:find('\\fs25',1,true))
capture('landscape')
show('变速模式  1.50× | A 减速 · D 加速 · S 退出','3')
check('REPLACE_PREVIOUS',overlay.data:find('1.50',1,true) and not overlay.data:find('3.000',1,true))
capture('speed')
W,H=360,640
show('已调整片段 | 1.234 – 7.890 秒','3')
check('PORTRAIT_READABLE',overlay.visible and overlay.res_x>=350)
capture('portrait')
cb('',{active=true,stage='encode',progress=.42})
show('正在导出 1/5','3')
check('NO_DUPLICATE_EXPORT',not overlay.data:find('1/5',1,true))
show('已有导出任务，请等待','3')
check('PORTRAIT_WARNING_BELOW_EXPORT',overlay.visible)
capture('portrait_export')
W,H=1280,720
show('已静音 | 导出不保留声音','2')
check('WIDE_EXPORT_NOTICE',overlay.visible)
capture('wide_export')
show('无法读取文件：C:\\sample\\{test}.mp4','5')
check('ASS_TAG_SANITIZED',not overlay.data:find('{test}',1,true))
capture('warning')
t=106;tick()
check('AUTO_HIDE',not overlay.visible)
cb('',{})
show('剪辑模式 | 定位后暂停','2')
ended()
check('FILE_CHANGE_CLEAR',not overlay.visible)
mp.commandv('quit','0')
'@
$driver=Join-Path $root 'driver.lua';$log=Join-Path $root 'test.log'
[IO.File]::WriteAllText($driver,$lua,[Text.UTF8Encoding]::new($false))
$psi=New-Object Diagnostics.ProcessStartInfo
$psi.FileName=$MpvPath;$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
$psi.Arguments='--no-config --idle=yes --vo=null --ao=null --script="'+$driver+'" --log-file="'+$log+'"'
$p=[Diagnostics.Process]::Start($psi)
if(-not $p.WaitForExit(15000)){$p.Kill();$p.WaitForExit();throw 'NOTICE_TEST_TIMEOUT'}
$l=[IO.File]::ReadAllLines($log)
$l|Where-Object{$_ -match 'NOTICE_TEST|\[[ef]\]\['}
if($p.ExitCode -ne 0 -or ($l -match '\[[ef]\]\[') -or @($l -match 'NOTICE_TEST .*pass=true').Count -ne 9){throw 'NOTICE_TEST_FAILED'}
Push-Location -LiteralPath $root
try{
 foreach($item in @(@('landscape','1280x720'),@('speed','1280x720'),@('portrait','360x640'),@('portrait_export','360x640'),@('wide_export','1280x720'),@('warning','1280x720'))){
  & ffmpeg.exe -hide_banner -loglevel error -y -f lavfi -i ('color=c=0x727D83:s='+$item[1]+':d=1') -vf ('ass='+$item[0]+'.ass') -frames:v 1 -threads 1 ($item[0]+'.png')
  if($LASTEXITCODE -ne 0){throw 'LIBASS_RENDER_FAILED'}
 }
}finally{Pop-Location}
Write-Output 'NOTICE_RENDER_PASS=True'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
