local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
-- FrameFlow export HUD and safe close handling; no forced termination of encoders.
local mp=require('mp')
local msg=require('mp.msg')
local prop='user-data/frameflow_export'
local overlay=mp.create_osd_overlay('ass-events')
local current={}
local confirm_open=false
local exit_after=false
local exit_command='quit'
local function seconds(s)
 s=math.max(0,math.floor((s or 0)+.5))
 return string.format('%02d:%02d',math.floor(s/60),s%60)
end
-- Compact rounded HUD, rendered with libass vectors. Colors are ASS BGR.
local function rounded(x,y,w,h,r,color,alpha)
 if w<=0 or h<=0 then return '' end
 r=math.min(r,w/2,h/2)
 local k=r*.55228475
 local f=string.format
 local path=table.concat({
  f('m %.2f 0 l %.2f 0',r,w-r),
  f('b %.2f 0 %.2f %.2f %.2f %.2f',w-r+k,w,r-k,w,r),
  f('l %.2f %.2f',w,h-r),
  f('b %.2f %.2f %.2f %.2f %.2f %.2f',w,h-r+k,w-r+k,h,w-r,h),
  f('l %.2f %.2f',r,h),
  f('b %.2f %.2f 0 %.2f 0 %.2f',r-k,h,h-r+k,h-r),
  f('l 0 %.2f',r),
  f('b 0 %.2f %.2f 0 %.2f 0',r-k,r-k,r)
 },' ')
 return f('{\\an7\\pos(%.2f,%.2f)\\bord0\\shad0\\1c&H%s&\\1a&H%s&\\p1}%s{\\p0}',x,y,color,alpha or '00',path)
end
local function text(x,y,size,color,value,align,bold)
 return string.format('{\\an%d\\pos(%.2f,%.2f)\\fnMicrosoft YaHei\\fs%d\\b%d\\bord0\\shad0\\1c&H%s&}%s',align or 7,x,y,size,bold and 1 or 0,color,value)
end
local function icon(x,y,kind,color)
 local path
 if kind=='done' then
  path='m 2 7 l 5 10 12 3 14 5 5 14 0 9'
 elseif kind=='error' then
  path='m 5 1 l 9 1 9 9 5 9 m 5 11 l 9 11 9 14 5 14'
 else
  path='m 5 1 l 9 1 9 7 12 4 15 7 7 15 0 7 3 4 5 7'
 end
 return string.format('{\\an7\\pos(%.2f,%.2f)\\bord0\\shad0\\1c&H%s&\\p1}%s{\\p0}',x,y,color,path)
end
local function render()
 local w,h=mp.get_osd_size()
 if not w or not h or w<=0 or h<=0 then return end
 local s=current
 if not s.active and (not s.finished or mp.get_time()-s.finished>(s.stage=='error' and 5 or 3.2)) then overlay:remove();return end
 -- Bound HUD to the window in portrait, landscape, and very small windows.
 -- Large readable type: reserve more space instead of shrinking text on normal windows.
 local preferred=math.max(1,math.min(2.4,math.min(w/950,h/540)))
 local scale=math.max(.01,math.min(preferred,w/372,h/244))
 local rw=math.floor(w/scale+.5);local rh=math.floor(h/scale+.5)
 local cw=math.min(500,rw-36)
 local narrow=cw<465
 local ch=narrow and 202 or 166
 local x=rw-cw-18;local y=math.floor(math.max(12,math.min(54,rh*.075,rh-ch-14)))
 local p=math.max(0,math.min(1,tonumber(s.progress) or 0))
 local finished=s.stage=='done'
 local failed=s.stage=='error'
 local accent=failed and '8585F4' or finished and '9DD785' or 'F5BA70'
 local badge_bg=failed and '3E283F' or finished and '344330' or '493924'
 local title=finished and '导出完成' or failed and '导出失败' or (s.title or '正在导出')
 local stage
 if s.stage=='prepare' then stage='正在读取视频信息'
 elseif s.stage=='verify' then stage='正在校验文件'
 elseif finished then stage='已保存至源视频目录'
 elseif failed then stage='请查看播放器日志'
 elseif (s.count or 0)>1 then stage=string.format('片段 %d / %d',s.index or 1,s.count)
 else stage='正在编码' end
 local detail
 if exit_after then detail='完成后自动退出'
 elseif s.active and s.stage=='verify' then detail='最后检查…'
 elseif s.active and s.eta and s.eta>=0 then detail='剩余约 '..seconds(s.eta)
 elseif s.active then detail='预计剩余时间计算中'
 elseif finished then detail='全部完成'
 else detail='未完成' end
 local pct=failed and '未完成' or string.format('%d%%',math.floor(p*100))
 local elapsed=seconds(s.active and (mp.get_time()-(s.start or mp.get_time())) or s.elapsed)
 local lines={
  rounded(x+1,y+3,cw,ch,16,'000000','C0'),
  rounded(x,y,cw,ch,16,'575351','40'),
  rounded(x+1,y+1,cw-2,ch-2,15,'242220','03'),
  rounded(x+16,y+17,42,42,11,badge_bg),
  icon(x+30,y+31,finished and 'done' or failed and 'error' or 'export',accent),
  text(x+70,y+13,34,'FFFFFF',title,7,true),
  text(x+cw-18,y+10,failed and 28 or 48,accent,pct,9,true),
  text(x+18,y+66,27,'F0EEEC',stage),
  rounded(x+18,y+104,cw-36,12,6,'514B46'),
 }
 -- Actual measured progress only; no speculative/fake advance.
 if p>0 then
  lines[#lines+1]=rounded(x+18,y+104,(cw-36)*p,12,6,accent)
 end
 lines[#lines+1]=text(x+18,y+129,27,'F0EEEC','已用时 '..elapsed)
 if narrow then
  lines[#lines+1]=text(x+18,y+166,27,exit_after and accent or 'F0EEEC',detail)
 else
  lines[#lines+1]=text(x+cw-18,y+129,27,exit_after and accent or 'F0EEEC',detail,9)
 end
 overlay.res_x=rw;overlay.res_y=rh;overlay.z=1000;overlay.data=table.concat(lines,'\n');overlay:update()
end
local function maybe_exit()
 if exit_after and not current.active then
  exit_after=false
  if current.stage=='done' then mp.command(exit_command)
  else frameflow_notice('导出未成功，已取消自动退出',4) end
 end
end
local function request_close(mode)
 local s=mp.get_property_native(prop,{})
 if type(s)=='table' then current=s end
 if not current.active then mp.command(mode=='watch' and 'quit-watch-later' or 'quit');return end
 if confirm_open then return end
 if exit_after then exit_after=false;frameflow_notice('已取消自动退出，继续导出',3);render();return end
 confirm_open=true
 local cmd=mode=='watch' and 'quit-watch-later' or 'quit'
 local script=mp.command_native({'expand-path','~~/brocin-tools/confirm-export-exit.ps1'})
 local id=mp.command_native_async({name='subprocess',playback_only=false,args={'powershell.exe','-NoProfile','-STA','-ExecutionPolicy','Bypass','-File',script},capture_stdout=true,capture_stderr=true},function(ok,r)
  confirm_open=false
  if ok and r and r.status==0 and (r.stdout or ''):match('WAIT_EXIT') then
   exit_command=cmd;exit_after=true
   current=mp.get_property_native(prop,current)
   maybe_exit();render()
  else render() end
 end)
 if not id then confirm_open=false;frameflow_notice('导出未完成，暂时不能退出',4) end
end
mp.observe_property(prop,'native',function(_,s)
 current=type(s)=='table' and s or {}
 render();maybe_exit()
end)
mp.add_periodic_timer(.25,render)
mp.register_script_message('request',request_close)
mp.add_forced_key_binding('CLOSE_WIN','frameflow-safe-close',function()request_close()end)
mp.add_forced_key_binding('Alt+F4','frameflow-safe-alt-f4',function()request_close()end)
mp.add_forced_key_binding('Shift+Q','frameflow-safe-quit-watch',function()request_close('watch')end)