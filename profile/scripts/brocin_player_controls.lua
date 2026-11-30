local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')
local ended = false

local function is_finished()
    if ended or mp.get_property_bool('eof-reached', false) then return true end
    local duration = mp.get_property_number('duration', 0)
    local pos = mp.get_property_number('time-pos', -1)
    return duration > 0 and pos >= duration - 0.04 and mp.get_property_bool('pause', false)
end

local function click()
    if not mp.get_property('path') then return end
    -- BROCIN play/edit mode: explicitly playing always leaves precision edit mode.
    if is_finished() then
        mp.set_property_bool('user-data/brocin_edit_mode',false)
        ended = false
        mp.commandv('seek', '0', 'absolute+exact')
        mp.set_property_bool('pause', false)
        mp.add_timeout(0.08, function()
            if mp.get_property('path') then mp.set_property_bool('pause', false) end
        end)
        msg.info('BROCIN_PLAYER_RESTART_FROM_END')
    else
        local will_pause = not mp.get_property_bool('pause',false)
        mp.set_property_bool('user-data/brocin_edit_mode',will_pause)
        mp.set_property_bool('pause',will_pause)
        msg.info('BROCIN_PLAYER_TOGGLE_PAUSE')
    end
end

local function register_button()
    local file = mp.get_property('path')
    local paused = mp.get_property_bool('pause', false)
    local finished = is_finished()
    local icon = finished and 'replay' or (paused and 'play_arrow' or 'pause')
    local title = finished and '重新播放' or (paused and '播放' or '暂停')
    local payload = utils.format_json({
        icon = icon,
        tooltip = title,
        command = 'script-message-to brocin_player_controls click'
    })
    mp.commandv('script-message-to', 'uosc', 'set-button', 'brocin_play', payload)
end

mp.register_script_message('click', click)
mp.register_script_message('probe', function()
    msg.info(string.format('BROCIN_PLAYER_PROBE eof=%s pause=%s time=%s duration=%s ended=%s',
        tostring(mp.get_property_native('eof-reached')), tostring(mp.get_property_native('pause')),
        tostring(mp.get_property_native('time-pos')), tostring(mp.get_property_native('duration')), tostring(ended)))
end)
mp.observe_property('pause', 'bool', function() register_button() end)
mp.observe_property('eof-reached', 'bool', function(_, value)
    if value then ended = true end
    register_button()
end)
mp.observe_property('time-pos', 'number', function(_, value)
    if ended and value and value < (mp.get_property_number('duration', 0) - 0.15) then
        ended = false
        register_button()
    end
end)
mp.register_event('file-loaded', function()
    ended = false
    mp.add_timeout(0.20, register_button)
end)
mp.register_event('end-file', function(event)
    if event and event.reason == 'eof' then
        ended = true
        register_button()
    end
end)
mp.add_timeout(0.50, register_button)