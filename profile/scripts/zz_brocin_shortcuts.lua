local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
-- BROCIN keyboard shortcuts and two-mode Q/E state.
local mp = require('mp')
local msg = require('mp.msg')
local speed_mode = false
local mode_property = 'user-data/brocin-shortcut-speed-mode'
local MIN_SPEED, MAX_SPEED = 0.3, 4.0
local function current_speed() return mp.get_property_number('speed', 1) or 1 end
local function show(text, seconds)
    frameflow_notice(text, seconds or 1.6)
    msg.info('BROCIN_SHORTCUT ' .. text)
end
local function set_mode(value)
    speed_mode = value
    mp.set_property_bool(mode_property, value)
    if speed_mode then
        show(string.format('变速模式  %.2f× | A 减速 · D 加速 · S 退出', current_speed()), 2.6)
    else
        show('剪辑快捷键 | Q 起点 · W 切分 · E 终点', 2.6)
    end
    msg.info('BROCIN_SHORTCUT MODE=' .. (speed_mode and 'SPEED' or 'MARK'))
end
local function adjust_speed(step)
    local old = current_speed()
    -- Exactly +/- 0.1 from current speed, including slider rates like 1.25x.
    local new_speed = math.max(MIN_SPEED, math.min(MAX_SPEED, math.floor((old + step) * 1000 + 0.5) / 1000))
    if math.abs(new_speed - old) < 0.0001 then
        show('倍速范围：0.3×–4.0×')
        return
    end
    mp.set_property_number('speed', new_speed)
    show(string.format('变速 %.2f× (%s0.1×)', new_speed, step > 0 and '+' or '-'), 1.3)
    msg.info(string.format('BROCIN_SHORTCUT SPEED old=%.3f new=%.3f', old, new_speed))
end
local function mark(key)
    mp.commandv('script-message-to','brocin_precision_clip',key=='q' and 'mark_in' or 'mark_out')
end
local function toggle_mute()
    local state = not mp.get_property_bool('mute', false)
    mp.set_property_bool('mute', state)
    show(state and '已静音 | 导出不保留声音' or '已取消静音', 1.5)
    msg.info('BROCIN_SHORTCUT MUTE=' .. tostring(state))
end
local function export()
    mp.commandv('script-message-to', 'brocin_precision_clip', 'export')
    msg.info('BROCIN_SHORTCUT EXPORT_REQUEST')
end
local function step_frame(direction)
    mp.set_property_bool('user-data/brocin_edit_mode',true)
    mp.set_property('user-data/brocin_scrub_intent','')
    mp.set_property_bool('pause',true)
    mp.set_property_bool('user-data/brocin_precise_position',true)
    mp.commandv(direction > 0 and 'frame-step' or 'frame-back-step')
    msg.info('BROCIN_SHORTCUT FRAME=' .. (direction > 0 and 'FORWARD' or 'BACKWARD'))
end
-- BROCIN play/edit mode: the on-screen play button and Space share the same logic.
local function toggle_playback()
    mp.commandv('script-message-to','brocin_player_controls','click')
end
mp.add_forced_key_binding('SPACE', 'brocin-hotkey-space-play', toggle_playback)
mp.add_forced_key_binding('Ctrl+SPACE','brocin-edit-mode-toggle',function()
    local edit=not mp.get_property_bool('user-data/brocin_edit_mode',false)
    mp.set_property_bool('user-data/brocin_edit_mode',edit)
    if edit then mp.set_property_bool('pause',true) end
    show(edit and '剪辑模式 | 定位后暂停' or '播放模式 | 定位后恢复播放',2)
end)
mp.add_forced_key_binding('s','brocin-hotkey-s-mode',function()set_mode(not speed_mode)end)
mp.add_forced_key_binding('w','brocin-hotkey-w-split',function()mp.commandv('script-message-to','brocin_multi_clip','split')end)
mp.add_forced_key_binding('q','brocin-hotkey-q',function()mark('q')end)
mp.add_forced_key_binding('e','brocin-hotkey-e',function()mark('e')end)
mp.add_forced_key_binding('r','brocin-hotkey-r-mute',toggle_mute)
mp.add_forced_key_binding('1','brocin-hotkey-1-join',function()mp.commandv('script-message-to','brocin_multi_clip','export_join')end)
mp.add_forced_key_binding('2','brocin-hotkey-2-export',export)
local function direction_key(delta,frame_direction)
    if speed_mode then adjust_speed(delta) else step_frame(frame_direction) end
end
mp.add_forced_key_binding('a','brocin-hotkey-a',function()direction_key(-0.1,1)end,{repeatable=true})
mp.add_forced_key_binding('d','brocin-hotkey-d',function()direction_key(0.1,-1)end,{repeatable=true})
for _,k in ipairs({'KP4','KP_LEFT'}) do
    mp.add_forced_key_binding(k,'brocin-hotkey-'..k,function()direction_key(-0.1,-1)end,{repeatable=true})
end
for _,k in ipairs({'KP6','KP_RIGHT'}) do
    mp.add_forced_key_binding(k,'brocin-hotkey-'..k,function()direction_key(0.1,1)end,{repeatable=true})
end
mp.register_script_message('shortcut_status', function()
    msg.info(string.format('BROCIN_SHORTCUT STATUS mode=%s speed=%.3f mute=%s', speed_mode and 'SPEED' or 'MARK', current_speed(), tostring(mp.get_property_bool('mute', false))))
end)
mp.register_event('file-loaded', function()
    -- Changing files resets just shortcut mode; selected speed remains unchanged.
    set_mode(false)
end)
mp.set_property_bool(mode_property, false)
msg.info('BROCIN_SHORTCUT INSTALLED keys=Q,W,E,S,A,D,R,1,2,KP4,KP6')
