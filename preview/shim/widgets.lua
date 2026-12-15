-- The widget half of the WoW API: frames, textures, font strings, anchors,
-- scripts and events. Everything is kept as plain Lua state; once per frame the
-- visible regions are resolved to screen rectangles and handed to the page
-- (preview/main.js), which draws them as absolutely positioned elements.

local js = require "js"
local host = js.global.__wowhost
local sfmt = __rawformat

local W = {
	frames = {}, byId = {}, roots = {}, events = {}, onUpdate = {}, onSize = {}, timers = {},
	gen = 1, dirty = true, now = 0, mx = 0, my = 0, sw = 1024, sh = 768, nextId = 0,
	fonts = {}, templates = {},
}
WowShim = W

local function touch()
	W.gen = W.gen + 1
	W.dirty = true
end
W.touch = touch

local function traceback(e) return debug.traceback(tostring(e), 2) end
function W.call(fn, ...)
	local ok, err = xpcall(fn, traceback, ...)
	if not ok then host:error(tostring(err)) end
	return ok
end

local function class(parent)
	local c = setmetatable({}, { __index = parent })
	c.__index = c
	return c
end

local STRATA = {
	WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
	FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local ORDER = { TOPLEFT = 1, TOP = 2, TOPRIGHT = 3, LEFT = 4, CENTER = 5, RIGHT = 6, BOTTOMLEFT = 7, BOTTOM = 8, BOTTOMRIGHT = 9 }
local POINTS = {
	TOPLEFT = { 0, 1 }, TOP = { 0.5, 1 }, TOPRIGHT = { 1, 1 },
	LEFT = { 0, 0.5 }, CENTER = { 0.5, 0.5 }, RIGHT = { 1, 0.5 },
	BOTTOMLEFT = { 0, 0 }, BOTTOM = { 0.5, 0 }, BOTTOMRIGHT = { 1, 0 },
}

-------------------------------------------------------------------------------
-- Region: anything with anchors and a size
-------------------------------------------------------------------------------
local Region = class()
W.Region = Region

local function newRegion(cls, objType, parent, name)
	W.nextId = W.nextId + 1
	local r = setmetatable({
		_id = W.nextId, _objType = objType, _parent = parent, _name = name,
		_points = {}, _shown = true, _alpha = 1,
	}, cls)
	W.byId[r._id] = r
	if name then _G[name] = r end
	return r
end

function Region:GetName() return self._name end
function Region:GetDebugName() return self._name or (self._objType .. "#" .. self._id) end
function Region:GetObjectType() return self._objType end
function Region:IsObjectType(t)
	local c = getmetatable(self)
	while c do
		if c.__type == t then return true end
		c = getmetatable(c) and getmetatable(c).__index
	end
	return false
end
function Region:IsForbidden() return false end
function Region:GetParent() return self._parent end

function Region:ClearAllPoints()
	if #self._points > 0 then self._points = {}; touch() end
end
function Region:ClearPoint(point)
	for i, p in ipairs(self._points) do
		if p.point == point then table.remove(self._points, i); touch(); return end
	end
end

local function lookup(obj)
	if type(obj) == "string" then return _G[obj] end
	return obj
end

function Region:SetPoint(point, a, b, c, d)
	point = tostring(point):upper()
	if not POINTS[point] then error("SetPoint: unknown point " .. point, 2) end
	local rel, relPoint, x, y
	if type(a) == "number" then
		rel, relPoint, x, y = self._parent, point, a, b
	elseif a == nil then
		if type(b) == "string" then rel, relPoint, x, y = false, b, c, d   -- relative to the screen
		else rel, relPoint, x, y = self._parent, point, nil, nil end
	else
		rel = lookup(a)
		if type(b) == "number" then relPoint, x, y = point, b, c
		else relPoint, x, y = b or point, c, d end
	end
	relPoint = tostring(relPoint):upper()
	if not POINTS[relPoint] then error("SetPoint: unknown relative point " .. relPoint, 2) end
	local entry = { point = point, rel = rel or false, relPoint = relPoint, x = x or 0, y = y or 0 }
	for i, p in ipairs(self._points) do
		if p.point == point then self._points[i] = entry; self._sorted = nil; touch(); return end
	end
	self._points[#self._points + 1] = entry
	self._sorted = nil
	touch()
end

function Region:SetAllPoints(rel)
	rel = lookup(rel) or self._parent or false
	self._points = {
		{ point = "TOPLEFT", rel = rel, relPoint = "TOPLEFT", x = 0, y = 0 },
		{ point = "BOTTOMRIGHT", rel = rel, relPoint = "BOTTOMRIGHT", x = 0, y = 0 },
	}
	touch()
end

function Region:GetNumPoints() return #self._points end
function Region:GetPoint(i)
	local p = self._points[i or 1]
	if not p then return nil end
	return p.point, p.rel or nil, p.relPoint, p.x, p.y
end

function Region:SetSize(w, h) self._width, self._height = w, h; touch() end
function Region:SetWidth(w) self._width = w; touch() end
function Region:SetHeight(h) self._height = h; touch() end

function Region:_iw() return 0 end
function Region:_ih() return 0 end

local function resolve(r)
	if r._gen == W.gen then return end
	if r._busy then return end
	r._busy = true
	local l, b, w, h
	local nopos = false
	if r == W.UIParent then
		l, b, w, h = 0, 0, W.sw, W.sh
	elseif r._scrollOf then
		local sf = r._scrollOf
		resolve(sf)
		w, h = r._width or 0, r._height or 0
		l = sf._l - (sf._hscroll or 0)
		b = sf._b + sf._h + (sf._vscroll or 0) - h
	elseif r._thumbOf then
		local s = r._thumbOf
		resolve(s)
		w, h = r._width or 16, r._height or 24
		local range = s._maxValue - s._minValue
		local frac = range > 0 and (s._value - s._minValue) / range or 0
		if s._orientation == "HORIZONTAL" then
			l = s._l + frac * (s._w - w)
			b = s._b + (s._h - h) / 2
		else
			l = s._l + (s._w - w) / 2
			b = s._b + s._h - h - frac * (s._h - h)
		end
	else
		local ew, eh = r._width, r._height
		if ew and ew <= 0 then ew = nil end
		if eh and eh <= 0 then eh = nil end
		local points = r._points
		if #points == 0 and r._fillParent and r._parent then
			local p = r._parent
			resolve(p)
			l, b, w, h = p._l, p._b, ew or p._w, eh or p._h
		else
			local left, right, cx, top, bottom, cy
			-- When two anchors disagree (LEFT and RIGHT at different heights) the game
			-- keeps the one that comes first in its own point order, not the last one set.
			-- (GetPoint keeps the order they were set in, so a sorted copy is used here.)
			if #points > 1 then
				local sorted = r._sorted
				if not sorted or r._sortedFrom ~= points or #sorted ~= #points then
					sorted = {}
					for i = 1, #points do sorted[i] = points[i] end
					table.sort(sorted, function(a, b) return ORDER[a.point] < ORDER[b.point] end)
					r._sorted, r._sortedFrom = sorted, points
				end
				points = sorted
			end
			for i = 1, #points do
				local p = points[i]
				local rel = p.rel or W.UIParent
				resolve(rel)
				local f = POINTS[p.relPoint]
				local tx = (rel._l or 0) + (rel._w or 0) * f[1] + p.x
				local ty = (rel._b or 0) + (rel._h or 0) * f[2] + p.y
				local pf = POINTS[p.point]
				if pf[1] == 0 then left = left or tx elseif pf[1] == 1 then right = right or tx else cx = cx or tx end
				if pf[2] == 0 then bottom = bottom or ty elseif pf[2] == 1 then top = top or ty else cy = cy or ty end
			end
			local fixedW = ew ~= nil
			if left and right then
				l, w, fixedW = left, right - left, true
			elseif left and cx then
				l, w, fixedW = left, (cx - left) * 2, true
			elseif right and cx then
				w, fixedW = (right - cx) * 2, true
				l = right - w
			else
				w = ew or r:_iw()
				if left then l = left elseif right then l = right - w elseif cx then l = cx - w / 2 end
			end
			if w < 0 then w = 0 end
			if top and bottom then
				b, h = bottom, top - bottom
			else
				h = eh or r:_ih(w, fixedW)
				if bottom then b = bottom elseif top then b = top - h elseif cy then b = cy - h / 2 end
			end
			if h < 0 then h = 0 end
			if l == nil or b == nil then nopos = true; l, b = l or 0, b or 0 end
			if r._clamped and not nopos then
				if l + w > W.sw then l = W.sw - w end
				if l < 0 then l = 0 end
				if b < 0 then b = 0 end
				if b + h > W.sh then b = W.sh - h end
			end
		end
	end
	r._l, r._b, r._w, r._h, r._nopos = l, b, w, h, nopos
	r._busy = false
	r._gen = W.gen
end
W.resolve = resolve

function Region:GetWidth() resolve(self); return self._w end
function Region:GetHeight() resolve(self); return self._h end
function Region:GetSize() resolve(self); return self._w, self._h end
function Region:GetLeft() resolve(self); return self._l end
function Region:GetRight() resolve(self); return self._l + self._w end
function Region:GetBottom() resolve(self); return self._b end
function Region:GetTop() resolve(self); return self._b + self._h end
function Region:GetCenter() resolve(self); return self._l + self._w / 2, self._b + self._h / 2 end
function Region:GetRect() resolve(self); return self._l, self._b, self._w, self._h end
function Region:GetScaledRect() return self:GetRect() end

function Region:Show() if not self._shown then self._shown = true; touch() end end
function Region:Hide() if self._shown then self._shown = false; touch() end end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:IsShown() return self._shown end
function Region:IsVisible()
	local r = self
	while r do
		if not r._shown then return false end
		r = r._parent
	end
	return true
end

function Region:SetAlpha(a) self._alpha = a or 1; touch() end
function Region:GetAlpha() return self._alpha end
function Region:GetEffectiveAlpha()
	local a, r = 1, self
	while r do a = a * r._alpha; r = r._parent end
	return a
end
function Region:SetScale(s) self._scale = s end
function Region:GetScale() return self._scale or 1 end
function Region:GetEffectiveScale() return 1 end
function Region:SetIgnoreParentAlpha() end
function Region:SetIgnoreParentScale() end

function Region:IsMouseOver(top, bottom, left, right)
	if not self:IsVisible() then return false end
	resolve(self)
	local x, y = W.mx, W.my
	return x >= self._l + (left or 0) and x <= self._l + self._w + (right or 0)
		and y >= self._b + (bottom or 0) and y <= self._b + self._h + (top or 0)
end

-------------------------------------------------------------------------------
-- Fonts
-------------------------------------------------------------------------------
local Font = class()
Font.__type = "Font"
function Font:GetFont() return self._file, self._size, self._flags end
function Font:SetFont(file, size, flags) self._file, self._size, self._flags = file, size, flags or ""; touch() end
function Font:GetTextColor() return self._tr, self._tg, self._tb, self._ta end
function Font:SetTextColor(r, g, b, a) self._tr, self._tg, self._tb, self._ta = r, g, b, a or 1; touch() end
function Font:GetName() return self._name end
function Font:GetFontObject() return self end
function Font:SetShadowColor() end
function Font:SetShadowOffset() end
function Font:GetObjectType() return "Font" end

function W.CreateFont(name, file, size, r, g, b, flags)
	local f = setmetatable({ _name = name, _file = file, _size = size, _flags = flags or "", _tr = r, _tg = g, _tb = b, _ta = 1, _shadow = true }, Font)
	W.fonts[name] = f
	_G[name] = f
	return f
end

local function fontObject(f)
	if type(f) == "string" then return W.fonts[f] or _G[f] end
	return f
end

-------------------------------------------------------------------------------
-- FontString
-------------------------------------------------------------------------------
local FontString = class(Region)
FontString.__type = "FontString"
W.FontString = FontString

local measureCache = {}
local function measure(fs, width)
	local text = fs._text
	if text == "" then text = " " end
	local key = fs._file .. "|" .. fs._size .. "|" .. fs._flags .. "|" .. (fs._spacing or 0) .. "|" .. (width or 0)
	local c = measureCache[key]
	if not c then c = {}; measureCache[key] = c end
	local v = c[text]
	if not v then
		if width then
			v = host:measureH(text, fs._file, fs._size, fs._flags, width, fs._spacing or 0)
		else
			v = host:measureW(text, fs._file, fs._size, fs._flags)
		end
		c[text] = v
	end
	return v
end

function FontString:_iw()
	if self._text == "" then return 0 end
	return measure(self)
end
function FontString:_ih(w, fixedW)
	if fixedW and self._wrap and w > 0 then return measure(self, w) end
	return measure(self, 100000)
end

local function applyFont(fs, fo)
	fo = fontObject(fo)
	if not fo then return end
	fs._fontObject = fo
	fs._file, fs._size, fs._flags = fo._file, fo._size, fo._flags
	fs._tr, fs._tg, fs._tb, fs._ta = fo._tr, fo._tg, fo._tb, fo._ta
	fs._shadow = fo._shadow
	touch()
end

function FontString:SetFontObject(fo) applyFont(self, fo) end
function FontString:GetFontObject() return self._fontObject end
function FontString:SetFont(file, size, flags)
	self._file, self._size, self._flags = file or self._file, size or self._size, flags or ""
	touch()
	return true
end
function FontString:GetFont() return self._file, self._size, self._flags end
function FontString:SetText(t)
	t = t == nil and "" or tostring(t)
	if t ~= self._text then self._text = t; touch() end
end
function FontString:SetFormattedText(fmt, ...) self:SetText(string.format(fmt, ...)) end
function FontString:GetText() return self._text ~= "" and self._text or nil end
function FontString:SetTextColor(r, g, b, a) self._tr, self._tg, self._tb, self._ta = r, g, b, a or 1; touch() end
function FontString:GetTextColor() return self._tr, self._tg, self._tb, self._ta end
FontString.SetVertexColor = FontString.SetTextColor
function FontString:SetJustifyH(j) self._justifyH = j; touch() end
function FontString:SetJustifyV(j) self._justifyV = j; touch() end
function FontString:GetJustifyH() return self._justifyH end
function FontString:GetJustifyV() return self._justifyV end
function FontString:SetWordWrap(w) self._wrap = w and true or false; touch() end
function FontString:CanWordWrap() return self._wrap end
function FontString:SetNonSpaceWrap() end
function FontString:SetIndentedWordWrap() end
function FontString:SetMaxLines(n) self._maxLines = n; touch() end
function FontString:SetSpacing(s) self._spacing = s; touch() end
function FontString:GetSpacing() return self._spacing or 0 end
function FontString:SetShadowColor() end
function FontString:SetShadowOffset() end
function FontString:SetTextScale() end
function FontString:SetDrawLayer(layer, sub) self._layer, self._sub = layer, sub or 0; touch() end
function FontString:GetDrawLayer() return self._layer, self._sub end
function FontString:GetUnboundedStringWidth() return self:_iw() end
function FontString:GetStringWidth()
	-- one-line text reports its full width, also when the region cuts it off
	local w = self:_iw()
	if not self._wrap then return w end
	resolve(self)
	if self._w > 0 and self._w < w then return self._w end
	return w
end
function FontString:GetWrappedWidth() return self:GetStringWidth() end
function FontString:GetStringHeight()
	resolve(self)
	if self._wrap and self._w > 0 then return measure(self, self._w) end
	return measure(self, 100000)
end
function FontString:GetLineHeight() return self._size end
function FontString:GetNumLines()
	return math.max(1, math.floor(self:GetStringHeight() / (self._size * 1.1) + 0.5))
end
function FontString:IsTruncated()
	if self._text == "" then return false end
	resolve(self)
	if not self._wrap then return self:_iw() > self._w + 0.5 end
	return self._w > 0 and measure(self, self._w) > self._h + 0.5 and self._h > 0
end

-------------------------------------------------------------------------------
-- Texture
-------------------------------------------------------------------------------
local Texture = class(Region)
Texture.__type = "Texture"
W.Texture = Texture

local function texPath(p)
	return (tostring(p):gsub("\\", "/"):gsub("%.[Bb][Ll][Pp]$", ""):gsub("%.[Tt][Gg][Aa]$", ""):gsub("%.[Pp][Nn][Gg]$", ""):lower())
end

function Texture:SetTexture(a, b, c, d)
	if type(a) == "number" and type(b) == "number" then return self:SetColorTexture(a, b, c, d) end
	if a == nil then self._kind = nil
	elseif type(a) == "number" then self._kind, self._file = "id", tostring(a)
	else self._kind, self._file, self._rawFile = "file", texPath(a), a end
	touch()
	return true
end
function Texture:GetTexture() return self._rawFile end
function Texture:SetColorTexture(r, g, b, a)
	self._kind = "color"
	self._cr, self._cg, self._cb, self._ca = r, g, b, a or 1
	self._gradient = nil
	touch()
end
function Texture:SetAtlas(name)
	self._kind, self._file = "atlas", tostring(name)
	touch()
end
function Texture:GetAtlas() return self._kind == "atlas" and self._file or nil end
function Texture:SetTexCoord(a, b, c, d, e, f, g, h)
	if e then self._tc = { a, e, b, d }   -- 8-value form: bounding box only, rotation is not drawn
	else self._tc = { a, b, c, d } end
	touch()
end
function Texture:GetTexCoord()
	local t = self._tc
	if not t then return 0, 0, 0, 1, 1, 0, 1, 1 end
	return t[1], t[3], t[1], t[4], t[2], t[3], t[2], t[4]
end
function Texture:SetVertexColor(r, g, b, a) self._vr, self._vg, self._vb, self._va = r, g, b, a or 1; touch() end
function Texture:GetVertexColor() return self._vr or 1, self._vg or 1, self._vb or 1, self._va or 1 end
function Texture:SetGradient(orientation, c1, c2)
	if type(c1) ~= "table" or type(c2) ~= "table" then error("SetGradient: expected two colors", 2) end
	self._gradient = { orientation, c1.r, c1.g, c1.b, c1.a or 1, c2.r, c2.g, c2.b, c2.a or 1 }
	touch()
end
function Texture:SetBlendMode(m) self._blend = m; touch() end
function Texture:GetBlendMode() return self._blend or "BLEND" end
function Texture:SetDesaturated(v) self._desat = v and true or false; touch() end
function Texture:IsDesaturated() return self._desat or false end
function Texture:SetDesaturation(v) self._desat = (v or 0) > 0; touch() end
function Texture:SetDrawLayer(layer, sub) self._layer, self._sub = layer, sub or 0; touch() end
function Texture:GetDrawLayer() return self._layer, self._sub end
function Texture:SetRotation() end
function Texture:SetHorizTile(v) self._tileH = v; touch() end
function Texture:SetVertTile(v) self._tileV = v; touch() end
function Texture:SetSnapToPixelGrid() end
function Texture:SetTexelSnappingBias() end
function Texture:SetMask() end
function Texture:AddMaskTexture() end

-------------------------------------------------------------------------------
-- Frame
-------------------------------------------------------------------------------
local Frame = class(Region)
Frame.__type = "Frame"
W.Frame = Frame

local function run(frame, script, ...)
	local fn = frame._scripts[script]
	if fn then W.call(fn, frame, ...) end
end
W.run = run

function Frame:CreateTexture(name, layer, template, sub)
	local t = newRegion(Texture, "Texture", self, name)
	t._layer, t._sub = layer or "ARTWORK", sub or 0
	t._fillParent = true
	self._regions[#self._regions + 1] = t
	touch()
	return t
end
function Frame:CreateMaskTexture(...) return self:CreateTexture(...) end

function Frame:CreateFontString(name, layer, template)
	local fs = newRegion(FontString, "FontString", self, name)
	fs._layer, fs._sub = layer or "ARTWORK", 0
	fs._text, fs._justifyH, fs._justifyV, fs._wrap = "", "CENTER", "MIDDLE", true
	applyFont(fs, template or "GameFontNormal")
	self._regions[#self._regions + 1] = fs
	touch()
	return fs
end

local MOUSE_SCRIPTS = { OnEnter = true, OnLeave = true, OnMouseDown = true, OnMouseUp = true, OnDragStart = true }
function Frame:SetScript(name, fn)
	self._scripts[name] = fn
	if name == "OnUpdate" then W.onUpdate[self] = fn and true or nil
	elseif name == "OnSizeChanged" then
		W.onSize[self] = fn and true or nil
		resolve(self)
		self._lastW, self._lastH = self._w, self._h
	elseif fn and MOUSE_SCRIPTS[name] then self._mouse = true
	elseif fn and name == "OnMouseWheel" then self._wheel = true end
	touch()
end
function Frame:GetScript(name) return self._scripts[name] end
function Frame:HasScript() return true end
function Frame:HookScript(name, hook)
	local old = self._scripts[name]
	self:SetScript(name, old and function(...) old(...); hook(...) end or hook)
end

function Frame:RegisterEvent(event)
	local set = W.events[event]
	if not set then set = {}; W.events[event] = set end
	set[self] = true
	return true
end
function Frame:RegisterUnitEvent(event) return self:RegisterEvent(event) end
function Frame:UnregisterEvent(event)
	if W.events[event] then W.events[event][self] = nil end
end
function Frame:UnregisterAllEvents()
	for _, set in pairs(W.events) do set[self] = nil end
end
function Frame:IsEventRegistered(event) return W.events[event] and W.events[event][self] or false end

function W.fire(event, ...)
	local set = W.events[event]
	if not set then return end
	local list = {}
	for frame in pairs(set) do list[#list + 1] = frame end
	table.sort(list, function(a, b) return a._id < b._id end)
	for _, frame in ipairs(list) do run(frame, "OnEvent", event, ...) end
end

local function parentVisible(frame)
	local p = frame._parent
	return not p or p:IsVisible()
end
local function fireVisibility(frame, script)
	run(frame, script)
	if script == "OnShow" and frame._autoFocus and frame.SetFocus then frame:SetFocus() end
	for _, c in ipairs(frame._children) do
		if c._shown then fireVisibility(c, script) end
	end
end
function Frame:Show()
	if self._shown then return end
	self._shown = true
	touch()
	if parentVisible(self) then fireVisibility(self, "OnShow") end
end
function Frame:Hide()
	if not self._shown then return end
	local was = parentVisible(self)
	self._shown = false
	touch()
	if was then fireVisibility(self, "OnHide") end
end

local function effectiveStrata(frame)
	while frame do
		if frame._strata then return frame._strata end
		frame = frame._parent
	end
	return "MEDIUM"
end
function Frame:SetFrameStrata(s) self._strata = s; touch() end
function Frame:GetFrameStrata() return effectiveStrata(self) end
function Frame:SetFixedFrameStrata() end
function Frame:SetFixedFrameLevel() end
local function shiftLevel(frame, delta)
	frame._level = frame._level + delta
	for _, c in ipairs(frame._children) do shiftLevel(c, delta) end
end
function Frame:SetFrameLevel(n)
	shiftLevel(self, math.max(0, n or 0) - self._level)
	touch()
end
function Frame:GetFrameLevel() return self._level end
function Frame:Raise()
	local top = self
	local strata = effectiveStrata(self)
	local maxLevel = -1
	local function scan(f, skip)
		if f == skip then return end
		if f._shown and effectiveStrata(f) == strata and f._level > maxLevel then maxLevel = f._level end
		for _, c in ipairs(f._children) do scan(c, skip) end
	end
	for _, root in ipairs(W.roots) do scan(root, top) end
	if maxLevel >= self._level and maxLevel < 9000 then shiftLevel(self, maxLevel + 1 - self._level) end
	touch()
end
function Frame:Lower() end
function Frame:SetToplevel(v) self._toplevel = v and true or false end
function Frame:IsToplevel() return self._toplevel or false end

function Frame:EnableMouse(v) self._mouse = v and true or false; touch() end
function Frame:IsMouseEnabled() return self._mouse or false end
Frame.SetMouseClickEnabled = Frame.EnableMouse
function Frame:SetMouseMotionEnabled() end
function Frame:EnableMouseWheel(v) self._wheel = v and true or false end
function Frame:IsMouseWheelEnabled() return self._wheel or false end
function Frame:EnableKeyboard(v) self._keyboard = v and true or false end
function Frame:IsKeyboardEnabled() return self._keyboard or false end
function Frame:SetPropagateKeyboardInput(v) self._propagateKeys = v and true or false end
function Frame:SetHitRectInsets(l, r, t, b) self._hit = { l or 0, r or 0, t or 0, b or 0 }; touch() end
function Frame:SetMovable(v) self._movable = v and true or false end
function Frame:IsMovable() return self._movable or false end
function Frame:SetResizable(v) self._resizable = v and true or false end
function Frame:IsResizable() return self._resizable or false end
function Frame:SetUserPlaced() end
function Frame:SetDontSavePosition() end
function Frame:SetClampedToScreen(v) self._clamped = v and true or false; touch() end
function Frame:SetClampRectInsets() end
function Frame:SetResizeBounds(minW, minH, maxW, maxH) self._bounds = { minW, minH, maxW, maxH } end
function Frame:SetMinResize(w, h) self._bounds = self._bounds or {}; self._bounds[1], self._bounds[2] = w, h end
function Frame:SetMaxResize(w, h) self._bounds = self._bounds or {}; self._bounds[3], self._bounds[4] = w, h end
function Frame:RegisterForDrag(...)
	self._drag = {}
	for i = 1, select("#", ...) do self._drag[(select(i, ...))] = true end
	self._mouse = true
end
function Frame:SetClipsChildren(v) self._clips = v and true or false; touch() end
function Frame:DoesClipChildren() return self._clips or false end
function Frame:SetID(id) self._userId = id end
function Frame:GetID() return self._userId or 0 end
function Frame:SetAttribute(k, v) self._attributes = self._attributes or {}; self._attributes[k] = v end
function Frame:GetAttribute(k) return self._attributes and self._attributes[k] end
function Frame:GetChildren() return unpack(self._children) end
function Frame:GetNumChildren() return #self._children end
function Frame:GetRegions() return unpack(self._regions) end
function Frame:GetNumRegions() return #self._regions end

local function anchorToScreen(frame)
	resolve(frame)
	local l, top = frame._l, frame._b + frame._h
	frame._points = { { point = "TOPLEFT", rel = false, relPoint = "BOTTOMLEFT", x = l, y = top } }
	touch()
end
function Frame:StartMoving()
	anchorToScreen(self)
	local p = self._points[1]
	W.moving = { frame = self, dx = p.x - W.mx, dy = p.y - W.my }
end
function Frame:StartSizing(point)
	local w, h = self:GetSize()
	anchorToScreen(self)
	W.sizing = { frame = self, point = point or "BOTTOMRIGHT", w = w, h = h, mx = W.mx, my = W.my }
end
function Frame:StopMovingOrSizing()
	if W.moving and W.moving.frame == self then W.moving = nil end
	if W.sizing and W.sizing.frame == self then W.sizing = nil end
end

function Frame:SetParent(parent)
	parent = lookup(parent)
	local old = self._parent
	if old == parent then return end
	local list = old and old._children or W.roots
	for i, c in ipairs(list) do if c == self then table.remove(list, i); break end end
	self._parent = parent
	list = parent and parent._children or W.roots
	list[#list + 1] = self
	touch()
end

-- Backdrop (BackdropTemplate). Every frame has it here, with or without the template.
function Frame:SetBackdrop(info)
	if info then
		local ins = info.insets or {}
		self._backdrop = {
			bg = info.bgFile and texPath(info.bgFile), edge = info.edgeFile and texPath(info.edgeFile),
			tile = info.tile and true or false, tileSize = info.tileSize or 0, edgeSize = info.edgeSize or 0,
			l = ins.left or 0, r = ins.right or 0, t = ins.top or 0, b = ins.bottom or 0, raw = info,
		}
		self._bdColor = self._bdColor or { 1, 1, 1, 1 }
		self._bdBorder = self._bdBorder or { 1, 1, 1, 1 }
	else
		self._backdrop = nil
	end
	touch()
end
function Frame:ApplyBackdrop() end
function Frame:ClearBackdrop() self._backdrop = nil; touch() end
function Frame:GetBackdrop() return self._backdrop and self._backdrop.raw end
function Frame:SetBackdropColor(r, g, b, a) self._bdColor = { r, g, b, a or 1 }; touch() end
function Frame:GetBackdropColor() return unpack(self._bdColor or { 1, 1, 1, 1 }) end
function Frame:SetBackdropBorderColor(r, g, b, a) self._bdBorder = { r, g, b, a or 1 }; touch() end
function Frame:GetBackdropBorderColor() return unpack(self._bdBorder or { 1, 1, 1, 1 }) end
BackdropTemplateMixin = {
	SetBackdrop = Frame.SetBackdrop, GetBackdrop = Frame.GetBackdrop, ApplyBackdrop = Frame.ApplyBackdrop,
	ClearBackdrop = Frame.ClearBackdrop, SetBackdropColor = Frame.SetBackdropColor,
	GetBackdropColor = Frame.GetBackdropColor, SetBackdropBorderColor = Frame.SetBackdropBorderColor,
	GetBackdropBorderColor = Frame.GetBackdropBorderColor,
}

-------------------------------------------------------------------------------
-- Button / CheckButton
-------------------------------------------------------------------------------
local Button = class(Frame)
Button.__type = "Button"
W.Button = Button

local function stateTexture(self, role, tex, layer)
	local key = "_tex_" .. role
	local t = self[key]
	if type(tex) == "table" then
		t = tex
	elseif tex ~= nil then
		if not t then
			t = self:CreateTexture(nil, layer or "ARTWORK")
			t:SetAllPoints(self)
		end
		t:SetTexture(tex)
	elseif t then
		t._kind = nil
	end
	if t then t._role = role end
	self[key] = t
	touch()
	return t
end
function Button:SetNormalTexture(tex) stateTexture(self, "normal", tex) end
function Button:GetNormalTexture() return self._tex_normal end
function Button:SetPushedTexture(tex) stateTexture(self, "pushed", tex) end
function Button:GetPushedTexture() return self._tex_pushed end
function Button:SetDisabledTexture(tex) stateTexture(self, "disabled", tex) end
function Button:GetDisabledTexture() return self._tex_disabled end
function Button:SetHighlightTexture(tex, blend)
	local t = stateTexture(self, "highlight", tex, "HIGHLIGHT")
	if t then t._layer = "HIGHLIGHT"; t._blend = blend or t._blend or "ADD" end
end
function Button:GetHighlightTexture() return self._tex_highlight end
function Button:ClearNormalTexture() stateTexture(self, "normal", nil) end
function Button:ClearPushedTexture() stateTexture(self, "pushed", nil) end
function Button:ClearHighlightTexture() stateTexture(self, "highlight", nil) end
function Button:ClearDisabledTexture() stateTexture(self, "disabled", nil) end

function Button:GetFontString() return self._fs end
function Button:SetFontString(fs) self._fs = fs; fs._btnText = true end
local function buttonText(self)
	if not self._fs then
		local fs = self:CreateFontString(nil, "ARTWORK", self._normalFont or "GameFontNormal")
		fs:SetPoint("CENTER", 0, 0)
		fs._btnText = true
		self._fs = fs
	end
	return self._fs
end
function Button:SetText(t) buttonText(self):SetText(t) end
function Button:SetFormattedText(fmt, ...) buttonText(self):SetText(string.format(fmt, ...)) end
function Button:GetText() return self._fs and self._fs:GetText() end
function Button:GetTextWidth() return self._fs and self._fs:GetStringWidth() or 0 end
function Button:GetTextHeight() return self._fs and self._fs:GetStringHeight() or 0 end
function Button:SetNormalFontObject(fo)
	self._normalFont = fontObject(fo)
	if self._fs then applyFont(self._fs, fo) end
end
function Button:GetNormalFontObject() return self._normalFont end
function Button:SetHighlightFontObject(fo) self._highlightFont = fontObject(fo); touch() end
function Button:SetDisabledFontObject(fo) self._disabledFont = fontObject(fo); touch() end
function Button:SetPushedTextOffset() end

function Button:Enable() self:SetEnabled(true) end
function Button:Disable() self:SetEnabled(false) end
function Button:SetEnabled(v)
	v = v and true or false
	if self._enabled ~= v then
		self._enabled = v
		if not v then self._pressed = false end
		touch()
	end
end
function Button:IsEnabled() return self._enabled end
function Button:SetMotionScriptsWhileDisabled(v) self._motionWhileDisabled = v and true or false end
function Button:RegisterForClicks(...)
	self._clicks = {}
	for i = 1, select("#", ...) do self._clicks[(select(i, ...))] = true end
end
function Button:SetButtonState(state, lock)
	self._pressed = state == "PUSHED"
	touch()
end
function Button:GetButtonState()
	if not self._enabled then return "DISABLED" end
	return self._pressed and "PUSHED" or "NORMAL"
end
function Button:LockHighlight() self._hlLock = true; touch() end
function Button:UnlockHighlight() self._hlLock = false; touch() end

function Button:_toggle() end
function Button:Click(button, down)
	if not self._enabled then return end
	button = button or "LeftButton"
	run(self, "PreClick", button, down or false)
	self:_toggle()
	local atts = self._attributes
	if atts and atts.type == "click" and atts.clickbutton and atts.clickbutton.Click then
		atts.clickbutton:Click(button)
	end
	run(self, "OnClick", button, down or false)
	run(self, "PostClick", button, down or false)
end

local CheckButton = class(Button)
CheckButton.__type = "CheckButton"
W.CheckButton = CheckButton
function CheckButton:SetChecked(v) self._checked = v and true or false; touch() end
function CheckButton:GetChecked() return self._checked or false end
function CheckButton:_toggle() self._checked = not self._checked; touch() end
function CheckButton:SetCheckedTexture(tex) stateTexture(self, "checked", tex, "OVERLAY") end
function CheckButton:GetCheckedTexture() return self._tex_checked end
function CheckButton:SetDisabledCheckedTexture(tex) stateTexture(self, "dischecked", tex, "OVERLAY") end
function CheckButton:GetDisabledCheckedTexture() return self._tex_dischecked end

-------------------------------------------------------------------------------
-- EditBox
-------------------------------------------------------------------------------
local EditBox = class(Frame)
EditBox.__type = "EditBox"
W.EditBox = EditBox

function EditBox:SetText(t)
	t = t == nil and "" or tostring(t)
	if t == self._text then return end
	self._text = t
	touch()
	run(self, "OnTextChanged", false)
end
function EditBox:GetText() return self._text end
function EditBox:SetNumber(n) self:SetText(n) end
function EditBox:GetNumber() return tonumber(self._text) or 0 end
function EditBox:GetNumLetters() return #self._text end
function EditBox:Insert(t) self:SetText(self._text .. tostring(t)) end
function EditBox:SetAutoFocus(v) self._autoFocus = v and true or false end
function EditBox:SetFocus()
	if W.focusBox == self then return end
	local old = W.focusBox
	W.focusBox = self
	touch()
	if old then run(old, "OnEditFocusLost") end
	run(self, "OnEditFocusGained")
end
function EditBox:ClearFocus()
	if W.focusBox ~= self then return end
	W.focusBox = nil
	touch()
	run(self, "OnEditFocusLost")
end
function EditBox:HasFocus() return W.focusBox == self end
function EditBox:SetMaxLetters(n) self._maxLetters = n; touch() end
function EditBox:GetMaxLetters() return self._maxLetters or 0 end
function EditBox:SetMaxBytes() end
function EditBox:SetNumeric(v) self._numeric = v and true or false; touch() end
function EditBox:IsNumeric() return self._numeric or false end
function EditBox:SetMultiLine(v) self._multiLine = v and true or false; touch() end
function EditBox:IsMultiLine() return self._multiLine or false end
function EditBox:SetTextInsets(l, r, t, b) self._insets = { l or 0, r or 0, t or 0, b or 0 }; touch() end
function EditBox:SetFontObject(fo) applyFont(self, fo) end
function EditBox:GetFontObject() return self._fontObject end
function EditBox:SetFont(file, size, flags) self._file, self._size, self._flags = file, size, flags or ""; touch() end
function EditBox:GetFont() return self._file, self._size, self._flags end
function EditBox:SetTextColor(r, g, b, a) self._tr, self._tg, self._tb, self._ta = r, g, b, a or 1; touch() end
function EditBox:GetTextColor() return self._tr, self._tg, self._tb, self._ta end
function EditBox:SetJustifyH(j) self._justifyH = j; touch() end
function EditBox:HighlightText() end
function EditBox:SetCursorPosition() end
function EditBox:GetCursorPosition() return #self._text end
function EditBox:SetHistoryLines() end
function EditBox:SetAltArrowKeyMode() end
function EditBox:SetCountInvisibleLetters() end
function EditBox:SetBlinkSpeed() end
function EditBox:SetPassword() end
function EditBox:SetEnabled(v) self._enabled = v and true or false; touch() end
function EditBox:Enable() self:SetEnabled(true) end
function EditBox:Disable() self:SetEnabled(false) end
function EditBox:IsEnabled() return self._enabled end

-------------------------------------------------------------------------------
-- Slider / ScrollFrame
-------------------------------------------------------------------------------
local Slider = class(Frame)
Slider.__type = "Slider"
W.Slider = Slider
function Slider:SetMinMaxValues(a, b)
	self._minValue, self._maxValue = a or 0, b or 0
	touch()
	self:SetValue(self._value)
end
function Slider:GetMinMaxValues() return self._minValue, self._maxValue end
function Slider:SetValue(v, user)
	v = tonumber(v) or 0
	local step = self._step
	if step and step > 0 then v = self._minValue + math.floor((v - self._minValue) / step + 0.5) * step end
	if v < self._minValue then v = self._minValue end
	if v > self._maxValue then v = self._maxValue end
	if v == self._value then return end
	self._value = v
	touch()
	run(self, "OnValueChanged", v, user or false)
end
function Slider:GetValue() return self._value end
function Slider:SetValueStep(s) self._step = s end
function Slider:GetValueStep() return self._step or 0 end
function Slider:SetStepsPerPage() end
function Slider:SetObeyStepOnDrag() end
function Slider:SetOrientation(o) self._orientation = tostring(o):upper(); touch() end
function Slider:GetOrientation() return self._orientation end
function Slider:SetThumbTexture(tex)
	local t = self._thumb
	if type(tex) == "table" then t = tex
	else
		t = t or self:CreateTexture(nil, "OVERLAY")
		t:SetTexture(tex)
	end
	t._thumbOf = self
	self._thumb = t
	touch()
end
function Slider:GetThumbTexture() return self._thumb end
function Slider:SetEnabled(v) self._enabled = v and true or false; touch() end
function Slider:Enable() self:SetEnabled(true) end
function Slider:Disable() self:SetEnabled(false) end
function Slider:IsEnabled() return self._enabled end

local ScrollFrame = class(Frame)
ScrollFrame.__type = "ScrollFrame"
W.ScrollFrame = ScrollFrame
function ScrollFrame:SetScrollChild(child)
	if self._scrollChild then self._scrollChild._scrollOf = nil end
	self._scrollChild = child
	if child then
		child._scrollOf = self
		if child._parent ~= self then child:SetParent(self) end
	end
	touch()
end
function ScrollFrame:GetScrollChild() return self._scrollChild end
function ScrollFrame:SetVerticalScroll(v) self._vscroll = v or 0; touch() end
function ScrollFrame:GetVerticalScroll() return self._vscroll or 0 end
function ScrollFrame:SetHorizontalScroll(v) self._hscroll = v or 0; touch() end
function ScrollFrame:GetHorizontalScroll() return self._hscroll or 0 end
function ScrollFrame:GetVerticalScrollRange()
	local c = self._scrollChild
	if not c then return 0 end
	return math.max(0, c:GetHeight() - self:GetHeight())
end
function ScrollFrame:GetHorizontalScrollRange()
	local c = self._scrollChild
	if not c then return 0 end
	return math.max(0, c:GetWidth() - self:GetWidth())
end
function ScrollFrame:UpdateScrollChildRect() end

-------------------------------------------------------------------------------
-- CreateFrame
-------------------------------------------------------------------------------
local CLASSES = {
	Frame = Frame, Button = Button, CheckButton = CheckButton, EditBox = EditBox,
	Slider = Slider, ScrollFrame = ScrollFrame, GameTooltip = Frame, StatusBar = Frame,
	Cooldown = Frame, Model = Frame, PlayerModel = Frame, MessageFrame = Frame, SimpleHTML = Frame,
}

function CreateFrame(frameType, name, parent, template, id)
	local cls = CLASSES[frameType]
	if not cls then error("CreateFrame: unsupported frame type " .. tostring(frameType), 2) end
	parent = lookup(parent)
	local f = newRegion(cls, frameType, parent, name)
	f._children, f._regions, f._scripts = {}, {}, {}
	f._level = parent and parent._level + 1 or 1
	if not parent then f._strata = "MEDIUM" end
	f._userId = id
	if cls == Button or cls == CheckButton then
		f._enabled, f._mouse, f._clicks = true, true, { LeftButtonUp = true }
	elseif cls == EditBox then
		f._enabled, f._mouse, f._text, f._autoFocus, f._justifyH = true, true, "", true, "LEFT"
		applyFont(f, "ChatFontNormal")
	elseif cls == Slider then
		f._enabled, f._mouse, f._minValue, f._maxValue, f._value, f._orientation = true, true, 0, 0, 0, "VERTICAL"
	elseif cls == ScrollFrame then
		f._clips = true
	end
	local list = parent and parent._children or W.roots
	list[#list + 1] = f
	W.frames[#W.frames + 1] = f
	if template then
		for t in tostring(template):gmatch("[^,%s]+") do
			local apply = W.templates[t]
			if apply then apply(f)
			else host:warn("template not emulated: " .. t) end
		end
	end
	touch()
	return f
end

function EnumerateFrames(prev)
	if not prev then return W.frames[1] end
	for i, f in ipairs(W.frames) do
		if f == prev then return W.frames[i + 1] end
	end
end

function GetCursorPosition() return W.mx, W.my end
function GetScreenWidth() return W.sw end
function GetScreenHeight() return W.sh end
function GetMouseFocus() return W.focus end
function GetMouseFoci() return { W.focus } end

-------------------------------------------------------------------------------
-- Timers
-------------------------------------------------------------------------------
C_Timer = {}
local function addTimer(sec, fn, iterations)
	local t = { at = W.now + (sec or 0), every = sec or 0, fn = fn, left = iterations }
	function t:Cancel() self.cancelled = true end
	function t:IsCancelled() return self.cancelled or false end
	W.timers[#W.timers + 1] = t
	return t
end
function C_Timer.After(sec, fn) addTimer(sec, fn, 1) end
function C_Timer.NewTimer(sec, fn) return addTimer(sec, fn, 1) end
function C_Timer.NewTicker(sec, fn, iterations) return addTimer(sec, fn, iterations or false) end

local function runTimers()
	local due = {}
	local keep = {}
	for _, t in ipairs(W.timers) do
		if t.cancelled then
			-- dropped
		elseif t.at <= W.now then
			due[#due + 1] = t
			if t.left == false or (t.left and t.left > 1) then
				if t.left then t.left = t.left - 1 end
				t.at = W.now + math.max(t.every, 0.01)
				keep[#keep + 1] = t
			end
		else
			keep[#keep + 1] = t
		end
	end
	W.timers = keep
	for _, t in ipairs(due) do
		if not t.cancelled then W.call(t.fn, t) end
	end
end

-------------------------------------------------------------------------------
-- Input (called from the page)
-------------------------------------------------------------------------------
local function click(frame, button)
	if not frame._enabled then return end
	local now = W.now
	if frame._scripts.OnDoubleClick and frame._lastClick and frame._lastButton == button and now - frame._lastClick < 0.35 then
		frame._lastClick = nil
		run(frame, "OnDoubleClick", button)
		return
	end
	frame._lastClick, frame._lastButton = now, button
	frame:Click(button, false)
end

local function sliderFromCursor(s)
	resolve(s)
	local thumb = s._thumb
	local frac
	if s._orientation == "HORIZONTAL" then
		local tw = thumb and (thumb._width or 16) or 0
		frac = (W.mx - s._l - tw / 2) / math.max(1, s._w - tw)
	else
		local th = thumb and (thumb._height or 24) or 0
		frac = (s._b + s._h - th / 2 - W.my) / math.max(1, s._h - th)
	end
	frac = math.max(0, math.min(1, frac))
	s:SetValue(s._minValue + frac * (s._maxValue - s._minValue), true)
end

local input = {}

function input.enter(frame)
	if W.focus == frame then return end
	W.focus = frame
	touch()
	if frame._enabled ~= false or frame._motionWhileDisabled then run(frame, "OnEnter", true) end
end
function input.leave(frame)
	if W.focus ~= frame then return end
	W.focus = nil
	touch()
	if frame._enabled ~= false or frame._motionWhileDisabled then run(frame, "OnLeave", true) end
end
function input.down(frame, button)
	W.fire("GLOBAL_MOUSE_DOWN", button)
	if not frame then return end
	local top = frame
	while top do
		if top._toplevel then top:Raise(); break end
		top = top._parent
	end
	W.pressed, W.pressedButton = frame, button
	if frame._objType == "Slider" then
		if frame._enabled and button == "LeftButton" then W.sliderDrag = frame; sliderFromCursor(frame) end
		return
	end
	if frame._enabled == false then return end
	if frame._clicks then frame._pressed = true; touch() end
	run(frame, "OnMouseDown", button)
	if frame._clicks and frame._clicks[button .. "Down"] then click(frame, button) end
	if frame._drag and frame._drag[button] then W.dragCandidate = { frame = frame, x = W.mx, y = W.my, button = button } end
end
function input.up(frame, button)
	W.fire("GLOBAL_MOUSE_UP", button)
	local pressed = W.pressed
	W.pressed, W.sliderDrag, W.dragCandidate = nil, nil, nil
	if not pressed then return end
	local dragging = W.dragging == pressed
	W.dragging = nil
	if pressed._pressed then pressed._pressed = false; touch() end
	if pressed._enabled ~= false then
		run(pressed, "OnMouseUp", button)
		if dragging then
			run(pressed, "OnDragStop")
		elseif frame == pressed and pressed._clicks and pressed._clicks[button .. "Up"] then
			click(pressed, button)
		end
	end
	W.moving, W.sizing = nil, nil
end
function input.wheel(frame, delta)
	while frame do
		if frame._wheel and frame._scripts.OnMouseWheel then
			run(frame, "OnMouseWheel", delta)
			return
		end
		frame = frame._parent
	end
end
function input.text(frame, value)
	if frame._text == value then return end
	frame._text = value
	touch()
	run(frame, "OnTextChanged", true)
end
function input.focus(frame)
	if frame.SetFocus then frame:SetFocus() end
end
function input.blur(frame)
	if frame.ClearFocus then frame:ClearFocus() end
end
function input.enterkey(frame) run(frame, "OnEnterPressed") end
function input.esckey(frame)
	if frame._scripts.OnEscapePressed then run(frame, "OnEscapePressed") else frame:ClearFocus() end
end
function input.key(_, key)
	local list = {}
	for _, f in ipairs(W.frames) do
		if f._keyboard and f._scripts.OnKeyDown and f:IsVisible() then list[#list + 1] = f end
	end
	table.sort(list, function(a, b)
		local sa, sb = STRATA[effectiveStrata(a)], STRATA[effectiveStrata(b)]
		if sa ~= sb then return sa > sb end
		return a._level > b._level
	end)
	for _, f in ipairs(list) do
		run(f, "OnKeyDown", key)
		if not f._propagateKeys then return end
	end
	if key == "ESCAPE" then
		for _, name in ipairs(UISpecialFrames or {}) do
			local f = _G[name]
			if f and f.IsShown and f:IsShown() then f:Hide() end
		end
	end
end

function W.dispatch(kind, id, a)
	local frame = id and W.byId[id] or nil
	local fn = input[kind]
	if fn then W.call(fn, frame, a) end
end

-------------------------------------------------------------------------------
-- Per-frame tick: cursor, drags, timers, OnUpdate, OnSizeChanged, draw
-------------------------------------------------------------------------------
local function jstr(s)
	return '"' .. tostring(s):gsub('[%c"\\]', function(c)
		if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" end
		return sfmt("\\u%04x", c:byte())
	end) .. '"'
end

local out, n
local function emit(s) n = n + 1; out[n] = s end

local function head(key, id, t, x, y, w, h, z, a, clip)
	local s = sfmt('%s%d|{"t":"%s","id":%d,"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"z":%.0f,"a":%.3f',
		key, id, t, id, x, y, w, h, z, a)
	if clip then s = s .. sfmt(',"c":[%.2f,%.2f,%.2f,%.2f]', clip[1], clip[2], clip[3], clip[4]) end
	return s
end

local function col(r, g, b, a) return sfmt("[%.3f,%.3f,%.3f,%.3f]", r or 1, g or 1, b or 1, a or 1) end

local function roleVisible(r, owner)
	local role = r._role
	if not role then
		if r._layer == "HIGHLIGHT" then return W.focus == owner or owner._hlLock end
		return true
	end
	local enabled = owner._enabled ~= false
	if role == "normal" then
		if owner._pressed and owner._tex_pushed and owner._tex_pushed._kind then return false end
		if not enabled and owner._tex_disabled and owner._tex_disabled._kind then return false end
		return true
	elseif role == "pushed" then return owner._pressed and enabled
	elseif role == "disabled" then return not enabled
	elseif role == "highlight" then return enabled and (W.focus == owner or owner._hlLock) or false
	elseif role == "checked" then
		return owner._checked and (enabled or not (owner._tex_dischecked and owner._tex_dischecked._kind)) or false
	elseif role == "dischecked" then return owner._checked and not enabled or false
	end
	return true
end

local function drawRegion(r, owner, base, alpha, clip)
	if not r._shown or not roleVisible(r, owner) then return end
	resolve(r)
	if r._nopos or r._w <= 0 or r._h <= 0 then return end
	local x, y, w, h = r._l, W.sh - r._b - r._h, r._w, r._h
	local z = base + (LAYER[r._layer] or 3) * 100 + (r._sub or 0) + 8
	local a = alpha * r._alpha
	if r._objType == "FontString" then
		if r._text == "" then return end
		local cr, cg, cb, ca = r._tr, r._tg, r._tb, r._ta
		if r._btnText then
			local fo = (owner._enabled == false and owner._disabledFont)
				or ((W.focus == owner or owner._hlLock) and owner._highlightFont) or nil
			if fo then cr, cg, cb, ca = fo._tr, fo._tg, fo._tb, fo._ta end
		end
		emit(head("s", r._id, "s", x, y, w, h, z, a, clip) .. sfmt(',"s":%s,"ff":%s,"fs":%.2f,"fl":%s,"col":%s,"jh":"%s","jv":"%s","wr":%d,"sp":%.1f,"sh":%d}',
			jstr(r._text), jstr(r._file), r._size, jstr(r._flags or ""), col(cr, cg, cb, ca),
			r._justifyH or "CENTER", r._justifyV or "MIDDLE", r._wrap and 1 or 0, r._spacing or 0, r._shadow and 1 or 0))
	else
		local kind = r._kind
		if not kind then return end
		local s = head("x", r._id, "x", x, y, w, h, z, a, clip)
		if r._gradient and kind == "color" then
			local g = r._gradient
			s = s .. sfmt(',"k":"g","o":"%s","c1":%s,"c2":%s', tostring(g[1]):sub(1, 1), col(g[2], g[3], g[4], g[5]), col(g[6], g[7], g[8], g[9]))
		elseif kind == "color" then
			s = s .. sfmt(',"k":"c","col":%s', col(r._cr, r._cg, r._cb, r._ca))
		else
			s = s .. sfmt(',"k":"%s","f":%s', kind == "file" and "f" or "a", jstr(r._file))
			if r._tc then s = s .. sfmt(',"tc":[%.5f,%.5f,%.5f,%.5f]', r._tc[1], r._tc[2], r._tc[3], r._tc[4]) end
		end
		if r._vr then s = s .. ',"vc":' .. col(r._vr, r._vg, r._vb, r._va) end
		if r._blend and r._blend ~= "BLEND" then s = s .. ',"bl":"' .. r._blend .. '"' end
		if r._desat then s = s .. ',"ds":1' end
		emit(s .. "}")
	end
end

local function intersect(clip, x, y, w, h)
	if not clip then return { x, y, w, h } end
	local l, t = math.max(clip[1], x), math.max(clip[2], y)
	local r, b = math.min(clip[1] + clip[3], x + w), math.min(clip[2] + clip[4], y + h)
	return { l, t, math.max(0, r - l), math.max(0, b - t) }
end

local function draw(frame, alpha, clip, strata)
	if not frame._shown then return end
	resolve(frame)
	alpha = alpha * frame._alpha
	local st = frame._strata and STRATA[frame._strata] or strata
	local base = st * 1e9 + frame._level * 1e5
	local x, y, w, h = frame._l, W.sh - frame._b - frame._h, frame._w, frame._h
	if not frame._nopos and w > 0 and h > 0 then
		local bd = frame._backdrop
		if bd and (bd.bg or bd.edge) then
			local s = head("b", frame._id, "b", x, y, w, h, base + 1, alpha, clip)
			if bd.bg then
				s = s .. sfmt(',"bg":%s,"bgc":%s,"tile":%d,"ts":%.1f,"ins":[%.1f,%.1f,%.1f,%.1f]',
					jstr(bd.bg), col(unpack(frame._bdColor)), bd.tile and 1 or 0, bd.tileSize, bd.l, bd.r, bd.t, bd.b)
			end
			if bd.edge and bd.edgeSize > 0 then
				s = s .. sfmt(',"ed":%s,"es":%.1f,"ec":%s', jstr(bd.edge), bd.edgeSize, col(unpack(frame._bdBorder)))
			end
			emit(s .. "}")
		end
		if frame._objType == "EditBox" then
			local ins = frame._insets or { 0, 0, 0, 0 }
			emit(head("e", frame._id, "e", x + ins[1], y + ins[3], w - ins[1] - ins[2], h - ins[3] - ins[4], base + 350, alpha, clip)
				.. sfmt(',"s":%s,"ff":%s,"fs":%.2f,"col":%s,"jh":"%s","fo":%d,"max":%d,"num":%d,"en":%d}',
					jstr(frame._text), jstr(frame._file), frame._size, col(frame._tr, frame._tg, frame._tb, frame._ta),
					frame._justifyH or "LEFT", W.focusBox == frame and 1 or 0, frame._maxLetters or 0,
					frame._numeric and 1 or 0, frame._enabled and 1 or 0))
		elseif frame._mouse or frame._wheel then
			local hit = frame._hit
			local mx, my, mw, mh = x, y, w, h
			if hit then mx, my, mw, mh = x + hit[1], y + hit[3], w - hit[1] - hit[2], h - hit[3] - hit[4] end
			emit(head("m", frame._id, "m", mx, my, mw, mh, base, 1, clip) .. sfmt(',"btn":%d}', frame._clicks and frame._enabled and 1 or 0))
		end
	end
	local regions = frame._regions
	for i = 1, #regions do drawRegion(regions[i], frame, base, alpha, clip) end
	local childClip = clip
	if frame._clips then childClip = intersect(clip, x, y, w, h) end
	local children = frame._children
	for i = 1, #children do draw(children[i], alpha, childClip, st) end
end

function W.serialize()
	out, n = {}, 0
	for _, root in ipairs(W.roots) do draw(root, 1, nil, STRATA.MEDIUM) end
	return table.concat(out, "\n")
end

local function sizeChanges()
	for _ = 1, 4 do
		local changed = false
		for frame in pairs(W.onSize) do
			resolve(frame)
			if frame._w ~= frame._lastW or frame._h ~= frame._lastH then
				frame._lastW, frame._lastH = frame._w, frame._h
				changed = true
				run(frame, "OnSizeChanged", frame._w, frame._h)
			end
		end
		if not changed then return end
	end
end

function W.tick(now, mx, my, sw, sh)
	local elapsed = math.max(0, now - W.now)
	W.now = now
	if sw ~= W.sw or sh ~= W.sh then W.sw, W.sh = sw, sh; touch() end
	if mx ~= W.mx or my ~= W.my then
		W.mx, W.my = mx, my
		local c = W.dragCandidate
		if c and (math.abs(mx - c.x) > 3 or math.abs(my - c.y) > 3) then
			W.dragCandidate = nil
			W.dragging = c.frame
			W.call(run, c.frame, "OnDragStart", c.button)
		end
		local m = W.moving
		if m then
			local p = m.frame._points[1]
			if p then p.x, p.y = mx + m.dx, my + m.dy; touch() end
		end
		local s = W.sizing
		if s then
			local w, h = s.w, s.h
			if s.point:find("RIGHT") then w = s.w + (mx - s.mx) end
			if s.point:find("BOTTOM") then h = s.h - (my - s.my) end
			local bnd = s.frame._bounds
			if bnd then
				if bnd[1] and w < bnd[1] then w = bnd[1] end
				if bnd[2] and h < bnd[2] then h = bnd[2] end
				if bnd[3] and bnd[3] > 0 and w > bnd[3] then w = bnd[3] end
				if bnd[4] and bnd[4] > 0 and h > bnd[4] then h = bnd[4] end
			end
			s.frame:SetSize(w, h)
		end
		if W.sliderDrag then W.call(sliderFromCursor, W.sliderDrag) end
	end
	runTimers()
	local list = {}
	for frame in pairs(W.onUpdate) do
		if frame:IsVisible() then list[#list + 1] = frame end
	end
	table.sort(list, function(a, b) return a._id < b._id end)
	for _, frame in ipairs(list) do run(frame, "OnUpdate", elapsed) end
	sizeChanges()
	if W.focusBox and not W.focusBox:IsVisible() then W.focusBox:ClearFocus() end
	if W.dirty then
		W.dirty = false
		local ok, res = xpcall(W.serialize, traceback)
		if ok then host:render(res) else host:error(tostring(res)) end
	end
end

function GetTime() return W.now end
