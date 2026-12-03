local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')
local ended = false
local replaying = false

local function is_finished()
    if replaying then return false end
    -- mpv's EOF flag is authoritative. A manually paused last frame is not EOF.
    return mp.get_property_bool('eof-reached', false) or ended
end

local function clear_position_intent()
    mp.set_property_bool('user-data/brocin_precise_position',false)
    mp.set_property('user-data/brocin_scrub_intent','')
end

local function click()
    if not mp.get_property('path') then return end
    if is_finished() then
        replaying = true
        ended = false
        mp.set_property_bool('user-data/brocin_edit_mode',false)
        clear_position_intent()
        mp.commandv('seek','0','absolute+exact')
        mp.set_property_bool('pause',false)
        -- Never unpause again from a delayed callback: a second click may pause.
        msg.info('BROCIN_PLAYER_RESTART_FROM_END')
    else
        local will_pause = not mp.get_property_bool('pause',false)
        mp.set_property_bool('user-data/brocin_edit_mode',will_pause)
        if not will_pause then clear_position_intent() end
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
    if value and not replaying then ended = true
    elseif value == false then ended = false; replaying = false end
    register_button()
end)
mp.register_event('seek', function()
    ended = false
end)
mp.register_event('playback-restart', function()
    if not mp.get_property_bool('eof-reached',false) then
        ended = false
        replaying = false
        register_button()
    end
end)
mp.register_event('start-file', function()
    ended = false
    replaying = false
end)
mp.register_event('file-loaded', function()
    ended = false
    replaying = false
    mp.add_timeout(0.20, register_button)
end)
mp.register_event('end-file', function(event)
    if event and event.reason == 'eof' then
        if not replaying then ended = true end
    else
        ended = false
        replaying = false
    end
    register_button()
end)
mp.add_timeout(0.50, register_button)