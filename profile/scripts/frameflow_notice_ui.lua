-- FrameFlow operation notices: independent, readable ASS toast, no input interception.
local mp=require('mp')
local msg=require('mp.msg')
local overlay=mp.create_osd_overlay('ass-events')
local current=nil
local export={}
local timer=nil
local function rounded(x,y,w,h,r,color,alpha)
 r=math.min(r,w/2,h/2)
 local k=r*.55228475
 local f=string.format
 local path=table.concat({
  f('m %.2f 0 l %.2f 0',r,w-r),
  f('b %.2f 0 %.2f %.2f %.2f %.2f',w-r+k,w,r-k,w,r),
  f('l %.2f %.2f',w,h-r),
  f('b %.2f %.2f %.2f %.2f %.2f %.2f',w,h-r+k,w-r+k,h,w-r,h),
  f('l %.2f %.2f',r,h),
  f('b %.2f %.2f 0 %.2f 0 %.2f',r-k,h,h-r+k,h-r),
  f('l 0 %.2f',r),
  f('b 0 %.2f %.2f 0 %.2f 0',r-k,r-k,r)
 },' ')
 return f('{\\an7\\pos(%.2f,%.2f)\\bord0\\shad0\\1c&H%s&\\1a&H%s&\\p1}%s{\\p0}',x,y,color,alpha or '00',path)
end
local function label(x,y,size,color,value,bold)
 return string.format('{\\an7\\pos(%.2f,%.2f)\\fnMicrosoft YaHei\\fs%d\\b%d\\bord0\\shad0\\q2\\1c&H%s&}%s',x,y,size,bold and 1 or 0,color,value)
end
local function sanitize(s)
 return (tostring(s or ''):gsub('[%z\1-\31]',' '):gsub('\\','＼'):gsub('{','｛'):gsub('}','｝'):gsub('%s+',' '))
end
local function width(c,size)
 -- Conservative glyph estimates; Chinese and wide punctuation occupy one em.
 if #c>1 then return size*1.03 end
 if c==' ' then return size*.36 end
 if c:match('[ilI1.,:;|]') then return size*.38 end
 return size*.65
end
local function wrap(s,size,maxwidth,maxlines)
 local lines,buf,n={},'',0
 for c in s:gmatch('[%z\1-\127\194-\244][\128-\191]*') do
  local cw=width(c,size)
  if n+cw>maxwidth and buf~='' then
   lines[#lines+1]={text=buf,width=n}
   if #lines>=maxlines then
    lines[#lines].text=lines[#lines].text..'…'
    lines[#lines].width=math.min(maxwidth,lines[#lines].width+size)
    return lines
   end
   buf,n='',0
  end
  buf=buf..c;n=n+cw
 end
 if buf~='' then lines[#lines+1]={text=buf,width=n} end
 return lines
end
local function contains(s,words)
 for _,word in ipairs(words) do if s:find(word,1,true) then return true end end
 return false
end
local function export_visible()
 return export.active or (export.finished and mp.get_time()-export.finished<(export.stage=='error' and 5 or 3.2))
end
local function redundant(s)
 if not export_visible() then return false end
 return contains(s,{'正在导出 ','正在检查 ','开始合并 ','整片变速/静音导出：','裁剪导出：','多段裁剪完成：','合并成功：','成功！输出 '})
end
local function render()
 if not current or mp.get_time()>=current.until_at then current=nil;overlay:remove();return end
 local w,h=mp.get_osd_size()
 if not w or not h or w<=0 or h<=0 then return end
 local preferred=math.max(1,math.min(2.4,math.min(w/950,h/540)))
 local scale=math.max(.01,math.min(preferred,w/350,h/180))
 local rw,rh=math.floor(w/scale+.5),math.floor(h/scale+.5)
 local x,y=18,math.floor(math.max(48,math.min(70,rh*.09)))
 local maxw=math.min(660,rw-36)
 local exp=export_visible()
 if exp then
  -- Match the export HUD's viewport geometry, not a guessed fixed pixel offset.
  local es=math.max(.01,math.min(preferred,w/372,h/244))
  local ew,eh=math.floor(w/es+.5),math.floor(h/es+.5)
  local ecw=math.min(500,ew-36)
  local ech=ecw<465 and 202 or 166
  local ey=math.floor(math.max(12,math.min(54,eh*.075,eh-ech-14)))
  local left=(ew-ecw-18)*es/scale
  if left-x-14>=310 then maxw=math.min(maxw,left-x-14)
  else y=math.max(y,math.ceil((ey+ech+12)*es/scale)) end
 end
 if maxw<150 then overlay:remove();return end
 local title=current.title
 local detail=current.detail
 local fs,ds=32,25
 local pad=17
 local maxtext=maxw-pad*2-15-fs
 local a=wrap(title,fs,maxtext,detail and 2 or 3)
 local b=detail and wrap(detail,ds,maxtext,2) or {}
 local bodyw=0
 for _,line in ipairs(a) do bodyw=math.max(bodyw,line.width) end
 for _,line in ipairs(b) do bodyw=math.max(bodyw,line.width) end
 local cw=math.min(maxw,math.max(192,math.ceil(bodyw+pad*2+15+fs)))
 local ch=pad*2+#a*40+#b*33+(#b>0 and 5 or 0)
 if y+ch>rh-16 then
  -- Never cover the export card or bottom controls in tiny windows.
  if exp then overlay:remove();return end
  y=math.max(8,rh-ch-16)
  if ch>rh-16 then overlay:remove();return end
 end
 local accent=current.kind=='warning' and '73C4F8' or current.kind=='success' and '9DD785' or 'F5BA70'
 local lines={
  rounded(x+1,y+3,cw,ch,14,'000000','B8'),
  rounded(x,y,cw,ch,14,'555250','55'),
  rounded(x+1,y+1,cw-2,ch-2,13,'242220','03'),
  rounded(x+pad,y+pad+7,7,27,3.5,accent)
 }
 local tx=x+pad+22
 local ty=y+pad
 for _,line in ipairs(a) do
  lines[#lines+1]=label(tx,ty,fs,'FFFFFF',line.text,true);ty=ty+40
 end
 if #b>0 then ty=ty+5 end
 for _,line in ipairs(b) do
  lines[#lines+1]=label(tx,ty,ds,'E4E1DE',line.text,false);ty=ty+33
 end
 overlay.res_x=rw;overlay.res_y=rh;overlay.z=990;overlay.data=table.concat(lines,'\n');overlay:update()
end
local function show(message,duration)
 local s=sanitize(message)
 if s=='' or redundant(s) then return end
 local title,detail=s:match('^(.-) | (.+)$')
 if not title then title=s end
 local kind=contains(s,{'失败','无法','无效','不足','重叠','不能','未通过','错误','上限','请先','请打开','太靠近'}) and 'warning'
  or (contains(s,{'已创建','已调整','已删除','已撤销','已恢复','已静音','已取消','已清空','已切分'}) and 'success' or 'info')
 local seconds=math.max(1.2,math.min(8,tonumber(duration) or 2.5))
 current={title=title,detail=detail,kind=kind,until_at=mp.get_time()+seconds}
 render()
end
mp.register_script_message('show',show)
mp.observe_property('user-data/frameflow_export','native',function(_,s)export=type(s)=='table' and s or {};if current then render() end end)
mp.observe_property('osd-dimensions','native',function()if current then render() end end)
mp.add_periodic_timer(.15,function()if current then render() end end)
mp.register_event('end-file',function()current=nil;overlay:remove()end)
msg.info('FRAMEFLOW_NOTICE_UI READY')