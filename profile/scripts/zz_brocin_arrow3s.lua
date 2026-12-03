local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
-- BROCIN main arrow keys: exact 3-second seeking independent of normal input.conf bindings.
local mp = require('mp')
local msg = require('mp.msg')
local function jump(seconds)
    if not mp.get_property('path') then return end
    -- BROCIN play/edit mode
    mp.set_property('user-data/brocin_scrub_intent','')
    if mp.get_property_bool('user-data/brocin_edit_mode',false) then mp.set_property_bool('pause',true) end
    mp.set_property_bool('user-data/brocin_precise_position',mp.get_property_bool('pause',false))
    local before = mp.get_property_number('time-pos', 0) or 0
    mp.commandv('seek', tostring(seconds), 'relative+exact')
    frameflow_notice(seconds > 0 and '↓ +3s' or '↑ -3s', 0.9)
    msg.info(string.format('BROCIN_ARROW_REAL key=%s before=%.4f seek=%d', seconds > 0 and 'DOWN' or 'UP', before, seconds))
end
mp.add_forced_key_binding('UP', 'brocin-arrow-3s-up', function() jump(-3) end, {repeatable = true})
mp.add_forced_key_binding('DOWN', 'brocin-arrow-3s-down', function() jump(3) end, {repeatable = true})
local function frame(direction)
    if not mp.get_property('path') then return end
    mp.set_property_bool('user-data/brocin_edit_mode',true)
    mp.set_property('user-data/brocin_scrub_intent','')
    mp.set_property_bool('pause',true)
    mp.set_property_bool('user-data/brocin_precise_position',true)
    mp.commandv(direction>0 and 'frame-step' or 'frame-back-step')
end
mp.add_forced_key_binding('LEFT','brocin-arrow-frame-left',function() frame(-1) end,{repeatable=true})
mp.add_forced_key_binding('RIGHT','brocin-arrow-frame-right',function() frame(1) end,{repeatable=true})
msg.info('BROCIN_ARROW_REAL forced arrows registered')
