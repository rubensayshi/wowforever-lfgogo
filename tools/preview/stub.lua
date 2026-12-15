-- A fake WoW client, just enough to load an addon by its .toc, lay out its
-- frames the way the client does (anchors, sizes, strata, levels, layers) and
-- dump every visible frame, texture and string as JSON for render.mjs.
--
-- Run with LuaJIT (Lua 5.1 semantics, like the game). Exposes the global `S`
-- (stub helpers for scenes and adapters); see README.md.

local S = {}
_G.S = S
S.W, S.H = 1280, 800
S.now = 1000
S.missingGlobals, S.missingMethods, S.prints, S.logLines = {}, {}, {}, {}
S.logCount = 0

local unpack = unpack or table.unpack

-------------------------------------------------------------------------------
-- Ghost: what an unknown method returns, so a call on it never crashes.
-------------------------------------------------------------------------------
local ghost
ghost = setmetatable({}, { __index = function() return ghost end, __call = function() return nil end })
S.ghost = ghost

-------------------------------------------------------------------------------
-- Objects
-------------------------------------------------------------------------------
local seq = 0
S.frames = {}          -- every frame, in creation order
local Methods = {}     -- [kind] = method table
S.Methods = Methods

local function metatableFor(kind)
	local m = Methods[kind]
	return { __index = function(_, k)
		local f = m[k]
		if f ~= nil then return f end
		if type(k) == "string" and k:match("^%u") then
			local key = kind .. ":" .. k
			if not S.missingMethods[key] then S.missingMethods[key] = true end
			return ghost
		end
	end }
end

local function inherit(child, parent)
	local t = setmetatable({}, { __index = parent })
	Methods[child] = t
	return t
end

local Region = {}
Methods.Region = Region
local Frame = inherit("Frame", Region)
local Button = inherit("Button", Frame)
local CheckButton = inherit("CheckButton", Button)
local EditBox = inherit("EditBox", Frame)
local Slider = inherit("Slider", Frame)
local ScrollFrame = inherit("ScrollFrame", Frame)
local Texture = inherit("Texture", Region)
local FontString = inherit("FontString", Region)
local MTS = {}
for _, k in ipairs({ "Frame", "Button", "CheckButton", "EditBox", "Slider", "ScrollFrame", "Texture", "FontString" }) do
	MTS[k] = metatableFor(k)
end
MTS.StatusBar, MTS.Cooldown, MTS.Model, MTS.GameTooltip = MTS.Frame, MTS.Frame, MTS.Frame, MTS.Frame
MTS.SimpleHTML, MTS.MessageFrame, MTS.ScrollingMessageFrame = MTS.Frame, MTS.Frame, MTS.Frame

local function newObj(kind, parent)
	seq = seq + 1
	local o = { __kind = kind, __seq = seq, __points = {}, __shown = true, __alpha = 1, __parent = parent }
	return setmetatable(o, MTS[kind] or MTS.Frame)
end

-------------------------------------------------------------------------------
-- Text measuring (shared rules with render.mjs: keep them in step)
-------------------------------------------------------------------------------
local function charW(c, size)
	if c == " " then return size * 0.28 end
	if c:match("^[il%.,'!|:;%[%]%(%)]$") then return size * 0.3 end
	if c:match("^[mwMW]$") then return size * 0.82 end
	if c:match("^%u$") then return size * 0.64 end
	if c:match("^%d$") then return size * 0.55 end
	if #c >= 3 then return size * 0.95 end   -- CJK and other wide scripts
	return size * 0.52
end

-- Splits a string into visible pieces: { text = "abc" } and { icon = size }
local function visiblePieces(s, size)
	local out = {}
	local i, n = 1, #s
	local buf = {}
	while i <= n do
		local c = s:sub(i, i)
		if c == "|" then
			local nx = s:sub(i + 1, i + 1)
			if nx == "c" then i = i + 10
			elseif nx == "r" then i = i + 2
			elseif nx == "n" then buf[#buf + 1] = "\n"; i = i + 2
			elseif nx == "|" then buf[#buf + 1] = "|"; i = i + 2
			elseif nx == "T" or nx == "A" then
				local close = s:find("|" .. (nx == "T" and "t" or "a"), i + 2, true)
				local body = s:sub(i + 2, (close or n) - 1)
				local h = tonumber(body:match("^[^:]*:(%d+)")) or 0
				if h == 0 then h = size end
				buf[#buf + 1] = "\1" .. h .. "\1"
				i = (close or n) + 2
			else buf[#buf + 1] = c; i = i + 1 end
		else
			local len = 1
			local b = c:byte()
			if b >= 0xF0 then len = 4 elseif b >= 0xE0 then len = 3 elseif b >= 0xC0 then len = 2 end
			buf[#buf + 1] = s:sub(i, i + len - 1)
			i = i + len
		end
	end
	return buf
end

function S.textWidth(s, size)
	local w, best = 0, 0
	for _, c in ipairs(visiblePieces(s or "", size)) do
		if c == "\n" then best = math.max(best, w); w = 0
		elseif c:sub(1, 1) == "\1" then w = w + tonumber(c:match("%d+")) + 1
		else w = w + charW(c, size) end
	end
	return math.max(best, w)
end

-- Greedy word wrap on the raw text (codes kept), returns lines.
function S.wrap(s, size, width)
	local lines = {}
	for para in ((s or "") .. "\n"):gmatch("(.-)\n") do
		if not width or S.textWidth(para, size) <= width then
			lines[#lines + 1] = para
		else
			local cur = ""
			for word in para:gmatch("%S+") do
				local try = cur == "" and word or (cur .. " " .. word)
				if cur ~= "" and S.textWidth(try, size) > width then
					lines[#lines + 1] = cur
					cur = word
				else
					cur = try
				end
			end
			lines[#lines + 1] = cur
		end
	end
	return lines
end

-------------------------------------------------------------------------------
-- Fonts
-------------------------------------------------------------------------------
local FONTS = {}
S.fonts = FONTS
local function Font(name, size, r, g, b)
	local fo = { __font = true, name = name, size = size, color = { r, g, b, 1 } }
	function fo:GetFont() return "Fonts\\FRIZQT__.TTF", self.size, "" end
	function fo:SetFont(_, sz) if sz then self.size = sz end end
	function fo:GetTextColor() return unpack(self.color) end
	function fo:SetTextColor(r2, g2, b2, a2) self.color = { r2, g2, b2, a2 or 1 } end
	function fo:CopyFontObject(o) if type(o) == "string" then o = FONTS[o] end; if o then self.size = o.size; self.color = { unpack(o.color) } end end
	function fo:GetName() return self.name end
	function fo:SetJustifyH() end
	function fo:SetJustifyV() end
	function fo:SetShadowOffset() end
	function fo:SetShadowColor() end
	function fo:SetSpacing() end
	FONTS[name] = fo
	_G[name] = fo
	return fo
end
local GOLD, WHITE, GREY = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }
for _, d in ipairs({
	{ "GameFontNormal", 12, GOLD }, { "GameFontNormalSmall", 10, GOLD }, { "GameFontNormalLarge", 16, GOLD },
	{ "GameFontNormalHuge", 20, GOLD }, { "GameFontNormalMed3", 14, GOLD }, { "GameFontNormalTiny", 9, GOLD },
	{ "GameFontHighlight", 12, WHITE }, { "GameFontHighlightSmall", 10, WHITE }, { "GameFontHighlightLarge", 16, WHITE },
	{ "GameFontHighlightMedium", 14, WHITE }, { "GameFontHighlightHuge", 20, WHITE }, { "GameFontWhite", 12, WHITE },
	{ "GameFontWhiteSmall", 10, WHITE }, { "GameFontHighlightLeft", 12, WHITE }, { "GameFontNormalLeft", 12, GOLD },
	{ "GameFontDisable", 12, GREY }, { "GameFontDisableSmall", 10, GREY }, { "GameFontDisableLarge", 16, GREY },
	{ "GameFontGreen", 12, { 0.1, 1, 0.1 } }, { "GameFontGreenSmall", 10, { 0.1, 1, 0.1 } },
	{ "GameFontRed", 12, { 1, 0.1, 0.1 } }, { "GameFontRedSmall", 10, { 1, 0.1, 0.1 } },
	{ "GameTooltipText", 12, WHITE }, { "GameTooltipHeaderText", 14, WHITE }, { "GameTooltipTextSmall", 10, WHITE },
	{ "ChatFontNormal", 12, WHITE }, { "ChatFontSmall", 11, WHITE }, { "NumberFontNormal", 12, WHITE },
	{ "NumberFontNormalSmall", 10, WHITE }, { "SystemFont_Small", 10, WHITE }, { "SystemFont_Med1", 12, WHITE },
	{ "SystemFont_Large", 16, WHITE }, { "SystemFont_Shadow_Small", 10, WHITE }, { "SystemFont_Shadow_Med1", 12, WHITE },
	{ "QuestFont", 13, { 0.18, 0.12, 0.06 } }, { "GameFontBlack", 12, { 0, 0, 0 } }, { "GameFontBlackSmall", 10, { 0, 0, 0 } },
}) do Font(d[1], d[2], d[3][1], d[3][2], d[3][3]) end

local function fontObj(fo)
	if type(fo) == "string" then
		if not FONTS[fo] then
			S.missingGlobals["font:" .. fo] = true
			Font(fo, 12, 1, 1, 1)
		end
		return FONTS[fo]
	end
	if type(fo) == "table" and fo.__font then return fo end
	return FONTS.GameFontNormal
end

function CreateFont(name)
	return Font(name or ("Font" .. (seq + 1)), 12, 1, 1, 1)
end

-------------------------------------------------------------------------------
-- Geometry
-------------------------------------------------------------------------------
local HF = { TOPLEFT = 0, LEFT = 0, BOTTOMLEFT = 0, TOP = 0.5, CENTER = 0.5, BOTTOM = 0.5, TOPRIGHT = 1, RIGHT = 1, BOTTOMRIGHT = 1 }
local VF = { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 0.5, CENTER = 0.5, RIGHT = 0.5, BOTTOMLEFT = 0, BOTTOM = 0, BOTTOMRIGHT = 0 }

local function lineH(fs) return math.floor(fs:__size() * 1.15 + 0.5) + (fs.__spacing or 0) end

-- rect = { l, b, w, h } in UIParent coordinates (y up)
local function rect(o, memo)
	if o == UIParent or o == WorldFrame then return { l = 0, b = 0, w = S.W, h = S.H } end
	memo = memo or {}
	local c = memo[o]
	if c ~= nil then return c or nil end
	memo[o] = false   -- in progress: a loop gives nil
	local pts = o.__points
	if #pts == 0 then return nil end
	local hs, vs = {}, {}
	for _, p in ipairs(pts) do
		local r = rect(p.rel or o.__parent or UIParent, memo)
		if r then
			local hp, vp = HF[p.point] or 0.5, VF[p.point] or 0.5
			hs[#hs + 1] = { f = hp, x = r.l + (HF[p.relPoint] or 0.5) * r.w + p.x }
			vs[#vs + 1] = { f = vp, y = r.b + (VF[p.relPoint] or 0.5) * r.h + p.y }
		end
	end
	if #hs == 0 then return nil end
	-- Like the client: two edges (left+right, top+bottom) give the size; else
	-- the explicit or natural size, placed by an edge, else by the centre.
	-- A centre anchor never stretches a frame that also has an edge anchor.
	local function solve(list, natural)
		local lo, hi, mid
		for _, a in ipairs(list) do
			local v = a.x or a.y
			if a.f == 0 then lo = lo or v elseif a.f == 1 then hi = hi or v else mid = mid or v end
		end
		if lo and hi and hi >= lo then return lo, hi - lo, true end
		local size = natural()
		if lo then return lo, size, false end
		if hi then return hi - size, size, false end
		return mid - size / 2, size, false
	end
	local l, w, wFromAnchors = solve(hs, function() return o:__naturalW() end)
	o.__layoutW = w
	local b, h = solve(vs, function() return o:__naturalH(w) end)
	if o.__clamped then
		if l + w > S.W then l = S.W - w end
		if l < 0 then l = 0 end
		if b < 0 then b = 0 end
		if b + h > S.H then b = S.H - h end
	end
	local res = { l = l, b = b, w = w, h = h, wFromAnchors = wFromAnchors }
	memo[o] = res
	return res
end
S.rect = rect

function Region:__naturalW() return self.__w or 0 end
function Region:__naturalH() return self.__h or 0 end
function FontString:__naturalW()
	if self.__w and self.__w > 0 then return self.__w end
	return math.ceil(S.textWidth(self.__text or "", self:__size()))
end
function FontString:__naturalH(w)
	if self.__h and self.__h > 0 then return self.__h end
	return #self:__lines(w) * lineH(self)
end
function FontString:__size() return self.__fontSize or fontObj(self.__font).size end
function FontString:__lines(w)
	local width = w or self.__w
	if self.__wrap == false or not width or width <= 0 then
		local lines = {}
		for line in ((self.__text or "") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
		return lines
	end
	return S.wrap(self.__text or "", self:__size(), width)
end

-------------------------------------------------------------------------------
-- Region methods (frames, textures and strings)
-------------------------------------------------------------------------------
function Region:GetObjectType() return self.__kind end
function Region:IsObjectType(t) return self.__kind == t or t == "Region" or t == "Frame" and self.__frame or t == "Button" and (self.__kind == "CheckButton") end
function Region:GetName() return self.__name end
function Region:GetDebugName() return self.__name or "?" end
function Region:GetParent() return self.__parent end
function Region:IsForbidden() return false end
function Region:IsProtected() return false end
function Region:SetPoint(point, rel, relPoint, x, y)
	if type(rel) == "number" then rel, relPoint, x, y = nil, nil, rel, relPoint
	elseif type(rel) == "table" and type(relPoint) == "number" then relPoint, x, y = nil, relPoint, x
	end
	if type(rel) == "string" then rel = _G[rel] end
	local p = { point = point, rel = rel, relPoint = relPoint or point, x = x or 0, y = y or 0 }
	for i, q in ipairs(self.__points) do
		if q.point == point then self.__points[i] = p; return end
	end
	self.__points[#self.__points + 1] = p
end
function Region:ClearAllPoints() self.__points = {} end
function Region:SetAllPoints(rel)
	if type(rel) == "string" then rel = _G[rel] end
	rel = rel or self.__parent
	self.__points = {}
	self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
	self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
end
function Region:GetNumPoints() return #self.__points end
function Region:GetPoint(i)
	local p = self.__points[i or 1]
	if not p then return nil end
	return p.point, p.rel or self.__parent, p.relPoint, p.x, p.y
end
function Region:GetPointByName(name)
	for _, p in ipairs(self.__points) do if p.point == name then return p.point, p.rel, p.relPoint, p.x, p.y end end
end
function Region:SetSize(w, h) self:SetWidth(w); self:SetHeight(h or w) end
function Region:SetWidth(w) self.__w = w end
function Region:SetHeight(h) self.__h = h end
function Region:GetWidth()
	local r = rect(self)
	if r then return r.w end
	return self.__w or 0
end
function Region:GetHeight()
	local r = rect(self)
	if r then return r.h end
	return self.__h or 0
end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:GetLeft() local r = rect(self); return r and r.l end
function Region:GetRight() local r = rect(self); return r and (r.l + r.w) end
function Region:GetBottom() local r = rect(self); return r and r.b end
function Region:GetTop() local r = rect(self); return r and (r.b + r.h) end
function Region:GetCenter() local r = rect(self); if r then return r.l + r.w / 2, r.b + r.h / 2 end end
function Region:GetRect() local r = rect(self); if r then return r.l, r.b, r.w, r.h end end
function Region:GetScaledRect() return self:GetRect() end
function Region:GetBoundsRect() return self:GetRect() end
function Region:IsRectValid() return rect(self) ~= nil end
function Region:IsAnchoringRestricted() return false end
function Region:GetScale() return 1 end
function Region:SetScale(s) self.__scale = s end
function Region:GetEffectiveScale() return 1 end
function Region:SetAlpha(a) self.__alpha = a end
function Region:GetAlpha() return self.__alpha end
function Region:GetEffectiveAlpha()
	local a, o = 1, self
	while o do a = a * (o.__alpha or 1); o = o.__parent end
	return a
end
function Region:IsShown() return self.__shown end
function Region:IsVisible()
	local o = self
	while o do
		if not o.__shown then return false end
		if o == UIParent then return true end
		o = o.__parent
	end
	return true
end
function Region:Show() self.__shown = true end
function Region:Hide() self.__shown = false end
function Region:SetShown(v) if v then self:Show() else self:Hide() end end
function Region:SetParent(p)
	if type(p) == "string" then p = _G[p] end
	self.__parent = p
end
function Region:IsMouseOver() return S.hovered == self end
function Region:SetIgnoreParentAlpha() end
function Region:SetIgnoreParentScale() end

-------------------------------------------------------------------------------
-- Scripts and events
-------------------------------------------------------------------------------
local function fire(o, name, ...)
	local fn = o.__scripts and o.__scripts[name]
	if fn then return fn(o, ...) end
end
S.fireScript = fire

function Frame:SetScript(name, fn)
	self.__scripts = self.__scripts or {}
	self.__scripts[name] = fn
end
function Frame:GetScript(name) return self.__scripts and self.__scripts[name] end
function Frame:HookScript(name, fn)
	self.__scripts = self.__scripts or {}
	local old = self.__scripts[name]
	if old then
		self.__scripts[name] = function(...) old(...); return fn(...) end
	else
		self.__scripts[name] = fn
	end
end
function Frame:HasScript() return true end

local eventFrames = {}
function Frame:RegisterEvent(ev)
	self.__events = self.__events or {}
	if not self.__events[ev] then
		self.__events[ev] = true
		eventFrames[#eventFrames + 1] = { frame = self, event = ev }
	end
	return true
end
Frame.RegisterUnitEvent = Frame.RegisterEvent
function Frame:UnregisterEvent(ev) if self.__events then self.__events[ev] = nil end end
function Frame:UnregisterAllEvents() self.__events = {} end
function Frame:IsEventRegistered(ev) return self.__events and self.__events[ev] or false end

function S.fire(ev, ...)
	local list = {}
	for _, r in ipairs(eventFrames) do
		if r.event == ev and r.frame.__events and r.frame.__events[ev] then list[#list + 1] = r.frame end
	end
	for _, f in ipairs(list) do
		local ok, err = xpcall(function(...) return fire(f, "OnEvent", ev, ...) end, debug.traceback, ...)
		if not ok then io.stderr:write("event " .. ev .. ": " .. tostring(err) .. "\n") end
	end
end

-------------------------------------------------------------------------------
-- Frames
-------------------------------------------------------------------------------
local function showRec(f)
	fire(f, "OnShow")
	for _, c in ipairs(f.__children or {}) do
		if c.__shown then showRec(c) end
	end
end
local function hideRec(f)
	fire(f, "OnHide")
	for _, c in ipairs(f.__children or {}) do
		if c.__shown then hideRec(c) end
	end
end
function Frame:Show()
	if self.__shown then return end
	self.__shown = true
	if self:IsVisible() then showRec(self) end
end
function Frame:Hide()
	if not self.__shown then return end
	local was = self:IsVisible()
	self.__shown = false
	if was then hideRec(self) end
end
function Frame:SetShown(v) if v then self:Show() else self:Hide() end end
function Frame:SetSize(w, h)
	local ow, oh = self.__w, self.__h
	self.__w, self.__h = w, h or w
	if (ow ~= self.__w or oh ~= self.__h) and self.__w and self.__h then fire(self, "OnSizeChanged", self.__w, self.__h) end
end
function Frame:SetWidth(w)
	local o = self.__w
	self.__w = w
	if o ~= w and self.__h then fire(self, "OnSizeChanged", w, self.__h) end
end
function Frame:SetHeight(h)
	local o = self.__h
	self.__h = h
	if o ~= h and self.__w then fire(self, "OnSizeChanged", self.__w, h) end
end
function Frame:SetParent(p)
	if type(p) == "string" then p = _G[p] end
	local old = self.__parent
	if old and old.__children then
		for i, c in ipairs(old.__children) do if c == self then table.remove(old.__children, i); break end end
	end
	self.__parent = p
	if p then p.__children = p.__children or {}; table.insert(p.__children, self) end
end
function Frame:GetChildren() return unpack(self.__children or {}) end
function Frame:GetNumChildren() return #(self.__children or {}) end
function Frame:GetRegions() return unpack(self.__regions or {}) end
function Frame:GetNumRegions() return #(self.__regions or {}) end
local STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local STRATA_IDX = {}
for i, s in ipairs(STRATA) do STRATA_IDX[s] = i end
function Frame:SetFrameStrata(s) self.__strata = s end
function Frame:GetFrameStrata()
	local o = self
	while o do
		if o.__strata then return o.__strata end
		o = o.__parent
	end
	return "MEDIUM"
end
function Frame:SetFixedFrameStrata() end
function Frame:SetFixedFrameLevel() end
function Frame:SetFrameLevel(l) self.__level = l end
function Frame:GetFrameLevel()
	if self.__level then return self.__level end
	if self == UIParent then return 0 end
	return (self.__parent and self.__parent:GetFrameLevel() or 0) + 1
end
function Frame:Raise() end
function Frame:Lower() end
function Frame:SetToplevel() end
function Frame:EnableMouse(v) self.__mouse = v end
function Frame:IsMouseEnabled() return self.__mouse end
function Frame:EnableMouseWheel() end
function Frame:EnableKeyboard() end
function Frame:SetPropagateKeyboardInput() end
function Frame:SetMovable() end
function Frame:SetResizable() end
function Frame:IsMovable() return true end
function Frame:SetResizeBounds() end
function Frame:SetMinResize() end
function Frame:SetMaxResize() end
function Frame:SetClampedToScreen(v) self.__clamped = v end
function Frame:SetClampRectInsets() end
function Frame:RegisterForDrag() end
function Frame:StartMoving() end
function Frame:StartSizing() end
function Frame:StopMovingOrSizing() end
function Frame:SetUserPlaced() end
function Frame:SetHitRectInsets() end
function Frame:SetClipsChildren(v) self.__clips = v end
function Frame:SetID(id) self.__id = id end
function Frame:GetID() return self.__id or 0 end
function Frame:SetAttribute(k, v) self.__attr = self.__attr or {}; self.__attr[k] = v end
function Frame:GetAttribute(k) return self.__attr and self.__attr[k] end
function Frame:SetBackdrop(b) self.__backdrop = b; if b == nil then self.__bdColor, self.__bdBorder = nil, nil end end
function Frame:GetBackdrop() return self.__backdrop end
function Frame:SetBackdropColor(r, g, b, a) self.__bdColor = { r, g, b, a or 1 } end
function Frame:SetBackdropBorderColor(r, g, b, a) self.__bdBorder = { r, g, b, a or 1 } end
function Frame:GetBackdropColor() return unpack(self.__bdColor or { 1, 1, 1, 1 }) end
function Frame:GetBackdropBorderColor() return unpack(self.__bdBorder or { 1, 1, 1, 1 }) end
function Frame:ApplyBackdrop() end
function Frame:OnBackdropLoaded() end
function Frame:SetDontSavePosition() end
function Frame:IsUserPlaced() return false end
function Frame:IsToplevel() return false end
function Frame:SetFlattensRenderLayers() end
function Frame:IsKeyboardEnabled() return false end

function Frame:CreateTexture(name, layer, template, sub)
	local t = newObj("Texture", self)
	t.__name, t.__layer, t.__sub = name, layer or "ARTWORK", sub or 0
	self.__regions = self.__regions or {}
	table.insert(self.__regions, t)
	if name then _G[name] = t end
	return t
end
Frame.CreateMaskTexture = Frame.CreateTexture
function Frame:CreateLine(...) return self:CreateTexture(...) end
function Frame:CreateFontString(name, layer, font)
	local fs = newObj("FontString", self)
	fs.__name, fs.__layer, fs.__sub = name, layer or "ARTWORK", 0
	fs.__font = font or "GameFontNormal"
	fs.__justifyH, fs.__justifyV = "CENTER", "MIDDLE"
	fs.__text = ""
	self.__regions = self.__regions or {}
	table.insert(self.__regions, fs)
	if name then _G[name] = fs end
	return fs
end
function Frame:CreateAnimationGroup()
	local ag = setmetatable({}, { __index = function() return ghost end })
	return ag
end

-------------------------------------------------------------------------------
-- Textures
-------------------------------------------------------------------------------
function Texture:SetTexture(path)
	self.__tex, self.__color, self.__atlas, self.__gradient = path, nil, nil, nil
	self.__coords = nil
	return true
end
function Texture:GetTexture() return self.__tex end
function Texture:GetTextureFilePath() return self.__tex end
function Texture:SetAtlas(atlas, useSize)
	self.__atlas, self.__tex, self.__color, self.__gradient, self.__coords = atlas, nil, nil, nil, nil
	if useSize then self.__w, self.__h = self.__w or 16, self.__h or 16 end
end
function Texture:GetAtlas() return self.__atlas end
function Texture:SetColorTexture(r, g, b, a)
	self.__color, self.__tex, self.__atlas, self.__gradient = { r, g, b, a or 1 }, nil, nil, nil
end
function Texture:SetTexCoord(...)
	local n = select("#", ...)
	local a = { ... }
	if n == 8 then self.__coords = { a[1], a[5], a[2], a[4] } else self.__coords = { a[1], a[2], a[3], a[4] } end
end
function Texture:GetTexCoord() local c = self.__coords or { 0, 1, 0, 1 }; return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4] end
function Texture:SetVertexColor(r, g, b, a) self.__vc = { r, g, b, a or 1 } end
function Texture:GetVertexColor() return unpack(self.__vc or { 1, 1, 1, 1 }) end
function Texture:SetDesaturated(v) self.__desat = v and true or false end
function Texture:IsDesaturated() return self.__desat end
function Texture:SetDesaturation(v) self.__desat = (v or 0) > 0.5 end
function Texture:SetBlendMode(m) self.__blend = m end
function Texture:SetDrawLayer(layer, sub) self.__layer = layer; self.__sub = sub or 0 end
function Texture:GetDrawLayer() return self.__layer, self.__sub end
function Texture:SetGradient(orient, c1, c2)
	local function rgba(c) return { c.r or c[1], c.g or c[2], c.b or c[3], c.a or c[4] or 1 } end
	self.__gradient = { orient = orient, from = rgba(c1), to = rgba(c2) }
end
function Texture:SetGradientAlpha(orient, r1, g1, b1, a1, r2, g2, b2, a2)
	self.__gradient = { orient = orient, from = { r1, g1, b1, a1 }, to = { r2, g2, b2, a2 } }
end
function Texture:SetRotation() end
function Texture:SetHorizTile() end
function Texture:SetVertTile() end
function Texture:SetSnapToPixelGrid() end
function Texture:SetTexelSnappingBias() end
function Texture:AddMaskTexture() end
function Texture:SetMask() end
function Texture:SetThickness() end
function Texture:SetStartPoint() end
function Texture:SetEndPoint() end

-------------------------------------------------------------------------------
-- Strings
-------------------------------------------------------------------------------
function FontString:SetText(t)
	if t == nil then t = "" end
	self.__text = tostring(t)
end
function FontString:GetText() return self.__text end
function FontString:SetFormattedText(fmt, ...) self.__text = string.format(fmt, ...) end
function FontString:SetFontObject(fo) self.__font = fo; self.__fontSize = nil; self.__tc = nil end
function FontString:GetFontObject() return fontObj(self.__font) end
function FontString:SetFont(_, size) self.__fontSize = size; return true end
function FontString:GetFont() return "Fonts\\FRIZQT__.TTF", self:__size(), "" end
function FontString:SetTextColor(r, g, b, a) self.__tc = { r, g, b, a or 1 } end
function FontString:GetTextColor()
	if self.__tc then return unpack(self.__tc) end
	return unpack(fontObj(self.__font).color)
end
function FontString:SetJustifyH(j) self.__justifyH = j end
function FontString:SetJustifyV(j) self.__justifyV = j end
function FontString:GetJustifyH() return self.__justifyH end
function FontString:SetWordWrap(v) self.__wrap = v and true or false end
function FontString:CanWordWrap() return self.__wrap ~= false end
function FontString:SetNonSpaceWrap() end
function FontString:SetMaxLines(n) self.__maxLines = n end
function FontString:SetSpacing(s) self.__spacing = s end
function FontString:SetShadowColor() end
function FontString:SetShadowOffset() end
function FontString:SetIndentedWordWrap() end
function FontString:SetDrawLayer(layer) self.__layer = layer end
function FontString:GetStringWidth() return S.textWidth(self.__text or "", self:__size()) end
FontString.GetUnboundedStringWidth = FontString.GetStringWidth
function FontString:GetWrappedWidth() return math.min(self:GetStringWidth(), self:GetWidth()) end
function FontString:GetStringHeight()
	local r = rect(self)
	local lines = self:__lines(r and r.w)
	return #lines * lineH(self)
end
function FontString:GetLineHeight() return lineH(self) end
function FontString:GetNumLines() local r = rect(self); return #self:__lines(r and r.w) end
function FontString:IsTruncated()
	local r = rect(self)
	if not r then return false end
	if self.__wrap == false or not r.wFromAnchors and not self.__w then
		return self:GetStringWidth() > r.w + 0.5
	end
	return #self:__lines(r.w) * lineH(self) > r.h + 0.5
end
function FontString:SetTextScale() end
function FontString:SetTextHeight(h) self.__fontSize = h end

-------------------------------------------------------------------------------
-- Buttons
-------------------------------------------------------------------------------
function Button:GetFontString() return self.__fs end
function Button:SetFontString(fs) self.__fs = fs end
local function ensureFS(self)
	if not self.__fs then
		local fs = self:CreateFontString(nil, "OVERLAY", self.__normalFont or "GameFontNormal")
		fs:SetPoint("CENTER", self, "CENTER", 0, 0)
		self.__fs = fs
	end
	return self.__fs
end
function Button:SetText(t) ensureFS(self):SetText(t) end
function Button:SetFormattedText(fmt, ...) ensureFS(self):SetText(string.format(fmt, ...)) end
function Button:GetText() return self.__fs and self.__fs:GetText() end
function Button:GetTextWidth() return self.__fs and self.__fs:GetStringWidth() or 0 end
function Button:GetTextHeight() return self.__fs and self.__fs:GetStringHeight() or 0 end
function Button:SetNormalFontObject(fo) self.__normalFont = fo; if self.__fs then self.__fs:SetFontObject(fo) end end
function Button:SetHighlightFontObject() end
function Button:SetDisabledFontObject(fo) self.__disabledFont = fo end
function Button:GetNormalFontObject() return fontObj(self.__normalFont) end
function Button:Enable() self.__disabled = false end
function Button:Disable() self.__disabled = true end
function Button:SetEnabled(v) self.__disabled = not v end
function Button:IsEnabled() return not self.__disabled end
function Button:RegisterForClicks() end
function Button:RegisterForMouse() end
function Button:SetMotionScriptsWhileDisabled() end
function Button:Click(btn)
	if self.__disabled then return end
	if self.__kind == "CheckButton" then self.__checked = not self.__checked end
	fire(self, "PreClick", btn or "LeftButton", false)
	fire(self, "OnClick", btn or "LeftButton", false)
	fire(self, "PostClick", btn or "LeftButton", false)
end
local function buttonTex(slot, layer)
	return function(self, tex, blend)
		local t = tex
		if type(tex) ~= "table" then
			t = self["__" .. slot] or self:CreateTexture(nil, layer)
			t:SetTexture(tex)
		end
		t.__layer = layer
		t.__buttonSlot = slot
		if blend then t:SetBlendMode(blend) end
		t:ClearAllPoints(); t:SetAllPoints(self)
		self["__" .. slot] = t
	end
end
Button.SetNormalTexture = buttonTex("normal", "ARTWORK")
Button.SetPushedTexture = buttonTex("pushed", "ARTWORK")
Button.SetHighlightTexture = buttonTex("highlight", "HIGHLIGHT")
Button.SetDisabledTexture = buttonTex("disabled", "ARTWORK")
Button.SetCheckedTexture = buttonTex("checked", "OVERLAY")
Button.SetDisabledCheckedTexture = buttonTex("disabledChecked", "OVERLAY")
function Button:GetNormalTexture() return self.__normal end
function Button:GetPushedTexture() return self.__pushed end
function Button:GetHighlightTexture() return self.__highlight end
function Button:GetDisabledTexture() return self.__disabled_t end
function Button:GetCheckedTexture() return self.__checked_t end
function Button:SetNormalAtlas(a) buttonTex("normal", "ARTWORK")(self, nil); self.__normal:SetAtlas(a) end
function Button:SetHighlightAtlas(a) buttonTex("highlight", "HIGHLIGHT")(self, nil); self.__highlight:SetAtlas(a) end
function Button:SetPushedAtlas(a) buttonTex("pushed", "ARTWORK")(self, nil); self.__pushed:SetAtlas(a) end
function Button:SetButtonState(s) self.__state = s end
function Button:GetButtonState() return self.__state or "NORMAL" end
function Button:LockHighlight() self.__lockHL = true end
function Button:UnlockHighlight() self.__lockHL = false end
function Button:SetPushedTextOffset() end

function CheckButton:SetChecked(v) self.__checked = v and true or false end
function CheckButton:GetChecked() return self.__checked or false end

-------------------------------------------------------------------------------
-- Edit boxes
-------------------------------------------------------------------------------
function EditBox:SetText(t)
	self.__text = tostring(t or "")
	fire(self, "OnTextChanged", false)
end
function EditBox:GetText() return self.__text or "" end
function EditBox:GetNumber() return tonumber(self.__text) or 0 end
function EditBox:SetNumber(n) self:SetText(tostring(n)) end
function EditBox:Insert(t) self:SetText((self.__text or "") .. t) end
function EditBox:SetAutoFocus() end
function EditBox:SetNumeric() end
function EditBox:SetMaxLetters() end
function EditBox:SetMaxBytes() end
function EditBox:SetMultiLine(v) self.__multi = v end
function EditBox:IsMultiLine() return self.__multi end
function EditBox:SetFocus()
	if S.focus == self then return end
	if S.focus then S.focus:ClearFocus() end
	S.focus = self
	fire(self, "OnEditFocusGained")
end
function EditBox:ClearFocus()
	if S.focus ~= self then return end
	S.focus = nil
	fire(self, "OnEditFocusLost")
end
function EditBox:HasFocus() return S.focus == self end
function EditBox:HighlightText() self.__hl = true end
function EditBox:SetCursorPosition() end
function EditBox:GetCursorPosition() return #(self.__text or "") end
function EditBox:SetTextInsets(l, r, t, b) self.__insets = { l, r, t, b } end
function EditBox:SetFontObject(fo) self.__font = fo end
function EditBox:GetFontObject() return fontObj(self.__font) end
function EditBox:SetFont(_, size) self.__fontSize = size end
function EditBox:SetTextColor(r, g, b, a) self.__tc = { r, g, b, a or 1 } end
function EditBox:SetJustifyH(j) self.__justifyH = j end
function EditBox:SetJustifyV() end
function EditBox:SetEnabled(v) self.__disabled = not v end
function EditBox:Enable() self.__disabled = false end
function EditBox:Disable() self.__disabled = true end
function EditBox:IsEnabled() return not self.__disabled end
function EditBox:SetCountInvisibleLetters() end
function EditBox:SetHistoryLines() end
function EditBox:AddHistoryLine() end
function EditBox:SetSecureText() end

-------------------------------------------------------------------------------
-- Sliders, scroll frames
-------------------------------------------------------------------------------
function Slider:SetOrientation(o) self.__orient = o end
function Slider:SetMinMaxValues(a, b) self.__min, self.__max = a, b; if (self.__value or 0) > b then self.__value = b end end
function Slider:GetMinMaxValues() return self.__min or 0, self.__max or 0 end
function Slider:SetValue(v)
	local old = self.__value
	self.__value = v
	if old ~= v then fire(self, "OnValueChanged", v, false) end
end
function Slider:GetValue() return self.__value or 0 end
function Slider:SetValueStep() end
function Slider:SetStepsPerPage() end
function Slider:SetObeyStepOnDrag() end
function Slider:SetThumbTexture(path)
	self.__thumb = self.__thumb or newObj("Texture", self)   -- not a drawn region: the slider record draws it
	if type(path) == "string" then self.__thumb.__tex = path end
end
function Slider:GetThumbTexture()
	self.__thumb = self.__thumb or newObj("Texture", self)
	return self.__thumb
end
function Slider:Enable() end
function Slider:Disable() end
function Slider:SetEnabled() end

function ScrollFrame:SetScrollChild(child)
	self.__scrollChild = child
	child:SetParent(self)
	child:ClearAllPoints()
	child:SetPoint("TOPLEFT", self, "TOPLEFT", 0, self.__vscroll or 0)
end
function ScrollFrame:GetScrollChild() return self.__scrollChild end
function ScrollFrame:SetVerticalScroll(v)
	self.__vscroll = v
	if self.__scrollChild then self.__scrollChild:SetPoint("TOPLEFT", self, "TOPLEFT", 0, v) end
	fire(self, "OnVerticalScroll", v)
end
function ScrollFrame:GetVerticalScroll() return self.__vscroll or 0 end
function ScrollFrame:SetHorizontalScroll() end
function ScrollFrame:GetHorizontalScroll() return 0 end
function ScrollFrame:GetVerticalScrollRange()
	local c = self.__scrollChild
	if not c then return 0 end
	return math.max(0, (c.__h or 0) - self:GetHeight())
end
function ScrollFrame:UpdateScrollChildRect() end

-------------------------------------------------------------------------------
-- CreateFrame and templates
-------------------------------------------------------------------------------
local TEMPLATES = {}
S.TEMPLATES = TEMPLATES

TEMPLATES.UIPanelButtonTemplate = function(b)
	b.__normalFont = "GameFontNormal"
	b.__disabledFont = "GameFontDisable"
	ensureFS(b)
	b.Text = b.__fs
	b.Left, b.Middle, b.Right = ghost, ghost, ghost
end
TEMPLATES.UIPanelButtonNoTooltipTemplate = TEMPLATES.UIPanelButtonTemplate
TEMPLATES.UIPanelDynamicResizeButtonTemplate = TEMPLATES.UIPanelButtonTemplate
TEMPLATES.UICheckButtonTemplate = function(c)
	c.__w, c.__h = 32, 32
	c.Text = c:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	c.Text:SetPoint("LEFT", c, "RIGHT", 0, 1)
	c.text = c.Text
end
TEMPLATES.ChatConfigCheckButtonTemplate = TEMPLATES.UICheckButtonTemplate
TEMPLATES.InterfaceOptionsCheckButtonTemplate = TEMPLATES.UICheckButtonTemplate
TEMPLATES.UIRadioButtonTemplate = function(c) c.__w, c.__h = 16, 16; c.__radio = true; TEMPLATES.UICheckButtonTemplate(c); c.__w, c.__h = 16, 16 end
TEMPLATES.InputBoxTemplate = function(e) e.__font = "ChatFontNormal" end
TEMPLATES.SearchBoxTemplate = TEMPLATES.InputBoxTemplate
TEMPLATES.InputBoxInstructionsTemplate = TEMPLATES.InputBoxTemplate
TEMPLATES.UIPanelCloseButton = function(b)
	b.__w, b.__h = 32, 32
	b:SetScript("OnClick", function(self) local p = self:GetParent(); if p then p:Hide() end end)
end
TEMPLATES.UIPanelCloseButtonNoScripts = function(b) b.__w, b.__h = 32, 32 end
TEMPLATES.BackdropTemplate = function() end
TEMPLATES.SecureActionButtonTemplate = function() end
TEMPLATES.SecureHandlerBaseTemplate = function() end
TEMPLATES.UIPanelScrollFrameTemplate = function(s)
	s.ScrollBar = CreateFrame("Slider", nil, s)
	s.ScrollBar:SetPoint("TOPLEFT", s, "TOPRIGHT", 6, -16)
	s.ScrollBar:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 6, 16)
	s.ScrollBar:SetWidth(16)
	s.ScrollBar:SetMinMaxValues(0, 0)
end
TEMPLATES.ScrollFrameTemplate = TEMPLATES.UIPanelScrollFrameTemplate
TEMPLATES.TooltipBorderedFrameTemplate = function(f)
	f.__backdrop = { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } }
	f.__bdColor = { 0, 0, 0, 0.9 }
end
TEMPLATES.GameTooltipTemplate = TEMPLATES.TooltipBorderedFrameTemplate
TEMPLATES.DialogBoxFrame = function(f)
	f.__backdrop = { bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } }
end
TEMPLATES.ButtonFrameTemplate = function(f) f.__nine = "ButtonFrameTemplateNoPortrait"; f.__nineShown = true end
TEMPLATES.BasicFrameTemplate = TEMPLATES.ButtonFrameTemplate
TEMPLATES.BasicFrameTemplateWithInset = TEMPLATES.ButtonFrameTemplate
TEMPLATES.PortraitFrameTemplate = TEMPLATES.ButtonFrameTemplate

function CreateFrame(kind, name, parent, templates, id)
	kind = kind or "Frame"
	if type(parent) == "string" then parent = _G[parent] end
	if parent == nil and UIParent then parent = UIParent end
	local f = newObj(kind, nil)
	f.__frame = true
	f.__name = name
	f.__children = {}
	f.__regions = {}
	f.__templates = templates
	f.__id = id
	if parent then f:SetParent(parent) end
	S.frames[#S.frames + 1] = f
	if type(name) == "string" then
		name = name:gsub("%$parent", parent and parent.__name or "")
		f.__name = name
		_G[name] = f
	end
	if type(templates) == "string" then
		for tpl in templates:gmatch("[^,%s]+") do
			local fn = TEMPLATES[tpl]
			if fn then fn(f) else S.missingGlobals["template:" .. tpl] = true end
			f.__template = f.__template or (fn and tpl)
		end
	end
	return f
end

-------------------------------------------------------------------------------
-- UIParent, tooltip
-------------------------------------------------------------------------------
UIParent = CreateFrame("Frame", "UIParent", nil)
UIParent.__parent = nil
UIParent.__children = {}
UIParent:SetFrameStrata("MEDIUM")
UIParent.__w, UIParent.__h = S.W, S.H
WorldFrame = CreateFrame("Frame", "WorldFrame", nil)
WorldFrame.__parent = nil

local tip = CreateFrame("GameTooltip", "GameTooltip", UIParent, "GameTooltipTemplate")
tip:SetFrameStrata("TOOLTIP")
tip:SetClampedToScreen(true)
tip:Hide()
tip.__lines = {}
tip.__pool = {}
function tip:SetOwner(owner, anchor, x, y)
	self:Hide()
	self.__owner, self.__anchor, self.__ax, self.__ay = owner, anchor or "ANCHOR_NONE", x or 0, y or 0
	self.__lines = {}
end
function tip:GetOwner() return self.__owner end
function tip:IsOwned(o) return self.__owner == o end
function tip:ClearLines() self.__lines = {} end
function tip:NumLines() return #self.__lines end
function tip:AddLine(text, r, g, b, wrap)
	local first = #self.__lines == 0
	self.__lines[#self.__lines + 1] = { left = tostring(text or ""), lc = r and { r, g, b } or (first and { 1, 1, 1 } or { 1, 0.82, 0 }), wrap = wrap }
end
function tip:AddDoubleLine(l, rt, lr, lg, lb, rr, rg, rb)
	self.__lines[#self.__lines + 1] = { left = tostring(l or ""), right = tostring(rt or ""),
		lc = lr and { lr, lg, lb } or { 1, 0.82, 0 }, rc = rr and { rr, rg, rb } or { 1, 0.82, 0 } }
end
function tip:SetText(text, r, g, b, a, wrap)
	self.__lines = {}
	self:AddLine(text, r or 1, g or 1, b or 1, wrap)
end
function tip:SetMinimumWidth(w) self.__minW = w end
function tip:SetPadding() end
function tip:AddTexture() end
function tip:SetHyperlink() end
function tip:SetUnit() end
function tip:FadeOut() self:Hide() end
function tip:Show()
	for _, fs in ipairs(self.__pool) do fs:Hide() end
	local pad, gap = 10, 2
	local width = self.__minW or 0
	for i, ln in ipairs(self.__lines) do
		local size = i == 1 and 14 or 12
		local w = S.textWidth(ln.left, size)
		if ln.right then w = w + 20 + S.textWidth(ln.right, size) end
		if not ln.wrap then width = math.max(width, w) end
	end
	local wrapW = math.max(width, 220)
	for _, ln in ipairs(self.__lines) do
		if ln.wrap then width = math.max(width, math.min(wrapW, S.textWidth(ln.left, 12))) end
	end
	width = math.ceil(width)
	local y, n = -pad, 0
	local function fs()
		n = n + 1
		local f = self.__pool[n]
		if not f then f = self:CreateFontString(nil, "ARTWORK", "GameTooltipText"); self.__pool[n] = f end
		f:Show(); f:ClearAllPoints(); f.__w = nil; f.__wrap = nil; f:SetJustifyH("LEFT")
		return f
	end
	for i, ln in ipairs(self.__lines) do
		local l = fs()
		l:SetFontObject(i == 1 and "GameTooltipHeaderText" or "GameTooltipText")
		l:SetText(ln.left)
		l:SetTextColor(ln.lc[1], ln.lc[2], ln.lc[3])
		l:SetPoint("TOPLEFT", self, "TOPLEFT", pad, y)
		if ln.wrap then l:SetWidth(width); l:SetWordWrap(true) end
		local h = l:GetStringHeight()
		if ln.right then
			local r = fs()
			r:SetFontObject(i == 1 and "GameTooltipHeaderText" or "GameTooltipText")
			r:SetText(ln.right)
			r:SetTextColor(ln.rc[1], ln.rc[2], ln.rc[3])
			r:SetJustifyH("RIGHT")
			r:SetPoint("TOPRIGHT", self, "TOPRIGHT", -pad, y)
		end
		y = y - h - gap
	end
	self.__w, self.__h = width + pad * 2, -y + pad - gap
	self:ClearAllPoints()
	local o, a = self.__owner, self.__anchor
	if o and a == "ANCHOR_RIGHT" then self:SetPoint("BOTTOMLEFT", o, "TOPRIGHT", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_LEFT" then self:SetPoint("BOTTOMRIGHT", o, "TOPLEFT", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_TOP" then self:SetPoint("BOTTOM", o, "TOP", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_BOTTOM" then self:SetPoint("TOP", o, "BOTTOM", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_TOPLEFT" then self:SetPoint("BOTTOMLEFT", o, "TOPLEFT", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_TOPRIGHT" then self:SetPoint("BOTTOMRIGHT", o, "TOPRIGHT", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_BOTTOMRIGHT" then self:SetPoint("TOPLEFT", o, "BOTTOMRIGHT", self.__ax, self.__ay)
	elseif o and a == "ANCHOR_BOTTOMLEFT" then self:SetPoint("TOPRIGHT", o, "BOTTOMLEFT", self.__ax, self.__ay)
	elseif a == "ANCHOR_CURSOR" or a == "ANCHOR_CURSOR_RIGHT" then self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", S.cursorX + 12, S.cursorY + 12)
	else self:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -100, 120) end
	Frame.Show(self)
end
ItemRefTooltip = CreateFrame("GameTooltip", "ItemRefTooltip", UIParent, "GameTooltipTemplate")
ItemRefTooltip:Hide()

-------------------------------------------------------------------------------
-- Timers, time
-------------------------------------------------------------------------------
S.timers = {}
local timerSeq = 0
local function addTimer(delay, fn, ticker)
	timerSeq = timerSeq + 1
	local t = { due = S.now + (delay or 0), fn = fn, seq = timerSeq, ticker = ticker }
	S.timers[#S.timers + 1] = t
	return t
end
local TimerHandle = {}
TimerHandle.__index = TimerHandle
function TimerHandle:Cancel() self.t.cancelled = true end
function TimerHandle:IsCancelled() return self.t.cancelled end
C_Timer = {
	After = function(d, fn) addTimer(d, fn) end,
	NewTimer = function(d, fn) local h = setmetatable({}, TimerHandle); h.t = addTimer(d, function() fn(h) end); return h end,
	NewTicker = function(d, fn, n)
		local h = setmetatable({}, TimerHandle)
		h.t = addTimer(d, function() fn(h) end, { every = d, left = n })
		return h
	end,
}

-- Runs due timers (and timers they start), moving the clock forward as needed.
function S.flush(maxSeconds)
	local limit = S.now + (maxSeconds or 10)
	for _ = 1, 500 do
		table.sort(S.timers, function(a, b) if a.due ~= b.due then return a.due < b.due end return a.seq < b.seq end)
		local t = S.timers[1]
		if not t or t.due > limit then break end
		table.remove(S.timers, 1)
		if not t.cancelled then
			if t.due > S.now then S.now = t.due end
			local ok, err = xpcall(t.fn, debug.traceback)
			if not ok then io.stderr:write("timer: " .. tostring(err) .. "\n") end
			if t.ticker and (not t.ticker.left or t.ticker.left > 1) then
				if t.ticker.left then t.ticker.left = t.ticker.left - 1 end
				t.due = t.due + t.ticker.every
				t.seq = t.seq + 100000
				S.timers[#S.timers + 1] = t
			end
		end
	end
end

-- Moves the clock and runs OnUpdate on every visible frame.
function S.tick(dt)
	dt = dt or 0.1
	S.now = S.now + dt
	S.flush(0)
	for _, f in ipairs(S.frames) do
		local fn = f.__scripts and f.__scripts.OnUpdate
		if fn and f:IsVisible() then
			local ok, err = xpcall(fn, debug.traceback, f, dt)
			if not ok then io.stderr:write("OnUpdate: " .. tostring(err) .. "\n") end
		end
	end
end

function GetTime() return S.now end
function GetTimePreciseSec() return S.now end
function debugprofilestop() return S.now * 1000 end
time = os.time
date = os.date
function GetServerTime() return os.time() end
function GetFramerate() return 60 end

-------------------------------------------------------------------------------
-- Scene helpers
-------------------------------------------------------------------------------
S.cursorX, S.cursorY = S.W / 2, S.H / 2
function GetCursorPosition() return S.cursorX, S.cursorY end
-- puts the cursor on a frame (fx, fy: 0..1 across it, default the middle)
function S.cursorAt(f, fx, fy)
	local r = rect(f)
	if r then S.cursorX, S.cursorY = r.l + r.w * (fx or 0.5), r.b + r.h * (fy or 0.5) end
end
-- hovers a frame: its HIGHLIGHT textures show and its OnEnter runs
function S.enter(f)
	if S.hovered and S.hovered ~= f then fire(S.hovered, "OnLeave") end
	S.hovered = f
	S.cursorAt(f, 0.6, 0.5)
	fire(f, "OnEnter", true)
end
function S.click(f, button)
	S.cursorAt(f, 0.6, 0.5)
	if button and button ~= "LeftButton" then
		fire(f, "PreClick", button, false)
		fire(f, "OnClick", button, false)
	else
		f:Click(button)
	end
end
function S.doubleClick(f) fire(f, "OnDoubleClick", "LeftButton") end
-- types into an edit box like a player would (OnTextChanged with userInput)
function S.type(eb, text)
	eb:SetFocus()
	eb.__text = text
	fire(eb, "OnTextChanged", true)
end
-- every frame (or region) whose field `key` equals `value`, under `root`
function S.findAll(root, pred)
	local out = {}
	local function walk(f)
		for _, c in ipairs(f.__children or {}) do
			if pred(c) then out[#out + 1] = c end
			walk(c)
		end
	end
	walk(root or UIParent)
	return out
end

-------------------------------------------------------------------------------
-- JSON
-------------------------------------------------------------------------------
local function jstr(s)
	return '"' .. s:gsub('[%c"\\]', function(c)
		if c == '"' then return '\\"' elseif c == "\\" then return "\\\\" elseif c == "\n" then return "\\n" end
		return string.format("\\u%04x", c:byte())
	end) .. '"'
end
local function json(v)
	local t = type(v)
	if v == nil then return "null"
	elseif t == "boolean" then return v and "true" or "false"
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "null" end
		if v == math.floor(v) then return string.format("%d", v) end
		return string.format("%.4f", v)
	elseif t == "string" then return jstr(v)
	elseif t == "table" then
		if #v > 0 or next(v) == nil then
			local out = {}
			for i = 1, #v do out[i] = json(v[i]) end
			return "[" .. table.concat(out, ",") .. "]"
		end
		local out = {}
		for k, val in pairs(v) do out[#out + 1] = jstr(tostring(k)) .. ":" .. json(val) end
		return "{" .. table.concat(out, ",") .. "}"
	end
	return "null"
end
S.json = json

-------------------------------------------------------------------------------
-- Dump
-------------------------------------------------------------------------------
local LAYER_IDX = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }

local function pathOf(p)
	if p == nil then return nil end
	return tostring(p)
end

function S.dump()
	local memo = {}
	local items = {}
	local function topRect(r)
		return { x = r.l, y = S.H - (r.b + r.h), w = r.w, h = r.h }
	end
	local function intersect(a, b)
		if not a then return b end
		local x1, y1 = math.max(a.x, b.x), math.max(a.y, b.y)
		local x2, y2 = math.min(a.x + a.w, b.x + b.w), math.min(a.y + a.h, b.y + b.h)
		return { x = x1, y = y1, w = math.max(0, x2 - x1), h = math.max(0, y2 - y1) }
	end
	local function hovered(f)
		local o = S.hovered
		return o == f or (f.__lockHL)
	end
	local function visit(f, clip, alpha)
		if not f.__shown then return end
		alpha = alpha * (f.__alpha or 1)
		local r = rect(f, memo)
		local strata, level = f:GetFrameStrata(), f:GetFrameLevel()
		local key = { STRATA_IDX[strata] or 3, level, f.__seq }
		local inner = clip
		if r then
			local tr = topRect(r)
			if f.__kind == "ScrollFrame" or f.__clips then inner = intersect(clip, tr) end
			local rec = { type = "frame", kind = f.__kind, name = f.__name, template = f.__template, rect = tr, clip = clip,
				alpha = alpha, strata = strata, level = level, key = { key[1], key[2], key[3], 0, 0 } }
			local draw = false
			if f.__backdrop then
				rec.backdrop = { bgFile = pathOf(f.__backdrop.bgFile), edgeFile = pathOf(f.__backdrop.edgeFile), edgeSize = f.__backdrop.edgeSize,
					insets = f.__backdrop.insets, tile = f.__backdrop.tile, color = f.__bdColor, border = f.__bdBorder }
				draw = true
			end
			if f.__nine and f.__nineShown then rec.nineSlice = f.__nine; draw = true end
			if f.__template then draw = true end
			if f.__kind == "CheckButton" then rec.checked = f.__checked or false; rec.radio = f.__radio; draw = true end
			if f.__kind == "Button" or f.__kind == "CheckButton" then
				rec.enabled = not f.__disabled
				rec.hover = hovered(f)
			end
			if f.__kind == "EditBox" then
				local fo = fontObj(f.__font)
				rec.text = f.__text or ""
				rec.font = { size = f.__fontSize or fo.size, color = f.__tc or fo.color }
				rec.focus = S.focus == f
				rec.multi = f.__multi
				rec.justifyH = f.__justifyH
				rec.insets = f.__insets
				draw = true
			end
			if f.__kind == "Slider" then
				rec.min, rec.max, rec.value, rec.orient = f.__min or 0, f.__max or 0, f.__value or 0, f.__orient
				rec.thumb = f.__thumb and f.__thumb.__tex
				rec.thumbW, rec.thumbH = f.__thumb and f.__thumb.__w, f.__thumb and f.__thumb.__h
				draw = true
			end
			if draw then items[#items + 1] = rec end
			-- regions
			for _, reg in ipairs(f.__regions or {}) do
				local show = reg.__shown
				if reg.__layer == "HIGHLIGHT" and not hovered(f) then show = false end
				if reg.__buttonSlot == "pushed" and f.__state ~= "PUSHED" then show = false end
				if reg.__buttonSlot == "disabled" and not f.__disabled then show = false end
				if reg.__buttonSlot == "normal" and f.__disabled and f.__disabled_t then show = false end
				if reg.__buttonSlot == "checked" and not f.__checked then show = false end
				if show then
					local rr = rect(reg, memo)
					if rr then
						local it = { type = reg.__kind == "FontString" and "text" or "texture", rect = topRect(rr), clip = inner,
							alpha = alpha * (reg.__alpha or 1), layer = reg.__layer,
							key = { key[1], key[2], key[3], LAYER_IDX[reg.__layer] or 3, (reg.__sub or 0) * 100000 + reg.__seq } }
						if reg.__kind == "FontString" then
							local fo = fontObj(reg.__font)
							local col = reg.__tc or fo.color
							if f.__disabled and f.__template and reg == f.__fs then col = { 0.5, 0.5, 0.5, 1 } end
							it.text = reg.__text or ""
							it.size = reg:__size()
							it.font = type(reg.__font) == "string" and reg.__font or fo.name
							it.color = col
							it.justifyH, it.justifyV = reg.__justifyH, reg.__justifyV
							it.lineHeight = lineH(reg)
							local fixed = rr.wFromAnchors or (reg.__w and reg.__w > 0)
							it.fixedWidth = fixed and true or false
							it.wrap = reg.__wrap ~= false and fixed
							it.lines = reg:__lines(fixed and rr.w or nil)
							if reg.__maxLines and #it.lines > reg.__maxLines then
								local cut = {}
								for i = 1, reg.__maxLines do cut[i] = it.lines[i] end
								it.lines = cut
							end
						else
							it.texture = pathOf(reg.__tex)
							it.atlas = reg.__atlas
							it.color = reg.__color
							it.coords = reg.__coords
							it.vertex = reg.__vc
							it.desaturated = reg.__desat
							it.blend = reg.__blend
							it.gradient = reg.__gradient
						end
						items[#items + 1] = it
					end
				end
			end
		end
		for _, c in ipairs(f.__children or {}) do visit(c, inner, alpha) end
	end
	visit(UIParent, nil, 1)
	table.sort(items, function(a, b)
		for i = 1, 5 do
			if a.key[i] ~= b.key[i] then return a.key[i] < b.key[i] end
		end
		return false
	end)
	for _, it in ipairs(items) do it.key = nil end
	return { screen = { w = S.W, h = S.H }, items = items }
end

-------------------------------------------------------------------------------
-- Loading an addon
-------------------------------------------------------------------------------
S.addons = {}
function S.loadAddon(dir)
	dir = dir:gsub("/$", "")
	local name = dir:match("([^/]+)$")
	local tocPath = dir .. "/" .. name .. ".toc"
	local fh = io.open(tocPath, "r")
	if not fh then error("no toc at " .. tocPath) end
	local meta, files = {}, {}
	for line in fh:lines() do
		line = line:gsub("\r", "")
		local k, v = line:match("^##%s*([%w%-_]+)%s*:%s*(.-)%s*$")
		if k then meta[k] = v
		elseif line:match("^%s*[^#%s]") then files[#files + 1] = (line:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\\", "/"))
		end
	end
	fh:close()
	S.addons[name] = { meta = meta, dir = dir }
	local ns = {}
	for _, file in ipairs(files) do
		if file:match("%.lua$") then
			local chunk, err = loadfile(dir .. "/" .. file)
			if not chunk then
				io.stderr:write("load " .. file .. ": " .. err .. "\n")
			else
				local ok, e = xpcall(chunk, debug.traceback, name, ns)
				if not ok then io.stderr:write("run " .. file .. ": " .. tostring(e) .. "\n") end
			end
		else
			io.stderr:write("skipped non-Lua toc entry: " .. file .. "\n")
		end
	end
	S.fire("ADDON_LOADED", name)
	return name, ns
end

return S
