local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
local progress=dofile(require('mp').command_native({'expand-path','~~/frameflow_export_progress.lua'}))
local export_names = dofile(require('mp').command_native({'expand-path','~~/brocin_export_names.lua'}))
-- BROCIN multi-source video merge for mpv (user-click initiated).
-- Inputs remain intact. Selection/reordering is handled by a Windows Forms dialog.
local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')

local selecting, merging, latest_output = false, false, nil
local picker_path = mp.command_native({'expand-path', '~~/brocin-tools/brocin_merge_picker.ps1'})
local function read_result(path)
    local f, err = io.open(path, 'rb')
    if not f then return nil, err end
    local str = f:read('*a')
    f:close()
    if str then str = str:gsub('^\239\187\191', '') end
    return str
end
local cfg_dir = mp.command_native({'expand-path', '~~/'})

local function inform(text, seconds)
    frameflow_notice(text, seconds or 4)
    msg.info('BROCIN_MERGE ' .. text)
end
local function update_ui()
    mp.commandv('script-message-to','uosc','set-button','brocin_tools',utils.format_json({
        icon='more_horiz',tooltip='剪辑工具菜单（窄窗口也可用）',
        command='script-message-to uosc show-submenu-blurred BROCIN工具',hide=false,
    }))
    local cmd = 'script-message-to brocin_media_merge choose'
    local label = merging and '合并正在编码，请等待' or
        (selecting and '合并器已打开' or '视频合并器（拖入、排序、单段裁剪）')
    mp.commandv('script-message-to','uosc','set-button','brocin_merge',utils.format_json({
        icon = merging and 'hourglass_top' or 'playlist_add',
        tooltip = label,
        command = cmd,
        hide = false,
    }))
end
local function local_file(path)
    if type(path) ~= 'string' or path == '' or path:match('^%a[%w+.-]*://') then return false end
    local info = utils.file_info(path)
    return info and info.is_file or false
end
local function numtext(value)
    return string.format('%.6f', tonumber(value) or 0)
end
local function cmd_async(args, cb)
    return mp.command_native_async({
        name = 'subprocess',
        playback_only = false,
        args = args,
        capture_stdout = true,
        capture_stderr = true,
    }, cb)
end
local function get_output_name(first, count)
    return export_names.unique(first,export_names.label('join',count,1,1,false,true))
end
local function probe_one(path, cb)
    local args={
        'ffprobe','-v','error','-show_entries',
        'format=duration:stream=codec_type,width,height',
        '-of','json',path,
    }
    cmd_async(args,function(success,res,err)
        if not success or not res or res.status ~= 0 then
            cb(nil,'无法识别视频：' .. tostring(path) .. ' / ' .. tostring(err or res and res.stderr))
            return
        end
        local meta = utils.parse_json(res.stdout or '')
        if type(meta) ~= 'table' then
            cb(nil,'视频探测返回格式错误：' .. path)
            return
        end
        local duration=meta.format and tonumber(meta.format.duration) or nil
        local video,audio=nil,false
        for _,stream in ipairs(meta.streams or {}) do
            if stream.codec_type == 'video' and not video then video=stream end
            if stream.codec_type == 'audio' then audio=true end
        end
        if not duration or duration <= 0 or not video or not tonumber(video.width) or not tonumber(video.height) then
            cb(nil,'文件缺少有效视频或时长：' .. path)
            return
        end
        cb({
            path=path,
            duration=duration,
            width=tonumber(video.width),
            height=tonumber(video.height),
            audio=audio,
        })
    end)
end
local function output_size(first)
    local w,h=first.width,first.height
    local factor=math.min(1,1080/w,1920/h)
    w=math.floor(w*factor/2)*2
    h=math.floor(h*factor/2)*2
    return math.max(2,w),math.max(2,h)
end
local function format_filters(info)
    local w,h=output_size(info[1])
    local blocks,pads={},{}
    local total=0
    for i,file in ipairs(info) do
        local id=i-1
        local duration=string.format('%.6f',file.duration)
        local start_at=string.format('%.6f',file.start_at or 0)
        local end_at=string.format('%.6f',file.end_at or file.duration)
        total=total+file.duration
        blocks[#blocks+1]=string.format(
            '[%d:v:0]setpts=PTS-STARTPTS,trim=start=%s:end=%s,setpts=PTS-STARTPTS,' ..
            'fps=30,scale=%d:%d:force_original_aspect_ratio=decrease,' ..
            'pad=%d:%d:(ow-iw)/2:(oh-ih)/2:black,setsar=1,' ..
            'format=yuv420p,trim=duration=%s,setpts=PTS-STARTPTS[v%d]',
            id,start_at,end_at,w,h,w,h,duration,id)
        if file.audio then
            blocks[#blocks+1]=string.format(
                '[%d:a:0]aresample=48000,' ..
                'aformat=sample_fmts=fltp:sample_rates=48000:channel_layouts=stereo,' ..
                'asetpts=PTS-STARTPTS,apad,atrim=start=%s:end=%s,asetpts=PTS-STARTPTS[a%d]',
                id,start_at,end_at,id)
        else
            blocks[#blocks+1]=string.format(
                'anullsrc=r=48000:cl=stereo,atrim=duration=%s,asetpts=PTS-STARTPTS[a%d]',
                duration,id)
        end
        pads[#pads+1]=string.format('[v%d][a%d]',id,id)
    end
    blocks[#blocks+1]=table.concat(pads) ..
        string.format('concat=n=%d:v=1:a=1[v][a]',#info)
    return table.concat(blocks,';'),total,w,h
end
local function merged(files)
    if merging or selecting or progress.busy() then inform('已经有选择或合并任务在进行') return end
    if type(files)~='table' or #files < 2 or #files > 25 then
        inform('请至少选择2条、最多25条视频',5)
        return
    end
    local seen, entries={}, {}
    for _,item in ipairs(files) do
        local path=type(item)=='table' and item.path or item
        if not local_file(path) then
            inform('无法读取文件：' .. tostring(path),7)
            return
        end
        local norm=path:lower()
        if seen[norm] then
            inform('不能重复选择同一文件：' .. path,6)
            return
        end
        seen[norm]=true
        local entry={path=path}
        if type(item)=='table' and (item.start_at~=nil or item.end_at~=nil) then
            local a,b=tonumber(item.start_at),tonumber(item.end_at)
            if not a or not b or a~=a or b~=b or a<0 or b-a<0.079 or b==math.huge then
                inform('无效裁剪范围：' .. path,7)
                return
            end
            entry.start_at=a
            entry.end_at=b
        end
        entries[#entries+1]=entry
    end
    files=entries
    if not progress.begin('正在合并') then inform('已有导出任务，请等待');return end
    merging=true
    update_ui()
    inform('正在检查 ' .. tostring(#files) .. ' 条视频的格式...',4)
    local info={}
    local function on_probe(i)
        if i>#files then
            local filters,expected,w,h=format_filters(info)
            local out=get_output_name(info[1].path,#info)
            if not out then
                progress.finish(false);merging=false
                update_ui()
                inform('无法创建唯一的输出文件名')
                return
            end
            local args={'ffmpeg','-hide_banner','-loglevel','error','-nostdin','-n'}
            for _,item in ipairs(info) do
                args[#args+1]='-i'
                args[#args+1]=item.path
            end
            for _,arg in ipairs({
                '-filter_complex',filters,
                '-map','[v]','-map','[a]',
                '-c:v','libx264','-preset','veryfast','-crf','19','-pix_fmt','yuv420p',
                '-r','30','-c:a','aac','-b:a','192k','-ar','48000',
                '-max_muxing_queue_size','4096',
                '-movflags','+faststart',out,
            }) do args[#args+1]=arg end
            msg.info(string.format('BROCIN_MERGE START n=%d expected=%.3f res=%dx%d output=%s',
                #info,expected,w,h,out))
            inform('开始合并 ' .. #info .. ' 条视频（' .. w .. '×' .. h ..
                '）。成片自动保存至第一条视频所在目录。',7)
            progress.encode(args,expected,1,1,0,expected,function(success,result,err)
                if not success or not result or result.status ~= 0 then
                    progress.finish(false);merging=false
                    update_ui()
                    msg.error('BROCIN_MERGE ffmpeg failed: ' ..
                        tostring(err or result and result.stderr or 'unknown'))
                    inform('合并失败：编码器返回错误，原文件未修改',8)
                    return
                end
                local stat=utils.file_info(out)
                if not stat or not stat.is_file or (tonumber(stat.size) or 0)<1000 then
                    progress.finish(false);merging=false
                    update_ui()
                    inform('合并失败：未找到有效输出文件',8)
                    return
                end
                probe_one(out,function(meta,probe_error)
                    merging=false
                    if not meta then
                        progress.finish(false)
                        msg.error('BROCIN_MERGE output probe failed: ' .. tostring(probe_error))
                        inform('成片已写入，但无法验证文件时长',8)
                        update_ui()
                        return
                    end
                    local diff=math.abs(meta.duration-expected)
                    if diff>math.max(0.3,0.12*#info) then
                        progress.finish(false)
                        msg.error(string.format('BROCIN_MERGE mismatch expected=%.3f actual=%.3f',
                            expected,meta.duration))
                        inform('合并文件已生成，但时长验证未通过，请检查输出',8)
                    else
                        progress.finish(true)
                        latest_output=out
                        mp.commandv('script-message-to','brocin_precision_clip','set_last_output',out)
                        msg.info(string.format('BROCIN_MERGE VERIFIED n=%d duration=%.3f expected=%.3f file=%s',
                            #info,meta.duration,expected,out))
                        inform(string.format('合并成功：%d条，总长%.2f秒。点击「定位成片」查看。',
                            #info,meta.duration),8)
                    end
                    update_ui()
                end)
            end)
            return
        end
        local entry=files[i]
        probe_one(entry.path,function(meta,err)
            if not meta then
                progress.finish(false);merging=false
                update_ui()
                msg.error('BROCIN_MERGE PROBE_ERROR ' .. tostring(err))
                inform(err,8)
                return
            end
            local original=meta.duration
            local a=entry.start_at or 0
            local b=entry.end_at or original
            if a>=original or b>original+0.12 or math.min(b,original)-a<0.079 then
                progress.finish(false);merging=false
                update_ui()
                inform('裁剪范围超出视频实际时长：' .. entry.path,8)
                return
            end
            meta.start_at=a
            meta.end_at=math.min(b,original)
            meta.duration=meta.end_at-a
            msg.info(string.format('BROCIN_MERGE RANGE index=%d start=%.6f end=%.6f duration=%.6f path=%s',i,a,meta.end_at,meta.duration,entry.path))
            info[#info+1]=meta
            on_probe(i+1)
        end)
    end
    on_probe(1)
end
local function choose()
    if merging or selecting or progress.busy() then inform('已有一个合并任务，请先完成') return end
    local media=mp.get_property('path')
    if media and not media:match('^%a[%w+.-]*://') and not media:match('^%a:[/\\]') and not media:match('^[/\\]') then
        media=utils.join_path(mp.get_property('working-directory',''), media)
    end
    if not local_file(media) then media=nil end
    if not local_file(picker_path) then inform('合并器脚本不存在',7) return end
    local result_path=utils.join_path(cfg_dir, 'brocin_merge_files_' .. tostring(os.time()) .. '_' .. tostring(math.random(100000,999999)) .. '.json')
    os.remove(result_path)
    local args={'powershell.exe','-NoProfile','-STA','-ExecutionPolicy','Bypass','-File',picker_path,'-ResultPath',result_path}
    if media then args[#args+1]='-InitialFile'; args[#args+1]=media end
    selecting=true
    update_ui()
    inform('打开合并器：可拖入视频和拖动调整顺序',3)
    msg.info('BROCIN_MERGE PICKER_START initial=' .. tostring(media))
    local launched = cmd_async(args,function(success,res,err)
        selecting=false
        update_ui()
        local str,read_err=read_result(result_path)
        os.remove(result_path)
        if not success or not res or res.status ~= 0 then
            msg.error('BROCIN_MERGE picker failed: ' .. tostring(err or res and res.stderr or read_err))
            inform('合并器启动或返回失败，详见日志',7)
            return
        end
        if not str then
            inform('已取消合并')
            return
        end
        local files=utils.parse_json(str)
        if type(files)~='table' then
            inform('未能读取合并文件列表',7)
            return
        end
        msg.info('BROCIN_MERGE PICKER_RETURN n=' .. tostring(#files))
        merged(files)
    end)
    if not launched then selecting=false; update_ui(); inform('无法启动合并器',5) end
end

mp.register_script_message('choose',choose)
mp.register_script_message('merge_json',function(json)
    local files=utils.parse_json(json or '')
    merged(files)
end)
mp.register_script_message('status',function()
    msg.info(string.format('BROCIN_MERGE STATUS selecting=%s running=%s last=%s picker=%s',
        tostring(selecting),tostring(merging),tostring(latest_output),tostring(picker_path)))
end)
update_ui()
mp.add_timeout(0.3,update_ui)
