param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$ErrorActionPreference='Stop'
$env:FRAMEFLOW_TEST_PROFILE=[IO.Path]::GetFullPath($ConfigDir)
$root=Join-Path ([IO.Path]::GetTempPath()) ('frameflow-guard-test-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try{
$lua=@"
local real=require('mp')
local msg=require('mp.msg')
local now=100
local current={}
local callbacks,keys={},{}
local commands={}
local dialogs,callback=0,nil
local overlay={update=function(self)self.visible=true end,remove=function(self)self.visible=false end}
local env=setmetatable({}, {__index=_G})
env.require=function(name)
 if name=='mp' then return env.mp end
 return require(name)
end
env.mp={
 get_time=function()return now end,
 get_osd_size=function()return 1280,720 end,
 get_property_native=function()return current end,
 create_osd_overlay=function()return overlay end,
 command=function(cmd)commands[#commands+1]=cmd end,
 commandv=function()end,
 command_native=function()return 'confirm.ps1' end,
 command_native_async=function(_,cb)dialogs=dialogs+1;callback=cb;return dialogs end,
 osd_message=function()end,
 observe_property=function(_,_,cb)callbacks.change=cb end,
 add_periodic_timer=function(_,cb)callbacks.render=cb end,
 register_script_message=function(_,cb)callbacks.request=cb end,
 add_forced_key_binding=function(key,_,cb)keys[key]=cb end,
}
local source=os.getenv('FRAMEFLOW_TEST_PROFILE'):gsub(string.char(92),'/')..'/scripts/frameflow_export_ui.lua'
local chunk=assert(loadfile(source));setfenv(chunk,env);chunk()
local fail=false
local function check(name,ok)
 msg.info('GUARD_TEST '..name..' pass='..tostring(ok))
 if not ok then fail=true end
end
local function set(s)current=s;callbacks.change('',s)end
local function active()
 set({active=true,stage='encode',progress=.42,index=2,count=4,elapsed=5,start=95,eta=7,title='Export'})
end
local function done()
 set({active=false,stage='done',progress=1,elapsed=8,finished=now})
end
active()
check('REAL_HUD_PERCENT',overlay.visible and overlay.data:find('42%%')~=nil)
check('HUD_PROGRESS_RECT',overlay.data:find('\\p1',1,true)~=nil)
keys.CLOSE_WIN()
check('CLOSE_REQUEST_BLOCKED',dialogs==1 and #commands==0)
keys.CLOSE_WIN()
check('NO_DUPLICATE_DIALOG',dialogs==1)
callback(true,{status=0,stdout='STAY'})
done()
check('DECLINE_STAYS_OPEN',#commands==0)
active()
keys.CLOSE_WIN();callback(true,{status=0,stdout='WAIT_EXIT'})
check('CONFIRM_WAITS_FOR_COMPLETION',#commands==0)
done()
check('VERIFIED_SUCCESS_QUITS',#commands==1 and commands[1]=='quit')
commands={}
active()
keys.CLOSE_WIN();callback(true,{status=0,stdout='WAIT_EXIT'})
set({active=false,stage='error',progress=.8,finished=now})
check('FAILURE_DOES_NOT_QUIT',#commands==0)
active()
keys['Shift+Q']();callback(true,{status=0,stdout='WAIT_EXIT'})
keys.CLOSE_WIN()
done()
check('CANCEL_DEFERRED_EXIT',#commands==0)
keys.CLOSE_WIN()
check('IDLE_CLOSE_IMMEDIATE',#commands==1 and commands[1]=='quit')
real.commandv('quit',fail and '3' or '0')
"@
$driver=Join-Path $root 'driver.lua';$log=Join-Path $root 'test.log'
[IO.File]::WriteAllText($driver,$lua,[Text.UTF8Encoding]::new($false))
$psi=New-Object Diagnostics.ProcessStartInfo
$psi.FileName=$MpvPath;$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
$psi.Arguments='--no-config --idle=yes --vo=null --ao=null --script="'+$driver+'" --log-file="'+$log+'"'
$p=[Diagnostics.Process]::Start($psi)
if(-not $p.WaitForExit(15000)){$p.Kill();$p.WaitForExit();throw 'GUARD_TEST_TIMEOUT'}
$l=[IO.File]::ReadAllLines($log)
$l|Where-Object{$_ -match 'GUARD_TEST|\[[ef]\]\['}
if($p.ExitCode -ne 0 -or ($l -match 'pass=false|\[[ef]\]\[') -or @($l -match 'GUARD_TEST .*pass=true').Count -ne 10){throw 'GUARD_TEST_FAILED'}
Write-Output 'GUARD_TESTS_PASS=True'
}finally{Remove-Item -LiteralPath $root -Recurse -Force}