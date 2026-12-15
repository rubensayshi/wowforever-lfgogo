local _, ns = ...
local L = ns.L
local UI = ns.UI

-- The settings window, opened from the gear: theme, search languages, auto
-- search, the saved message, whisper on invite, and the window options.
-- Every change is saved at once; there is no OK button.

local Settings = {}
ns.Settings = Settings

local W, H = 440, 500
local p   -- the window

-------------------------------------------------------------------------------
-- Languages
-------------------------------------------------------------------------------
local function LanguageValue()
	local n, name = 0, nil
	for _, l in ipairs(ns.LANGUAGES) do
		if ns.db.languages[l[1]] then n = n + 1; name = l[2] end
	end
	if n == #ns.LANGUAGES then return L["All languages"] end
	if n == 0 then return L["Only my language"] end
	if n == 1 then return name end
	return string.format(L["%d languages"], n)
end

local function LanguagesChanged()
	p.langDD:SetValue(LanguageValue())
	if ns.Finder.SearchChanged then ns.Finder.SearchChanged() end
end

local function LanguageMenu(m)
	m:Title(L["Search in these languages"])
	m:Item(ns.Gold(L["All languages"]), function()
		ns.db.languages = ns.AllLanguages()
		LanguagesChanged()
	end)
	m:Item(ns.Gold(L["Only my language"]), function()
		ns.db.languages = { [ns.MyLanguage()] = true }
		LanguagesChanged()
	end)
	m:Line()
	for _, l in ipairs(ns.LANGUAGES) do
		local loc = l[1]
		m:Check(l[2], function() return ns.db.languages[loc] end, function()
			ns.db.languages[loc] = not ns.db.languages[loc] or nil
			LanguagesChanged()
		end)
	end
end

-------------------------------------------------------------------------------
-- Building blocks
-------------------------------------------------------------------------------
local y   -- where the next line goes, from the top

local function Heading(text)
	y = y - 14
	local h = UI.Text(p, text, "GameFontNormal")
	h:SetPoint("TOPLEFT", 16, y)
	local line = p:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(1, 0.82, 0, 0.25)
	line:SetHeight(1)
	line:SetPoint("LEFT", h, "RIGHT", 8, 0)
	line:SetPoint("RIGHT", p, "RIGHT", -16, 0)
	y = y - 22
end

-- a label on the left, a dropdown on the right
local function DropdownLine(label, build)
	local t = UI.Text(p, label, "GameFontHighlightSmall")
	t:SetPoint("TOPLEFT", 24, y - 7)
	local dd = UI.Dropdown(p, 170, build)
	dd:SetPoint("TOPLEFT", 150, y)
	y = y - 30
	return dd
end

local function CheckLine(label, tip, onToggle, indent)
	local c = UI.Check(p, label, onToggle)
	c:SetPoint("TOPLEFT", 20 + (indent or 0), y)
	if tip then UI.Tip(c, label, tip) end
	y = y - 26
	return c
end

local function InputLine(placeholder, onChange, tipTitle, tip)
	local eb = UI.Input(p, W - 56, 20, placeholder)
	eb:SetPoint("TOPLEFT", 30, y)
	eb:SetMaxLetters(255)
	eb:SetScript("OnTextChanged", function(self, user) if user then onChange(self:GetText() or "") end end)
	if tip then
		eb:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(tipTitle)
			GameTooltip:AddLine(tip, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		eb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	y = y - 28
	return eb
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function Build()
	p = UI.Panel(UIParent, "panel", "LFGogoSettings")
	p:SetSize(W, H)
	p:SetFrameStrata("DIALOG")
	p:SetToplevel(true)
	p:SetClampedToScreen(true)
	p:SetMovable(true)
	p:EnableMouse(true)
	p:RegisterForDrag("LeftButton")
	p:SetScript("OnDragStart", p.StartMoving)
	p:SetScript("OnDragStop", p.StopMovingOrSizing)
	tinsert(UISpecialFrames, "LFGogoSettings")
	p:Hide()
	Settings.frame = p

	local title = UI.Text(p, L["Settings"], "GameFontNormalLarge")
	title:SetPoint("TOPLEFT", 16, -14)
	local x = CreateFrame("Button", nil, p, "UIPanelCloseButton")
	x:SetPoint("TOPRIGHT", -4, -4)
	x:SetScript("OnClick", function() p:Hide() end)

	y = -30
	Heading(L["Look"])
	p.themeDD = DropdownLine(L["Theme"], function(m)
		ns.ThemeItems(m)
		m:OnClose(function() p.themeDD:SetValue(ns.ThemeName()) end)
	end)

	Heading(L["Searching"])
	p.langDD = DropdownLine(L["Languages"], LanguageMenu)
	p.auto = CheckLine(L["Search again when I press any key"],
		L["While the window is open, pressing any key searches again (at most every 5 seconds). The game only lets addons search when you press a key or click."],
		function(on) ns.db.autoSearch = on; ns.Finder.Tick() end)

	Heading(L["Messages"])
	local saved = UI.Text(p, L["Saved message (this character)"], "GameFontHighlightSmall")
	saved:SetPoint("TOPLEFT", 24, y)
	y = y - 16
	p.saved = InputLine(string.format(L["e.g. %s"], '"' .. L["Hi level 44 balance druid"] .. '"'),
		function(text) ns.SetSavedMessage(text) end,
		L["Saved message"], L["Send Saved Message whispers it to the selected player or group leader."])
	p.inviteOn = CheckLine(L["Whisper players when I invite them"],
		L["Each invite you send from LFGogo also whispers them the message below."],
		function(on) ns.db.inviteWhisper.on = on end)
	p.inviteText = InputLine(string.format(L["e.g. %s"], '"' .. L["Invited you, we're heading to the dungeon now"] .. '"'),
		function(text) ns.db.inviteWhisper.text = ns.Trim(text) end)

	Heading(L["Window"])
	p.replace = CheckLine(L["Replace Blizzard's LFG window"],
		L["The LFG key and Blizzard's buttons open LFGogo instead. The Blizzard UI button still opens Blizzard's window."],
		function(on)
			ns.db.replaceBlizzard = on
			ns.Blizz.UpdateBinding()
		end)
	p.export = CheckLine(L["Send results to the companion app"],
		L["Writes search results and armory lookups to Logs\\General.log, where the LFGogo Companion app reads them."],
		function(on)
			ns.Export.Command(on and "on" or "off")
			Settings.Update()
		end)
	p.pump = CheckLine(L["Write them to disk at once"],
		L["The game only writes its log every 50 KB or so. This adds padding after each update so the companion sees it right away."],
		function(on) if on ~= ns.db.export.pump then ns.Export.Command("pump") end end, 20)

	local reset = UI.Button(p, L["Reset window"], 120, 22)
	reset:SetPoint("BOTTOMLEFT", 16, 14)
	reset:SetScript("OnClick", function() ns.Win.ResetPosition() end)
	UI.Tip(reset, L["Reset window"], L["Puts the window back in the middle at its normal size."])
	local tour = UI.Button(p, L["Show the tour"], 120, 22)
	tour:SetPoint("LEFT", reset, "RIGHT", 6, 0)
	tour:SetScript("OnClick", function()
		p:Hide()
		ns.Win.Show()
		ns.Tour.Start()
	end)

	p:SetHeight(-y + 50)
	p:SetScript("OnShow", Settings.Update)
	p:SetScript("OnHide", function()
		p.saved:ClearFocus()
		p.inviteText:ClearFocus()
		ns.Menu.Close()
	end)
end

-- show the saved values
function Settings.Update()
	if not (p and p:IsShown()) then return end
	p.themeDD:SetValue(ns.ThemeName())
	p.langDD:SetValue(LanguageValue())
	p.auto:SetChecked(ns.db.autoSearch)
	if not p.saved:HasFocus() then p.saved:SetText(ns.SavedMessage()) end
	p.inviteOn:SetChecked(ns.db.inviteWhisper.on)
	if not p.inviteText:HasFocus() then p.inviteText:SetText(ns.db.inviteWhisper.text or "") end
	p.replace:SetChecked(ns.db.replaceBlizzard)
	local canExport = ns.Export.CanLookup()
	p.export:SetChecked(canExport and ns.db.export.enabled)
	p.export:SetEnabled(canExport)
	p.pump:SetChecked(ns.db.export.pump)
	p.pump:SetEnabled(canExport and ns.db.export.enabled)
end

function Settings.Toggle()
	if not p then Build() end
	if p:IsShown() then p:Hide(); return end
	-- next to the main window when there's room, else over it
	local main = ns.Win.frame
	p:ClearAllPoints()
	if main and main:IsShown() and (main:GetRight() or 0) + W + 8 < UIParent:GetWidth() then
		p:SetPoint("TOPLEFT", main, "TOPRIGHT", 4, 0)
	elseif main and main:IsShown() then
		p:SetPoint("TOPRIGHT", main, "TOPRIGHT", -40, -40)
	else
		p:SetPoint("CENTER")
	end
	p:Show()
end

function Settings.IsShown() return p ~= nil and p:IsShown() end

ns.Listen("MESSAGE", Settings.Update)
