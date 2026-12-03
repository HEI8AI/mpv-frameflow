param([string]$ConfigDir=(Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mpv'),[string]$MpvPath=(Get-Command mpv.exe -ErrorAction Stop).Source)
$ErrorActionPreference='Stop'
$root=Join-Path ([IO.Path]::GetTempPath()) ('frameflow-replay-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root|Out-Null
try{
 $src=Join-Path $root 'sample.mp4';$log=Join-Path $root 'test.log'
 & ffmpeg.exe -hide_banner -loglevel error -y -f lavfi -i 'testsrc2=size=320x180:r=20:d=1.5' -c:v libx264 -preset ultrafast $src
 if($LASTEXITCODE -ne 0){throw 'SAMPLE_FAILED'}
 $lua=@"
local mp=require('mp')
local msg=require('mp.msg')
local phase=0
local function check(name,ok)
 msg.info('REPLAY_TEST '..name..' pass='..tostring(ok))
 if not ok then mp.commandv('quit','3');return false end
 return true
end
local function click()mp.commandv('script-message-to','brocin_player_controls','click')end
mp.observe_property('eof-reached','bool',function(_,v)
 if not v then return end
 if phase==0 then
  phase=1
  mp.add_timeout(.15,function()
   if not check('NATURAL_EOF_PAUSED',mp.get_property_bool('pause')) then return end
   click()
   mp.add_timeout(.25,function()
    if not check('CLICK_RESTARTS',not mp.get_property_bool('pause') and not mp.get_property_bool('eof-reached') and mp.get_property_number('time-pos',99)<.7)then return end
    if not check('REPLAY_PLAY_MODE',not mp.get_property_bool('user-data/brocin_edit_mode',true))then return end
    click()
    mp.add_timeout(.15,function()
     if not check('CLICK_PAUSES_REPLAY',mp.get_property_bool('pause'))then return end
     click()
     phase=2
    end)
   end)
  end)
 elseif phase==2 then
  phase=3
  mp.add_timeout(.15,function()
   click()
   mp.add_timeout(.025,function()click()end)
   mp.add_timeout(.25,function()
    if not check('RAPID_SECOND_CLICK_STAYS_PAUSED',mp.get_property_bool('pause') and not mp.get_property_bool('eof-reached'))then return end
    mp.commandv('seek','1.40','absolute+exact')
    mp.add_timeout(.25,function()
     if not check('MANUAL_NEAR_TAIL_NOT_EOF',not mp.get_property_bool('eof-reached') and mp.get_property_bool('pause'))then return end
     click()
     mp.add_timeout(.025,function()
      if not check('MANUAL_TAIL_RESUMES_NOT_REWINDS',mp.get_property_number('time-pos',0)>.8)then return end
      msg.info('REPLAY_TEST_ALL_PASS')
      mp.commandv('quit','0')
     end)
    end)
   end)
  end)
 end
end)
mp.add_timeout(12,function()msg.error('REPLAY_TEST_TIMEOUT phase='..phase);mp.commandv('quit','2')end)
"@
 $driver=Join-Path $root 'driver.lua'
 [IO.File]::WriteAllText($driver,$lua,[Text.UTF8Encoding]::new($false))
 $psi=New-Object Diagnostics.ProcessStartInfo
 $psi.FileName=$MpvPath;$psi.UseShellExecute=$false;$psi.CreateNoWindow=$true
 $psi.Arguments='--config-dir="'+$ConfigDir+'" --vo=null --ao=null --pause=no --keep-open=yes --keep-open-pause=yes --script="'+$driver+'" --log-file="'+$log+'" -- "'+$src+'"'
 $proc=[Diagnostics.Process]::Start($psi)
 if(-not $proc.WaitForExit(16000)){$proc.Kill();$proc.WaitForExit();throw 'TIMEOUT'}
 $l=[IO.File]::ReadAllLines($log)
 $l|Where-Object{$_ -match 'REPLAY_TEST|BROCIN_PLAYER_RESTART|BROCIN_PLAYER_TOGGLE|\[[ef]\]\['}
 if($proc.ExitCode -ne 0 -or -not ($l -match 'REPLAY_TEST_ALL_PASS') -or ($l -match 'pass=false|\[[ef]\]\[')){throw 'REPLAY_REGRESSION_FAILED'}
}finally{if(Test-Path -LiteralPath $root){Remove-Item -LiteralPath $root -Recurse -Force};Write-Output 'TEST_MEDIA_CLEANED=True'}