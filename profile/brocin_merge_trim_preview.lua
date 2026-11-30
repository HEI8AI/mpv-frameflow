-- BROCIN merge-only range editor. Loaded explicitly by an isolated mpv preview.
local mp=require('mp')
local utils=require('mp.utils')
local msg=require('mp.msg')
local result=os.getenv('BROCIN_MERGE_TRIM_RESULT')
local saved_start=tonumber(os.getenv('BROCIN_MERGE_TRIM_START'))
local saved_end=tonumber(os.getenv('BROCIN_MERGE_TRIM_END'))
local duration,start_at,end_at=0,0,0
local ready=false
local overlay=mp.create_osd_overlay('ass-events')
overlay.res_x=1280
overlay.res_y=720
local function fmt(t)
    t=math.max(0,tonumber(t) or 0)
    return string.format('%02d:%06.3f',math.floor(t/60),t%60)
end
local function update()
    if not ready then return end
    local now=mp.get_property_number('time-pos',0) or 0
    local x1,x2=20,1260
    local left=x1+(x2-x1)*start_at/duration
    local right=x1+(x2-x1)*end_at/duration
    local current=x1+(x2-x1)*math.min(duration,math.max(0,now))/duration
    local text=string.format('{\\an7\\pos(20,16)\\fs25\\bord2\\shad1}合并器 · 单段裁剪  |  Q 起点  E 终点  Enter 确认  Esc 取消  R 整段\\N{\\fs22}起点 %s  |  终点 %s  |  保留 %.3f 秒  |  当前 %s',fmt(start_at),fmt(end_at),end_at-start_at,fmt(now))
    local function rect(a,b,y,h,color)
        return string.format('{\\an7\\pos(0,0)\\bord0\\shad0\\1c&H%s&\\p1}m %.2f %d l %.2f %d %.2f %d %.2f %d{\\p0}',color,a,y,b,y,b,y+h,a,y+h)
    end
    overlay.data=text..'\n'..rect(x1,x2,86,8,'555555')..'\n'..rect(left,right,86,8,'F0A03E')..'\n'..rect(current-1,current+1,83,14,'FFFFFF')
    overlay:update()
end
local function notice(t) mp.osd_message(t,1.8) end
local function mark(is_start)
    if not ready then return end
    local now=math.max(0,math.min(duration,mp.get_property_number('time-pos',0) or 0))
    if is_start then
        if duration-now<0.08 then notice('起点距离视频结尾太近');return end
        start_at=now;end_at=duration
    else
        if now-start_at<0.08 then notice('终点必须晚于起点');return end
        end_at=now
    end
    update()
end
local function save()
    if not ready or not result or result=='' then return end
    if end_at-start_at<0.08 then notice('保留区间至少 0.08 秒');return end
    local f,err=io.open(result,'wb')
    if not f then notice('保存范围失败');msg.error(tostring(err));return end
    f:write(utils.format_json({start_at=start_at,end_at=end_at}));f:close()
    msg.info(string.format('BROCIN_TRIM SAVED start=%.6f end=%.6f',start_at,end_at))
    mp.commandv('quit','0')
end
mp.add_forced_key_binding('q','trim-start',function()mark(true)end)
mp.add_forced_key_binding('e','trim-end',function()mark(false)end)
mp.add_forced_key_binding('ENTER','trim-save',save)
mp.add_forced_key_binding('KP_ENTER','trim-save-kp',save)
mp.add_forced_key_binding('ESC','trim-cancel',function()mp.commandv('quit','0')end)
mp.add_forced_key_binding('r','trim-reset',function()if ready then start_at=0;end_at=duration;update()end end)
mp.add_forced_key_binding('LEFT','trim-left',function()mp.commandv('frame-back-step')end,{repeatable=true})
mp.add_forced_key_binding('RIGHT','trim-right',function()mp.commandv('frame-step')end,{repeatable=true})
mp.add_forced_key_binding('UP','trim-up',function()mp.commandv('seek','-3','relative+exact')end,{repeatable=true})
mp.add_forced_key_binding('DOWN','trim-down',function()mp.commandv('seek','3','relative+exact')end,{repeatable=true})
mp.add_forced_key_binding('a','trim-a',function()mp.commandv('frame-step')end,{repeatable=true})
mp.add_forced_key_binding('d','trim-d',function()mp.commandv('frame-back-step')end,{repeatable=true})
mp.register_event('file-loaded',function()
    duration=mp.get_property_number('duration',0) or 0
    if duration<=0 then notice('无法读取视频时长');return end
    start_at=math.max(0,math.min(saved_start or 0,math.max(0,duration-0.08)))
    end_at=math.min(duration,math.max(start_at+0.08,saved_end or duration))
    ready=true
    mp.set_property_bool('pause',true)
    if start_at>0 then mp.commandv('seek',tostring(start_at),'absolute+exact') end
    update()
end)
mp.observe_property('time-pos','number',update)
