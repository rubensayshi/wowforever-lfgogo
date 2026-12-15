local _, ns = ...
local L = ns.L

-- Colour themes. Every painted piece is registered with ns.Skin(obj, part);
-- switching theme paints them all again, no reload.
--
-- Parts: window (the main frame), inset (list, listing bar), well (boxes
-- inside a page), panel (solid: menus, popups, the editor), title (a font
-- string), plaque (the title header art), titlebar (a slim strip behind the
-- title in flat themes), crest (a faint faction logo), widget (buttons,
-- dropdowns, column headers and tabs: Blizzard art, or flat boxes).

local WHITE = "Interface\\Buttons\\WHITE8X8"
local TIP_BG = "Interface\\Tooltips\\UI-Tooltip-Background"
local TIP_EDGE = "Interface\\Tooltips\\UI-Tooltip-Border"

-- frame: "dialog" (gold dialog border), "metal" (the game's own frame art),
-- "flat" (1 px lines). lines: insets drawn as 1 px lines instead of soft edges.
-- flat: buttons, dropdowns, headers and tabs drawn as flat boxes, the title in
-- a slim bar instead of the plaque.
local THEMES = {
	modern = {
		label = L["Modern"], frame = "flat", lines = true, flat = true,
		edge = { 0.5, 0.4, 0.2 }, fill = { 0.085, 0.075, 0.065, 0.97 },
		inset = { 0.045, 0.04, 0.035, 0.92 }, insetEdge = { 0.26, 0.21, 0.13, 1 },
		title = { 1, 0.84, 0.4 },
	},
	classic = {
		label = L["Classic"], frame = "dialog",
		edge = { 1, 1, 1 }, fill = { 1, 1, 1, 1 },
		inset = { 0, 0, 0, 0.55 }, insetEdge = { 0.6, 0.5, 0.3, 1 },
		title = { 1, 0.82, 0 },
	},
	forever = {
		label = L["WoW: Forever"], frame = "metal", lines = true,
		fill = { 0.55, 0.52, 0.5, 1 },
		inset = { 0.07, 0.06, 0.05, 0.85 }, insetEdge = { 0.42, 0.34, 0.21, 1 },
		title = { 1, 0.82, 0 },
	},
	horde = {
		label = L["Horde"], frame = "dialog",
		edge = { 0.9, 0.3, 0.2 }, fill = { 0.75, 0.33, 0.28, 1 },
		inset = { 0.14, 0.02, 0.01, 0.65 }, insetEdge = { 0.72, 0.22, 0.12, 1 },
		title = { 1, 0.36, 0.22 }, crest = "Interface\\Timer\\Horde-Logo",
	},
	alliance = {
		label = L["Alliance"], frame = "dialog",
		edge = { 0.6, 0.75, 1 }, fill = { 0.42, 0.5, 0.8, 1 },
		inset = { 0.01, 0.04, 0.13, 0.65 }, insetEdge = { 0.38, 0.55, 0.9, 1 },
		title = { 0.6, 0.82, 1 }, crest = "Interface\\Timer\\Alliance-Logo",
	},
	rusty = {
		label = L["Rusty"], frame = "dialog",
		edge = { 0.78, 0.47, 0.26 }, fill = { 0.7, 0.5, 0.36, 1 },
		inset = { 0.11, 0.05, 0.02, 0.7 }, insetEdge = { 0.62, 0.36, 0.16, 1 },
		title = { 0.98, 0.66, 0.32 },
	},
	guild = {
		label = L["Guild colours"], frame = "dialog", tabard = true,
		edge = { 1, 1, 1 }, fill = { 1, 1, 1, 1 },
		inset = { 0, 0, 0, 0.55 }, insetEdge = { 0.6, 0.5, 0.3, 1 },
		title = { 1, 0.82, 0 },
	},
	shadow = {
		label = L["Shadow"], frame = "flat", lines = true, flat = true,
		edge = { 0.25, 0.25, 0.28 }, fill = { 0.06, 0.06, 0.07, 0.96 },
		inset = { 0.03, 0.03, 0.035, 0.9 }, insetEdge = { 0.2, 0.2, 0.23, 1 },
		title = { 1, 1, 1 },
	},
}
local ORDER = { "modern", "classic", "forever", "horde", "alliance", "rusty", "guild", "shadow" }
ns.THEMES, ns.THEME_ORDER = THEMES, ORDER

local function Lighten(c, k)
	return { c[1] + (1 - c[1]) * k, c[2] + (1 - c[2]) * k, c[3] + (1 - c[3]) * k, c[4] }
end

-- the guild theme: colours of your guild's tabard (classic when guildless)
local function FromTabard(t)
	if not (C_GuildInfo and C_GuildInfo.GetGuildTabardInfo and IsInGuild and IsInGuild()) then return t end
	local ok, tab = pcall(C_GuildInfo.GetGuildTabardInfo, "player")
	if not ok or not tab then return t end
	local function rgb(c)
		if not c then return nil end
		if c.GetRGB then return { c:GetRGB() } end
		if c.r then return { c.r, c.g, c.b } end
	end
	local bg, border, emblem = rgb(tab.backgroundColor), rgb(tab.borderColor), rgb(tab.emblemColor)
	if not bg then return t end
	border = border or bg
	local accent = Lighten(emblem or border, 0.15)
	return {
		label = t.label, frame = "dialog",
		edge = Lighten(border, 0.2),
		fill = { 0.4 + bg[1] * 0.54, 0.4 + bg[2] * 0.54, 0.4 + bg[3] * 0.54, 1 },
		inset = { bg[1] * 0.18, bg[2] * 0.18, bg[3] * 0.18, 0.65 },
		insetEdge = { border[1], border[2], border[3], 1 },
		title = accent,
	}
end

function ns.Theme()
	local id = ns.db and ns.db.theme or "classic"
	local t = THEMES[id] or THEMES.classic
	if t.tabard then t = FromTabard(t) end
	return t, id
end

-------------------------------------------------------------------------------
-- Painters
-------------------------------------------------------------------------------
local function Backdrop(f)
	if not f.SetBackdrop and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
end

-- The metal frame art draws on its own child frame, high above the window;
-- the window's top buttons sit on a layer above that (ns.TopLayer).
local function ArtLayer(f)
	if not f.lfgoArt then
		local art = CreateFrame("Frame", nil, f)
		art:SetAllPoints()
		art:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
		f.lfgoArt = art
	end
	return f.lfgoArt
end

function ns.TopLayer(f)
	if not f.lfgoTop then
		local top = CreateFrame("Frame", nil, ArtLayer(f))
		top:SetAllPoints()
		top:SetFrameLevel(f.lfgoArt:GetFrameLevel() + 5)
		f.lfgoTop = top
	end
	return f.lfgoTop
end

local function MetalArt(f, on)
	local art = f.lfgoArt
	if not (art and NineSliceUtil) then return false end
	if on then
		local ok = NineSliceUtil.ApplyLayoutByName and pcall(NineSliceUtil.ApplyLayoutByName, art, "ButtonFrameTemplateNoPortrait")
		if ok and NineSliceUtil.ShowLayout then NineSliceUtil.ShowLayout(art) end
		return ok and true or false
	end
	if NineSliceUtil.HideLayout then NineSliceUtil.HideLayout(art) end
	return true
end

local PAINT = {}

function PAINT.window(f, t)
	Backdrop(f)
	ArtLayer(f)
	if t.frame == "metal" and MetalArt(f, true) then
		f:SetBackdrop({ bgFile = "Interface\\FrameGeneral\\UI-Background-Rock", tile = true, tileSize = 256,
			insets = { left = 2, right = 2, top = 2, bottom = 2 } })
		f:SetBackdropColor(unpack(t.fill))
		return
	end
	MetalArt(f, false)
	local e = t.edge or { 1, 1, 1 }
	if t.frame == "flat" then
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1 })
	else
		f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
			edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32,
			insets = { left = 11, right = 12, top = 12, bottom = 11 } })
	end
	f:SetBackdropColor(unpack(t.fill))
	f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
end

local function InsetBackdrop(f, t, bg)
	if t.lines then
		f:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
	else
		f:SetBackdrop({ bgFile = bg or TIP_BG, edgeFile = TIP_EDGE, tile = bg == nil, tileSize = 16, edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 } })
	end
end

function PAINT.inset(f, t)
	Backdrop(f)
	InsetBackdrop(f, t)
	f:SetBackdropColor(unpack(t.inset))
	f:SetBackdropBorderColor(unpack(t.insetEdge))
end

function PAINT.well(f, t)
	Backdrop(f)
	InsetBackdrop(f, t, WHITE)
	local e = Lighten(t.insetEdge, 0.3)
	f:SetBackdropColor(0, 0, 0, 0.45)
	f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
end

-- like an inset but fully opaque, so nothing shows through
function PAINT.panel(f, t)
	PAINT.inset(f, t)
	local c = t.inset
	if not f.lfgoFill then
		f.lfgoFill = f:CreateTexture(nil, "BACKGROUND", nil, -8)
		f.lfgoFill:SetPoint("TOPLEFT", 3, -3)
		f.lfgoFill:SetPoint("BOTTOMRIGHT", -3, 3)
	end
	f.lfgoFill:SetColorTexture(c[1] + 0.03, c[2] + 0.03, c[3] + 0.03, 1)
	f:SetBackdropColor(c[1], c[2], c[3], 1)
	local e = Lighten(t.insetEdge, 0.2)
	f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
end

-- a window title sits on the plaque, or at the top left in flat themes
function PAINT.title(fs, t)
	local plaque = fs.lfgoPlaque
	if plaque then
		fs:ClearAllPoints()
		if t.flat then
			fs:SetPoint("TOPLEFT", fs.lfgoWindow, "TOPLEFT", 52, -12)
			fs:SetFontObject("GameFontNormalLarge")
		else
			fs:SetPoint("TOP", plaque, "TOP", 0, -14)
			fs:SetFontObject("GameFontNormal")
		end
	end
	-- after the font: a new font object brings its own colour
	fs:SetTextColor(t.title[1], t.title[2], t.title[3])
end

-- the metal frame has its own title bar, the plaque would clash with it
function PAINT.plaque(tex, t) tex:SetShown(t.frame ~= "metal" and not t.flat) end

function PAINT.titlebar(tex, t)
	tex:SetShown(t.flat and true or false)
	tex:SetColorTexture(t.title[1], t.title[2], t.title[3], 0.05)
end

-- flat widget colours, from the theme's inset colours
function ns.WidgetColors(t)
	local e = t.insetEdge
	return {
		bg = { e[1] * 0.55, e[2] * 0.55, e[3] * 0.55, 1 },
		edge = { math.min(1, e[1] * 1.7), math.min(1, e[2] * 1.7), math.min(1, e[3] * 1.7), 1 },
		well = { 0, 0, 0, 0.4 },
		line = { e[1] * 1.2, e[2] * 1.2, e[3] * 1.2, 1 },
		accent = { t.title[1], t.title[2], t.title[3] },
	}
end

-- each widget paints itself (UI.Button, UI.Dropdown, UI.Header, UI.Tab)
function PAINT.widget(w, t) w:LfgoPaint(t, ns.WidgetColors(t)) end

function PAINT.crest(tex, t)
	if t.crest then
		tex:SetTexture(t.crest)
		tex:Show()
	else
		tex:Hide()
	end
end

local skinned = {}

function ns.Skin(obj, part)
	if not obj then return obj end
	skinned[part] = skinned[part] or {}
	table.insert(skinned[part], obj)
	PAINT[part](obj, ns.Theme())
	return obj
end

function ns.SetTheme(id)
	if THEMES[id] then ns.db.theme = id end
	local t = ns.Theme()
	for part, list in pairs(skinned) do
		for _, obj in ipairs(list) do PAINT[part](obj, t) end
	end
	ns.Emit("THEME")
end

-- the theme choices, for a menu: one radio item per theme
function ns.ThemeItems(m)
	for _, id in ipairs(ORDER) do
		m:Radio(THEMES[id].label, function() return (ns.db.theme or "classic") == id end, function() ns.SetTheme(id) end)
	end
end

function ns.ThemeName()
	local t = THEMES[ns.db.theme or "classic"] or THEMES.classic
	return t.label
end
