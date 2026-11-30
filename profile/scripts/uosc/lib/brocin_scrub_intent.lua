-- Gesture classification uses normalized horizontal movement, not video length or pixel density.
local M={}
function M.record(samples,x,t)
 local prev=samples[#samples]
 if prev and math.abs(x-prev.x)<0.5 then return end
 samples[#samples+1]={x=x,t=t}
 while #samples>80 do table.remove(samples,1) end
end
function M.classify(samples,width)
 if #samples<2 or not width or width<=0 then return 'precise' end
 local last=samples[#samples]
 local first=#samples-1
 while first>1 and last.t-samples[first-1].t<=0.36 do first=first-1 end
 local base=samples[first]
 local dt=math.max(0.016,last.t-base.t)
 local net=(last.x-base.x)/width
 local travel,reversals,small,prev_dir=0,0,0,0
 for i=first+1,#samples do
  local dx=(samples[i].x-samples[i-1].x)/width
  travel=travel+math.abs(dx)
  if math.abs(dx)<=0.025 then small=small+1 end
  local dir=dx>0.002 and 1 or dx< -0.002 and -1 or 0
  if dir~=0 then
   if prev_dir~=0 and prev_dir~=dir then reversals=reversals+1 end
   prev_dir=dir
  end
 end
 -- A small correction after a fast scrub takes precedence over the earlier flick.
 local correction=false
 if #samples>=3 then
  local k=#samples-1
  local dx=(last.x-samples[k].x)/width
  local recent=last.t-samples[k].t
  local prior=(samples[k].x-samples[k-1].x)/width
  correction=math.abs(dx)<=0.025 and (dx>0.002 and prior< -0.04 or recent>=0.12 and math.abs(prior)>0.04)
 end
 local precise=correction or (reversals>0 and travel>math.abs(net)*1.3) or (small>=3 and math.abs(net)<0.08)
 if not precise and net<=-0.15 and -net/dt>=0.60 then return 'head' end
 return 'precise'
end
return M
