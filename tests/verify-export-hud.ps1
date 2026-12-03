param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$ErrorActionPreference='Stop'
$profile=[IO.Path]::GetFullPath($ConfigDir)
$mpv=$MpvPath
$root=Join-Path ([IO.Path]::GetTempPath()) ('frameflow-hud-style-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
$env:FRAMEFLOW_TEST_PROFILE=$profile
$env:FRAMEFLOW_TEST_ROOT=$root
try{
$lua=@'
local mp=require('mp')
local msg=require('mp.msg')
local root=os.getenv('FRAMEFLOW_TEST_ROOT'):gsub(string.char(92),'/')
local profile=os.getenv('FRAMEFLOW_TEST_PROFILE'):gsub(string.char(92),'/')
local W,H=800,450
local t=100
local cb
local overlay={update=function(self) self.visible=true end,remove=function(self)self.visible=false end}
local env=setmetatable({},{__index=_G})
env.require=function(name)if name=='mp' then return env.mp end;return require(name)end
env.mp={
 create_osd_overlay=function()return overlay end,
 get_time=function()return t end,
 get_osd_size=function()return W,H end,
 observe_property=function(_,_,f)cb=f end,
 add_periodic_timer=function()end,
 register_script_message=function()end,
 add_forced_key_binding=function()end,
}
local chunk=assert(loadfile(profile..'/scripts/frameflow_export_ui.lua'));setfenv(chunk,env);chunk()
local function capture(name,w,h,state)
 W,H=w,h;cb('',state)
 assert(overlay.visible and overlay.data and #overlay.data>100,name)
 assert(overlay.res_x>=372 and overlay.res_y>=170,name..' safe viewport')
 assert(overlay.data:find(' b ',1,true),name..' rounded path')
 local file=assert(io.open(root..'/'..name..'.ass','wb'))
 file:write('[Script Info]\nScriptType: v4.00+\nPlayResX: '..overlay.res_x..'\nPlayResY: '..overlay.res_y..'\nScaledBorderAndShadow: yes\n[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding\nStyle: Default,Microsoft YaHei,20,&H00FFFFFF,&H00FFFFFF,&H00000000,&H00000000,0,0,0,0,100,100,0,0,1,0,0,7,0,0,0,1\n[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n')
 local j=0
 for line in overlay.data:gmatch('[^\n]+') do
  j=j+1;file:write('Dialogue: '..j..',0:00:00.00,0:00:03.00,Default,,0,0,0,,'..line..'\n')
 end
 file:close()
 msg.info('HUD_STYLE_CASE '..name..' pass=true res='..overlay.res_x..'x'..overlay.res_y)
end
local active={active=true,stage='encode',title='正在导出',progress=.68,index=3,count=5,start=92,eta=4}
capture('landscape',800,450,active)
capture('portrait',360,640,active)
capture('tiny',240,150,active)
capture('prepare',800,450,{active=true,stage='prepare',title='正在导出',progress=0,start=100,eta=-1})
capture('verify',800,450,{active=true,stage='verify',title='正在导出',progress=.995,start=90,eta=-1})
capture('done',800,450,{active=false,stage='done',progress=1,finished=100,elapsed=10})
capture('error',800,450,{active=false,stage='error',progress=.6,finished=100,elapsed=8})
t=106;cb('',{active=false,stage='done',progress=1,finished=100,elapsed=10});assert(not overlay.visible,'expired HUD')
msg.info('HUD_STYLE_CASE auto_hide pass=true')
mp.commandv('quit','0')
'@
$driver=Join-Path $root 'driver.lua';$log=Join-Path $root 'test.log'
[IO.File]::WriteAllText($driver,$lua,[Text.UTF8Encoding]::new($false))
$psi=New-Object Diagnostics.ProcessStartInfo
$psi.FileName=$mpv;$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
$psi.Arguments='--no-config --idle=yes --vo=null --ao=null --script="'+$driver+'" --log-file="'+$log+'"'
$p=[Diagnostics.Process]::Start($psi)
if(-not $p.WaitForExit(15000)){$p.Kill();$p.WaitForExit();throw 'HUD_TIMEOUT'}
$l=[IO.File]::ReadAllLines($log)
$l|Where-Object{$_ -match 'HUD_STYLE_CASE|\[[ef]\]\['}
if($p.ExitCode -ne 0 -or ($l -match '\[[ef]\]\[') -or @($l -match 'HUD_STYLE_CASE .*pass=true').Count -ne 8){throw 'HUD_TEST_FAILED'}
Push-Location -LiteralPath $root
try{
 & ffmpeg.exe -hide_banner -loglevel error -y -f lavfi -i 'color=c=0x727D83:s=800x450:d=1' -vf 'ass=landscape.ass' -frames:v 1 -threads 1 preview.png
 if($LASTEXITCODE -ne 0){throw 'LIBASS_RENDER_FAILED'}
}finally{Pop-Location}
Write-Output 'HUD_STYLE_PASS=True'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
