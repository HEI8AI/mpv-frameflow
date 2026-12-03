local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
-- BROCIN speed button: click cycles preview/export speed.
-- mpv's native "speed" property is also used by BROCIN precision MP4 export.
local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')

local rates = {1.0, 1.25, 1.5, 2.0, 3.0, 4.0, 0.5, 0.75}
local function fmt(v) return string.format('%.2f', v):gsub('0+$',''):gsub('%.$','') end
local function draw()
    local speed = mp.get_property_number('speed', 1) or 1
    local text = '播放及导出倍速：'..fmt(speed)..'×。点击切换；旁边滑杆可细调'
    mp.commandv('script-message-to','uosc','set-button','brocin_speed',
        utils.format_json({
            icon='speed',
            tooltip=text,
            command='script-message-to brocin_speed_control cycle',
            hide=false,
        }))
end
local last_click=nil
-- BROCIN double-click reset
local function cycle()
    local now=mp.get_time()
    if last_click and now-last_click<=0.35 then
        last_click=nil
        mp.set_property_number('speed',1)
        draw()
        return
    end
    last_click=now
    local current = mp.get_property_number('speed', 1) or 1
    local closest,dist=1,math.huge
    for i,v in ipairs(rates) do
        local d=math.abs(v-current)
        if d<dist then dist,closest=d,i end
    end
    local next_value = rates[(closest % #rates)+1]
    mp.set_property_number('speed', next_value)
    local shown=fmt(next_value)..'×'
    frameflow_notice('播放及导出倍速  '..shown,2.2)
    msg.info('BROCIN_SPEED_SET='..shown)
    draw()
end
mp.register_script_message('cycle', cycle)
mp.register_script_message('reset', function()
    mp.set_property_number('speed',1)
    draw()
end)
mp.observe_property('speed','number', function() draw() end)
mp.add_timeout(0.2,draw)
