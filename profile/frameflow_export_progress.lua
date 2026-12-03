-- FrameFlow: real FFmpeg progress shared by each export workflow.
local mp=require('mp')
local u=require('mp.utils')
local M={}
local state,timer,progress_file=nil,nil,nil
local prop='user-data/frameflow_export'
local function publish()
 if state then mp.set_property_native(prop,state) end
end
function M.busy()
 local s=mp.get_property_native(prop,{})
 return type(s)=='table' and s.active==true
end
function M.begin(title)
 if M.busy() then return false end
 state={active=true,stage='prepare',title=title,progress=0,index=0,count=0,elapsed=0,eta=-1,start=mp.get_time(),owner=mp.get_script_name()}
 publish()
 return true
end
local function stop_poll()
 if timer then timer:kill();timer=nil end
 if progress_file then os.remove(progress_file);progress_file=nil end
end
function M.finish(ok)
 stop_poll()
 if not state then return end
 state.active=false;state.stage=ok and 'done' or 'error'
 if ok then state.progress=1 end
 state.elapsed=mp.get_time()-state.start
 state.eta=0;state.finished=mp.get_time();publish();state=nil
end
function M.encode(args,expected,index,count,completed,total,cb)
 if not state then return nil end
 stop_poll()
 expected=math.max(.001,expected or 0)
 total=math.max(expected,total or expected)
 completed=completed or 0
 state.index=index or 1;state.count=count or 1
 state.stage='encode';state.progress=completed/total;state.eta=-1
 local encoded_start=mp.get_time()
 local base=os.getenv('TEMP') or os.getenv('TMP') or mp.command_native({'expand-path','~~/'})
 progress_file=u.join_path(base,'frameflow-progress-'..mp.get_script_name()..'-'..tostring(os.time())..'-'..tostring(math.floor(mp.get_time()*1000000))..'.txt')
 local progress_path=progress_file
 local command={args[1],'-progress',progress_path,'-stats_period','0.25','-nostats'}
 for i=2,#args do command[#command+1]=args[i] end
 local function poll()
  if not state then return end
  local f=io.open(progress_path,'rb')
  local value=nil
  if f then
   local size=f:seek('end') or 0
   f:seek('set',math.max(0,size-8192))
   local data=f:read('*a') or '';f:close()
   for v in data:gmatch('out_time_us=([%-%d]+)') do value=tonumber(v) end
  end
  local elapsed=mp.get_time()-state.start
  state.elapsed=elapsed
  if value then
   local seconds=math.max(0,math.min(expected,value/1000000))
   state.progress=math.max(state.progress,math.min(.995,(completed+seconds)/total))
   if seconds>.05 then
    local rate=seconds/math.max(.01,mp.get_time()-encoded_start)
    state.eta=math.max(0,(total-completed-seconds)/math.max(.001,rate))
   end
  end
  publish()
 end
 publish()
 timer=mp.add_periodic_timer(.25,poll)
 local id=mp.command_native_async({name='subprocess',playback_only=false,args=command,capture_stdout=true,capture_stderr=true},function(ok,result,err)
  poll();stop_poll()
  if state and ok and result and result.status==0 then
   state.stage='verify';state.progress=math.min(.995,(completed+expected)/total);state.eta=-1;publish()
  end
  cb(ok,result,err)
 end)
 if not id then stop_poll() end
 return id
end
mp.register_event('shutdown',stop_poll)
return M