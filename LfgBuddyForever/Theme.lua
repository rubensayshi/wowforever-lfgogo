local ADDON, M = ...
local L = M.L

-------------------------------------------------------------------------------
-- Themes (the same ones as GuildFrame Buddy). Every skinned piece registers
-- itself with a role; switching theme repaints them all at once, no reload.
-------------------------------------------------------------------------------
local DIALOG_BG = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local DIALOG_EDGE = "Interface\\DialogFrame\\UI-DialogBox-Border"
local ROCK_BG = "Interface\\FrameGeneral\\UI-Background-Rock"
local WHITE = "Interface\\Buttons\\WHITE8X8"

M.THEMES = {
	classic = {
		name = L["Classic"], window = "dialog",
		border = { 1, 1, 1 }, bg = { 1, 1, 1, 1 },
		insetBg = { 0, 0, 0, 0.55 }, insetBorder = { 0.6, 0.5, 0.3, 1 },
		accent = { 1, 0.82, 0 }, line = { 0.85, 0.7, 0.3, 0.45 },
		band = { 0.10, 0.06, 0.02, 0.15, 0.32, 0.20, 0.06, 0.65 },
		title = { 1, 0.82, 0 },
	},
	forever = {
		name = L["WoW: Forever"], window = "metal",
		bg = { 0.55, 0.52, 0.5, 1 },
		insetBg = { 0.07, 0.06, 0.05, 0.85 }, insetBorder = { 0.42, 0.34, 0.21, 1 }, insetStyle = "line",
		accent = { 1, 0.82, 0 }, line = { 0.55, 0.44, 0.26, 0.8 },
		band = { 0.08, 0.07, 0.05, 0.0, 0.30, 0.24, 0.14, 0.55 },
		title = { 1, 0.82, 0 },
	},
	horde = {
		name = L["Horde"], window = "dialog",
		border = { 0.9, 0.28, 0.2 }, bg = { 0.75, 0.32, 0.28, 1 },
		insetBg = { 0.14, 0.02, 0.01, 0.65 }, insetBorder = { 0.72, 0.2, 0.12, 1 },
		accent = { 1, 0.3, 0.18 }, line = { 0.85, 0.22, 0.12, 0.55 },
		band = { 0.15, 0.01, 0.0, 0.15, 0.50, 0.07, 0.03, 0.8 },
		title = { 1, 0.35, 0.22 }, watermark = "Interface\\Timer\\Horde-Logo",
	},
	alliance = {
		name = L["Alliance"], window = "dialog",
		border = { 0.6, 0.75, 1 }, bg = { 0.4, 0.5, 0.8, 1 },
		insetBg = { 0.01, 0.04, 0.13, 0.65 }, insetBorder = { 0.38, 0.55, 0.9, 1 },
		accent = { 0.45, 0.72, 1 }, line = { 0.45, 0.62, 1, 0.55 },
		band = { 0.0, 0.03, 0.12, 0.15, 0.08, 0.20, 0.50, 0.8 },
		title = { 0.6, 0.82, 1 }, watermark = "Interface\\Timer\\Alliance-Logo",
	},
	rusty = {
		name = L["Rusty"], window = "dialog",
		border = { 0.78, 0.46, 0.26 }, bg = { 0.7, 0.5, 0.36, 1 },
		insetBg = { 0.11, 0.05, 0.02, 0.7 }, insetBorder = { 0.62, 0.36, 0.16, 1 },
		accent = { 0.96, 0.58, 0.22 }, line = { 0.75, 0.42, 0.16, 0.55 },
		band = { 0.10, 0.04, 0.01, 0.15, 0.42, 0.20, 0.07, 0.8 },
		title = { 0.98, 0.66, 0.32 },
	},
	guild = {
		name = L["Guild colours"], window = "dialog", fromTabard = true,
		border = { 1, 1, 1 }, bg = { 1, 1, 1, 1 },
		insetBg = { 0, 0, 0, 0.55 }, insetBorder = { 0.6, 0.5, 0.3, 1 },
		accent = { 1, 0.82, 0 }, line = { 0.85, 0.7, 0.3, 0.45 },
		band = { 0.10, 0.06, 0.02, 0.15, 0.32, 0.20, 0.06, 0.65 },
		title = { 1, 0.82, 0 },
	},
	shadow = {
		name = L["Shadow"], window = "flat",
		border = { 0.25, 0.25, 0.28 }, bg = { 0.06, 0.06, 0.07, 0.96 },
		insetBg = { 0.03, 0.03, 0.035, 0.9 }, insetBorder = { 0.2, 0.2, 0.23, 1 }, insetStyle = "line",
		accent = { 0.85, 0.85, 0.9 }, line = { 0.3, 0.3, 0.34, 1 },
		band = { 0.06, 0.06, 0.07, 0, 0.14, 0.14, 0.16, 1 },
		title = { 1, 1, 1 },
	},
}
M.THEME_ORDER = { "classic", "forever", "horde", "alliance", "rusty", "guild", "shadow" }

-- Guild colours: built from the tabard
local function TabardColors()
	local ok, info = false, nil
	if C_GuildInfo and C_GuildInfo.GetGuildTabardInfo and IsInGuild and IsInGuild() then ok, info = pcall(C_GuildInfo.GetGuildTabardInfo, "player") end
	if not ok then info = nil end
	if not info then return nil end
	local function rgb(c)
		if not c then return nil end
		if c.GetRGB then return { c:GetRGB() } end
		if c.r then return { c.r, c.g, c.b } end
	end
	return rgb(info.backgroundColor), rgb(info.borderColor), rgb(info.emblemColor)
end

local function Mix(c, k) return { c[1] * k, c[2] * k, c[3] * k } end
local function Lift(c, amt) return { c[1] + (1 - c[1]) * amt, c[2] + (1 - c[2]) * amt, c[3] + (1 - c[3]) * amt } end

function M.CurrentTheme()
	local id = M.db and M.db.theme or "classic"
	local t = M.THEMES[id] or M.THEMES.classic
	if t.fromTabard then
		local bg, border, emblem = TabardColors()
		if bg then
			local acc = Lift(emblem or border or bg, 0.15)
			local b = Mix(bg, 0.9)
			t.border = Lift(border or bg, 0.2)
			t.bg = { 0.4 + b[1] * 0.6, 0.4 + b[2] * 0.6, 0.4 + b[3] * 0.6, 1 }
			t.insetBg = { bg[1] * 0.18, bg[2] * 0.18, bg[3] * 0.18, 0.65 }
			t.insetBorder = { (border or bg)[1], (border or bg)[2], (border or bg)[3], 1 }
			t.accent = acc
			t.line = { acc[1], acc[2], acc[3], 0.5 }
			t.band = { bg[1] * 0.15, bg[2] * 0.15, bg[3] * 0.15, 0.15, bg[1] * 0.6, bg[2] * 0.6, bg[3] * 0.6, 0.8 }
			t.title = acc
		end
	end
	return t, id
end

-------------------------------------------------------------------------------
-- Painting
-------------------------------------------------------------------------------
M.skins = {}

local function EnsureBackdrop(frame)
	if not frame.SetBackdrop and BackdropTemplateMixin then Mixin(frame, BackdropTemplateMixin) end
end

local PAINT = {}

-- The metal frame art lives on its own layer (+20). Anything that has to sit on
-- top of it (title, ?, gear, close) goes on a child of that layer, so it always
-- draws above the art no matter how WoW re-levels the window.
function M.ChromeLayer(f)
	if not f.__gfbNine then
		local ns = CreateFrame("Frame", nil, f)
		ns:SetAllPoints()
		ns:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
		f.__gfbNine = ns
	end
	if not f.__gfbChrome then
		local c = CreateFrame("Frame", nil, f.__gfbNine)
		c:SetAllPoints()
		c:SetFrameLevel(f.__gfbNine:GetFrameLevel() + 5)
		f.__gfbChrome = c
	end
	return f.__gfbChrome
end

local function ShowMetal(f, on)
	local ns = f.__gfbNine
	if not ns or not NineSliceUtil then return end
	if on and NineSliceUtil.ShowLayout then NineSliceUtil.ShowLayout(ns)
	elseif not on and NineSliceUtil.HideLayout then NineSliceUtil.HideLayout(ns) end
end

function PAINT.window(f, t)
	EnsureBackdrop(f)
	if t.window == "metal" and NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
		M.ChromeLayer(f)
		local ok = pcall(NineSliceUtil.ApplyLayoutByName, f.__gfbNine, "ButtonFrameTemplateNoPortrait")
		if ok then
			ShowMetal(f, true)
			f:SetBackdrop({ bgFile = ROCK_BG, tile = true, tileSize = 256, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
			f:SetBackdropColor(unpack(t.bg))
			return
		end
	end
	-- only the art is hidden; the layer itself stays shown because it carries the top buttons
	ShowMetal(f, false)
	if t.window == "flat" then
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
		f:SetBackdropColor(unpack(t.bg))
		local b = t.border or { 1, 1, 1 }
		f:SetBackdropBorderColor(b[1], b[2], b[3], 1)
	else
		f:SetBackdrop({ bgFile = DIALOG_BG, edgeFile = DIALOG_EDGE, tile = true, tileSize = 32, edgeSize = 32,
			insets = { left = 11, right = 12, top = 12, bottom = 11 } })
		f:SetBackdropColor(unpack(t.bg))
		local b = t.border or { 1, 1, 1 }   -- (the metal theme falls back here if its frame art is missing)
		f:SetBackdropBorderColor(b[1], b[2], b[3], 1)
	end
end

function PAINT.inset(f, t)
	EnsureBackdrop(f)
	if t.insetStyle == "line" then
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
	else
		f:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	end
	f:SetBackdropColor(unpack(t.insetBg))
	f:SetBackdropBorderColor(unpack(t.insetBorder))
end

-- an outlined box inside a page (activity list, description): darker than the
-- page with a bright edge, so lines and corners read in every theme
function PAINT.well(f, t)
	EnsureBackdrop(f)
	local b = Lift(t.insetBorder, 0.3)
	if t.insetStyle == "line" then
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
	else
		f:SetBackdrop({ bgFile = WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	end
	f:SetBackdropColor(0, 0, 0, 0.45)
	f:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

-- like an inset, but fully solid: for pages that cover the list (Edit Listing)
function PAINT.panel(f, t)
	PAINT.inset(f, t)
	local c = t.insetBg
	if not f.__solid then
		f.__solid = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.__solid:SetPoint("TOPLEFT", 3, -3)
		f.__solid:SetPoint("BOTTOMRIGHT", -3, 3)
	end
	-- a touch lighter than pure black so the page doesn't look like a hole
	f.__solid:SetColorTexture(c[1] + 0.03, c[2] + 0.03, c[3] + 0.03, 1)
	f:SetBackdropColor(c[1], c[2], c[3], 1)
	local b = Lift(t.insetBorder, 0.2)   -- a clear outer edge for the page
	f:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

function PAINT.line(tex, t) tex:SetColorTexture(unpack(t.line)) end
function PAINT.accentLine(tex, t) tex:SetColorTexture(t.accent[1], t.accent[2], t.accent[3], 0.9) end
function PAINT.band(tex, t) M.Gradient(tex, unpack(t.band)) end
function PAINT.sel(tex, t)
	local a = t.accent
	M.Gradient(tex, a[1], a[2], a[3], 0.05, a[1], a[2], a[3], 0.28)
end
function PAINT.hl(tex, t)
	local a = t.accent
	M.Gradient(tex, a[1], a[2], a[3], 0, a[1], a[2], a[3], 0.16)
end
function PAINT.tabbg(tex, t)
	local a = t.accent
	M.Gradient(tex, 0, 0, 0, 0, a[1] * 0.3, a[2] * 0.3, a[3] * 0.3, 0.6)
end
-- the dialog plaque doesn't fit the metal frame, which has its own title bar
function PAINT.plaque(tex, t)
	if t.window == "metal" then tex:Hide() else tex:Show() end
end
function PAINT.title(fs, t) fs:SetTextColor(unpack(t.title)) end
function PAINT.watermark(tex, t)
	if t.watermark then
		tex:SetTexture(t.watermark)
		tex:Show()
	else
		tex:Hide()
	end
end
function PAINT.tab(b, t)
	if b.SetActive then b:SetActive(b.active) end
end

function M.Skin(obj, role)
	if not obj then return obj end
	M.skins[role] = M.skins[role] or {}
	table.insert(M.skins[role], obj)
	local t = M.CurrentTheme()
	PAINT[role](obj, t)
	return obj
end

function M.ApplyTheme(id)
	if id and M.THEMES[id] then M.db.theme = id end
	local t = M.CurrentTheme()
	for role, list in pairs(M.skins) do
		local fn = PAINT[role]
		for _, obj in ipairs(list) do fn(obj, t) end
	end
	if M.frame and M.frame:IsShown() and M.Refresh then M.Refresh() end
	if M.OnThemeChanged then M.OnThemeChanged() end
end

function M.Accent()
	local t = M.CurrentTheme()
	return t.accent[1], t.accent[2], t.accent[3]
end

-- a soft vertical fade
if not M.Gradient then
	function M.Gradient(tex, r1, g1, b1, a1, r2, g2, b2, a2)
		tex:SetColorTexture(1, 1, 1, 1)
		if CreateColor and tex.SetGradient then
			local ok = pcall(tex.SetGradient, tex, "VERTICAL", CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
			if ok then return end
		end
		tex:SetColorTexture(r2, g2, b2, (a1 + a2) / 2)
	end
end

-------------------------------------------------------------------------------
-- Theme picker: our own little menu (Blizzard's shared menu frames get tainted
-- when addons use them).
-------------------------------------------------------------------------------
local menu
local function MouseOver(frame)
	if not (frame and frame:IsShown()) then return false end
	local ok, over = pcall(frame.IsMouseOver, frame)
	if not ok or (issecretvalue and issecretvalue(over)) then return false end
	return over and true or false
end

function M.ThemeMenu(owner)
	if menu and menu:IsShown() then menu:Hide() return end
	if not menu then
		menu = CreateFrame("Frame", "LfgBuddyThemeMenu", UIParent, "BackdropTemplate")
		menu:SetFrameStrata("FULLSCREEN_DIALOG")
		menu:SetClampedToScreen(true)
		menu:EnableMouse(true)
		if menu.SetBackdrop then
			menu:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
				tile = true, tileSize = 16, edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
			menu:SetBackdropColor(0.05, 0.05, 0.06, 0.96)
			menu:SetBackdropBorderColor(0.7, 0.6, 0.4, 1)
		end
		menu.title = menu:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
		menu.title:SetPoint("TOPLEFT", 10, -8)
		menu.title:SetText(L["Theme"])
		menu.rows = {}
		for i, id in ipairs(M.THEME_ORDER) do
			local r = CreateFrame("Button", nil, menu)
			r:SetHeight(18)
			r:SetPoint("TOPLEFT", 8, -8 - i * 18)
			r:SetPoint("RIGHT", -8, 0)
			r.dot = r:CreateTexture(nil, "ARTWORK")
			r.dot:SetSize(14, 14); r.dot:SetPoint("LEFT")
			r.dot:SetTexture("Interface\\Buttons\\UI-RadioButton")
			r.text = r:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
			r.text:SetPoint("LEFT", 18, 0)
			r.text:SetText(M.THEMES[id].name)
			local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.15)
			r.id = id
			r:SetScript("OnClick", function(self) menu:Hide(); M.ApplyTheme(self.id) end)
			menu.rows[i] = r
		end
		menu:SetSize(170, 16 + (#M.THEME_ORDER + 1) * 18)
		menu:SetScript("OnEvent", function(self)
			if not MouseOver(self) and not MouseOver(self.owner) then self:Hide() end
		end)
		menu:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
		menu:SetScript("OnHide", function(self) pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
		tinsert(UISpecialFrames, "LfgBuddyThemeMenu")
	end
	local cur = M.db and M.db.theme or "classic"
	for _, r in ipairs(menu.rows) do
		if r.id == cur then r.dot:SetTexCoord(0.25, 0.5, 0, 1) else r.dot:SetTexCoord(0, 0.25, 0, 1) end
	end
	menu.owner = owner
	menu:ClearAllPoints()
	menu:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, -2)
	menu:Show()
	menu:Raise()
	return menu
end
