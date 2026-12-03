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
local function rect(x,y,w,h,color,alpha)
 return string.format('{\\an7\\pos(%d,%d)\\bord0\\shad0\\1c&H%s&\\1a&H%s&\\p1}m 0 0 l %d 0 %d %d 0 %d{\\p0}',x,y,color,alpha or '00',w,w,h,h)
end
local function text(x,y,size,color,value,align)
 return string.format('{\\an%d\\pos(%d,%d)\\fnMicrosoft YaHei\\fs%d\\bord0\\shad0\\1c&H%s&}%s',align or 7,x,y,size,color,value)
end
local function render()
 local w,h=mp.get_osd_size()
 if not w or not h or w<=0 or h<=0 then return end
 local s=current
 if not s.active and (not s.finished or mp.get_time()-s.finished>3.2) then overlay:remove();return end
 local scale=math.max(.72,math.min(1.25,math.min(w/1000,h/600)))
 local rw=math.floor(w/scale+.5);local rh=math.floor(h/scale+.5)
 local cw=math.min(340,rw-36);local x=rw-cw-18;local y=math.max(16,math.min(50,rh*.08))
 y=math.floor(y)
 local p=math.max(0,math.min(1,tonumber(s.progress) or 0))
 local title=s.stage=='done' and '导出完成' or s.stage=='error' and '导出失败' or (s.title or '正在导出')
 local stage=s.stage=='prepare' and '正在读取视频信息' or s.stage=='verify' and '正在校验输出文件' or s.stage=='done' and '文件已保存至源视频目录' or s.stage=='error' and '请查看播放器日志' or string.format('正在处理 %d / %d',s.index or 1,s.count or 1)
 local detail=exit_after and '完成后自动退出' or (s.eta and s.eta>=0 and s.active and ('预计剩余 '..seconds(s.eta)) or (s.active and '计算剩余时间…' or ''))
 local lines={rect(x,y,cw,99,'201B18','12'),rect(x,y,cw,3,s.stage=='error' and '6565E8' or 'D1B65A'),text(x+15,y+12,19,'FFFFFF',title),text(x+cw-15,y+12,19,'D1B65A',string.format('%d%%',math.floor(p*100)),9),text(x+15,y+40,13,'CBCBCB',stage),rect(x+15,y+63,cw-30,7,'5A5650')}
 if p>0 then lines[#lines+1]=rect(x+15,y+63,math.max(1,math.floor((cw-30)*p)),7,s.stage=='error' and '6565E8' or 'D1B65A') end
 lines[#lines+1]=text(x+15,y+77,12,'B6B6B6','已用时 '..seconds(s.active and (mp.get_time()-(s.start or mp.get_time())) or s.elapsed))
 lines[#lines+1]=text(x+cw-15,y+77,12,'B6B6B6',detail,9)
 overlay.res_x=rw;overlay.res_y=rh;overlay.z=1000;overlay.data=table.concat(lines,'\n');overlay:update()
end
local function maybe_exit()
 if exit_after and not current.active then
  exit_after=false
  if current.stage=='done' then mp.command(exit_command)
  else mp.osd_message('导出未成功，已取消自动退出',4) end
 end
end
local function request_close(mode)
 local s=mp.get_property_native(prop,{})
 if type(s)=='table' then current=s end
 if not current.active then mp.command(mode=='watch' and 'quit-watch-later' or 'quit');return end
 if confirm_open then return end
 if exit_after then exit_after=false;mp.osd_message('已取消自动退出，继续导出',3);render();return end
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
 if not id then confirm_open=false;mp.osd_message('导出未完成，暂时不能退出',4) end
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