local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
local progress=dofile(require('mp').command_native({'expand-path','~~/frameflow_export_progress.lua'}))
local export_names = dofile(require('mp').command_native({'expand-path','~~/brocin_export_names.lua'}))
-- BROCIN direct precision clipping controls for mpv/uosc.
-- No original media files are modified.
local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')

local mark_in, mark_out = nil, nil
local running, last_output = false, nil
local last_source = nil

local function format_time(s)
    s = math.max(0, tonumber(s) or 0)
    local minutes = math.floor(s / 60)
    return string.format('%02d:%05.2f', minutes, s - minutes * 60)
end

local function notify(message, seconds)
    frameflow_notice(message, seconds or 3.5)
    msg.info('BROCIN_CLIP: ' .. message)
end

local function set_button(name, icon, tooltip, command, hidden)
    local cfg = utils.format_json({
        icon = icon,
        tooltip = tooltip,
        command = command,
        hide = hidden == true,
    })
    mp.commandv('script-message-to', 'uosc', 'set-button', name, cfg)
end

local function update_buttons()
    local is_file = mp.get_property('path') ~= nil
    local speed = mp.get_property_number('speed', 1) or 1
    set_button('brocin_in', 'first_page',
        mark_in and ('起点 ' .. format_time(mark_in)) or '设置剪辑起点',
        'script-message-to brocin_precision_clip mark_in', false)
    set_button('brocin_out', 'last_page',
        mark_out and ('终点 ' .. format_time(mark_out)) or '设置剪辑终点',
        'script-message-to brocin_precision_clip mark_out', false)
    local muted = mp.get_property_bool('mute', false)
    local summary
    local multi_count=mp.get_property_number('user-data/brocin_multi_count',0)
    local multi_selected=mp.get_property_number('user-data/brocin_multi_mouse_count',0)
    local multi_pending=mp.get_property_number('user-data/brocin_multi_pending',-1)
    if multi_pending>=0 then
        summary='起点 '..format_time(multi_pending)..'；按 E 确认片段'
    elseif multi_selected>0 then
        summary='选中 '..multi_selected..' 段；1 合并 / 2 逐段'
    elseif multi_count>0 then
        summary='全部 '..multi_count..' 段；1 合并 / 2 逐段'
    elseif mark_in and mark_out then
        summary = '截取 ' .. format_time(mark_in) .. ' → ' .. format_time(mark_out)
    elseif not mark_in and not mark_out and muted and math.abs(speed - 1) <= 0.001 then
        summary = '整片静音：无需标记起点和终点'
    elseif not mark_in and not mark_out and math.abs(speed - 1) > 0.001 then
        summary = muted and '整片变速静音：无需标记起点和终点' or '整片变速：无需标记起点和终点'
    elseif mark_in or mark_out then
        summary = '仅设置了一个标记，请补齐起点和终点'
    else
        summary = '未切割：整片导出'
    end
    if muted then summary = summary .. '；静音导出' end
    set_button('brocin_export', running and 'hourglass_top' or 'save_alt',
        running and '正在真实编码导出...' or ('导出MP4（' .. string.format('%.2f×', speed) .. '）：' .. summary),
        'script-message-to brocin_precision_clip export', false)
    set_button('brocin_result', 'folder_open', '定位最近导出的MP4文件',
        'script-message-to brocin_precision_clip reveal', false)
end

local function media_path()
    local path = mp.get_property('path')
    if type(path) ~= 'string' or path == '' or path:match('^%a[%w+.-]*://') then return nil end
    local info = utils.file_info(path)
    if not info or not info.is_file then return nil end
    return path
end

local function publish_selection()
    -- uosc's timeline reads these public values to tint the exact selected interval.
    mp.set_property_number('user-data/brocin_clip_start', mark_in or -1)
    mp.set_property_number('user-data/brocin_clip_end', mark_out or -1)
    mp.commandv('script-binding', 'uosc/flash-timeline')
end

local function mark(which)
    if mp.get_property_bool('user-data/brocin_multi_active',false) then
        mp.commandv('script-message-to','brocin_multi_clip',which=='in' and 'mark_in' or 'mark_out')
        return
    end
    if running or progress.busy() or mp.get_property_bool('user-data/brocin_multi_busy',false) then notify('已有导出或片段管理任务在运行') return end
    if not media_path() then notify('请先打开本地视频') return end
    local duration = mp.get_property_number('duration', 0) or 0
    if duration <= 0 then notify('视频总时长未知，暂不能标记剪辑范围', 5) return end
    local pos = math.max(0, math.min(duration, mp.get_property_number('time-pos', 0) or 0))
    if which == 'in' then
        if duration - pos < 0.08 then
            notify('起点已到视频末尾，请向前移动再标记', 4)
            return
        end
        mark_in = pos
        mark_out = duration  -- Includes the final video frame during export.
        notify('起点 ' .. format_time(mark_in) .. '；终点已自动设为尾帧 ' .. format_time(mark_out), 4)
    else
        if mark_in and pos <= mark_in + 0.08 then
            notify('终点必须晚于起点至少0.08秒，请向后移动', 4)
            return
        end
        mark_out = pos
        notify('终点已改为：' .. format_time(mark_out), 2.5)
    end
    publish_selection()
    update_buttons()
end

local function current_speed()
    local speed = mp.get_property_number('speed', 1) or 1
    return math.max(0.25, math.min(4, speed))
end

local function atempo(speed)
    local parts = {}
    while speed > 2.000001 do
        parts[#parts+1] = 'atempo=2.0'
        speed = speed / 2
    end
    while speed < 0.499999 do
        parts[#parts+1] = 'atempo=0.5'
        speed = speed * 2
    end
    parts[#parts+1] = string.format('atempo=%.6f', speed)
    return table.concat(parts, ',')
end

local function unique_output(path, start_ms, end_ms, speed, muted)
    local duration=mp.get_property_number('duration',0)
    local cut=start_ms>1 or end_ms<duration*1000-70
    return export_names.unique(path,export_names.label('separate',1,1,speed,muted,cut))
end

local function reveal()
    if not last_output or not utils.file_info(last_output) then
        notify('尚无有效导出文件')
        return
    end
    mp.command_native_async({
        name = 'subprocess',
        playback_only = false,
        args = {'explorer.exe', '/select,', last_output},
    }, function(success, result, error)
        if not success then msg.warn('BROCIN_CLIP explorer failed ' .. tostring(error)) end
    end)
end

local function export_clip()
    if running or progress.busy() or mp.get_property_bool('user-data/brocin_multi_busy',false) then notify('已有导出或片段管理任务在运行') return end
    if mp.get_property_bool('user-data/brocin_multi_active',false) then
        mp.commandv('script-message-to','brocin_multi_clip','export')
        return
    end
    local src = media_path()
    if not src then notify('请选择本地视频，在线流不能直接导出') return end
    local duration = mp.get_property_number('duration', 0) or 0
    if duration <= 0 then notify('无法读取视频总时长，停止导出', 5) return end
    local speed = current_speed()
    local export_muted = mp.get_property_bool('mute', false)
    local whole_export = mark_in == nil and mark_out == nil and
        (math.abs(speed - 1) > 0.001 or export_muted)
    if not whole_export and (mark_in == nil or mark_out == nil) then
        if math.abs(speed - 1) < 0.001 and not export_muted and mark_in == nil and mark_out == nil then
            notify('原速未静音整片不允许无变化导出；请先调倍速、开启静音或标记起终点', 5)
        else
            notify('只设置了一个标记，请补齐起点和终点再导出', 5)
        end
        return
    end
    local start = whole_export and 0 or math.max(0, math.min(duration, mark_in))
    local ending = whole_export and duration or math.max(0, math.min(duration, mark_out))
    if ending <= start + 0.08 then
        notify('起点必须早于终点，并至少间隔0.08秒', 5)
        return
    end
    local selected = ending - start
    if duration > 0 and selected >= duration - 0.07 and
        math.abs(speed - 1) < 0.001 and not export_muted then
        notify('当前几乎选择了整个原片且为1×，导出将无变化；请调整范围或速度', 5)
        return
    end
    local start_ms = math.floor(start * 1000 + 0.5)
    local end_ms = math.floor(ending * 1000 + 0.5)
    local output = unique_output(src, start_ms, end_ms, speed, export_muted)
    if not output then notify('无法生成唯一的文件名') return end

    local args = {
        'ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostdin', '-n',
        '-ss', string.format('%.6f', start), '-i', src,
        '-t', string.format('%.6f', selected / speed),
        '-map', '0:v:0',
        '-c:v', 'libx264', '-preset', 'veryfast', '-crf', '18',
        '-pix_fmt', 'yuv420p',
        '-movflags', '+faststart',
    }
    if export_muted then
        args[#args+1] = '-an'
    else
        args[#args+1] = '-map'
        args[#args+1] = '0:a:0?'
        args[#args+1] = '-c:a'
        args[#args+1] = 'aac'
        args[#args+1] = '-b:a'
        args[#args+1] = '192k'
    end
    if math.abs(speed - 1) > 0.001 then
        args[#args+1] = '-vf'
        args[#args+1] = string.format('setpts=(PTS-STARTPTS)/%.6f', speed)
        if not export_muted then
            args[#args+1] = '-af'
            args[#args+1] = atempo(speed)
        end
    end
    args[#args+1] = output

    if not progress.begin('正在导出') then notify('已有导出任务，请等待');return end
    running = true
    mp.set_property_bool('user-data/brocin_single_busy',true)
    update_buttons()
    notify((whole_export and '整片变速/静音导出：' or '裁剪导出：') .. format_time(selected) .. ' → 预计 ' ..
        format_time(selected/speed) .. '，倍速 ' .. string.format('%.2f×', speed) ..
        (export_muted and '（无音轨）' or '（保留音轨）'), 5)
    msg.info(string.format('BROCIN_CLIP start source=%s start=%.4f end=%.4f speed=%.4f whole_speed=%s muted=%s output=%s',
        src, start, ending, speed, tostring(whole_export), tostring(export_muted), output))
    local started = progress.encode(args,selected/speed,1,1,0,selected/speed,function(success, result, error)
        local status = type(result) == 'table' and result.status or -1
        if not success or status ~= 0 then
            progress.finish(false);running = false
            mp.set_property_bool('user-data/brocin_single_busy',false)
            update_buttons()
            local why = tostring(error or (type(result)=='table' and result.stderr) or status)
            msg.error('BROCIN_CLIP FFMPEG_EXPORT_FAILED status=' .. tostring(status) ..
                ' error=' .. why)
            notify('导出失败：编码器返回错误，未修改原视频。详见mpv日志', 7)
            return
        end
        local info = utils.file_info(output)
        if not info or not info.is_file or (tonumber(info.size) or 0) < 1000 then
            progress.finish(false);running = false
            mp.set_property_bool('user-data/brocin_single_busy',false)
            update_buttons()
            notify('导出失败：目标文件不存在或为空', 7)
            return
        end
        mp.command_native_async({
            name = 'subprocess',
            playback_only = false,
            args = {'ffprobe', '-v', 'error', '-show_entries', 'format=duration',
                '-of', 'default=noprint_wrappers=1:nokey=1', output},
            capture_stdout = true,
            capture_stderr = true,
        }, function(ok, probed, probe_error)
            running = false
            mp.set_property_bool('user-data/brocin_single_busy',false)
            local actual = ok and probed and tonumber(probed.stdout) or nil
            local expected = selected/speed
            local diff = actual and math.abs(actual - expected) or 10000
            if not actual or diff > math.max(0.18, expected * 0.07) then
                progress.finish(false)
                msg.error('BROCIN_CLIP verification failed: expected=' .. tostring(expected) ..
                    ' actual=' .. tostring(actual) .. ' probe=' .. tostring(probe_error))
                notify('导出未通过校验：输出时长不正确。文件已保留以供排查', 8)
            else
                progress.finish(true)
                last_output = output
                msg.info(string.format('BROCIN_CLIP VERIFIED output=%s expected=%.4f actual=%.4f bytes=%d',
                    output, expected, actual, info.size))
                notify('成功！输出 ' .. format_time(actual) .. '；原片未改动。点击文件夹图标定位', 7)
            end
            update_buttons()
        end)
    end)
    if not started then
        progress.finish(false);running = false
        mp.set_property_bool('user-data/brocin_single_busy',false)
        update_buttons()
        notify('无法调用FFmpeg，请检查ffmpeg.exe是否安装', 7)
    end
end

mp.register_script_message('clear_selection', function()
    if running then return end
    mark_in, mark_out = nil, nil
    publish_selection()
    update_buttons()
end)
mp.set_property_bool('user-data/brocin_single_busy',false)
mp.register_script_message('mark_in', function() mark('in') end)
mp.register_script_message('mark_out', function() mark('out') end)
mp.register_script_message('export', export_clip)
mp.register_script_message('reveal', reveal)
mp.register_script_message('set_last_output', function(path)
    if type(path)=='string' and utils.file_info(path) then
        last_output = path
        update_buttons()
    end
end)
mp.register_script_message('status', function()
    msg.info(string.format('BROCIN_CLIP STATUS source=%s in=%s out=%s speed=%s busy=%s last=%s',
        tostring(last_source), tostring(mark_in), tostring(mark_out), tostring(current_speed()),
        tostring(running), tostring(last_output)))
end)
mp.register_event('file-loaded', function()
    local path = mp.get_property('path')
    if path ~= last_source then
        mark_in, mark_out = nil, nil
        -- Clear prior selection when switching source files.
        publish_selection()
        -- Keep the last export accessible after switching to another video.
        last_source = path
    end
    mp.add_timeout(0.15, update_buttons)
end)
mp.observe_property('user-data/brocin_multi_count','number',function() update_buttons() end)
mp.observe_property('user-data/brocin_multi_mouse_count','number',function() update_buttons() end)
mp.observe_property('user-data/brocin_multi_pending','number',function() update_buttons() end)
mp.observe_property('speed', 'number', function() update_buttons() end)
mp.observe_property('mute', 'bool', function() update_buttons() end)
mp.add_timeout(0.5, function()
    publish_selection()
    update_buttons()
end)
