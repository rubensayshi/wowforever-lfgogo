-- Blizzard's shared UI pieces that addons lean on: the standard fonts, UIParent,
-- GameTooltip and the common XML templates. These are look-alikes built from
-- the shim's own widgets, not Blizzard's code.

local W = WowShim

-------------------------------------------------------------------------------
-- Fonts
-------------------------------------------------------------------------------
local FRIZ = "Fonts\\FRIZQT__.TTF"
local ARIAL = "Fonts\\ARIALN.TTF"
local function font(name, file, size, r, g, b, flags) return W.CreateFont(name, file, size, r, g, b, flags) end

local GOLD, WHITE, GREY, RED, GREEN = { 1, 0.82, 0 }, { 1, 1, 1 }, { 0.5, 0.5, 0.5 }, { 1, 0.1, 0.1 }, { 0.1, 1, 0.1 }
for _, def in ipairs({
	{ "GameFontNormal", 12, GOLD }, { "GameFontHighlight", 12, WHITE }, { "GameFontDisable", 12, GREY },
	{ "GameFontRed", 12, RED }, { "GameFontGreen", 12, GREEN }, { "GameFontWhite", 12, WHITE },
	{ "GameFontNormalSmall", 10, GOLD }, { "GameFontHighlightSmall", 10, WHITE }, { "GameFontDisableSmall", 10, GREY },
	{ "GameFontRedSmall", 10, RED }, { "GameFontGreenSmall", 10, GREEN }, { "GameFontWhiteSmall", 10, WHITE },
	{ "GameFontNormalMed3", 14, GOLD }, { "GameFontHighlightMedium", 14, WHITE },
	{ "GameFontNormalLarge", 16, GOLD }, { "GameFontHighlightLarge", 16, WHITE }, { "GameFontDisableLarge", 16, GREY },
	{ "GameFontNormalHuge", 20, GOLD }, { "GameFontHighlightHuge", 20, WHITE },
	{ "GameFontNormalTiny", 9, GOLD }, { "GameFontHighlightExtraSmall", 9, WHITE },
	{ "GameTooltipHeaderText", 14, WHITE }, { "GameTooltipText", 12, WHITE }, { "GameTooltipTextSmall", 10, WHITE },
	{ "SystemFont_Small", 10, WHITE }, { "SystemFont_Med1", 12, WHITE }, { "SystemFont_Large", 16, WHITE },
	{ "QuestFont", 13, { 0, 0, 0 } }, { "QuestTitleFont", 18, { 0, 0, 0 } },
	{ "NumberFontNormal", 14, WHITE }, { "NumberFontNormalSmall", 12, WHITE },
	{ "FriendsFont_Normal", 12, WHITE }, { "FriendsFont_Small", 10, WHITE },
}) do
	font(def[1], FRIZ, def[2], unpack(def[3]))
end
font("ChatFontNormal", ARIAL, 14, 1, 1, 1)
font("ChatFontSmall", ARIAL, 12, 1, 1, 1)
STANDARD_TEXT_FONT, UNIT_NAME_FONT, DAMAGE_TEXT_FONT = FRIZ, FRIZ, FRIZ

-------------------------------------------------------------------------------
-- UIParent / WorldFrame
-------------------------------------------------------------------------------
WorldFrame = CreateFrame("Frame", "WorldFrame")
WorldFrame._strata = "WORLD"
UIParent = CreateFrame("Frame", "UIParent")
W.UIParent = UIParent
WorldFrame:SetAllPoints(UIParent)
UISpecialFrames = {}

function ShowUIPanel(f) if f then f:Show() end end
function HideUIPanel(f) if f then f:Hide() end end
function ToggleFrame(f) if f then f:SetShown(not f:IsShown()) end end

-------------------------------------------------------------------------------
-- Templates
-------------------------------------------------------------------------------
local T = W.templates

T.BackdropTemplate = function() end
T.SecureActionButtonTemplate = function() end
T.SecureHandlerBaseTemplate = function() end
T.SecureFrameTemplate = function() end

-- three-slice red panel button
local function panelSlices(b, file, layer)
	local l = b:CreateTexture(nil, layer)
	l:SetTexture(file); l:SetTexCoord(0, 0.09375, 0, 0.6875)
	l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(12)
	local r = b:CreateTexture(nil, layer)
	r:SetTexture(file); r:SetTexCoord(0.53125, 0.625, 0, 0.6875)
	r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(12)
	local m = b:CreateTexture(nil, layer)
	m:SetTexture(file); m:SetTexCoord(0.09375, 0.53125, 0, 0.6875)
	m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
	return { l, m, r }
end
T.UIPanelButtonTemplate = function(b)
	b:SetSize(40, 22)
	for role, file in pairs({
		normal = "Interface\\Buttons\\UI-Panel-Button-Up",
		pushed = "Interface\\Buttons\\UI-Panel-Button-Down",
		disabled = "Interface\\Buttons\\UI-Panel-Button-Disabled",
	}) do
		for _, t in ipairs(panelSlices(b, file, "BACKGROUND")) do t._role = role end
	end
	-- the slices above are plain textures, so tell the state logic they exist
	b._tex_pushed, b._tex_disabled = { _kind = "file" }, { _kind = "file" }
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
	hl:SetTexCoord(0, 0.625, 0, 0.6875)
	hl:SetBlendMode("ADD"); hl:SetAllPoints()
	hl._role = "highlight"
	b:SetNormalFontObject("GameFontNormal")
	b:SetHighlightFontObject("GameFontHighlight")
	b:SetDisabledFontObject("GameFontDisable")
	b.Text = nil
end
T.UIPanelButtonNoTooltipTemplate = T.UIPanelButtonTemplate
T.GameMenuButtonTemplate = T.UIPanelButtonTemplate
T.UIPanelDynamicResizeButtonTemplate = T.UIPanelButtonTemplate

T.UICheckButtonTemplate = function(c)
	c:SetSize(32, 32)
	c:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
	c:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
	c:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight", "ADD")
	c:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
	c:SetDisabledCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check-Disabled")
	local fs = c:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	fs:SetPoint("LEFT", c, "RIGHT", -2, 0)
	c.Text = fs
end
T.InterfaceOptionsCheckButtonTemplate = T.UICheckButtonTemplate
T.ChatConfigCheckButtonTemplate = T.UICheckButtonTemplate
T.UIRadioButtonTemplate = function(c)
	c:SetSize(16, 16)
	c:SetNormalTexture("Interface\\Buttons\\UI-RadioButton")
	c:GetNormalTexture():SetTexCoord(0, 0.25, 0, 1)
	c:SetCheckedTexture("Interface\\Buttons\\UI-RadioButton")
	c:GetCheckedTexture():SetTexCoord(0.25, 0.5, 0, 1)
end

T.UIPanelCloseButton = function(b)
	b:SetSize(32, 32)
	b:SetNormalTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Up")
	b:SetPushedTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Down")
	b:SetHighlightTexture("Interface\\Buttons\\UI-Panel-MinimizeButton-Highlight", "ADD")
	b:SetScript("OnClick", function(self)
		local p = self:GetParent()
		if p then p:Hide() end
	end)
end
T.UIPanelCloseButtonNoScripts = T.UIPanelCloseButton

T.InputBoxTemplate = function(e)
	local file = "Interface\\Common\\Common-Input-Border"
	local l = e:CreateTexture(nil, "BACKGROUND")
	l:SetTexture(file); l:SetTexCoord(0, 0.0625, 0, 0.625)
	l:SetSize(8, 20); l:SetPoint("LEFT", -5, 0)
	local r = e:CreateTexture(nil, "BACKGROUND")
	r:SetTexture(file); r:SetTexCoord(0.9375, 1, 0, 0.625)
	r:SetSize(8, 20); r:SetPoint("RIGHT", 0, 0)
	local m = e:CreateTexture(nil, "BACKGROUND")
	m:SetTexture(file); m:SetTexCoord(0.0625, 0.9375, 0, 0.625)
	m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
	e.Left, e.Middle, e.Right = l, m, r
	e:SetAutoFocus(false)
	e:SetFontObject("ChatFontNormal")
	e:SetHeight(20)
end
T.SearchBoxTemplate = T.InputBoxTemplate

-------------------------------------------------------------------------------
-- GameTooltip
-------------------------------------------------------------------------------
local PAD = 10
local tip = CreateFrame("Frame", "GameTooltip", UIParent)
tip:SetFrameStrata("TOOLTIP")
tip:SetClampedToScreen(true)
tip:SetBackdrop({
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
})
tip:SetBackdropColor(0.03, 0.03, 0.07, 0.95)
tip:SetBackdropBorderColor(0.8, 0.8, 0.8, 1)
tip:Hide()
tip.lines, tip.used = {}, 0

local function line(i)
	local l = tip.lines[i]
	if not l then
		l = {
			left = tip:CreateFontString("GameTooltipTextLeft" .. i, "ARTWORK", i == 1 and "GameTooltipHeaderText" or "GameTooltipText"),
			right = tip:CreateFontString("GameTooltipTextRight" .. i, "ARTWORK", i == 1 and "GameTooltipHeaderText" or "GameTooltipText"),
		}
		l.left:SetJustifyH("LEFT"); l.right:SetJustifyH("RIGHT")
		tip.lines[i] = l
	end
	return l
end

function tip:ClearLines()
	for _, l in ipairs(self.lines) do l.left:SetText(""); l.right:SetText(""); l.left:Hide(); l.right:Hide() end
	self.used = 0
end
function tip:NumLines() return self.used end
function tip:SetOwner(owner, anchor, x, y)
	self.owner, self.anchorType, self.ox, self.oy = owner, anchor or "ANCHOR_TOPLEFT", x or 0, y or 0
	self:ClearLines()
	self:Hide()
end
function tip:GetOwner() return self.owner end
function tip:IsOwned(owner) return self.owner == owner end
function tip:GetAnchorType() return self.anchorType end
function tip:SetAnchorType(a, x, y) self.anchorType, self.ox, self.oy = a, x or 0, y or 0 end
function tip:AddLine(text, r, g, b, wrap)
	self.used = self.used + 1
	local l = line(self.used)
	l.left:SetText(text or " ")
	l.left:SetTextColor(r or 1, g or 0.82, b or 0)
	l.left.wrapLine = wrap and true or false
	l.left:Show()
	l.right:Hide()
end
function tip:AddDoubleLine(lt, rt, lr, lg, lb, rr, rg, rb)
	self:AddLine(lt, lr, lg, lb)
	local l = line(self.used)
	l.right:SetText(rt or "")
	l.right:SetTextColor(rr or 1, rg or 0.82, rb or 0)
	l.right:Show()
end
function tip:SetText(text, r, g, b, a, wrap)
	self:ClearLines()
	self:AddLine(text, r or 1, g or 1, b or 1, wrap)
	self:Show()
end
function tip:AddTexture() end
function tip:SetMinimumWidth(w) self.minWidth = w end
function tip:SetPadding() end
function tip:SetHyperlink(link) self:SetText(tostring(link)) end
function tip:FadeOut() self:Hide() end

local ANCHORS = {
	ANCHOR_RIGHT = { "BOTTOMLEFT", "TOPRIGHT" }, ANCHOR_LEFT = { "BOTTOMRIGHT", "TOPLEFT" },
	ANCHOR_TOP = { "BOTTOM", "TOP" }, ANCHOR_BOTTOM = { "TOP", "BOTTOM" },
	ANCHOR_TOPLEFT = { "BOTTOMLEFT", "TOPLEFT" }, ANCHOR_TOPRIGHT = { "BOTTOMRIGHT", "TOPRIGHT" },
	ANCHOR_BOTTOMLEFT = { "TOPRIGHT", "BOTTOMLEFT" }, ANCHOR_BOTTOMRIGHT = { "TOPLEFT", "BOTTOMRIGHT" },
}
local frameShow = W.Frame.Show
function tip:Show()
	-- widths first: wrapped lines follow the widest plain line
	local width, anyWrap = self.minWidth or 0, false
	for i = 1, self.used do
		local l = self.lines[i]
		l.left:SetWidth(0); l.left:ClearAllPoints()
		if l.left.wrapLine then
			anyWrap = true
		else
			local w = l.left:GetUnboundedStringWidth()
			if l.right:IsShown() then w = w + 40 + l.right:GetUnboundedStringWidth() end
			if w > width then width = w end
		end
	end
	if anyWrap and width < 220 then width = 220 end
	local y = -PAD
	for i = 1, self.used do
		local l = self.lines[i]
		l.left:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, y)
		l.left:SetWordWrap(l.left.wrapLine)
		if l.left.wrapLine then l.left:SetWidth(width) end
		if l.right:IsShown() then
			l.right:ClearAllPoints()
			l.right:SetPoint("TOPRIGHT", self, "TOPRIGHT", -PAD, y)
		end
		y = y - l.left:GetHeight() - 2
	end
	self:SetSize(width + PAD * 2, -y + PAD - 2)
	local a = ANCHORS[self.anchorType]
	if self.anchorType == "ANCHOR_CURSOR" or not self.owner then
		self:ClearAllPoints()
		self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", W.mx + 16, W.my + 8)
	elseif a then
		self:ClearAllPoints()
		self:SetPoint(a[1], self.owner, a[2], self.ox or 0, self.oy or 0)
	elseif self:GetNumPoints() == 0 then
		self:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -20, 80)   -- ANCHOR_NONE: the addon places it itself
	end
	frameShow(self)
end
GameTooltip_SetDefaultAnchor = function(t, parent) t:SetOwner(parent, "ANCHOR_NONE") end
