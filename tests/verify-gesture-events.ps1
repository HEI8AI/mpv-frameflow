param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$env:FRAMEFLOW_TEST_CONFIG=[IO.Path]::GetFullPath($ConfigDir)
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('brocin-play-edit-events-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try{
$lua=@'
local real_mp=require('mp')
local msg=require('mp.msg')
local path=assert(os.getenv('FRAMEFLOW_TEST_CONFIG')):gsub(string.char(92),'/')..'/scripts/uosc/'
local env=setmetatable({}, {__index=_G})
local events,props,t={},{},0
local failed=false
local function check(name,ok)
 msg.info('GESTURE_TEST '..name..' pass='..tostring(ok))
 if not ok then failed=true end
end
env.require=function(name)
 if name=='elements/Element' then return {} end
 if name=='lib/brocin_scrub_intent' then return dofile(path..'lib/brocin_scrub_intent.lua') end
 return require(name)
end
env.class=function()return {}end
env.state={pause=false,duration=10,time=4,is_video=true,scale=1,speed=1.5}
env.Elements={curtain={opacity=0},v=function()return false end}
env.cursor={x=0,y=100,get_velocity=function()return{x=0}end}
env.mp={
 get_time=function()return t end,
 get_property=function(k,v)if props[k]==nil then return v end return props[k] end,
 get_property_bool=function(k,v)if props[k]==nil then return v end return props[k] end,
 get_property_native=function(k,v)if props[k]==nil then return v end return props[k] end,
 set_property_native=function(k,v)props[k]=v;if k=='pause' then env.state.pause=v end end,
 set_property_bool=function(k,v)props[k]=v;if k=='pause' then env.state.pause=v end end,
 set_property=function(k,v)props[k]=v end,
 commandv=function(...)events[#events+1]={...}end,
 add_periodic_timer=function(_,cb)local a={cb=cb,killed=false};a.kill=function(self)self.killed=true end;return a end
}
env.clamp=function(a,b,c)return math.min(math.max(a,b),c)end
env.request_render=function()end
env.get_point_to_point_proximity=function(a,b)return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2)end
local function load_element(name)
 local c=assert(loadfile(path..'elements/'..name..'.lua'));setfenv(c,env);return c()
end
local Timeline=load_element('Timeline')
local obj=setmetatable({width=1000,ax=0,bx=1000,ay=80,by=100,pressed=false},{__index=Timeline})
obj.get_time_at_x=function(self,x)return x/100 end
obj.set_from_cursor=function(self,fast)env.mp.commandv('seek',tostring(self:get_time_at_x(env.cursor.x)),fast and 'absolute+keyframes' or 'absolute+exact')end
obj.brocin_boundaries={{x=300,time=3},{x=600,time=6}}
local function event(name,ctrl)
 for _,v in ipairs(events) do
  if v[1]=='script-message-to' and v[2]=='brocin_multi_clip' and v[3]==name and (ctrl==nil or v[5]==ctrl) then return true end
 end
 return false
end
local function reset(edit,paused)
 events={};props={['user-data/brocin_edit_mode']=edit,['user-data/brocin_multi_ranges']={{start_at=1,end_at=3},{start_at=6,end_at=9}}}
 env.state.pause=paused;env.state.time=4;t=0
 obj.pressed=false;obj.center_scrub=nil;obj.center_timer=nil
end
local function timeline(x,x2,zone,ctrl)
 env.cursor.x=x;obj:handle_cursor_down({modifiers=ctrl and 'ctrl' or nil},zone)
 if x2~=x then env.cursor.x=x2;t=t+0.1;obj:on_global_mouse_move()end
 t=t+0.1;obj:handle_cursor_up()
end
reset(false,false);timeline(400,450,true,false)
check('PLAYING_TIMELINE_RESUMES',props.pause==false and not event('click_at'))
reset(false,true);timeline(400,450,true,false)
check('PAUSED_TIMELINE_STAYS_PAUSED',props.pause==true)
reset(true,false);timeline(400,450,false,false)
check('EDITING_WIDE_STAYS_PAUSED',props.pause==true and not event('click_at'))
reset(false,false);timeline(200,200,true,false)
check('SEGMENT_CLICK_ENTER_EDIT',props.pause==true and props['user-data/brocin_edit_mode']==true and event('click_at','0'))
reset(false,false);timeline(302,302,true,false)
check('BOUNDARY_ENTER_EDIT_NO_SELECT',props.pause==true and props['user-data/brocin_edit_mode']==true and not event('click_at'))
reset(false,false);timeline(400,400,true,false)
check('BLANK_CLICK_RESUMES',props.pause==false and event('click_at','0'))
local function center(edit,paused,dx)
 reset(edit,paused);env.cursor.x=500;env.cursor.y=100;obj:brocin_center_down()
 env.cursor.x=500+dx;t=t+0.05;obj:brocin_center_move()
 local active=obj.center_scrub.active and obj.center_timer~=nil
 local before=obj.center_scrub.target
 t=t+0.1;obj:brocin_center_tick()
 local after=obj.center_scrub.target
 local timer=obj.center_timer
 obj:brocin_center_stop(true)
 return active,before,after,props.pause,timer and timer.killed
end
local a,b,c,p,k=center(false,false,200)
check('CENTER_RIGHT_HOLD_CONTINUES',a and c>b and p==false and k)
a,b,c,p,k=center(true,false,-200)
check('CENTER_LEFT_HOLD_EDIT_PAUSES',a and c<b and p==true and k)
a,b,c,p,k=center(false,true,200)
check('CENTER_PAUSED_STAYS_PAUSED',a and c>b and p==true and k)
reset(false,false);env.cursor.x=500;env.cursor.y=100;obj:brocin_center_down()
env.cursor.x=700;t=.1;obj:brocin_center_move()
env.cursor.x=500;t=.2;obj:brocin_center_move()
local before=obj.center_scrub.target;t=.3;obj:brocin_center_tick()
check('CENTER_DEADZONE_STOPS',math.abs(obj.center_scrub.target-before)<0.000001)
obj:brocin_center_stop(true)
reset(false,false);env.cursor.x=500;obj:brocin_center_down();obj:brocin_center_stop(true)
check('CENTER_LEAVE_NO_TOGGLE',#events==0)
local function taps(dx,dy,dt,release)
 reset(false,false);env.cursor.x=500;env.cursor.y=100;obj:brocin_center_down()
 if dx~=0 or dy~=0 then env.cursor.x=500+dx;env.cursor.y=100+dy;t=0.05;obj:brocin_center_move()end
 t=dt;obj:brocin_center_stop(true,release)
 local count=0
 for _,v in ipairs(events)do if v[1]=='script-message-to' and v[2]=='brocin_player_controls' and v[3]=='click' then count=count+1 end end
 return count
end
check('CENTER_TAP_TOGGLES_ONCE',taps(0,0,.1,true)==1)
check('CENTER_TINY_JITTER_TOGGLES',taps(3,2,.1,true)==1)
check('CENTER_VERTICAL_DRAG_NO_TOGGLE',taps(0,40,.15,true)==0)
check('CENTER_HORIZONTAL_DRAG_NO_TOGGLE',taps(100,0,.15,true)==0)
check('CENTER_LONG_HOLD_NO_TOGGLE',taps(0,0,.6,true)==0)
check('CENTER_LEAVE_NO_TOGGLE_2',taps(0,0,.1,false)==0)
local Speed=load_element('Speed')
local sp=setmetatable({notch_spacing=10,notch_every=.1,tween_stop=function()end},{__index=Speed})
props.speed=1.5;env.state.speed=1.5;t=1;env.cursor.x=500
sp:handle_cursor_down();t=1.04;sp:handle_cursor_up()
check('SPEED_SINGLE_CLICK_NOT_RESET',props.speed==1.5)
t=1.15;sp:handle_cursor_down();t=1.19;sp:handle_cursor_up()
check('SPEED_DOUBLE_CLICK_RESET',props.speed==1)
if failed then real_mp.commandv('quit','3')else msg.info('GESTURE_TEST_ALL_PASS');real_mp.commandv('quit','0')end
'@
$driver=Join-Path $root 'driver.lua'
[IO.File]::WriteAllText($driver,$lua,[Text.UTF8Encoding]::new($false))
$log=Join-Path $root 'test.log'
$psi=New-Object Diagnostics.ProcessStartInfo
$psi.FileName=$MpvPath
$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
$psi.Arguments='--no-config --idle=yes --vo=null --ao=null --script="'+$driver+'" --log-file="'+$log+'"'
$p=[Diagnostics.Process]::Start($psi)
if(-not $p.WaitForExit(15000)){$p.Kill();$p.WaitForExit();if(Test-Path -LiteralPath $log){Get-Content -LiteralPath $log | Select-String 'driver|error|GESTURE_TEST'};throw 'TIMEOUT'}
$l=[IO.File]::ReadAllLines($log)
$l|Where-Object{$_ -match 'GESTURE_TEST|Lua error|Error loading script|attempt to|error while running'}|ForEach-Object{Write-Output $_}
if($p.ExitCode -ne 0 -or -not ($l -match 'GESTURE_TEST_ALL_PASS') -or ($l -match 'GESTURE_TEST .*pass=false')){throw ('PLAYER_EXIT='+$p.ExitCode)}
}finally{Remove-Item -LiteralPath $root -Recurse -Force}
