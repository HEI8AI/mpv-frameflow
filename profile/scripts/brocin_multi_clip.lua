local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
local progress=dofile(require('mp').command_native({'expand-path','~~/frameflow_export_progress.lua'}))
local export_names = dofile(require('mp').command_native({'expand-path','~~/brocin_export_names.lua'}))
-- BROCIN single-source multi-range clipping; original files are never modified.
local mp=require('mp')
local u=require('mp.utils')
local msg=require('mp.msg')
local ranges,source={},nil
local pending_start,selected,tail_draft=nil,nil,nil
local busy=false
local mouse_selected={}
local undo_stack,redo_stack={},{}
local HISTORY_LIMIT=100
local last_position=nil
local seek_pending=false
local picker=mp.command_native({'expand-path','~~/brocin-tools/brocin_multi_clip_picker.ps1'})
local root=mp.command_native({'expand-path','~~/'})
local function notice(s,t) frameflow_notice(s,t or 3);msg.info('BROCIN_MULTI '..s) end
local function path()
 local p=mp.get_property('path')
 if not p or p:match('^%a[%w+.-]*://') then return nil end
 if not p:match('^%a:[/\\]') and not p:match('^[/\\]') then p=u.join_path(mp.get_property('working-directory',''),p) end
 local info=u.file_info(p)
 return info and info.is_file and p or nil
end
local function sync()
 mp.set_property_bool('user-data/brocin_multi_active',true)
 mp.set_property_number('user-data/brocin_multi_count',#ranges)
 local indices={}
 for i,r in ipairs(ranges) do if mouse_selected[r] then indices[#indices+1]=i end end
 mp.set_property_number('user-data/brocin_multi_selected',selected or 0)
 mp.set_property_native('user-data/brocin_multi_mouse_selected',indices)
 mp.set_property_number('user-data/brocin_multi_mouse_count',#indices)
 mp.set_property_number('user-data/brocin_multi_pending',pending_start or -1)
 mp.set_property_bool('user-data/brocin_multi_tail_draft',tail_draft~=nil)
 mp.set_property_native('user-data/brocin_multi_ranges',ranges)
 mp.set_property_bool('user-data/brocin_multi_busy',busy)
 mp.set_property_number('user-data/brocin_multi_undo',#undo_stack)
 mp.set_property_number('user-data/brocin_multi_redo',#redo_stack)
 mp.commandv('script-message-to','uosc','set-button','brocin_multi',u.format_json({icon='playlist_add',tooltip='管理及排序 | '..#ranges..' 段 | 1 合并 / 2 逐段 | 已选 '..#indices..' 段',command='script-message-to brocin_multi_clip choose',hide=false}))
 mp.commandv('script-binding','uosc/flash-timeline')
end
local function locked()
 if busy or progress.busy() or mp.get_property_bool('user-data/brocin_single_busy',false) then notice('正在导出或编辑片段，请先完成');return true end
 return false
end
local function valid(a,b,d)
 return type(a)=='number' and type(b)=='number' and a==a and b==b and a>=0 and b<=d+0.00001 and b-a>=0.079
end
local function sort_time(list)
 table.sort(list,function(a,b) if a.start_at==b.start_at then return a.end_at<b.end_at end return a.start_at<b.start_at end)
end
local function conflict(a,b,except)
 for i,r in ipairs(ranges) do
  if i~=except and a<r.end_at-0.000001 and b>r.start_at+0.000001 then return i end
 end
end
local function duration() return mp.get_property_number('duration',0) or 0 end
local function position()
 return math.max(0,math.min(duration(),mp.get_property_number('time-pos',0) or 0))
end
local function precise()
 return mp.get_property_bool('user-data/brocin_timeline_hover',false)
    or (mp.get_property_bool('pause',false) and mp.get_property_bool('user-data/brocin_precise_position',false))
end
local function current_end(p,d)
 local fps=mp.get_property_number('container-fps',30) or 30
 if mp.get_property_bool('eof-reached',false) or (fps>0 and d-p<=1/fps+0.0001) then return d end
 return p
end
local function resume()
 mp.set_property('user-data/brocin_scrub_intent','')
 mp.set_property_bool('user-data/brocin_precise_position',false)
 if mp.get_property_bool('eof-reached',false) then mp.commandv('seek','0','absolute+exact') end
 mp.set_property_bool('pause',false)
end
local function index_of(ref)
 for i,r in ipairs(ranges) do if r==ref then return i end end
end
local function at(t)
 local d=duration()
 for i,r in ipairs(ranges) do
  if t>=r.start_at-0.000001 and (t<r.end_at-0.000001 or (r.end_at>=d-0.000001 and t<=d)) then return i end
 end
end
local function snapshot()
 local out={ranges={},selected=selected,tail=index_of(tail_draft),mouse={}}
 for i,r in ipairs(ranges) do out.ranges[i]={start_at=r.start_at,end_at=r.end_at};if mouse_selected[r] then out.mouse[#out.mouse+1]=i end end
 return out
end
local function checkpoint()
 undo_stack[#undo_stack+1]=snapshot()
 if #undo_stack>HISTORY_LIMIT then table.remove(undo_stack,1) end
 redo_stack={}
end
local function finalize_tail() tail_draft=nil;pending_start=nil end
local function deselect() selected=nil;mouse_selected={} end
local function restore(s)
 ranges=s.ranges
 mouse_selected={}
 for _,i in ipairs(s.mouse or {}) do if ranges[i] then mouse_selected[ranges[i]]=true end end
 selected=s.selected and ranges[s.selected] and s.selected or nil
 tail_draft=s.tail and ranges[s.tail] or nil
 pending_start=nil
 sync()
end
local function history(redo)
 if locked() or not path() then return end
 local from,to=redo and redo_stack or undo_stack,redo and undo_stack or redo_stack
 if #from==0 then notice(redo and '没有可恢复的操作' or '没有可撤销的操作');return end
 to[#to+1]=snapshot()
 restore(table.remove(from))
 notice(redo and '已恢复上一步操作' or '已撤销上一步操作',2)
end
local function cancel_selection()
 if locked() then return end
 finalize_tail();deselect();sync();notice('已退出片段编辑',2)
end
local function select_at(t,quiet)
 if busy or mp.get_property_bool('user-data/brocin_single_busy',false) then return end
 t=tonumber(t);if not t then return end
 local hit=at(t)
 if selected==hit then return end
 selected=hit;sync()
 if hit and not quiet then notice('片段 '..hit..' | Q/E 修边 · W 切分 · Backspace 删除',3) end
end
local function click_at(t,ctrl)
 if locked() then return end
 t=tonumber(t);if not t then return end
 local i=at(t)
 local r=i and ranges[i]
 if r then mp.set_property_bool('user-data/brocin_edit_mode',true) end
 if ctrl=='1' then
  if r then mouse_selected[r]=not mouse_selected[r] or nil end
 else
  local only=r and mouse_selected[r] and next(mouse_selected)==r and next(mouse_selected,r)==nil
  mouse_selected={}
  if r and not only then mouse_selected[r]=true end
 end
 selected=i
 if tail_draft and r~=tail_draft then finalize_tail() end
 sync()
end
local function delete_selected()
 if locked() then return end
 local i=at(position()) or selected
 if not i or not ranges[i] then notice('没有选中片段');return end
 checkpoint()
 mp.set_property_bool('user-data/brocin_edit_mode',true)
 if ranges[i]==tail_draft then finalize_tail() end
 mouse_selected[ranges[i]]=nil
 table.remove(ranges,i);selected=nil
 sync();notice('已删除片段；Ctrl+Z 撤销',3)
end
local function next_boundary(p,d)
 local b=d
 for _,r in ipairs(ranges) do if r.start_at>p and r.start_at<b then b=r.start_at end end
 return b
end
local function insert_default(r)
 -- Preserve a user-defined order if the list was already reordered.
 local ordered=true
 for i=2,#ranges do if ranges[i-1].start_at>ranges[i].start_at then ordered=false;break end end
 if ordered then
  local i=1
  while i<=#ranges and ranges[i].start_at<r.start_at do i=i+1 end
  table.insert(ranges,i,r);return i
 end
 ranges[#ranges+1]=r;return #ranges
end
local function edit_existing(i,which,p,d,provisional)
 local r=ranges[i]
 if not r then return end
 local a,b=r.start_at,r.end_at
 local boundary=which=='in' and p or current_end(p,d)
 local na,nb=a,b
 if which=='in' then na=boundary else nb=boundary end
 if not valid(na,nb,d) then notice('边界无效：片段至少保留 0.08 秒');return end
 if conflict(na,nb,i) then notice('与其他片段重叠，操作已拒绝');return end
 if math.abs(na-a)<0.000001 and math.abs(nb-b)<0.000001 then return end
 checkpoint()
 r.start_at=na;r.end_at=nb;selected=i
 if provisional and which=='out' then finalize_tail() end
 if which=='in' then resume() else mp.set_property_bool('pause',true) end
 sync();notice(string.format('已调整片段 | %.3f – %.3f 秒',na,nb),3)
end
local function split_here()
 if locked() then return end
 if not path() or duration()<=0 then notice('请打开有效本地视频');return end
 mp.set_property_bool('user-data/brocin_edit_mode',true)
 local d,p=duration(),position()
 local i=at(p)
 if #ranges==0 then
  if not valid(0,p,d) or not valid(p,d,d) then notice('切分点太靠近首尾帧');return end
  checkpoint()
  ranges={{start_at=0,end_at=p},{start_at=p,end_at=d}}
  selected=2
 elseif i then
  local r=ranges[i]
  if not valid(r.start_at,p,d) or not valid(p,r.end_at,d) then notice('切分点太靠近片段边界');return end
  if #ranges>=25 then notice('已达 25 段上限');return end
  checkpoint()
  local right={start_at=p,end_at=r.end_at}
  r.end_at=p
  table.insert(ranges,i+1,right)
  if mouse_selected[r] then mouse_selected[right]=true end
  selected=i+1
 else
  notice('当前播放头处于空白区，无法切分');return
 end
 finalize_tail();mp.set_property_bool('pause',true)
 sync();notice(string.format('已切分 · 共 %d 段 | 位置 %.3f 秒',#ranges,p),3)
end
local function mark(which)
 if locked() then return end
 if not path() or duration()<=0 then notice('请打开有效本地视频');return end
 mp.set_property_bool('user-data/brocin_edit_mode',true)
 local d,p=duration(),position()
 local hit=at(p)
 -- End boundaries are exclusive. At a shared boundary Q edits the right
 -- range, E edits the left range (already ending there), never overlaps.
 if which=='out' then
  for i,r in ipairs(ranges) do
   if math.abs(p-r.end_at)<0.000001 then hit=i;break end
  end
 end
 if hit then edit_existing(hit,which,p,d,false);return end
 local a,b
 if which=='in' then
  a=p;b=next_boundary(p,d)
 else
  a=0;b=current_end(p,d)
  for _,r in ipairs(ranges) do if r.end_at<=p and r.end_at>a then a=r.end_at end end
 end
 if not valid(a,b,d) then notice('空白区间不足 0.08 秒');return end
 if conflict(a,b) then notice('与已有片段重叠，未创建');return end
 if #ranges>=25 then notice('单次最多 25 个片段');return end
 checkpoint();finalize_tail()
 local r={start_at=a,end_at=b}
 selected=insert_default(r)
 if which=='in' then resume() else mp.set_property_bool('pause',true) end
 sync();notice(string.format('已创建片段 | %.3f – %.3f 秒',a,b),4)
end
local function async(args,cb)
 return mp.command_native_async({name='subprocess',playback_only=false,args=args,capture_stdout=true,capture_stderr=true},cb)
end
local function read_file(p)
 local f=io.open(p,'rb');if not f then return nil end
 local s=f:read('*a');f:close();return s
end
local function write_file(p,s)
 local f=io.open(p,'wb');if not f then return false end
 f:write(s);f:close();return true
end
local function tempo(s)
 local t={}
 while s>2.000001 do t[#t+1]='atempo=2';s=s/2 end
 while s<0.499999 do t[#t+1]='atempo=0.5';s=s*2 end
 t[#t+1]=string.format('atempo=%.6f',s);return table.concat(t,',')
end
local function num(n) return string.format('%.6f',n) end
local function make_args(src,list,speed,audio,out,fps)
 local n=#list
 local f={}
 if n>1 then
  local v,a={},{}
  for i=1,n do v[i]='[vi'..i..']';a[i]='[ai'..i..']' end
  f[#f+1]='[0:v:0]split='..n..table.concat(v)
  if audio then f[#f+1]='[0:a:0]asplit='..n..table.concat(a) end
 end
 local pads={}
 for i,r in ipairs(list) do
  local a,b=r.start_at,r.end_at
  local d=(b-a)/speed
  local vin=n>1 and ('[vi'..i..']') or '[0:v:0]'
  f[#f+1]=vin..'setpts=PTS-STARTPTS,trim=start='..num(a)..':end='..num(b)..',setpts=(PTS-STARTPTS)/'..num(speed)..',fps='..fps..',scale=trunc(iw/2)*2:trunc(ih/2)*2,setsar=1,format=yuv420p[v'..i..']'
  pads[#pads+1]='[v'..i..']'
  if audio then
   local ain=n>1 and ('[ai'..i..']') or '[0:a:0]'
   f[#f+1]=ain..'asetpts=PTS-STARTPTS,aresample=48000,aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,apad,atrim=start='..num(a)..':end='..num(b)..',asetpts=PTS-STARTPTS,'..tempo(speed)..',apad,atrim=duration='..num(d)..',asetpts=PTS-STARTPTS[a'..i..']'
   pads[#pads+1]='[a'..i..']'
  end
 end
 local vout,aout='[v1]','[a1]'
 if n>1 then
  vout='[vout]';aout='[aout]'
  f[#f+1]=table.concat(pads)..'concat=n='..n..':v=1:a='..(audio and '1' or '0')..vout..(audio and aout or '')
 end
 local last_end=0;for _,r in ipairs(list) do last_end=math.max(last_end,r.end_at) end
 local args={'ffmpeg','-hide_banner','-loglevel','error','-nostdin','-n','-t',num(last_end+0.15),'-i',src,'-filter_complex',table.concat(f,';'),'-map',vout}
 if audio then
  args[#args+1]='-map';args[#args+1]=aout
  for _,x in ipairs({'-c:a','aac','-b:a','192k'}) do args[#args+1]=x end
 else args[#args+1]='-an' end
 for _,x in ipairs({'-c:v','libx264','-preset','veryfast','-crf','18','-pix_fmt','yuv420p','-movflags','+faststart',out}) do args[#args+1]=x end
 return args
end
local function total(list,speed)
 local t=0;for _,r in ipairs(list) do t=t+(r.end_at-r.start_at)/speed end;return t
end
local function export_list(src,list,mode,speed,muted)
 if not progress.begin('正在导出') then busy=false;sync();notice('已有导出任务，请等待');return end
 local reserved={}
 local function fail(s) progress.finish(false);busy=false;sync();notice(s,7) end
 local function on_probe(ok,res,err)
  if not ok or not res or res.status~=0 then fail('无法探测源视频：'..tostring(err or res and res.stderr));return end
  local meta=u.parse_json(res.stdout or '')
  local d=meta and meta.format and tonumber(meta.format.duration)
  local audio,video=false,false
  local fps='30'
  for _,v in ipairs(meta and meta.streams or {}) do
   if v.codec_type=='audio' then audio=true elseif v.codec_type=='video' and not video then
    video=true
    local a,b=tostring(v.avg_frame_rate or ''):match('^(%d+)/(%d+)$')
    if a and b and tonumber(b)>0 and tonumber(a)/tonumber(b)>=1 and tonumber(a)/tonumber(b)<=240 then fps=a..'/'..b end
   end
  end
  if not d or not video then fail('源视频没有有效视频流');return end
  for _,r in ipairs(list) do
   if not valid(r.start_at,r.end_at,d+0.12) or math.min(d,r.end_at)-r.start_at<0.079 then fail('片段超出源文件时长');return end
   r.end_at=math.min(d,r.end_at)
  end
  audio=audio and not muted
   local jobs={}
   if mode=='separate' then
    for i,r in ipairs(list) do
     local cut=r.start_at>0.001 or r.end_at<d-0.07
     local out=export_names.unique(src,export_names.label(mode,#list,i,speed,muted,cut),reserved)
     if not out then fail('无法生成唯一文件名');return end
     jobs[#jobs+1]={list={r},out=out}
    end
   else
    local out=export_names.unique(src,export_names.label(mode,#list,1,speed,muted,true),reserved)
    if not out then fail('无法生成唯一文件名');return end
    jobs[1]={list=list,out=out}
   end
  local completed,completed_duration=0,0
  local expected_total=total(list,speed)
  local function run(i)
   if i>#jobs then
    progress.finish(true);busy=false;sync()
    notice('多段裁剪完成：成功导出 '..completed..' 个 MP4，原视频未修改',7)
    msg.info('BROCIN_MULTI COMPLETE mode='..mode..' count='..completed);return
   end
   local j=jobs[i]
   notice(string.format('正在导出 %d/%d',i,#jobs),3)
   local started=progress.encode(make_args(src,j.list,speed,audio,j.out,fps),total(j.list,speed),i,#jobs,completed_duration,expected_total,function(ok2,r2,e2)
    if not ok2 or not r2 or r2.status~=0 then
     msg.error('BROCIN_MULTI FFMPEG_ERROR '..tostring(e2 or r2 and r2.stderr));fail('导出失败，已完成 '..completed..' 个；原文件未修改');return
    end
    local p=async({'ffprobe','-v','error','-show_entries','format=duration','-of','default=noprint_wrappers=1:nokey=1',j.out},function(ok3,r3,e3)
     local actual=ok3 and r3 and r3.status==0 and tonumber(r3.stdout)
     local expected=total(j.list,speed)
     if not actual or math.abs(actual-expected)>math.max(0.18,0.06*#j.list) then
      fail('导出时长校验失败，输出保留供检查');return
     end
     completed=completed+1;completed_duration=completed_duration+expected
     msg.info(string.format('BROCIN_MULTI VERIFIED index=%d expected=%.4f actual=%.4f path=%s',i,expected,actual,j.out))
     mp.commandv('script-message-to','brocin_precision_clip','set_last_output',j.out)
     run(i+1)
    end)
    if not p then fail('无法启动时长校验') end
   end)
   if not started then fail('无法启动编码器') end
  end
  run(1)
 end
 local started=async({'ffprobe','-v','error','-show_entries','format=duration:stream=codec_type,avg_frame_rate','-of','json',src},on_probe)
 if not started then fail('无法启动视频探测') end
end
local function choose()
 if locked() then return end
 local src=path()
 if not src then notice('请先打开本地视频');return end
 finalize_tail();sync()
 local list={}
 for _,r in ipairs(ranges) do list[#list+1]={start_at=r.start_at,end_at=r.end_at} end
 if pending_start~=nil then notice('还有未完成片段，请按 E 确认或 Esc 取消');return end
 if #list==0 then notice('请先用 Q/E 创建片段');return end
 local d=mp.get_property_number('duration',0)
 local speed=math.max(0.25,math.min(4,mp.get_property_number('speed',1)))
 local muted=mp.get_property_bool('mute',false)
 local token=os.time()..'_'..math.random(100000,999999)
 local input=u.join_path(root,'multi_clip_in_'..token..'.json')
 local output=u.join_path(root,'multi_clip_out_'..token..'.json')
 if not write_file(input,u.format_json({ranges=list,duration=d,speed=speed,muted=muted,source=src})) then notice('无法创建片段清单');return end
 busy=true;sync()
 local started=async({'powershell.exe','-NoProfile','-STA','-ExecutionPolicy','Bypass','-File',picker,'-InputPath',input,'-ResultPath',output},function(ok,res,err)
  local raw=read_file(output);os.remove(input);os.remove(output)
  if not ok or not res or res.status~=0 then busy=false;sync();msg.error('BROCIN_MULTI PICKER_ERROR '..tostring(err or res and res.stderr));notice('片段管理窗口启动失败');return end
  if not raw then busy=false;sync();notice('已取消，保留原片段');return end
  local response=u.parse_json(raw)
  if not response or type(response.ranges)~='table' or #response.ranges>25 then busy=false;sync();notice('片段列表无效');return end
  if path()~=src then busy=false;sync();notice('视频已切换，取消本次操作');return end
  local result={}
  for _,r in ipairs(response.ranges) do
   if type(r)~='table' or not valid(r.start_at,r.end_at,d) then busy=false;sync();notice('片段范围无效');return end
   result[#result+1]={start_at=r.start_at,end_at=r.end_at}
  end
  local different=#result~=#ranges
  if not different then
   for i,v in ipairs(result) do
    if v.start_at~=ranges[i].start_at or v.end_at~=ranges[i].end_at then different=true;break end
   end
  end
  -- Validate even picker-returned ranges before accepting the list.
  for i,a in ipairs(result) do
   for j=i+1,#result do
    local b=result[j]
    if a.start_at<b.end_at-0.000001 and b.start_at<a.end_at-0.000001 then busy=false;sync();notice('片段重叠，未保存');return end
   end
  end
  if different then checkpoint() end
  local keep={}
  for _,newr in ipairs(result) do for oldr in pairs(mouse_selected) do if math.abs(newr.start_at-oldr.start_at)<0.000001 and math.abs(newr.end_at-oldr.end_at)<0.000001 then keep[newr]=true end end end
  ranges=result;finalize_tail();selected=nil;mouse_selected=keep
  if response.mode=='save' or #result==0 then busy=false;sync();notice('片段列表已更新');return end
  if response.mode~='separate' and response.mode~='join' then busy=false;sync();notice('无效导出方式');return end
  local export_ranges={}
  local any=next(mouse_selected)~=nil
  for _,r in ipairs(result) do
   if not any or mouse_selected[r] then export_ranges[#export_ranges+1]={start_at=r.start_at,end_at=r.end_at} end
  end
  local mode=#export_ranges==1 and 'separate' or response.mode
  sync();export_list(src,export_ranges,mode,speed,muted)
 end)
 if not started then os.remove(input);busy=false;sync();notice('无法启动片段管理窗口') end
end
local function export_current(mode)
 if locked() then return end
 local src=path();if not src or duration()<=0 then notice('请打开有效本地视频');return end
 local list={}
 local explicit=0
 for _,r in ipairs(ranges) do if mouse_selected[r] then explicit=explicit+1 end end
 if #ranges==0 then
  list[1]={start_at=0,end_at=duration()}
 else
  for _,r in ipairs(ranges) do
   if explicit==0 or mouse_selected[r] then list[#list+1]={start_at=r.start_at,end_at=r.end_at} end
  end
 end
 if #list==1 then mode='separate' end
 msg.info(string.format('BROCIN_MULTI EXPORT_SCOPE mode=%s explicit=%d count=%d',mode,explicit,#list))
 finalize_tail();busy=true;sync()
 export_list(src,list,mode,math.max(0.25,math.min(4,mp.get_property_number('speed',1))),mp.get_property_bool('mute',false))
end
mp.register_script_message('mark_in',function()mark('in')end)
mp.register_script_message('mark_out',function()mark('out')end)
mp.register_script_message('select_at',function(t)select_at(t,false)end)
mp.register_script_message('click_at',click_at)
mp.register_script_message('split',split_here)
mp.register_script_message('export',function() export_current('separate') end)
mp.register_script_message('export_join',function() export_current('join') end)
mp.register_script_message('choose',choose)
mp.register_script_message('deselect',cancel_selection)
mp.register_script_message('delete_selected',delete_selected)
mp.register_script_message('clear',function()
 if not locked() and #ranges>0 then checkpoint();ranges={};finalize_tail();deselect();sync();notice('已清空片段') end
end)
mp.register_script_message('undo',function()history(false)end)
mp.register_script_message('redo',function()history(true)end)
mp.add_forced_key_binding('BS','brocin-multi-backspace',delete_selected)
mp.add_forced_key_binding('DEL','brocin-multi-delete',delete_selected)
mp.add_forced_key_binding('Ctrl+z','brocin-multi-undo',function()history(false)end)
mp.add_forced_key_binding('Ctrl+x','brocin-multi-redo',function()history(true)end)
-- Keep normal Escape handling when no edit target exists.
mp.observe_property('user-data/brocin_multi_mouse_count','number',function(_,n)
 if (n and n>0) or selected then mp.add_forced_key_binding('ESC','brocin-multi-escape',cancel_selection)
 else mp.remove_key_binding('brocin-multi-escape') end
end)
mp.observe_property('user-data/brocin_multi_selected','number',function(_,n)
 if (n and n>0) or next(mouse_selected) then mp.add_forced_key_binding('ESC','brocin-multi-escape',cancel_selection)
 else mp.remove_key_binding('brocin-multi-escape') end
end)
mp.register_event('seek',function()seek_pending=true end)
mp.register_event('playback-restart',function()
 if seek_pending then
  seek_pending=false
  if mp.get_property_bool('pause',false) and not busy then select_at(position(),true) end
 end
end)
mp.register_event('file-loaded',function()
 local p=path()
 if p~=source then ranges={};finalize_tail();deselect();undo_stack={};redo_stack={};seek_pending=false;last_position=nil;source=p end
 mp.set_property('user-data/brocin_scrub_intent','')
 sync()
end)
mp.observe_property('pause','bool',function(_,paused)
 if paused==false then mp.set_property_bool('user-data/brocin_precise_position',false);mp.set_property('user-data/brocin_scrub_intent','') end
end)
mp.observe_property('time-pos','number',function(_,t)
 if not t then last_position=nil;return end
 local moved=last_position==nil or math.abs(t-last_position)>0.000001
 last_position=t
 if moved and not busy and mp.get_property_bool('pause',false) and mp.get_property_bool('user-data/brocin_precise_position',false) then
  select_at(t,true)
 end
end)
-- BROCIN play/edit mode
mp.register_event('file-loaded',function()
 mp.set_property_bool('user-data/brocin_precise_position',false)
 mp.set_property_bool('user-data/brocin_edit_mode',false)
end)
sync()
mp.add_timeout(0.4,sync)
