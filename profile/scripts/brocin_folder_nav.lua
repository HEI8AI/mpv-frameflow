local function frameflow_notice(message,seconds)
 require('mp').commandv('script-message-to','frameflow_notice_ui','show',tostring(message),tostring(seconds or 2.5))
end
-- BROCIN numpad folder navigation.
-- Honors an explicit mpv playlist; otherwise browses adjacent media files in the current folder.
-- Does not preload files or scan folders in the background.
local mp = require('mp')
local utils = require('mp.utils')
local msg = require('mp.msg')

local extensions = {
    mp4=true, m4v=true, mov=true, mkv=true, webm=true,
    avi=true, flv=true, mpg=true, mpeg=true, ts=true,
    mts=true, m2ts=true, wmv=true,  ['3gp']=true,
    mp3=true, wav=true, flac=true, m4a=true, aac=true,
    opus=true, ogg=true
}

local function natural_less(left, right)
    local a, b = left:lower(), right:lower()
    local i, j = 1, 1
    while i <= #a and j <= #b do
        local aa = a:match('^%d+', i)
        local bb = b:match('^%d+', j)
        if aa and bb then
            local an = aa:gsub('^0+', '')
            local bn = bb:gsub('^0+', '')
            if #an ~= #bn then return #an < #bn end
            if an ~= bn then return an < bn end
            if #aa ~= #bb then return #aa < #bb end
            i = i + #aa
            j = j + #bb
        else
            local ac, bc = a:byte(i), b:byte(j)
            if ac ~= bc then return ac < bc end
            i, j = i+1, j+1
        end
    end
    if #a - i ~= #b - j then return #a - i < #b - j end
    return left < right
end

local function find_folder_peer(direction)
    local path = mp.get_property('path')
    if not path or path == '' or path:match('^%a[%w+.-]*://') then
        frameflow_notice('请先打开本地媒体', 2)
        return
    end

    local dir, file = utils.split_path(path)
    if not dir or dir == '' then
        dir = mp.get_property('working-directory') or '.'
    end

    local candidates, names = {}, utils.readdir(dir, 'files')
    if not names then
        frameflow_notice('无法读取当前媒体文件夹', 3)
        return
    end

    for _, name in ipairs(names) do
        local ext = name:match('%.([^.]+)$')
        if ext and extensions[ext:lower()] then
            candidates[#candidates+1] = name
        end
    end
    table.sort(candidates, natural_less)

    local current = nil
    for index, name in ipairs(candidates) do
        if name == file then current = index; break end
    end
    if not current then
        for index, name in ipairs(candidates) do
            if name:lower() == file:lower() then current = index; break end
        end
    end
    if not current then
        frameflow_notice('当前媒体未在文件夹候选中', 3)
        return
    end
    local index = current + direction
    if index < 1 or index > #candidates then
        frameflow_notice(direction < 0 and '已经是文件夹第一条媒体' or '已经是文件夹最后一条媒体', 2)
        return
    end
    local next_name = candidates[index]
    local path_target = utils.join_path(dir, next_name)
    msg.info(string.format('BROCIN_FOLDER_NAV direction=%d current=%s target=%s count=%d', direction, file, next_name, #candidates))
    mp.commandv('loadfile', path_target, 'replace')
end

local function navigate(direction)
    local count = mp.get_property_number('playlist-count', 1) or 1
    if count > 1 then
        msg.info('BROCIN_PLAYLIST_NAV direction='..tostring(direction)..' count='..tostring(count))
        mp.commandv(direction < 0 and 'playlist-prev' or 'playlist-next')
        return
    end
    find_folder_peer(direction)
end

mp.register_script_message('previous', function() navigate(-1) end)
mp.register_script_message('next', function() navigate(1) end)
msg.info('BROCIN_FOLDER_NAV_READY')
