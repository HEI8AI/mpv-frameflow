-- Single readable export label; preserve the source stem and never overwrite.
local u = require('mp.utils')
local M = {}
function M.stem(name)
 local s = name:gsub('%.[^.]*$','')
 -- Remove only our own known labels when a previously exported clip is reused.
 while true do
  local old=s
  s=s:gsub('^【已静音】',''):gsub('^【分段%d+】',''):gsub('^【合并】',''):gsub('^【已裁剪】',''):gsub('^【已导出】',''):gsub('^【%d+%.?%d*倍速】','')
  if s==old then break end
 end
 return s~='' and s or '视频'
end
function M.label(mode,count,index,speed,muted,cut)
 if mode=='join' and count>1 then return '【合并】' end
 if mode=='separate' and count>1 then return '【分段'..index..'】' end
 if muted then return '【已静音】' end
 if math.abs((speed or 1)-1)>0.001 then
  local v=string.format('%.3f',speed):gsub('0+$',''):gsub('%.$','')
  return '【'..v..'倍速】'
 end
 return cut and '【已裁剪】' or '【已导出】'
end
function M.unique(src,label,reserved)
 local dir,name=u.split_path(src)
 local root=label..M.stem(name)
 for i=1,9999 do
  local path=u.join_path(dir,root..(i==1 and '' or ' ('..i..')')..'.mp4')
  if path:lower()~=src:lower() and not u.file_info(path) and not (reserved and reserved[path:lower()]) then
   if reserved then reserved[path:lower()]=true end
   return path
  end
 end
end
return M