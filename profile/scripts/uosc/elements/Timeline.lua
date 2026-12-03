-- FrameFlow for mpv: modified uosc 5.13.0 source, 2026-11-19 to 2026-11-30.
-- Original authors/contributors: https://github.com/tomasklaen/uosc
-- GNU LGPL v2.1; see LICENSE and THIRD_PARTY_NOTICES.md.
local Element = require('elements/Element')
local brocin_intent = require('lib/brocin_scrub_intent')

---@class Timeline : Element
local Timeline = class(Element)

function Timeline:new() return Class.new(self) --[[@as Timeline]] end
function Timeline:init()
	Element.init(self, 'timeline', {render_order = 5})
	---@type false|{pause: boolean, distance: number, last: {x: number, y: number}}
	self.pressed = false
	self.obstructed = false
	self.size = 0
	self.progress_size = 0
	self.min_progress_size = 0 -- used for `flash-progress`
	self.font_size = 0
	self.top_border = 0
	self.line_width = 0
	self.progress_line_width = 0
	self.is_hovered = false
	self.has_thumbnail = false
	self.heatmap = nil

	self:decide_progress_size()
	self:update_dimensions()

	-- Load Youtube heatmap data if available
	self:register_mp_event('file-loaded', function()
		self.heatmap = load_youtube_heatmap()
	end)
	-- Release any dragging and clear heatmap when file gets unloaded
	self:register_mp_event('end-file', function(event)
		if event and event.reason == 'eof' and self.center_scrub and not self.center_scrub.active then
			-- Preserve a stationary press across natural EOF; release will replay.
			self.pressed = false
		else
			self:brocin_center_stop(false)
			self.pressed = false
		end
		self.heatmap = nil
	end)
end

function Timeline:get_visibility()
	return math.max(Elements:maybe('controls', 'get_visibility') or 0, Element.get_visibility(self))
end

function Timeline:decide_enabled()
	local previous = self.enabled
	self.enabled = not self.obstructed and state.duration ~= nil and state.duration > 0 and state.time ~= nil
	if self.enabled ~= previous then Elements:trigger('timeline_enabled', self.enabled) end
end

function Timeline:get_effective_size()
	if Elements:v('speed', 'dragging') then return self.size end
	local progress_size = math.max(self.min_progress_size, self.progress_size)
	return progress_size + math.ceil((self.size - self.progress_size) * self:get_visibility())
end

function Timeline:get_is_hovered() return self.enabled and self.is_hovered end

function Timeline:update_dimensions()
	self.size = round(options.timeline_size * state.scale)
	self.top_border = round(options.timeline_border * state.scale)
	self.line_width = round(options.timeline_line_width * state.scale)
	self.progress_line_width = round(options.progress_line_width * state.scale)
	self.font_size = math.floor(math.min((self.size + 60 * state.scale) * 0.2, self.size * 0.96) * options.font_scale)
	local window_border_size = Elements:v('window_border', 'size', 0)
	self.ax = window_border_size
	self.ay = display.height - window_border_size - self.size - self.top_border
	self.bx = display.width - window_border_size
	self.by = display.height - window_border_size
	self.width = self.bx - self.ax
	self.chapter_size = math.max((self.by - self.ay) / 10, 3)
	self.chapter_size_hover = self.chapter_size * 2

	-- Disable if not enough space
	local available_space = display.height - window_border_size * 2 - Elements:v('top_bar', 'size', 0)
	self.obstructed = available_space < self.size + 10
	self:decide_enabled()
end

function Timeline:decide_progress_size()
	local show = options.progress == 'always'
		or (options.progress == 'fullscreen' and state.fullormaxed)
		or (options.progress == 'windowed' and not state.fullormaxed)
	self.progress_size = show and options.progress_size or 0
end

function Timeline:toggle_progress()
	local current = self.progress_size
	self:tween_property('progress_size', current, current > 0 and 0 or options.progress_size)
	request_render()
end

function Timeline:flash_progress()
	if self.enabled and options.flash_duration > 0 then
		if not self._flash_progress_timer then
			self._flash_progress_timer = mp.add_timeout(options.flash_duration / 1000, function()
				self:tween_property('min_progress_size', options.progress_size, 0)
			end)
			self._flash_progress_timer:kill()
		end

		self:tween_stop()
		self.min_progress_size = options.progress_size
		request_render()
		self._flash_progress_timer.timeout = options.flash_duration / 1000
		self._flash_progress_timer:kill()
		self._flash_progress_timer:resume()
	end
end

function Timeline:get_time_at_x(x)
	local line_width = (options.timeline_style == 'line' and self.line_width - 1 or 0)
	local time_width = self.width - line_width - 1
	local fax = (time_width) * state.time / state.duration
	local fbx = fax + line_width
	-- time starts 0.5 pixels in
	x = x - self.ax - 0.5
	if x > fbx then
		x = x - line_width
	elseif x > fax then
		x = fax
	end
	local progress = clamp(0, x / time_width, 1)
	return state.duration * progress
end

---@param fast? boolean
function Timeline:set_from_cursor(fast)
	if state.time and state.duration then
		mp.commandv('seek', self:get_time_at_x(cursor.x), fast and 'absolute+keyframes' or 'absolute+exact')
	end
end

function Timeline:clear_thumbnail()
	if self.has_thumbnail then
		mp.commandv('script-message-to', 'thumbfast', 'clear')
		self.has_thumbnail = false
	end
end

-- BROCIN precision focus: separate hover from deliberate playhead positioning.
function Timeline:brocin_focus(value)
	if self.brocin_hover ~= value then
		self.brocin_hover = value
		mp.set_property_bool('user-data/brocin_timeline_hover', value)
	end
end
-- BROCIN boundary click jump: use the actual rendered separator coordinates.
function Timeline:brocin_boundary_at(x)
	local nearest, distance = nil, math.max(5, math.floor(6 * state.scale))
	for _, marker in ipairs(self.brocin_boundaries or {}) do
		local delta = math.abs(marker.x - x)
		if delta <= distance then nearest, distance = marker.time, delta end
	end
	return nearest
end
-- BROCIN center relative hold scrub: separate from the absolute timeline.
function Timeline:brocin_center_down()
	if not state.duration or not state.time then return end
	self:brocin_center_stop(false)
	self.center_scrub = {x=cursor.x,y=cursor.y, origin=state.time, target=state.time, path=mp.get_property("path"), active=false, dx=0, max_distance=0, start_time=mp.get_time(), pause=state.pause, edit=mp.get_property_bool("user-data/brocin_edit_mode",false)}
end
function Timeline:brocin_center_tick()
	local g=self.center_scrub
	if not g or not g.active then return end
	if cursor.hidden or cursor.disabled or Elements.curtain.opacity>0 then self:brocin_center_stop(true);return end
	local threshold=math.max(12,12*state.scale)
	if math.abs(g.dx)<=threshold then g.tick_time=mp.get_time();return end
	local fraction=math.min(1,(math.abs(g.dx)-threshold)/math.max(1,self.width*0.28))
	local rate=math.min(60,math.max(1.5,state.duration*0.20))*(0.20+0.80*fraction)
	local now=mp.get_time()
	local dt=math.max(0.02,math.min(0.20,now-(g.tick_time or (now-0.10))))
	g.tick_time=now
	local target=clamp(0,g.target+(g.dx>0 and 1 or -1)*rate*dt,state.duration)
	if math.abs(target-g.target)>0.000001 then
		g.target=target
		mp.commandv('seek', tostring(target), 'absolute+exact')
	end
end
function Timeline:brocin_center_move()
	local g=self.center_scrub
	if not g then return end
	local dx,dy=cursor.x-g.x,cursor.y-g.y
	g.max_distance=math.max(g.max_distance or 0,math.sqrt(dx*dx+dy*dy))
	local threshold=math.max(12,12*state.scale)
	if not g.active then
		if math.abs(dx)<threshold or math.abs(dx)<math.abs(dy)*1.3 then return end
		g.active=true;g.tick_time=mp.get_time()
		mp.set_property_native('pause', true)
		mp.set_property_bool('user-data/brocin_precise_position',true)
		mp.set_property('user-data/brocin_scrub_intent','')
		self:brocin_focus(true)
		self.center_timer=mp.add_periodic_timer(0.10,function() self:brocin_center_tick() end)
	end
	g.dx=dx
	-- Return to the press origin to stop continuous scrolling; cross it to reverse.
	if math.abs(dx)>threshold then
		local delta=dx-(g.last_dx or 0)
		local target=clamp(0,g.target+delta/math.max(1,self.width)*state.duration,state.duration)
		g.target=target
		mp.commandv('seek',tostring(target),'absolute+exact')
	end
	g.last_dx=dx
end
function Timeline:brocin_center_stop(commit, released)
	local g=self.center_scrub
	self.center_scrub=nil
	if self.center_timer then self.center_timer:kill();self.center_timer=nil end
	if commit and g and g.active and state.duration and state.duration>0 then
		mp.commandv('seek',tostring(g.target),'absolute+exact')
		mp.commandv('script-message-to','brocin_multi_clip','select_at',tostring(g.target))
		self:brocin_restore_pause(g,false,g.target)
	elseif released and commit and g and not g.active and g.path==mp.get_property("path") then
		-- BROCIN center tap toggle: only an actual stationary release, never a leave or drag.
		local dx,dy=cursor.x-g.x,cursor.y-g.y
		local distance=math.max(g.max_distance or 0,math.sqrt(dx*dx+dy*dy))
		if distance<=math.max(6,6*state.scale) and mp.get_time()-g.start_time<=0.45 then
			mp.commandv('script-message-to','brocin_player_controls','click')
		end
	end
end
-- BROCIN play/edit mode restore: never infer mode from temporary pause during a drag.
function Timeline:brocin_restore_pause(gesture,force_edit,target)
	local edit=force_edit or gesture.edit or mp.get_property_bool('user-data/brocin_edit_mode',false)
	if force_edit then mp.set_property_bool('user-data/brocin_edit_mode',true) end
	local at_end=state.duration and target and target>=state.duration-0.00001
	local pause=edit or gesture.pause or at_end or false
	mp.set_property_native('pause',pause)
	mp.set_property_bool('user-data/brocin_precise_position',pause)
end
function Timeline:handle_cursor_down(shortcut, segment_zone)
	self.pressed = {pause = state.pause, distance = 0, last = {x = cursor.x, y = cursor.y}, samples = {{x = cursor.x, t = mp.get_time()}}, edit = mp.get_property_bool("user-data/brocin_edit_mode",false), explicit = segment_zone == true, ctrl = shortcut and shortcut.modifiers and shortcut.modifiers:find('ctrl', 1, true) ~= nil}
	mp.set_property_native('pause', true)
	mp.set_property_bool('user-data/brocin_precise_position', true)
	self:brocin_focus(true)
	self.pressed.boundary = segment_zone and self:brocin_boundary_at(cursor.x) or nil
	if not self.pressed.boundary then self:set_from_cursor() end
end
function Timeline:on_prop_duration() self:decide_enabled() end
function Timeline:on_prop_time() self:decide_enabled() end
function Timeline:on_prop_border() self:update_dimensions() end
function Timeline:on_prop_title_bar() self:update_dimensions() end
function Timeline:on_prop_fullormaxed()
	self:decide_progress_size()
	self:update_dimensions()
end
function Timeline:on_display() self:update_dimensions() end
function Timeline:on_options()
	self:decide_progress_size()
	self:update_dimensions()
end
function Timeline:handle_cursor_up()
	if self.pressed then
		-- Always land on an exact frame after a fast keyframe-based drag.
		brocin_intent.record(self.pressed.samples, cursor.x, mp.get_time())
		local intent = brocin_intent.classify(self.pressed.samples, self.width)
		mp.set_property('user-data/brocin_scrub_intent', intent)
		local is_click = self.pressed.distance < math.max(5, 5 * state.scale)
		if is_click and self.pressed.boundary then
			mp.set_property('user-data/brocin_scrub_intent', '')
			mp.commandv('seek', tostring(self.pressed.boundary), 'absolute+exact')
			mp.commandv('script-message-to', 'brocin_multi_clip', 'select_at', tostring(self.pressed.boundary))
			self:brocin_restore_pause(self.pressed,true,self.pressed.boundary)
			self.pressed = false
			return
		end
		self:set_from_cursor(false)
		-- BROCIN explicit mouse selection: only actual timeline clicks select export ranges.
		-- Scrubbing, including the invisible wide region, only moves the edit target.
		local target, explicit_edit = nil, false
		if state.duration and state.duration > 0 then
			target = self:get_time_at_x(cursor.x)
			local t = tostring(target)
			if self.pressed.explicit and is_click then
				for _,r in ipairs(mp.get_property_native('user-data/brocin_multi_ranges',{}) or {}) do
					if target>=r.start_at and target<r.end_at then explicit_edit=true;break end
				end
				mp.commandv('script-message-to', 'brocin_multi_clip', 'click_at', t, self.pressed.ctrl and '1' or '0')
			else
				mp.commandv('script-message-to', 'brocin_multi_clip', 'select_at', t)
			end
		end
		self:brocin_restore_pause(self.pressed,explicit_edit,target)
		self.pressed = false
	end
end
function Timeline:on_global_mouse_leave()
	self:brocin_center_stop(true)
	if self.pressed then self:brocin_restore_pause(self.pressed,false,state.time) end
	self.pressed = false
	self:brocin_focus(false)
end

function Timeline:on_global_mouse_move()
	if self.center_scrub then self:brocin_center_move();return end
	if self.pressed then
		brocin_intent.record(self.pressed.samples, cursor.x, mp.get_time())
		self.pressed.distance = self.pressed.distance + get_point_to_point_proximity(self.pressed.last, cursor)
		self.pressed.last.x, self.pressed.last.y = cursor.x, cursor.y
		if state.is_video and math.abs(cursor:get_velocity().x) / self.width * state.duration > 30 then
			self:set_from_cursor(true)
		else
			self:set_from_cursor()
		end
	end
end

function Timeline:cursor_command(command)
	if type(command) == 'string' and #command > 0 and state.time and state.duration then
		local expanded_command = command:gsub("{time}", self:get_time_at_x(cursor.x))
		mp.command(expanded_command)
	end
end

function Timeline:render()
	self.brocin_boundaries = {}
	-- BROCIN wide scrub interaction: independent hitbox, no visual geometry changes.
	-- Controls/volume/menu render later and their own hitboxes take priority.
	if self.enabled and state.duration and state.duration > 0 and state.time
		and Elements.curtain.opacity <= 0 and not Elements:v('speed', 'dragging') then
		local center = {ax = self.ax, ay = display.height * 0.15, bx = self.bx, by = math.max(0,self.by-display.height*0.25)}
		if state.is_video and center.by>center.ay then
			cursor:zone('primary_down', center, function()
				self:brocin_center_down()
				cursor:once('primary_up', function() self:brocin_center_stop(true,true) end)
			end)
		end
		local wide = {ax = self.ax, ay = math.max(0, self.by - display.height * 0.25), bx = self.bx, by = self.by}
		cursor:zone('primary_down', wide, function(shortcut)
			self:handle_cursor_down(shortcut, false)
			cursor:once('primary_up', function() self:handle_cursor_up() end)
		end)
	end
	if self.size == 0 then
		self:brocin_focus(false)
		self:clear_thumbnail()
		return
	end

	local size = self:get_effective_size()
	local visibility = self:get_visibility()
	self.is_hovered = false

	if size < 1 then
		self:brocin_focus(false)
		self:clear_thumbnail()
		return
	end

	self:brocin_focus(visibility > 0 and self.proximity_raw <= 0)
	if self.proximity_raw <= 0 then
		self.is_hovered = true
	end
	if visibility > 0 then
		cursor:zone('primary_down', self, function(shortcut)
			self:handle_cursor_down(shortcut, true)
			cursor:once('primary_up', function() self:handle_cursor_up() end)
		end)
		if #options.timeline_mbtn_right > 0 then
			cursor:zone('secondary_down', self, function()
				self:cursor_command(options.timeline_mbtn_right)
			end)
		end
		if config.timeline_step ~= 0 then
			cursor:zone('wheel_down', self, function()
				mp.set_property('user-data/brocin_scrub_intent', '')
				if mp.get_property_bool('user-data/brocin_edit_mode',false) then mp.set_property_bool('pause',true) end
				mp.set_property_bool('user-data/brocin_precise_position',mp.get_property_bool('pause',false))
				mp.commandv('seek', -config.timeline_step, config.timeline_step_flag)
			end)
			cursor:zone('wheel_up', self, function()
				mp.set_property('user-data/brocin_scrub_intent', '')
				if mp.get_property_bool('user-data/brocin_edit_mode',false) then mp.set_property_bool('pause',true) end
				mp.set_property_bool('user-data/brocin_precise_position',mp.get_property_bool('pause',false))
				mp.commandv('seek', config.timeline_step, config.timeline_step_flag)
			end)
		end
	end

	local ass = assdraw.ass_new()
	local progress_size = math.max(self.min_progress_size, self.progress_size)

	-- Text opacity rapidly drops to 0 just before it starts overflowing, or before it reaches progress_size
	local hide_text_below = math.max(self.font_size * 0.8, progress_size * 2)
	local hide_text_ramp = hide_text_below / 2
	local text_opacity = clamp(0, size - hide_text_below, hide_text_ramp) / hide_text_ramp

	local tooltip_gap = round(2 * state.scale)
	local timestamp_gap = tooltip_gap

	local spacing = math.max(math.floor((self.size - self.font_size) / 2.5), 4)
	local progress = state.time / state.duration
	local is_line = options.timeline_style == 'line'

	-- Foreground & Background bar coordinates
	local bax, bay, bbx, bby = self.ax, self.by - size - self.top_border, self.bx, self.by
	local fax, fay, fbx, fby = 0, bay + self.top_border, 0, bby
	local fcy = fay + (size / 2)

	local line_width = 0

	if is_line then
		local minimized_fraction = 1 - math.min((size - progress_size) / ((self.size - progress_size) / 8), 1)
		local progress_delta = progress_size > 0 and self.progress_line_width - self.line_width or 0
		line_width = self.line_width + (progress_delta * minimized_fraction)
		fax = bax + (self.width - line_width) * progress
		fbx = fax + line_width
		line_width = line_width - 1
	else
		fax, fbx = bax, bax + self.width * progress
	end

	local foreground_size = fby - fay
	local foreground_coordinates = round(fax) .. ',' .. fay .. ',' .. round(fbx) .. ',' .. fby -- for clipping

	-- time starts 0.5 pixels in
	local time_ax = bax + 0.5
	local time_width = self.width - line_width - 1

	-- time to x: calculates x coordinate so that it never lies inside of the line
	local function t2x(time)
		local x = time_ax + time_width * time / state.duration
		return time <= state.time and x or x + line_width
	end

	-- Background
	ass:new_event()
	ass:pos(0, 0)
	ass:append('{\\rDefault\\an7\\blur0\\bord0\\1c&H' .. bg .. '}')
	ass:opacity(config.opacity.timeline)
	ass:draw_start()
	ass:rect_cw(bax, bay, fax, bby) --left of progress
	ass:rect_cw(fbx, bay, bbx, bby) --right of progress
	ass:rect_cw(fax, bay, fbx, fay) --above progress
	ass:draw_stop()

	-- Progress
	local function draw_progress()
		ass:rect(fax, fay, fbx, fby, {opacity = config.opacity.position})
	end

	-- Youtube heatmap
	local function draw_heatmap()
		if options.timeline_heatmap ~= 'no' and self.heatmap and config.opacity.heatmap > 0 and visibility > 0 then
			local is_above = options.timeline_heatmap == 'above'
			local height = math.min(40, size / self.size * 40)
			local ax, ay = bax, is_above and (bay - height) or (bay + self.top_border)
			local bx, by = bbx, is_above and bay or bby
			local opts = {color = config.color.heatmap, opacity = config.opacity.heatmap * visibility}
			local clip_ay = is_above and (ay - 10) or ay
			opts.clip = string.format('\\clip(%d,%d,%d,%d)', ax, clip_ay, bx, by)
			ass:smooth_curve(ax, ay, bx, by, self.heatmap, opts)
		end
	end

	-- Change draw order based on 'timeline_style' to keep the heatmap visible
	if is_line then
		draw_heatmap()
		draw_progress()
	else
		draw_progress()
		draw_heatmap()
	end

	-- BROCIN multi-range selections: selected segment uses stronger blue and a white outline.
	local brocin_ranges = mp.get_property_native('user-data/brocin_multi_ranges', {})
	-- Playhead editing target is deliberately not drawn as a selection.
	local brocin_explicit = {}
	for _, i in ipairs(mp.get_property_native('user-data/brocin_multi_mouse_selected', {}) or {}) do
		brocin_explicit[i] = true
	end
	local brocin_pending = mp.get_property_number('user-data/brocin_multi_pending', -1)
	if type(brocin_ranges) == 'table' and state.duration and state.duration > 0 then
		for i, range in ipairs(brocin_ranges) do
			local a, b = tonumber(range.start_at), tonumber(range.end_at)
			if a and b and a >= 0 and b > a then
				local ax = clamp(bax, t2x(clamp(0, a, state.duration)), bbx)
				local bx = clamp(bax, t2x(clamp(0, b, state.duration)), bbx)
				if bx > ax then
					local chosen = brocin_explicit[i] == true
					-- Only explicitly mouse-selected ranges receive selection highlighting.
					ass:rect(ax, fay, bx, fby, {color = chosen and 'FFB34A' or 'EC9431', opacity = chosen and 0.95 or 0.68})
					if fby - fay > 7 then
						local edge = math.min(3, (fby-fay)/5, (bx-ax)/2)
						ass:rect(ax, fay, bx, fay + edge, {color = chosen and 'FFFFFF' or 'FFAE43', opacity = 0.96})
						local boundary = math.min(math.max(2, math.floor(3 * state.scale)), (bx-ax)/2)
						ass:rect(ax, fay, ax+boundary, fby, {color='202020', opacity=1})
						ass:rect(bx-boundary, fay, bx, fby, {color='202020', opacity=1})
						if chosen then
							ass:rect(ax, fby-edge, bx, fby, {color='FFFFFF', opacity=0.95})
							ass:rect(ax, fay, ax+edge, fby, {color='FFFFFF', opacity=0.95})
							ass:rect(bx-edge, fay, bx, fby, {color='FFFFFF', opacity=0.95})
						end
					end
				end
			end
		end
		if brocin_pending >= 0 then
			local px = clamp(bax, t2x(clamp(0, brocin_pending, state.duration)), bbx)
			ass:rect(math.max(bax,px-2), fay, math.min(bbx,px+2), fby, {color='FFFFFF', opacity=1})
		end
	end

	-- BROCIN strong segment separators: independent of selected or editing state.
	if type(brocin_ranges) == 'table' and state.duration and state.duration > 0 then
		local marked = {}
		for _, range in ipairs(brocin_ranges) do
			for _, t in ipairs({range.start_at, range.end_at}) do
				if type(t) == 'number' and t > 0.00001 and t < state.duration - 0.00001 then
					local x = clamp(bax, t2x(t), bbx)
					local key = math.floor(x + 0.5)
					if not marked[key] then
						marked[key] = true
						self.brocin_boundaries[#self.brocin_boundaries+1] = {x=x, time=t}
						local width = math.max(2, math.floor(4 * state.scale))
						ass:rect(math.max(bax,x-width/2),fay,math.min(bbx,x+width/2),fby,{color='191919',opacity=1})
						local line = math.max(1, math.floor(state.scale))
						ass:rect(math.max(bax,x-line/2),fay,math.min(bbx,x+line/2),fby,{color='FFFFFF',opacity=0.98})
					end
				end
			end
		end
	end

	-- BROCIN blue clipping range: drawn over progress so both played and
	-- unplayed portions of the selection stay visibly blue.
	local brocin_in = mp.get_property_number('user-data/brocin_clip_start', -1)
	local brocin_out = mp.get_property_number('user-data/brocin_clip_end', -1)
	if brocin_in and brocin_out and brocin_in >= 0 and
		brocin_out > brocin_in and state.duration and state.duration > 0 then
		local selection_start = clamp(0, brocin_in, state.duration)
		local selection_end = clamp(0, brocin_out, state.duration)
		if selection_end > selection_start then
			local selection_ax = clamp(bax, t2x(selection_start), bbx)
			local selection_bx = clamp(bax, t2x(selection_end), bbx)
			if selection_bx > selection_ax then
				-- ASS color values are BGR. These shades render blue.
				ass:rect(selection_ax, fay, selection_bx, fby,
					{color = 'EC9431', opacity = 0.62})
				if fby - fay > 7 then
					local tip_height = math.min(3, (fby - fay) / 5)
					ass:rect(selection_ax, fay, selection_bx, fay + tip_height,
						{color = 'FFAE43', opacity = 0.96})
					ass:rect(selection_ax, fay, selection_ax + 2, fby,
						{color = 'FFAE43', opacity = 0.92})
					ass:rect(selection_bx - 2, fay, selection_bx, fby,
						{color = 'FFAE43', opacity = 0.92})
				end
			end
		end
	end

	-- Uncached ranges
	if state.uncached_ranges then
		local opts = {size = 80, anchor_y = fby}
		local texture_char = visibility > 0 and 'b' or 'a'
		local offset = opts.size / (visibility > 0 and 24 or 28)
		for _, range in ipairs(state.uncached_ranges) do
			if options.timeline_cache then
				local ax = range[1] < 0.5 and bax or math.floor(t2x(range[1]))
				local bx = range[2] > state.duration - 0.5 and bbx or math.ceil(t2x(range[2]))
				opts.color, opts.opacity, opts.anchor_x = 'ffffff', 0.4 - (0.2 * visibility), bax
				ass:texture(ax, fay, bx, fby, texture_char, opts)
				opts.color, opts.opacity, opts.anchor_x = '000000', 0.6 - (0.2 * visibility), bax + offset
				ass:texture(ax, fay, bx, fby, texture_char, opts)
			end
		end
	end

	-- Custom ranges
	for _, chapter_range in ipairs(state.chapter_ranges) do
		local rax = chapter_range.start < 0.1 and bax or t2x(chapter_range.start)
		local rbx = chapter_range['end'] > state.duration - 0.1 and bbx
			or t2x(math.min(chapter_range['end'], state.duration))
		ass:rect(rax, fay, rbx, fby, {color = chapter_range.color, opacity = chapter_range.opacity})
	end

	-- Chapters
	local hovered_chapter = nil
	if (config.opacity.chapters > 0 and (#state.chapters > 0 or state.ab_loop_a or state.ab_loop_b)) then
		local diamond_radius = math.min(math.max(1, foreground_size * 0.8), self.chapter_size)
		local diamond_radius_hovered = diamond_radius * 2
		local diamond_border = options.timeline_border and math.max(options.timeline_border, 1) or 1

		if diamond_radius > 0 then
			local function draw_chapter(time, radius)
				local chapter_x, chapter_y = t2x(time), fay - 1
				ass:new_event()
				ass:append(string.format(
					'{\\pos(0,0)\\rDefault\\an7\\blur0\\yshad0.01\\bord%f\\1c&H%s\\3c&H%s\\4c&H%s\\1a&H%X&\\3a&H00&\\4a&H00&}',
					diamond_border, fg, bg, bg, opacity_to_alpha(config.opacity.chapters)
				))
				ass:draw_start()
				ass:move_to(chapter_x - radius, chapter_y)
				ass:line_to(chapter_x, chapter_y - radius)
				ass:line_to(chapter_x + radius, chapter_y)
				ass:line_to(chapter_x, chapter_y + radius)
				ass:draw_stop()
			end

			if #state.chapters > 0 then
				-- Find hovered chapter indicator
				local closest_delta = math.huge

				if self.proximity_raw < diamond_radius_hovered then
					for i, chapter in ipairs(state.chapters) do
						local chapter_x, chapter_y = t2x(chapter.time), fay - 1
						local cursor_chapter_delta = math.sqrt((cursor.x - chapter_x) ^ 2 + (cursor.y - chapter_y) ^ 2)
						if cursor_chapter_delta <= diamond_radius_hovered and cursor_chapter_delta < closest_delta then
							hovered_chapter, closest_delta = chapter, cursor_chapter_delta
							self.is_hovered = true
						end
					end
				end

				for i, chapter in ipairs(state.chapters) do
					if chapter ~= hovered_chapter then draw_chapter(chapter.time, diamond_radius) end
					local circle = {point = {x = t2x(chapter.time), y = fay - 1}, r = diamond_radius_hovered}
					if visibility > 0 and chapter == hovered_chapter then
						cursor:zone('primary_down', circle, function()
							mp.commandv('seek', chapter.time, 'absolute+exact')
						end)
					end
				end

				-- Render hovered chapter above others
				if hovered_chapter then
					draw_chapter(hovered_chapter.time, diamond_radius_hovered)
					timestamp_gap = tooltip_gap + round(diamond_radius_hovered)
				else
					timestamp_gap = tooltip_gap + round(diamond_radius)
				end
			end

			-- A-B loop indicators
			local has_a, has_b = state.ab_loop_a and state.ab_loop_a >= 0, state.ab_loop_b and state.ab_loop_b > 0
			local ab_radius = round(math.min(math.max(8, foreground_size * 0.25), foreground_size))

			---@param time number
			---@param kind 'a'|'b'
			local function draw_ab_indicator(time, kind)
				local x = t2x(time)
				ass:new_event()
				ass:append(string.format(
					'{\\pos(0,0)\\rDefault\\an7\\blur0\\yshad0.01\\bord%f\\1c&H%s\\3c&H%s\\4c&H%s\\1a&H%X&\\3a&H00&\\4a&H00&}',
					diamond_border, fg, bg, bg, opacity_to_alpha(config.opacity.chapters)
				))
				ass:draw_start()
				ass:move_to(x, fby - ab_radius)
				if kind == 'b' then ass:line_to(x + 3, fby - ab_radius) end
				ass:line_to(x + (kind == 'a' and 0 or ab_radius), fby)
				ass:line_to(x - (kind == 'b' and 0 or ab_radius), fby)
				if kind == 'a' then ass:line_to(x - 3, fby - ab_radius) end
				ass:draw_stop()
			end

			if has_a then draw_ab_indicator(state.ab_loop_a, 'a') end
			if has_b then draw_ab_indicator(state.ab_loop_b, 'b') end
		end
	end

	local function draw_timeline_timestamp(x, y, align, timestamp, opts)
		opts.color, opts.border_color = fgt, fg
		opts.clip = '\\clip(' .. foreground_coordinates .. ')'
		local func = options.time_precision > 0 and ass.timestamp or ass.txt
		func(ass, x, y, align, timestamp, opts)
		opts.color, opts.border_color = bgt, bg
		opts.clip = '\\iclip(' .. foreground_coordinates .. ')'
		func(ass, x, y, align, timestamp, opts)
	end

	-- Time values
	if text_opacity > 0 then
		local time_opts = {size = self.font_size, opacity = text_opacity, border = options.text_border * state.scale}
		-- Upcoming cache time
		local cache_duration = state.cache_duration and state.cache_duration / state.speed or nil
		if cache_duration and options.buffered_time_threshold > 0
			and cache_duration < options.buffered_time_threshold then
			local margin = 5 * state.scale
			local x, align = fbx + margin, 4
			local cache_opts = {
				size = self.font_size * 0.8, opacity = text_opacity * 0.6, border = options.text_border * state.scale,
			}
			local human = round(cache_duration) .. 's'
			local width = text_width(human, cache_opts)
			local time_width = timestamp_width(state.time_human, time_opts)
			local time_width_end = timestamp_width(state.destination_time_human, time_opts)
			local min_x, max_x = bax + spacing + margin + time_width, bbx - spacing - margin - time_width_end
			if x < min_x then x = min_x elseif x + width > max_x then x, align = max_x, 6 end
			draw_timeline_timestamp(x, fcy, align, human, cache_opts)
		end

		-- Elapsed time
		if state.time_human then
			draw_timeline_timestamp(bax + spacing, fcy, 4, state.time_human, time_opts)
		end

		-- End time
		if state.destination_time_human then
			draw_timeline_timestamp(bbx - spacing, fcy, 6, state.destination_time_human, time_opts)
		end
	end

	-- Hovered time and chapter
	local rendered_thumbnail = false
	if (self.proximity_raw <= 0 or self.pressed or hovered_chapter) and not Elements:v('speed', 'dragging') then
		local cursor_x = hovered_chapter and t2x(hovered_chapter.time) or cursor.x
		local hovered_seconds = hovered_chapter and hovered_chapter.time or self:get_time_at_x(cursor.x)

		-- Cursor line
		-- 0.5 to switch when the pixel is half filled in
		local color = ((fax - 0.5) < cursor_x and cursor_x < (fbx + 0.5)) and bg or fg
		local ax, ay, bx, by = cursor_x - 0.5, fay, cursor_x + 0.5, fby
		ass:rect(ax, ay, bx, by, {color = color, opacity = 0.33})
		local tooltip_anchor = {ax = ax, ay = ay - self.top_border, bx = bx, by = by}

		-- Timestamp
		local opts = {
			size = self.font_size, offset = timestamp_gap, margin = tooltip_gap, timestamp = options.time_precision > 0,
		}
		local hovered_time_human = format_time(hovered_seconds, state.duration)
		opts.width_overwrite = timestamp_width(hovered_time_human, opts)
		tooltip_anchor = ass:tooltip(tooltip_anchor, hovered_time_human, opts)

		-- Thumbnail
		if not thumbnail.disabled
			and (not self.pressed or self.pressed.distance < 5)
			and thumbnail.width ~= 0
			and thumbnail.height ~= 0
		then
			local border = math.ceil(math.max(2, state.radius / 2) * state.scale)
			local thumb_x_margin, thumb_y_margin = border + tooltip_gap + bax, border + tooltip_gap
			local thumb_width, thumb_height = thumbnail.width, thumbnail.height
			local thumb_x = round(clamp(
				thumb_x_margin,
				cursor_x - thumb_width / 2,
				display.width - thumb_width - thumb_x_margin
			))
			local thumb_y = round(tooltip_anchor.ay - thumb_y_margin - thumb_height)
			local ax, ay = (thumb_x - border), (thumb_y - border)
			local bx, by = (thumb_x + thumb_width + border), (thumb_y + thumb_height + border)
			ass:rect(ax, ay, bx, by, {
				color = bg,
				border = 1,
				opacity = {main = config.opacity.thumbnail, border = 0.08 * config.opacity.thumbnail},
				border_color = fg,
				radius = state.radius,
			})
			local thumb_seconds = (state.rebase_start_time == false and state.start_time) and
				(hovered_seconds - state.start_time) or hovered_seconds
			mp.commandv('script-message-to', 'thumbfast', 'thumb', thumb_seconds, thumb_x, thumb_y)
			self.has_thumbnail, rendered_thumbnail = true, true
			tooltip_anchor.ay = ay
		end

		-- Chapter title
		if config.opacity.chapters > 0 and #state.chapters > 0 then
			local _, chapter = itable_find(state.chapters, function(c) return hovered_seconds >= c.time end,
				#state.chapters, 1)
			if chapter and not chapter.is_end_only then
				ass:tooltip(tooltip_anchor, chapter.title_wrapped, {
					size = self.font_size,
					offset = tooltip_gap,
					responsive = false,
					bold = true,
					width_overwrite = chapter.title_wrapped_width * self.font_size,
					lines = chapter.title_lines,
					margin = tooltip_gap,
				})
			end
		end
	end

	-- Clear thumbnail
	if not rendered_thumbnail then self:clear_thumbnail() end

	return ass
end

return Timeline
