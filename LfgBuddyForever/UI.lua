local ADDON, M = ...
local L = M.L

local ROW_HEIGHT = 22
local FRAME_W, FRAME_H = 880, 560        -- default (and minimum) width, default height
local MIN_H, MAX_W, MAX_H = 420, 1600, 1200
local GOLD = { 1, 0.82, 0 }

-- Column layout: key is the sort key (nil = not sortable)
local COLUMNS = {
	{ key = "name",     label = L["Name"],     x = 6,   w = 140 },
	{ key = "level",    label = L["Lvl"],      x = 132, w = 32  },
	{ key = "class",    label = L["Class"],    x = 166, w = 92  },
	{ key = "role",     label = L["Roles"],    x = 260, w = 84  },
	{ key = "activity", label = L["Activity"], x = 320, w = 126 },
	{ key = "zone",     label = L["Zone"],     x = 470, w = 98  },
	{ key = "members",  label = L["Group"],    x = 590, w = 96  },
	{ key = "style",    label = L["Style"],    x = 568, w = 78  },
	{ key = "age",      label = L["Listed"],   x = 648, w = 48  },
}

-------------------------------------------------------------------------------
-- Small helpers
-------------------------------------------------------------------------------
-- Remember the starting widths so resizing can grow some columns.
for _, c in ipairs(COLUMNS) do c.baseW = c.w end
-- Extra width from resizing goes to these columns (share of the extra space).
local GROW = { name = 0.35, activity = 0.65 }

local function LayoutColumns(extra)
	extra = math.max(0, extra or 0)
	local x = COLUMNS[1].x
	for _, c in ipairs(COLUMNS) do
		c.x = x
		c.w = c.baseW + math.floor(extra * (GROW[c.key] or 0))
		x = x + c.w + 2
	end
end

local function AtlasExists(atlas)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) ~= nil
end

local ROLE_COORDS = {
	TANK = { 0, 19 / 64, 22 / 64, 41 / 64 },
	HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
	DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}

function M.SetRoleIcon(tex, role)
	local atlas = M.ROLE_ATLAS[role]
	if atlas and AtlasExists(atlas) then
		tex:SetAtlas(atlas)
	else
		tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
		tex:SetTexCoord(unpack(ROLE_COORDS[role]))
	end
	tex:Show()
end

function M.SetClassIcon(tex, class)
	if not class then tex:Hide(); return end
	local atlas = "groupfinder-icon-class-" .. class:lower()
	if AtlasExists(atlas) then
		tex:SetAtlas(atlas)
	elseif CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
		tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
		tex:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
	else
		tex:Hide()
		return
	end
	tex:Show()
end

local function SetEmptySlot(tex)
	if AtlasExists("groupfinder-icon-emptyslot") then
		tex:SetAtlas("groupfinder-icon-emptyslot")
	else
		tex:SetColorTexture(0.2, 0.2, 0.2, 0.6)
	end
	tex:Show()
end

function M.FormatAge(sec)
	sec = math.max(0, math.floor(sec or 0))
	if sec < 60 then return string.format(L["%ds"], sec) end
	if sec < 3600 then return string.format(L["%dm"], math.floor(sec / 60)) end
	return string.format(L["%dh %dm"], math.floor(sec / 3600), math.floor(sec % 3600 / 60))
end

local function CurrentAge(e)
	local extra = M.lastResults and (GetTime() - M.lastResults) or 0
	return e.age + extra
end

-- Classic "dark parchment" panel with the gold dialog border
function M.ClassicBackdrop(frame, inset)
	if not frame.SetBackdrop then Mixin(frame, BackdropTemplateMixin) end
	-- painted by the current theme (Theme.lua)
	return M.Skin(frame, inset and "inset" or "window")
end

-- Buttons grow to fit their text, so longer languages (German, French...) never spill out.
local function FitButton(b)
	local fs = b.GetFontString and b:GetFontString()
	local tw = fs and fs:GetStringWidth()
	if tw and tw > 0 then b:SetWidth(math.max(b.minWidth, math.ceil(tw) + 24)) end
end

function M.Button(parent, text, w, h)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b.minWidth = w or 100
	b:SetSize(b.minWidth, h or 22)
	local setText = b.SetText
	b.SetText = function(self, t)
		setText(self, t)
		FitButton(self)
	end
	b:SetText(text)
	return b
end

function M.Label(parent, text, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
	fs:SetText(text or "")
	return fs
end

function M.Check(parent, label, onClick)
	local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	c:SetSize(24, 24)
	local fs = M.Label(c, label, "GameFontHighlightSmall")
	fs:SetPoint("LEFT", c, "RIGHT", 0, 1)
	c.label = fs
	c:SetHitRectInsets(0, -fs:GetStringWidth() - 4, 0, 0)
	c:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
		onClick(self:GetChecked() and true or false)
	end)
	return c
end

-- Vanilla-looking dropdown: the old UIDropDownMenu textures, opening a modern menu
function M.Dropdown(parent, width, generator)
	local dd = CreateFrame("Button", nil, parent)
	dd:SetSize(width, 26)
	local tex = "Interface\\Glues\\CharacterCreate\\CharacterCreate-LabelFrame"
	local l = dd:CreateTexture(nil, "BACKGROUND")
	l:SetTexture(tex); l:SetTexCoord(0, 0.1953125, 0, 1)
	l:SetSize(25, 64); l:SetPoint("LEFT", -16, 1)
	local r = dd:CreateTexture(nil, "BACKGROUND")
	r:SetTexture(tex); r:SetTexCoord(0.8046875, 1, 0, 1)
	r:SetSize(25, 64); r:SetPoint("RIGHT", 16, 1)
	local m = dd:CreateTexture(nil, "BACKGROUND")
	m:SetTexture(tex); m:SetTexCoord(0.1953125, 0.8046875, 0, 1)
	m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")

	local arrow = dd:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	arrow:SetSize(22, 22); arrow:SetPoint("RIGHT", -2, 3)
	dd.arrow = arrow

	local text = dd:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	text:SetPoint("LEFT", 6, 3); text:SetPoint("RIGHT", arrow, "LEFT", -2, 0)
	text:SetJustifyH("CENTER"); text:SetWordWrap(false)
	dd.text = text

	-- A second click on the button closes the menu. Blizzard's menu manager
	-- closes open menus on any mouse-down, before our OnClick runs, so we
	-- remember whether the menu was open when this click started.
	local function MenuOpen()
		return dd.menu and dd.menu.IsShown and dd.menu:IsShown() and dd.menu.__lfgbOwner == dd
	end
	dd:SetScript("OnMouseDown", function()
		arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
		dd.wasOpen = MenuOpen() or (dd.closedAt and GetTime() - dd.closedAt < 0.25)
	end)
	dd:SetScript("OnMouseUp", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up") end)
	dd:SetScript("OnClick", function(self)
		PlaySound(SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115)
		local wasOpen = self.wasOpen or MenuOpen()
		self.wasOpen = nil
		if wasOpen then
			if MenuOpen() and self.menu.Close then self.menu:Close() end
			self.menu = nil
			return
		end
		self:OpenMenu()
	end)
	function dd:OpenMenu()
		local self = dd
		do
			local menu = M.ContextMenu(self, function(owner, root)
				root:SetScrollMode(420)
				root:AddMenuReleasedCallback(function() self.closedAt = GetTime() end)
				generator(root)
			end, self)
			self.menu = menu
			if menu then
				menu.__lfgbOwner = self
				if not menu.__lfgbHooked and menu.HookScript then
					menu.__lfgbHooked = true
					menu:HookScript("OnHide", function(m)
						local owner = m.__lfgbOwner
						if owner then owner.closedAt = GetTime() end
					end)
				end
			end
		end
	end
	-- Rebuild an open menu, e.g. after an option changes which items it lists.
	function dd:Reopen()
		if MenuOpen() and dd.menu.Close then dd.menu:Close() end
		C_Timer.After(0, function() dd:OpenMenu() end)
	end
	function dd:SetText(s) text:SetText(s) end
	return dd
end

-------------------------------------------------------------------------------
-- Main window
-------------------------------------------------------------------------------
local f, rows, headerButtons = nil, {}, {}
local display = {}        -- flat list of { header = key } or { entry = e }
local offset = 0
local selectedID = nil
local visibleRows = 0

local function SelectedEntry()
	if not selectedID then return nil end
	for _, e in ipairs(M.entries) do
		if e.id == selectedID then return e end
	end
end
M.SelectedEntry = SelectedEntry
M.Listen("WHISPER_CHANGED", function() if M.UpdateButtons then M.UpdateButtons() end end)

local function UpdateButtons()
	if not f then return end
	local e = SelectedEntry()
	f.whisperBtn:SetEnabled(e ~= nil and not e.hasSelf)
	f.quickBtn:SetEnabled(e ~= nil and not e.hasSelf and M.GetQuickWhisper() ~= "")
	f.inviteBtn:SetEnabled(M.CanInvite(e))
	f.inviteBtn:SetText(M.InviteLabel())
	f.hideBtn:SetEnabled(e ~= nil and not e.hasSelf)
end
M.UpdateButtons = UpdateButtons

-- speech bubble after a name you whispered lately; green text once they answered
function M.WhisperTag(name)
	local c = M.WhisperState(name)
	if not c then return "" end
	-- tinted in your chat's whisper colour (pink/purple by default)
	local info = ChatTypeInfo and ChatTypeInfo.WHISPER
	local r, g, b = (info and info.r) or 1, (info and info.g) or 0.5, (info and info.b) or 1
	return string.format(" |TInterface\\GossipFrame\\GossipGossipIcon:13:13:0:0:16:16:0:16:0:16:%d:%d:%d|t",
		math.floor(r * 255), math.floor(g * 255), math.floor(b * 255)) .. (c.replied and "|cff66ff66!|r" or "")
end

function M.WhisperTooltipLine(name)
	local c = M.WhisperState(name)
	if not c then return end
	GameTooltip:AddLine(string.format(L["You whispered them %s ago"], M.FormatAge(time() - c.sent)), 0.6, 0.8, 1)
	if c.replied then GameTooltip:AddLine(string.format(L["They answered %s ago"], M.FormatAge(time() - c.replied)), 0.4, 1, 0.4) end
end

local function ShowEntryTooltip(row, e)
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	local r, g, b = M.ClassColor(e.class)
	GameTooltip:AddLine(e.name, r, g, b)
	if e.delisted then GameTooltip:AddLine(L["This listing was removed."], 1, 0.2, 0.2) end
	M.WhisperTooltipLine(e.name)
	if e.isSolo then
		if e.numFriends > 0 then GameTooltip:AddLine(L["Your friend"], 0.4, 0.8, 1) end
		if e.numGuild > 0 then GameTooltip:AddLine(L["In your guild"], 0.25, 1, 0.25) end
	else
		if e.numFriends > 0 then GameTooltip:AddLine(string.format(e.numFriends == 1 and L["%d friend in this group"] or L["%d friends in this group"], e.numFriends), 0.4, 0.8, 1) end
		if e.numGuild > 0 then GameTooltip:AddLine(string.format(e.numGuild == 1 and L["%d guild member in this group"] or L["%d guild members in this group"], e.numGuild), 0.25, 1, 0.25) end
	end
	if e.isSolo then
		GameTooltip:AddLine(string.format(L["Level %s %s"], e.level or "?", M.ClassName(e.class)), 1, 1, 1)
		local roles = {}
		for _, role in ipairs(M.ROLES) do if e.roles[role] then roles[#roles + 1] = M.ROLE_LABEL[role] end end
		if #roles > 0 then GameTooltip:AddLine(L["Can play:"] .. " " .. table.concat(roles, ", "), 0.8, 0.8, 0.8) end
		if e.area and e.area ~= "" then GameTooltip:AddLine(e.area, 0.6, 0.6, 0.6) end
	else
		GameTooltip:AddLine(string.format(L["%d/%d members"], e.numMembers, e.maxPlayers), 1, 1, 1)
		for _, m in ipairs(e.members) do
			local mr, mg, mb = M.ClassColor(m.class)
			local role = m.role and M.ROLE_LABEL[m.role] or ""
			local right = m.area and (m.area .. (role ~= "" and ("  |cff888888" .. role .. "|r") or "")) or role
			GameTooltip:AddDoubleLine((m.isLeader and "|cffffd100*|r " or "  ") .. (m.name or "?") .. "  |cffaaaaaa" .. (m.level or "") .. "|r",
				right, mr, mg, mb, 0.7, 0.7, 0.7)
		end
		local need = {}
		for _, role in ipairs(M.ROLES) do if e.needs and e.needs[role] then need[#need + 1] = M.ROLE_LABEL[role] end end
		if #need > 0 then GameTooltip:AddLine(L["Needs:"] .. " " .. table.concat(need, ", "), 0.4, 1, 0.4) end
	end
	if e.comment ~= "" then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine('"' .. e.comment .. '"', 1, 0.82, 0, true)
	end
	GameTooltip:AddLine(" ")
	for _, aid in ipairs(e.activityIDs) do
		local on = M.db.activities[aid]
		GameTooltip:AddLine(M.ActivityFullName(aid), on and 0.4 or 0.6, on and 0.8 or 0.6, on and 1 or 0.6)
	end
	local style = M.PlaystyleName(e.playstyle)
	if style ~= "" then GameTooltip:AddLine(L["Playstyle:"] .. " " .. style, 0.6, 1, 0.6) end
	if e.newPlayerFriendly then GameTooltip:AddLine(L["New player friendly"], 0.4, 1, 0.4) end
	GameTooltip:AddLine(string.format(L["Listed %s ago"], M.FormatAge(CurrentAge(e))), 0.5, 0.5, 0.5)
	GameTooltip:AddLine(L["Double-click to whisper. Right-click for options."], 0.5, 0.5, 0.5)
	GameTooltip:Show()
end

-- Tiny window holding a player's name, selected and ready for Ctrl+C
-- (addons can't write to the clipboard themselves).
local copyPop
function M.ShowCopyName(name)
	if not copyPop then
		local p = CreateFrame("Frame", "LfgBuddyCopyName", UIParent, "BackdropTemplate")
		if not p.SetBackdrop then Mixin(p, BackdropTemplateMixin) end
		M.Skin(p, "panel")
		p:SetFrameStrata("FULLSCREEN_DIALOG")
		p:SetSize(240, 58)
		p:SetClampedToScreen(true)
		p:EnableMouse(true)
		p:Hide()
		p.label = M.Label(p, L["Press Ctrl+C to copy"], "GameFontHighlightSmall")
		p.label:SetPoint("TOPLEFT", 10, -8)
		local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
		close:SetSize(22, 22); close:SetPoint("TOPRIGHT", 0, 0)
		local eb = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
		eb:SetAutoFocus(false)
		eb:SetHeight(20)
		eb:SetPoint("BOTTOMLEFT", 14, 10); eb:SetPoint("BOTTOMRIGHT", -10, 10)
		-- keep the name intact and selected whatever gets typed
		eb:SetScript("OnTextChanged", function(self, user)
			if user then self:SetText(p.name or ""); self:HighlightText() end
		end)
		eb:SetScript("OnKeyDown", function(self, key)
			if key == "C" and (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) then
				-- let the copy happen first, then get out of the way
				C_Timer.After(0.1, function() p:Hide() end)
			end
		end)
		eb:SetScript("OnEnterPressed", function() p:Hide() end)
		eb:SetScript("OnEscapePressed", function() p:Hide() end)
		p.edit = eb
		if UISpecialFrames then tinsert(UISpecialFrames, "LfgBuddyCopyName") end
		copyPop = p
	end
	local p = copyPop
	p.name = name or ""
	local x, y = GetCursorPosition()
	local s = UIParent:GetEffectiveScale()
	p:ClearAllPoints()
	p:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
	p:Show()
	p.edit:SetText(p.name)
	p.edit:SetCursorPosition(0)
	p.edit:SetFocus()
	p.edit:HighlightText()
end

local function OpenRowMenu(row, e)
	M.ContextMenu(row, function(owner, root)
		root:CreateTitle(e.name)
		root:CreateButton(L["Whisper"], function() M.Whisper(e.name) end)
		if M.CanInvite(e) then
			root:CreateButton(L["Invite"], function() M.Invite(e) end)
		end
		root:CreateButton(L["Copy name"], function() M.ShowCopyName(e.name) end)
		if M.CanArmoryLookup and M.CanArmoryLookup() then
			root:CreateButton(L["Armory"], function() M.ArmoryLookup(e.name, e.class, e.level) end)
			-- a group: the other members too
			if not e.isSolo and #e.members <= 10 then
				root:CreateButton(L["Armory"] .. ": " .. L["compare the whole group"], function()
					for _, m in ipairs(e.members) do
						if m.name then M.ArmoryLookup(m.name, m.class, m.level, true) end
					end
				end)
				for _, m in ipairs(e.members) do
					if m.name and m.name ~= e.name then
						root:CreateButton(L["Armory"] .. ": " .. m.name, function() M.ArmoryLookup(m.name, m.class, m.level) end)
					end
				end
			end
		end
		if not e.hasSelf then
			root:CreateButton(L["Hide this player"], function() M.HidePlayer(e.name) end)
		end
		if not e.hasSelf and M.StartReport then
			root:CreateButton(L["Report..."], function() M.StartReport(e) end)
		end
	end)
end

local function CreateRow(parent, i)
	local row = CreateFrame("Button", nil, parent)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT", parent, "RIGHT", -24, 0)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	hl:SetBlendMode("ADD"); hl:SetAllPoints(); hl:SetAlpha(0.5)

	row.sel = row:CreateTexture(nil, "BACKGROUND")
	row.sel:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight")
	row.sel:SetBlendMode("ADD"); row.sel:SetAllPoints()
	row.sel:SetVertexColor(1, 0.82, 0, 0.45)

	row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.stripe:SetAllPoints(); row.stripe:SetColorTexture(1, 1, 1, 0.03)

	-- section header pieces
	row.bar = row:CreateTexture(nil, "BACKGROUND")
	row.bar:SetAllPoints(); row.bar:SetColorTexture(0.35, 0.25, 0.08, 0.75)
	row.headText = M.Label(row, "", "GameFontNormal")
	row.headText:SetPoint("LEFT", 22, 0)
	row.toggle = row:CreateTexture(nil, "ARTWORK")
	row.toggle:SetSize(14, 14); row.toggle:SetPoint("LEFT", 4, 0)

	local function col(i) return COLUMNS[i] end
	row.crown = row:CreateTexture(nil, "ARTWORK")
	row.crown:SetSize(12, 12)
	row.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
	row.crown:SetPoint("LEFT", col(1).x, 0)
	row.name = M.Label(row, "", "GameFontNormal")
	row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)

	row.level = M.Label(row, "", "GameFontHighlightSmall")
	row.level:SetPoint("LEFT", col(2).x, 0); row.level:SetWidth(col(2).w); row.level:SetJustifyH("LEFT")

	row.classIcon = row:CreateTexture(nil, "ARTWORK")
	row.classIcon:SetSize(16, 16); row.classIcon:SetPoint("LEFT", col(3).x, 0)
	row.className = M.Label(row, "", "GameFontHighlightSmall")
	row.className:SetPoint("LEFT", row.classIcon, "RIGHT", 3, 0)
	row.className:SetWidth(col(3).w - 20); row.className:SetJustifyH("LEFT"); row.className:SetWordWrap(false)

	-- up to 5 role icons: a player's roles, or one per group member
	row.roleIcons = {}
	for r = 1, 5 do
		local t = row:CreateTexture(nil, "ARTWORK")
		t:SetSize(15, 15)
		t:SetPoint("LEFT", col(4).x + (r - 1) * 16, 0)
		row.roleIcons[r] = t
	end

	row.activity = M.Label(row, "", "GameFontHighlightSmall")
	row.activity:SetPoint("LEFT", col(5).x, 0); row.activity:SetWidth(col(5).w)
	row.activity:SetJustifyH("LEFT"); row.activity:SetWordWrap(false)

	row.slots = {}
	for s = 1, 5 do
		local t = row:CreateTexture(nil, "ARTWORK")
		t:SetSize(16, 16)
		t:SetPoint("LEFT", col(6).x + (s - 1) * 18, 0)
		row.slots[s] = t
	end
	row.groupText = M.Label(row, "", "GameFontHighlightSmall")
	row.groupText:SetPoint("LEFT", col(6).x, 0); row.groupText:SetWidth(col(6).w); row.groupText:SetJustifyH("LEFT")

	row.style = M.Label(row, "", "GameFontHighlightSmall")
	row.style:SetPoint("LEFT", col(7).x, 0); row.style:SetWidth(col(7).w)
	row.style:SetJustifyH("LEFT"); row.style:SetWordWrap(false)

	row.zone = M.Label(row, "", "GameFontHighlightSmall")
	row.zone:SetJustifyH("LEFT"); row.zone:SetWordWrap(false)

	row.age = M.Label(row, "", "GameFontDisableSmall")
	row.age:SetPoint("LEFT", col(8).x, 0); row.age:SetWidth(col(8).w); row.age:SetJustifyH("LEFT")

	row:SetScript("OnClick", function(self, button)
		if self.headerKey then
			M.db.collapsed[self.headerKey] = not M.db.collapsed[self.headerKey]
			M.Refresh()
			return
		end
		local e = self.entry
		if not e then return end
		if button == "RightButton" then
			selectedID = e.id
			M.RefreshRows()
			OpenRowMenu(self, e)
		else
			selectedID = (selectedID == e.id) and nil or e.id
			M.RefreshRows()
		end
	end)
	row:SetScript("OnDoubleClick", function(self, button)
		if button ~= "LeftButton" then return end   -- right double-click is the menu, not a whisper
		if self.entry and not self.entry.hasSelf then M.Whisper(self.entry.name) end
	end)
	row:SetScript("OnEnter", function(self)
		if self.entry then ShowEntryTooltip(self, self.entry) end
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

-- Re-anchor a row's cells to the current column positions (after a resize).
local function PositionRow(row)
	local C = {}
	for _, c in ipairs(COLUMNS) do C[c.key] = c end
	C[1], C[2], C[3], C[4], C[5] = C.name, C.level, C.class, C.role, C.activity
	C[6], C[7], C[8] = C.members, C.style, C.age
	row.zone:ClearAllPoints(); row.zone:SetPoint("LEFT", C.zone.x, 0); row.zone:SetWidth(C.zone.w)
	row.crown:ClearAllPoints(); row.crown:SetPoint("LEFT", C[1].x, 0)
	row.level:ClearAllPoints(); row.level:SetPoint("LEFT", C[2].x, 0); row.level:SetWidth(C[2].w)
	row.classIcon:ClearAllPoints(); row.classIcon:SetPoint("LEFT", C[3].x, 0)
	row.className:SetWidth(C[3].w - 20)
	for r = 1, 5 do
		row.roleIcons[r]:ClearAllPoints(); row.roleIcons[r]:SetPoint("LEFT", C[4].x + (r - 1) * 16, 0)
	end
	row.activity:ClearAllPoints(); row.activity:SetPoint("LEFT", C[5].x, 0); row.activity:SetWidth(C[5].w)
	for k = 1, 5 do
		row.slots[k]:ClearAllPoints(); row.slots[k]:SetPoint("LEFT", C[6].x + (k - 1) * 18, 0)
	end
	row.groupText:ClearAllPoints(); row.groupText:SetPoint("LEFT", C[6].x, 0); row.groupText:SetWidth(C[6].w)
	row.style:ClearAllPoints(); row.style:SetPoint("LEFT", C[7].x, 0); row.style:SetWidth(C[7].w)
	row.age:ClearAllPoints(); row.age:SetPoint("LEFT", C[8].x, 0); row.age:SetWidth(C[8].w)
end

local function HideEntryParts(row)
	row.crown:Hide(); row.name:Hide(); row.level:Hide(); row.classIcon:Hide(); row.className:Hide()
	row.activity:Hide(); row.style:Hide(); row.age:Hide(); row.groupText:Hide(); row.sel:Hide(); row.zone:Hide()
	for _, t in ipairs(row.roleIcons) do t:Hide() end
	for _, t in ipairs(row.slots) do t:Hide() end
end

local function FillHeaderRow(row, item)
	HideEntryParts(row)
	row.entry, row.headerKey = nil, item.header
	row.bar:Show(); row.headText:Show(); row.toggle:Show(); row.stripe:Hide()
	local collapsed = M.db.collapsed[item.header]
	row.toggle:SetTexture(collapsed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
	row.headText:SetText(string.format("%s |cffaaaaaa(%d)|r", item.label, item.count))
end

local function FillEntryRow(row, e, index)
	row.bar:Hide(); row.headText:Hide(); row.toggle:Hide()
	row.headerKey, row.entry = nil, e
	row.stripe:SetShown(index % 2 == 0)
	row.sel:SetShown(e.id == selectedID)

	local dim = e.delisted
	-- name
	row.name:ClearAllPoints()
	if not e.isSolo then
		row.crown:Show()
		row.name:SetPoint("LEFT", row.crown, "RIGHT", 2, 0)
		row.name:SetWidth(COLUMNS[1].w - 14)
	else
		row.crown:Hide()
		row.name:SetPoint("LEFT", COLUMNS[1].x, 0)
		row.name:SetWidth(COLUMNS[1].w)
	end
	local tag = ""
	if e.numFriends > 0 then tag = tag .. " |TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:14:14|t" end
	if e.numGuild > 0 then tag = tag .. " |TInterface\\GossipFrame\\TabardGossipIcon:13:13|t" end
	tag = tag .. M.WhisperTag(e.name)
	row.name:SetText((e.hasSelf and (e.name .. " |cff66ff66(you)|r") or e.name) .. tag)
	if dim then row.name:SetTextColor(0.4, 0.4, 0.4) else row.name:SetTextColor(M.ClassColor(e.class)) end
	row.name:Show()

	local lvl = e.level or e.avgLevel   -- the leader's level, also for groups
	row.level:SetText(lvl and tostring(lvl) or "")
	row.level:Show()

	M.SetClassIcon(row.classIcon, e.class)
	row.classIcon:SetDesaturated(dim)
	row.className:SetText(M.ClassName(e.class))
	row.className:Show()

	-- players: the roles they can play; groups: one icon per member's role
	-- (1 tank + 3 damage = tank, dps, dps, dps), so a missing healer stands out
	local n = 0
	local function add(role)
		if n >= 5 then return end
		n = n + 1
		M.SetRoleIcon(row.roleIcons[n], role)
		row.roleIcons[n]:SetDesaturated(dim)
		row.roleIcons[n]:Show()
	end
	for _, role in ipairs(M.ROLES) do
		if e.isSolo then
			if e.roles[role] then add(role) end
		else
			for _ = 1, (e.counts and e.counts[role] or 0) do add(role) end
		end
	end
	for k = n + 1, 5 do row.roleIcons[k]:Hide() end

	row.activity:SetText(e.activityText or "")
	local ar, ag, ab = M.ActivityColor(e.mainActivity)
	if dim then ar, ag, ab = 0.4, 0.4, 0.4
	elseif not ar then ar, ag, ab = 0.55, 0.75, 1 end
	row.activity:SetTextColor(ar, ag, ab)
	row.activity:Show()

	for _, t in ipairs(row.slots) do t:Hide() end
	row.groupText:Hide()
	if e.isSolo then
		row.groupText:SetText("|cff777777" .. L["solo"] .. "|r"); row.groupText:Show()
	elseif e.maxPlayers <= 5 then
		local s = 0
		-- leader first, then members in role order
		local ordered = {}
		for _, m in ipairs(e.members) do ordered[#ordered + 1] = m end
		table.sort(ordered, function(a, b)
			if a.isLeader ~= b.isLeader then return a.isLeader end
			return (M.ROLE_RANK[a.role] or 4) < (M.ROLE_RANK[b.role] or 4)
		end)
		for _, m in ipairs(ordered) do
			s = s + 1
			if s > 5 then break end
			M.SetClassIcon(row.slots[s], m.class)
			row.slots[s]:SetDesaturated(dim)
		end
		for k = s + 1, e.maxPlayers do
			if k > 5 then break end
			SetEmptySlot(row.slots[k])
		end
	else
		row.groupText:SetText(string.format("%d/%d", e.numMembers, e.maxPlayers)); row.groupText:Show()
	end

	row.zone:SetText(e.area or "")
	if dim then row.zone:SetTextColor(0.4, 0.4, 0.4) else row.zone:SetTextColor(0.85, 0.85, 0.85) end
	row.zone:Show()

	row.style:SetText(M.PlaystyleName(e.playstyle))
	row.style:SetTextColor(dim and 0.4 or 0.3, dim and 0.4 or 1, dim and 0.4 or 0.3)
	row.style:Show()

	row.age:SetText(M.FormatAge(CurrentAge(e)))
	row.age:Show()
end

function M.RefreshRows()
	if not f then return end
	local maxOffset = math.max(0, #display - visibleRows)
	if offset > maxOffset then offset = maxOffset end
	f.scroll:SetMinMaxValues(0, maxOffset)
	f.scroll:SetShown(maxOffset > 0)
	f.scroll:SetValue(offset)

	local entryIndex = 0
	for i = 1, visibleRows do
		local row = rows[i]
		local item = display[offset + i]
		if item then
			if item.header then
				FillHeaderRow(row, item)
			else
				entryIndex = entryIndex + 1
				FillEntryRow(row, item.entry, offset + i)
			end
			row:Show()
		else
			row.entry, row.headerKey = nil, nil
			row:Hide()
		end
	end
	UpdateButtons()
end

local function UpdateHeaders()
	for _, b in ipairs(headerButtons) do
		if b.key == M.db.sortKey then
			b.arrow:Show()
			b.arrow:SetTexCoord(0, 0.5625, M.db.sortAsc and 1 or 0, M.db.sortAsc and 0 or 1)
			b.text:SetTextColor(1, 1, 1)
		else
			b.arrow:Hide()
			b.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
		end
	end
end

function M.Refresh()
	if not f or not f:IsShown() then return end
	local groups, players, filtered = M.GetView()
	wipe(display)

	local sections = {
		{ key = "groups", label = L["Groups"], list = groups },
		{ key = "players", label = L["Players"], list = players },
	}
	-- Blizzard's rule: a leader looking to fill wants players first
	if IsInGroup() then sections[1], sections[2] = sections[2], sections[1] end

	-- your own listing always first
	for _, sec in ipairs(sections) do
		for i = #sec.list, 1, -1 do
			if sec.list[i].hasSelf then
				display[#display + 1] = { entry = table.remove(sec.list, i) }
			end
		end
	end
	for _, sec in ipairs(sections) do
		if #sec.list > 0 then
			display[#display + 1] = { header = sec.key, label = sec.label, count = #sec.list }
			if not M.db.collapsed[sec.key] then
				for _, e in ipairs(sec.list) do display[#display + 1] = { entry = e } end
			end
		end
	end

	-- status line
	local status
	if M.searching then
		status = L["Searching..."]
	elseif M.searchFailed then
		status = "|cffff5555" .. L["Search failed. Wait a moment and try again."] .. "|r"
	elseif #M.entries == 0 then
		status = M.lastSearch and L["No listings found."] or L["Pick a category and press Search."]
	end
	f.empty:SetShown(#display == 0)
	f.empty:SetText(status or (filtered > 0 and L["Your filters hide every listing."] or L["No listings found."]))

	f.count:SetText(string.format(L["%d groups, %d players"], #groups, #players) ..
		(filtered > 0 and ("  |cff888888" .. string.format(L["(%d filtered)"], filtered) .. "|r") or ""))
	M.UpdateHiddenButton()

	UpdateHeaders()
	M.RefreshRows()
end

-------------------------------------------------------------------------------
-- Top bar: category, activities, search
-------------------------------------------------------------------------------
local function CategoryText()
	if not M.db.category then return L["Category"] end
	for _, c in ipairs(M.GetCategories()) do
		if c.id == M.db.category then return c.name end
	end
	return L["Category"]
end

local function ActivityText()
	local sel = M.SelectedActivityList()
	if #sel == 0 then return L["All activities"] end
	if #sel == 1 then return M.ActivityShortName(sel[1]) end
	return string.format(L["%d activities selected"], #sel)
end

function M.UpdateTopBar()
	if not f then return end
	f.langDD:SetText(M.LanguageText())
	f.catDD:SetText(CategoryText())
	f.actDD:SetText(ActivityText())
end

function M.LanguageText()
	local n, total, only = 0, #M.LANGUAGES, nil
	for _, l in ipairs(M.LANGUAGES) do
		if M.db.languages and M.db.languages[l[1]] then n = n + 1; only = l[2] end
	end
	if n == 0 or n == total then
		if n == total then return L["All languages"] end
		return L["Only my language"]
	end
	if n == 1 then return only end
	return string.format(L["%d languages"], n)
end

local function BuildLanguageMenu(root)
	root:CreateTitle(L["Search in these languages"])
	root:CreateButton("|cffffd100" .. L["All languages"] .. "|r", function()
		M.db.languages = M.AllLanguages(); M.UpdateTopBar(); M.AutoSearch()
	end)
	root:CreateButton("|cffffd100" .. L["Only my language"] .. "|r", function()
		M.db.languages = { [M.MyLanguage()] = true }; M.UpdateTopBar(); M.AutoSearch()
	end)
	root:CreateDivider()
	for _, l in ipairs(M.LANGUAGES) do
		local loc, name = l[1], l[2]
		root:CreateCheckbox(name, function() return M.db.languages[loc] end, function()
			M.db.languages[loc] = not M.db.languages[loc] or nil
			M.UpdateTopBar()
			M.AutoSearch()
		end)
	end
end

local function BuildCategoryMenu(root)
	for _, c in ipairs(M.GetCategories()) do
		root:CreateRadio(c.name, function() return M.db.category == c.id end, function()
			if M.db.category ~= c.id then
				M.db.category = c.id
				wipe(M.db.activities)
			end
			M.UpdateTopBar()
			M.AutoSearch()
		end)
	end
end

local function BuildActivityMenu(root)
	if not M.db.category then
		root:CreateTitle(L["Pick a category first."])
		return
	end
	if C_LFGList.HasActiveEntryInfo() then
		root:CreateButton("|cff33ff33" .. L["Your listing"] .. "|r", function() M.SearchMyListing() end)
	end
	root:CreateButton("|cffffd100" .. L["Clear (search all)"] .. "|r", function()
		wipe(M.db.activities); M.UpdateTopBar(); M.AutoSearch()
	end)
	root:CreateCheckbox(L["Show all levels"], function() return M.db.showAllLevels end, function()
		M.db.showAllLevels = not M.db.showAllLevels
		-- the dungeon list depends on this, so rebuild the open menu right away
		f.actDD:Reopen()
	end)
	root:CreateDivider()
	for _, id in ipairs(M.GetActivities(M.db.category)) do
		local info = M.ActivityInfo(id)
		local label = M.ColorActivity(id, info.fullName or "?")
		if info.minLevelSuggestion and info.minLevelSuggestion > 0 then
			label = string.format("%s |cff888888(%d-%d)|r", label, info.minLevelSuggestion, info.maxLevelSuggestion or 60)
		end
		root:CreateCheckbox(label, function() return M.db.activities[id] end, function()
			M.db.activities[id] = not M.db.activities[id] or nil
			M.UpdateTopBar()
			M.AutoSearch()
		end)
	end
end

-------------------------------------------------------------------------------
-- Filter bar
-------------------------------------------------------------------------------
local function ClassFilterText()
	local n, last = 0, nil
	for class, on in pairs(M.db.filters.classes) do if on then n = n + 1; last = class end end
	if n == 0 then return L["All classes"] end
	if n == 1 then return M.ClassName(last) end
	return string.format(L["%d classes"], n)
end

local function StyleFilterText()
	local n, last = 0, nil
	for style, on in pairs(M.db.filters.playstyles) do if on then n = n + 1; last = style end end
	if n == 0 then return L["Any style"] end
	if n == 1 then return M.PlaystyleName(last) end
	return string.format(L["%d styles"], n)
end

function M.UpdateFilterBar()
	if not f then return end
	local fl = M.db.filters
	f.groupsCheck:SetChecked(fl.showGroups)
	f.playersCheck:SetChecked(fl.showPlayers)
	for role, b in pairs(f.roleButtons) do
		local on = fl.roles[role]
		b.icon:SetDesaturated(not on)
		b.icon:SetAlpha(on and 1 or 0.5)
		b.glow:SetShown(on)
	end
	f.classDD:SetText(ClassFilterText())
	f.styleDD:SetText(StyleFilterText())
	f.nearbyCheck:SetChecked(fl.nearby)
	f.minLvl:SetText(fl.minLevel and tostring(fl.minLevel) or "")
	f.maxLvl:SetText(fl.maxLevel and tostring(fl.maxLevel) or "")
	if f.textBox:GetText() ~= (fl.text or "") then f.textBox:SetText(fl.text or "") end
	if f.resetBtn then f.resetBtn:SetEnabled(M.FiltersActive()) end
end

local function FiltersChanged()
	M.UpdateFilterBar()
	M.Refresh()
end

local function BuildFilterBar(bar)
	local fl = M.db.filters

	f.groupsCheck = M.Check(bar, L["Groups"], function(v) fl.showGroups = v; FiltersChanged() end)
	f.groupsCheck:SetPoint("LEFT", 8, 0)
	f.playersCheck = M.Check(bar, L["Players"], function(v) fl.showPlayers = v; FiltersChanged() end)
	f.playersCheck:SetPoint("LEFT", f.groupsCheck.label, "RIGHT", 12, -1)

	local rolesLabel = M.Label(bar, L["Role:"])
	rolesLabel:SetPoint("LEFT", f.playersCheck.label, "RIGHT", 16, 0)
	f.roleButtons = {}
	local prev = rolesLabel
	for _, role in ipairs(M.ROLES) do
		local b = CreateFrame("Button", nil, bar)
		b:SetSize(22, 22)
		b:SetPoint("LEFT", prev, "RIGHT", prev == rolesLabel and 4 or 2, 0)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		M.SetRoleIcon(b.icon, role)
		b.glow = b:CreateTexture(nil, "OVERLAY")
		b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
		b.glow:SetBlendMode("ADD"); b.glow:SetAllPoints()
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetScript("OnClick", function()
			fl.roles[role] = not fl.roles[role]
			FiltersChanged()
		end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(M.ROLE_LABEL[role])
			GameTooltip:AddLine(L["Players who can play this role,\nand groups that still need it."], 1, 1, 1)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
		f.roleButtons[role] = b
		prev = b
	end

	f.classDD = M.Dropdown(bar, 112, function(root)
		root:CreateButton("|cffffd100" .. L["All classes"] .. "|r", function() wipe(fl.classes); FiltersChanged() end)
		root:CreateDivider()
		for _, class in ipairs(M.CLASSES) do
			local r, g, b = M.ClassColor(class)
			local label = string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, M.ClassName(class))
			root:CreateCheckbox(label, function() return fl.classes[class] end, function()
				fl.classes[class] = not fl.classes[class] or nil
				FiltersChanged()
			end)
		end
	end)
	f.classDD:SetPoint("LEFT", prev, "RIGHT", 22, 0)

	local lvlLabel = M.Label(bar, L["Lvl:"])
	lvlLabel:SetPoint("LEFT", f.classDD, "RIGHT", 22, 1)
	local function LevelBox(onSet)
		local eb = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
		eb:SetSize(26, 18); eb:SetAutoFocus(false); eb:SetNumeric(true); eb:SetMaxLetters(2)
		eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
		eb:SetScript("OnTextChanged", function(self, user)
			if not user then return end
			local n = tonumber(self:GetText())
			onSet(n and n > 0 and n or nil)
			M.Refresh()
		end)
		return eb
	end
	f.minLvl = LevelBox(function(v) fl.minLevel = v end)
	f.minLvl:SetPoint("LEFT", lvlLabel, "RIGHT", 8, 0)
	local dash = M.Label(bar, "-", "GameFontHighlightSmall")
	dash:SetPoint("LEFT", f.minLvl, "RIGHT", 2, 0)
	f.maxLvl = LevelBox(function(v) fl.maxLevel = v end)
	f.maxLvl:SetPoint("LEFT", dash, "RIGHT", 6, 0)

	f.styleDD = M.Dropdown(bar, 100, function(root)
		root:CreateButton("|cffffd100" .. L["Any style"] .. "|r", function() wipe(fl.playstyles); FiltersChanged() end)
		root:CreateDivider()
		for _, v in ipairs(M.PLAYSTYLES) do
			root:CreateCheckbox(M.PlaystyleName(v), function() return fl.playstyles[v] end, function()
				fl.playstyles[v] = not fl.playstyles[v] or nil
				FiltersChanged()
			end)
		end
	end)
	f.styleDD:SetPoint("LEFT", f.maxLvl, "RIGHT", 20, 0)

	-- Nearby: only players and groups already close to the dungeon
	f.nearbyCheck = M.Check(bar, L["Nearby"], function(v) fl.nearby = v; FiltersChanged() end)
	f.nearbyCheck:SetPoint("LEFT", f.styleDD, "RIGHT", 18, 0)
	f.nearbyCheck:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Nearby"])
		GameTooltip:AddLine(L["Only players and groups that are in the dungeon's zone, or one zone away from it."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.nearbyCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)

	f.textBox = CreateFrame("EditBox", nil, bar, "InputBoxTemplate")
	f.textBox:SetHeight(18); f.textBox:SetAutoFocus(false)
	-- fill the space up to the right edge, so it never sticks out of the window
	f.resetBtn = M.Button(bar, L["Reset"], 60, 22)
	f.resetBtn:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
	f.resetBtn:SetMotionScriptsWhileDisabled(true)
	f.resetBtn:SetScript("OnClick", function()
		M.ResetFilters()
		f.textBox:ClearFocus()
		FiltersChanged()
	end)
	f.resetBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Reset filters"])
		GameTooltip:AddLine(L["Clears roles, classes, level, playstyle and Find, and shows groups and players again."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.resetBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- Hide words: a list of words; listings mentioning any of them are hidden
	local hw = M.Button(bar, L["Hide words"], 90, 22)
	hw:SetPoint("LEFT", f.nearbyCheck.label, "RIGHT", 14, -1)
	f.hideWordsBtn = hw
	local pop = CreateFrame("Frame", nil, f, "BackdropTemplate")
	if not pop.SetBackdrop then Mixin(pop, BackdropTemplateMixin) end
	M.Skin(pop, "panel")
	pop:SetFrameStrata("DIALOG")
	pop:SetSize(380, 74)
	pop:SetPoint("TOPLEFT", hw, "BOTTOMLEFT", 0, -4)
	pop:EnableMouse(true)
	pop:Hide()
	pop.label = M.Label(pop, L["Hide listings that mention any of these words (separate with commas):"], "GameFontHighlightSmall")
	pop.label:SetPoint("TOPLEFT", 10, -8); pop.label:SetPoint("RIGHT", -10, 0)
	pop.label:SetJustifyH("LEFT")
	local pe = CreateFrame("EditBox", nil, pop, "InputBoxTemplate")
	pe:SetAutoFocus(false); pe:SetMaxLetters(255)
	pe:SetHeight(20)
	pe:SetPoint("BOTTOMLEFT", 14, 10); pe:SetPoint("BOTTOMRIGHT", -10, 10)
	local eg = M.Label(pe, L["e.g. service, unwanted, wts"], "GameFontDisableSmall")
	eg:SetPoint("LEFT", 2, 0)
	pe:SetScript("OnTextChanged", function(self, user)
		eg:SetShown((self:GetText() or "") == "" and not self:HasFocus())
		if not user then return end
		M.db.hideWords = self:GetText() or ""
		M.UpdateHideWordsButton()
		M.Refresh()
	end)
	pe:SetScript("OnEditFocusGained", function() eg:Hide() end)
	pe:SetScript("OnEditFocusLost", function(self) eg:SetShown((self:GetText() or "") == "") end)
	pe:SetScript("OnEnterPressed", function(self) self:ClearFocus(); pop:Hide() end)
	pe:SetScript("OnEscapePressed", function(self) self:ClearFocus(); pop:Hide() end)
	pop.edit = pe
	f.hideWordsPop = pop
	function M.UpdateHideWordsButton()
		local n = #M.HideWordList()
		hw:SetText(n > 0 and string.format(L["Hide words (%d)"], n) or L["Hide words"])
	end
	M.UpdateHideWordsButton()
	hw:SetScript("OnClick", function()
		if pop:IsShown() then pop:Hide(); return end
		pe:SetText(M.db.hideWords or "")
		M.UpdateHideWordsButton()
		pop:Show(); pe:SetFocus()
	end)
	hw:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Hide words"])
		GameTooltip:AddLine(L["Hides players and groups whose description mentions one of your words, like \"service\". Kept until you remove the words."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	hw:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.textBox:SetPoint("LEFT", hw, "RIGHT", 14, 0)
	f.textBox:SetPoint("RIGHT", f.resetBtn, "LEFT", -8, 0)
	f.textBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	f.textBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	f.textBox:SetScript("OnTextChanged", function(self, user)
		if not user then return end
		fl.text = self:GetText() or ""
		if f.resetBtn then f.resetBtn:SetEnabled(M.FiltersActive()) end
		M.Refresh()
	end)
	local ph = M.Label(f.textBox, L["Find..."], "GameFontDisableSmall")
	ph:SetPoint("LEFT", 2, 0)
	f.textBox:HookScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == "") end)
end

-------------------------------------------------------------------------------
-- Your listing bar
-------------------------------------------------------------------------------
function M.UpdateListingBar()
	if not f then return end
	local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
	if active then
		local names = {}
		for i, id in ipairs(active.activityIDs or {}) do
			if i > 3 then names[#names + 1] = "+" .. (#active.activityIDs - 3); break end
			names[#names + 1] = M.ActivityShortName(id)
		end
		local roles = {}
		if C_LFGListRoles and C_LFGListRoles.GetRoles then
			local r = C_LFGListRoles.GetRoles() or {}
			if r.tank then roles[#roles + 1] = "Tank" end
			if r.healer then roles[#roles + 1] = "Healer" end
			if r.dps then roles[#roles + 1] = "Damage" end
		end
		local text = "|cff66ff66" .. L["Listed:"] .. "|r " .. table.concat(names, ", ")
		if #roles > 0 and not IsInGroup() then text = text .. "  |cffaaaaaa(" .. table.concat(roles, ", ") .. ")|r" end
		f.listingText:SetText(text)
		f.listBtn:SetText(L["Edit Listing"])
		f.delistBtn:Show()
		f.delistBtn:SetEnabled(not IsInGroup() or UnitIsGroupLeader("player"))
		if f.eye then f.eye:SetDesaturated(false) end
	else
		f.listingText:SetText("|cffaaaaaa" .. L["You are not listed."] .. "|r")
		f.listBtn:SetText(L["List Myself"])
		f.delistBtn:Hide()
		if f.eye then f.eye:SetDesaturated(true) end
	end
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function CreateMainFrame()
	f = CreateFrame("Frame", "LfgBuddyFrame", UIParent, "BackdropTemplate")
	M.frame = f
	f:SetSize(FRAME_W, FRAME_H)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		M.db.point = { p, rp, x, y }
	end)
	if M.db.point then
		f:SetPoint(M.db.point[1], UIParent, M.db.point[2], M.db.point[3], M.db.point[4])
	else
		f:SetPoint("CENTER")
	end
	M.ClassicBackdrop(f)
	tinsert(UISpecialFrames, "LfgBuddyFrame")

	-- title plaque
	-- (on its own layer above the WoW: Forever metal frame, which sits at +20)
	local top = M.ChromeLayer(f)
	f.topLayer = top
	local header = top:CreateTexture(nil, "ARTWORK")
	header:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
	header:SetSize(300, 64)
	header:SetPoint("TOP", 0, 12)
	M.Skin(header, "plaque")
	local title = M.Label(top, L["Looking For Group"], "GameFontNormal")
	title:SetPoint("TOP", header, "TOP", 0, -14)
	M.Skin(title, "title")

	local close = CreateFrame("Button", nil, top, "UIPanelCloseButton")
	close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function() f:Hide() end)   -- its parent is the top layer now, not the window

	-- theme picker
	local gear = CreateFrame("Button", nil, top)
	gear:SetSize(18, 18)
	gear:SetPoint("RIGHT", close, "LEFT", -2, 0)
	gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
	gear:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	gear:SetScript("OnClick", function(self) M.ThemeMenu(self) end)
	f.themeBtn = gear
	gear:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Theme"])
		GameTooltip:Show()
	end)
	gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.gear = gear

	-- faction crest, faint (Horde / Alliance themes)
	local wm = f:CreateTexture(nil, "BORDER", nil, 1)
	wm:SetSize(110, 110)
	wm:SetPoint("TOPRIGHT", -70, -10)
	wm:SetAlpha(0.15)
	M.Skin(wm, "watermark")
	f.watermark = wm

	-- the LFG eye, lit while you are listed
	f.eye = f:CreateTexture(nil, "ARTWORK")
	f.eye:SetTexture("Interface\\LFGFrame\\LFG-Eye")
	f.eye:SetTexCoord(0, 0.125, 0, 0.25)
	f.eye:SetSize(36, 36)
	f.eye:SetPoint("TOPLEFT", 16, -14)

	-- top bar --------------------------------------------------------------
	f.catDD = M.Dropdown(f, 150, BuildCategoryMenu)
	f.catDD:SetPoint("TOPLEFT", 74, -34)
	f.actDD = M.Dropdown(f, 200, BuildActivityMenu)
	f.actDD:SetPoint("LEFT", f.catDD, "RIGHT", 30, 0)

	f.langDD = M.Dropdown(f, 130, BuildLanguageMenu)
	f.langDD:SetPoint("LEFT", f.actDD, "RIGHT", 28, 0)

	f.searchBtn = M.Button(f, L["Search"], 96, 24)
	f.searchBtn:SetPoint("LEFT", f.langDD, "RIGHT", 24, 0)
	f.searchBtn:SetScript("OnClick", function(self)
		M.Search()
		self:Disable()
		C_Timer.After(2, function() self:Enable() end)
	end)

	f.updated = M.Label(f, "", "GameFontDisableSmall")
	f.updated:SetPoint("BOTTOMLEFT", f.searchBtn, "RIGHT", 10, 1)
	f.updated:SetPoint("RIGHT", f, "RIGHT", -40, 0)
	f.updated:SetJustifyH("LEFT"); f.updated:SetWordWrap(false)

	-- auto search on/off, with a note on how it works
	f.autoCheck = M.Check(f, "", function(on)
		M.db.autoSearch = on
		M.UpdateAutoNote()
	end)
	f.autoCheck:SetSize(18, 18)
	f.autoCheck:SetPoint("TOPLEFT", f.searchBtn, "RIGHT", 6, 1)
	f.autoNote = M.Label(f, "", "GameFontDisableSmall")
	f.autoNote:SetPoint("LEFT", f.autoCheck, "RIGHT", 0, 0)
	f.autoNote:SetPoint("RIGHT", f, "RIGHT", -40, 0)
	f.autoNote:SetJustifyH("LEFT"); f.autoNote:SetWordWrap(false)
	f.autoCheck:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L["Auto search"])
		GameTooltip:AddLine(L["While the window is open, pressing any key searches again (at most every 5 seconds). The game only lets addons search when you press a key or click."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.autoCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
	function M.UpdateAutoNote()
		local on = M.db.autoSearch ~= false
		f.autoCheck:SetChecked(on)
		f.autoNote:SetText(on and L["Press any key to update"] or L["Auto search off"])
		f.autoNote:SetTextColor(on and 0.6 or 0.45, on and 0.6 or 0.45, on and 0.6 or 0.45)
	end
	M.UpdateAutoNote()

	-- listing bar ------------------------------------------------------------
	local listing = CreateFrame("Frame", nil, f, "BackdropTemplate")
	M.ClassicBackdrop(listing, true)
	listing:SetPoint("TOPLEFT", 16, -64)
	listing:SetPoint("TOPRIGHT", -16, -64)
	listing:SetHeight(32)
	f.listingText = M.Label(listing, "", "GameFontHighlight")
	f.listingText:SetPoint("LEFT", 10, 0)
	f.listingText:SetPoint("RIGHT", -230, 0)
	f.listingText:SetJustifyH("LEFT"); f.listingText:SetWordWrap(false)
	f.delistBtn = M.Button(listing, L["Delist"], 80, 22)
	f.delistBtn:SetPoint("RIGHT", -6, 0)
	f.delistBtn:SetScript("OnClick", function()
		PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
		if C_LFGList.HasActiveEntryInfo() then
			M.pendingDelist = true   -- play Blizzard's delist sound once the game confirms it
			C_LFGList.RemoveListing()
		end
	end)
	f.listBtn = M.Button(listing, L["List Myself"], 110, 22)
	f.listBtn:SetPoint("RIGHT", f.delistBtn, "LEFT", -4, 0)
	f.listBtn:SetScript("OnClick", function() M.ToggleListingEditor() end)

	-- filter bar -------------------------------------------------------------
	local bar = CreateFrame("Frame", nil, f)
	bar:SetPoint("TOPLEFT", 16, -100)
	bar:SetPoint("TOPRIGHT", -16, -100)
	bar:SetHeight(28)
	BuildFilterBar(bar)

	-- list -----------------------------------------------------------------
	local list = CreateFrame("Frame", nil, f, "BackdropTemplate")
	M.ClassicBackdrop(list, true)
	list:SetPoint("TOPLEFT", 16, -152)
	list:SetPoint("BOTTOMRIGHT", -16, 46)
	f.list = list

	-- column headers in the old Who-list style
	for i, c in ipairs(COLUMNS) do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(c.w + 2, 22)
		b:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 4 + c.x - 4, -2)
		local l = b:CreateTexture(nil, "BACKGROUND")
		l:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		l:SetTexCoord(0, 0.078125, 0, 0.75); l:SetSize(5, 24); l:SetPoint("TOPLEFT")
		local r = b:CreateTexture(nil, "BACKGROUND")
		r:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		r:SetTexCoord(0.90625, 0.96875, 0, 0.75); r:SetSize(4, 24); r:SetPoint("TOPRIGHT")
		local m = b:CreateTexture(nil, "BACKGROUND")
		m:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		m:SetTexCoord(0.078125, 0.90625, 0, 0.75)
		m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
		b.text = M.Label(b, c.label, "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", 8, 0)
		b.arrow = b:CreateTexture(nil, "OVERLAY")
		b.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
		b.arrow:SetSize(9, 8)
		b.arrow:SetPoint("LEFT", b.text, "RIGHT", 3, -1)
		b:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
		b.key = c.key
		b:SetScript("OnClick", function()
			if M.db.sortKey == c.key then
				M.db.sortAsc = not M.db.sortAsc
			else
				M.db.sortKey = c.key
				-- sensible first direction per column
				M.db.sortAsc = (c.key == "name" or c.key == "class" or c.key == "role" or c.key == "activity" or c.key == "style" or c.key == "zone")
			end
			PlaySound(SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115)
			M.Refresh()
		end)
		headerButtons[i] = b
	end

	f.headers = headerButtons

	f.empty = M.Label(list, "", "GameFontDisable")
	f.empty:SetPoint("CENTER")

	-- scroll bar
	local sb = CreateFrame("Slider", nil, list, "BackdropTemplate")
	sb:SetOrientation("VERTICAL")
	sb:SetWidth(16)
	sb:SetPoint("TOPRIGHT", -4, -6)
	sb:SetPoint("BOTTOMRIGHT", -4, 6)
	sb:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
		tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
	sb:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
	sb:GetThumbTexture():SetSize(18, 24)
	sb:SetValueStep(1)
	sb:SetObeyStepOnDrag(true)
	sb:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v + 0.5)
		if v ~= offset then offset = v; M.RefreshRows() end
	end)
	f.scroll = sb
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		local maxOffset = math.max(0, #display - visibleRows)
		offset = math.max(0, math.min(maxOffset, offset - delta * 3))
		M.RefreshRows()
	end)

	-- bottom bar -----------------------------------------------------------
	f.whisperBtn = M.Button(f, L["Send Message"], 116, 24)
	f.whisperBtn:SetPoint("BOTTOMLEFT", 18, 16)
	f.whisperBtn:SetScript("OnClick", function()
		local e = SelectedEntry(); if e then M.Whisper(e.name) end
	end)
	f.quickBtn = M.Button(f, L["Send Saved Message"], 150, 24)
	f.quickBtn:SetPoint("LEFT", f.whisperBtn, "RIGHT", 4, 0)
	f.quickBtn:SetMotionScriptsWhileDisabled(true)
	f.quickBtn:SetScript("OnClick", function()
		local e = SelectedEntry()
		if e and M.SendQuickWhisper(e.name) then
			M.Print(string.format(L["Whispered %s: %s"], e.name, M.GetQuickWhisper()))
		end
	end)
	f.quickBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		local text = M.GetQuickWhisper()
		if text == "" then
			GameTooltip:SetText(L["Send Saved Message"])
			GameTooltip:AddLine(L["Write your saved message in List Myself first."], 1, 1, 1, true)
		else
			GameTooltip:SetText(L["Send Saved Message"])
			GameTooltip:AddLine('"' .. text .. '"', 1, 0.82, 0, true)
		end
		GameTooltip:Show()
	end)
	f.quickBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.inviteBtn = M.Button(f, L["Group Invite"], 106, 24)
	f.inviteBtn:SetPoint("LEFT", f.quickBtn, "RIGHT", 4, 0)
	f.inviteBtn:SetScript("OnClick", function() M.Invite(SelectedEntry()) end)
	f.inviteBtn:SetScript("OnEnter", function(self)
		if not M.InviteIsRequest() then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Suggest Invite"])
		GameTooltip:AddLine(L["You're not the group leader, so this asks your leader to invite the player."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	f.inviteBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local rosterEv = CreateFrame("Frame")
	for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED" }) do pcall(rosterEv.RegisterEvent, rosterEv, e) end
	rosterEv:SetScript("OnEvent", function() if f:IsShown() then UpdateButtons() end end)
	f.hideBtn = M.Button(f, L["Hide"], 60, 24)
	f.hideBtn:SetPoint("LEFT", f.inviteBtn, "RIGHT", 4, 0)
	f.hideBtn:SetScript("OnClick", function()
		local e = SelectedEntry()
		if e then selectedID = nil; M.HidePlayer(e.name) end
	end)

	f.hiddenBtn = M.Button(f, string.format(L["Hidden (%d)"], 0), 92, 24)
	f.hiddenBtn:SetPoint("LEFT", f.hideBtn, "RIGHT", 4, 0)
	f.hiddenBtn:SetScript("OnClick", function(self) M.OpenHiddenMenu(self) end)
	f.hiddenBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Players you hid"])
		GameTooltip:AddLine(L["Click to see them and bring someone back."], 1, 1, 1)
		GameTooltip:Show()
	end)
	f.hiddenBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)

	local blizz = M.Button(f, L["Blizzard UI"], 96, 22)
	blizz:SetPoint("BOTTOMRIGHT", -30, 17)
	f.blizzBtn = blizz

	f.count = M.Label(f, "", "GameFontHighlightSmall")
	f.count:SetPoint("LEFT", f.hiddenBtn, "RIGHT", 12, 0)
	f.count:SetPoint("RIGHT", blizz, "LEFT", -8, 0)
	f.count:SetJustifyH("LEFT"); f.count:SetWordWrap(false)

	-- tutorial button next to the close button
	local help = M.Button(top, "?", 22, 20)
	if f.themeBtn then
		help:SetPoint("RIGHT", f.themeBtn, "LEFT", -4, 0)
	else
		help:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -11)
	end
	help:SetScript("OnClick", function() if M.StartTour then M.StartTour() end end)
	help:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Show the tutorial"])
		GameTooltip:Show()
	end)
	help:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.helpBtn = help

	-- resize grip in the bottom-right corner
	f:SetResizable(true)
	M.FitToScreen = function()
		-- never bigger than the game screen (with a small margin), so the
		-- resize grip and the close button always stay reachable
		local sw = (UIParent:GetWidth() or MAX_W) - 20
		local sh = (UIParent:GetHeight() or MAX_H) - 20
		local maxW = math.max(FRAME_W, math.min(MAX_W, sw))
		local maxH = math.max(MIN_H, math.min(MAX_H, sh))
		if f.SetResizeBounds then
			f:SetResizeBounds(FRAME_W, MIN_H, maxW, maxH)
		elseif f.SetMinResize then
			f:SetMinResize(FRAME_W, MIN_H)
			f:SetMaxResize(maxW, maxH)
		end
		local w, h = f:GetSize()
		if w and h and (w > maxW or h > maxH) then
			f:SetSize(math.min(w, maxW), math.min(h, maxH))
			M.db.size = { math.floor(math.min(w, maxW) + 0.5), math.floor(math.min(h, maxH) + 0.5) }
		end
		return maxW, maxH
	end
	local fitEvents = CreateFrame("Frame")
	for _, e in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do pcall(fitEvents.RegisterEvent, fitEvents, e) end
	fitEvents:SetScript("OnEvent", function() M.FitToScreen() end)
	local grip = CreateFrame("Button", nil, f)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -8, 8)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		M.db.size = { math.floor(f.curW + 0.5), math.floor(f.curH + 0.5) }
		local p, _, rp, x, y = f:GetPoint()
		if p then M.db.point = { p, rp, x, y } end
	end)
	grip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Drag to resize"])
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.grip = grip

	f:SetScript("OnSizeChanged", function(_, w, h) M.ApplySize(w, h) end)
	local size = M.db.size
	local w = size and size[1] or FRAME_W
	local h = size and size[2] or FRAME_H
	local maxW, maxH = M.FitToScreen()
	w = math.max(FRAME_W, math.min(maxW, w))
	h = math.max(MIN_H, math.min(maxH, h))
	f:SetSize(w, h)
	M.ApplySize(w, h)
	-- Opens (or closes) Blizzard's window next to ours; ours stays open.
	-- It must be opened by Blizzard's own code, not ours: opened from addon
	-- code, Blizzard's window counts as "tainted" and its own automatic search
	-- (after you list yourself there) gets blocked and blamed on LfgBuddy.
	-- So an invisible secure button on top "clicks" Blizzard's minimap LFG
	-- button for us, exactly as if you had clicked it yourself.
	blizz:SetScript("OnClick", function()   -- fallback when the secure route isn't there
		if LFGParentFrame and LFGParentFrame:IsShown() then
			HideUIPanel(LFGParentFrame)
		else
			M.OpenBlizzard()
		end
	end)
	local function BlizzardLFGButton()
		if _G.LFGMinimapFrame then return _G.LFGMinimapFrame end
		if not (LFGMinimapMixin and EnumerateFrames) then return nil end
		local fr = EnumerateFrames()
		while fr do
			if fr.OnClick == LFGMinimapMixin.OnClick then return fr end
			fr = EnumerateFrames(fr)
		end
	end
	function M.SetupSecureBlizzButton()
		if f.blizzSecure or InCombatLockdown() then return end
		local target = BlizzardLFGButton()
		if not target then return end
		local sb = CreateFrame("Button", "LfgBuddyBlizzardUIButton", blizz, "SecureActionButtonTemplate")
		sb:SetAllPoints(blizz)
		sb:SetFrameLevel(blizz:GetFrameLevel() + 2)
		sb:RegisterForClicks("LeftButtonUp")
		sb:SetAttribute("type", "click")
		sb:SetAttribute("clickbutton", target)
		sb:SetScript("PreClick", function()
			-- let Blizzard's window stay open this time instead of being replaced
			if not (LFGParentFrame and LFGParentFrame:IsShown()) then M.allowBlizzard = true end
			PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
		end)
		sb:SetScript("OnEnter", function() blizz:LockHighlight() end)
		sb:SetScript("OnLeave", function() blizz:UnlockHighlight() end)
		sb:SetScript("OnMouseDown", function() blizz:SetButtonState("PUSHED") end)
		sb:SetScript("OnMouseUp", function() blizz:SetButtonState("NORMAL") end)
		f.blizzSecure = sb
	end
	M.SetupSecureBlizzButton()
	blizz:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Open Blizzard's original window this once."])
		GameTooltip:AddLine(L["Type /lfgb replace to stop LfgBuddy replacing it."], 1, 1, 1)
		GameTooltip:Show()
	end)
	blizz:SetScript("OnLeave", function() GameTooltip:Hide() end)

	-- Report guide ---------------------------------------------------------------
	-- Blizzard doesn't let addons send reports, and opening its window from addon
	-- code would break it. So Report... only guides you: Blizzard UI lights up,
	-- then the group is marked in Blizzard's list, where you right-click it and
	-- report with Blizzard's own menu. We only read Blizzard's frames, never change them.
	local glow = blizz:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
	glow:SetTexCoord(0, 0.625, 0, 0.6875)
	glow:SetBlendMode("ADD")
	glow:SetPoint("TOPLEFT", -4, 4)
	glow:SetPoint("BOTTOMRIGHT", 4, -4)
	glow:Hide()
	f.reportGlow = glow

	local guide = CreateFrame("Frame", nil, UIParent)
	guide:SetFrameStrata("DIALOG")
	guide:SetAllPoints(UIParent)
	guide:EnableMouse(false)          -- clicks go straight through to Blizzard's window
	local mark = CreateFrame("Frame", nil, guide)
	mark:EnableMouse(false)
	mark:Hide()
	local function Edge(p1, p2, w, h)
		local t = mark:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(1, 0.82, 0, 1)
		t:SetPoint(p1); t:SetPoint(p2)
		if w then t:SetWidth(w) else t:SetHeight(h) end
	end
	Edge("TOPLEFT", "TOPRIGHT", nil, 2); Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
	Edge("TOPLEFT", "BOTTOMLEFT", 2); Edge("TOPRIGHT", "BOTTOMRIGHT", 2)
	local tip = CreateFrame("Frame", nil, mark, "BackdropTemplate")
	if not tip.SetBackdrop then Mixin(tip, BackdropTemplateMixin) end
	tip:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
	tip:SetBackdropColor(0, 0, 0, 0.85)
	tip:SetPoint("BOTTOMLEFT", mark, "TOPLEFT", 0, 2)
	tip.text = tip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	tip.text:SetPoint("LEFT", 6, 0)
	f.reportMark, f.reportTip = mark, tip

	local markedOn
	local function MarkAround(target, text)
		if markedOn ~= target then
			mark:ClearAllPoints()
			mark:SetPoint("TOPLEFT", target, "TOPLEFT", -3, 3)
			mark:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 3, -3)
			markedOn = target
		end
		tip.text:SetText(text)
		tip:SetSize((tip.text:GetStringWidth() or 100) + 12, 20)
		mark:Show()
	end
	local function Unmark() mark:Hide(); markedOn = nil end

	-- the row in Blizzard's list showing this result, if it's in view
	local function BlizzardRow(id)
		local sb = LFGBrowseFrame and LFGBrowseFrame.ScrollBox
		local target = sb and sb.ScrollTarget
		if not (target and target.GetChildren) then return nil end
		for _, fr in ipairs({ target:GetChildren() }) do
			if fr.resultID == id and fr:IsVisible() then return fr end
		end
	end

	function M.StopReport()
		M.reportTarget = nil
		glow:Hide(); Unmark()
	end

	function M.StartReport(e)
		M.reportTarget = { id = e.id, name = e.name, started = GetTime() }
		M.Print(string.format(L["Click Blizzard UI, then right-click %s there and choose Report. Addons aren't allowed to report."], e.name))
		M.UpdateReportGuide()
	end

	function M.UpdateReportGuide()
		local t = M.reportTarget
		if not t then glow:Hide(); Unmark(); return end
		if GetTime() - t.started > 180 then M.StopReport(); return end
		local parent = LFGParentFrame
		if not (parent and parent:IsShown()) then
			if t.seen then M.StopReport(); return end   -- you closed Blizzard's window
			glow:SetShown(f:IsShown())
			glow:SetAlpha(0.55 + 0.45 * math.sin(GetTime() * 5))
			Unmark()
			return
		end
		t.seen = true
		glow:Hide()
		if not (LFGBrowseFrame and LFGBrowseFrame:IsShown()) then
			if LFGParentFrameTab2 then MarkAround(LFGParentFrameTab2, L["Click the Browse tab"]) else Unmark() end
			return
		end
		local row = BlizzardRow(t.id)
		if row then
			MarkAround(row, L["Right-click, then Report"])
		elseif LFGBrowseFrame.ScrollBox then
			MarkAround(LFGBrowseFrame.ScrollBox, string.format(L["Scroll to find %s"], t.name))
		else
			Unmark()
		end
	end

	local reportAcc = 0
	guide:SetScript("OnUpdate", function(_, dt)
		if not M.reportTarget then return end
		reportAcc = reportAcc + dt
		if reportAcc < 0.05 then return end
		reportAcc = 0
		M.UpdateReportGuide()
	end)
	guide:RegisterEvent("REPORT_PLAYER_RESULT")
	guide:SetScript("OnEvent", function() M.StopReport() end)

	-- tick the "updated x ago" text and listing ages
	local acc = 0
	f:SetScript("OnUpdate", function(_, dt)
		acc = acc + dt
		if acc < 1 then return end
		acc = 0
		if M.searching then
			f.updated:SetText(L["Searching..."])
		elseif M.searchStale then
			f.updated:SetText("|cff33ff33" .. L["Press Search to update"] .. "|r")
		elseif M.lastResults then
			f.updated:SetText(string.format(L["Updated %s ago"], M.FormatAge(GetTime() - M.lastResults)))
		else
			f.updated:SetText("")
		end
		for i = 1, visibleRows do
			local row = rows[i]
			if row:IsShown() and row.entry then row.age:SetText(M.FormatAge(CurrentAge(row.entry))) end
		end
	end)

	-- Auto refresh while the window is open. Searching needs a key press or
	-- click, so this listens to every key you press (and passes it on to the
	-- game untouched) and searches again at most every 5 seconds.
	local kb = CreateFrame("Frame", nil, f)
	kb:SetAllPoints(f)
	local function EnableKeys()
		if kb.ready or InCombatLockdown() then return end
		kb:SetPropagateKeyboardInput(true)   -- never swallow your keys
		kb:EnableKeyboard(true)
		kb.ready = true
	end
	kb:SetScript("OnKeyDown", function()
		if M.activeTab == 2 or (M.ListingEditorShown and M.ListingEditorShown()) then return end
		M.AutoSearch(5)
	end)
	-- In combat the game won't pass keys on from an addon frame, so the listener
	-- would eat your movement keys. It's switched off for the whole fight.
	kb:RegisterEvent("PLAYER_REGEN_ENABLED")
	kb:RegisterEvent("PLAYER_REGEN_DISABLED")
	kb:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			kb:Hide()
		else
			EnableKeys()
			kb:Show()
		end
	end)
	EnableKeys()
	if InCombatLockdown() then kb:Hide() end
	f.keyRefresh = kb

	f:SetScript("OnShow", function()
		PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_OPEN or 839)
		if C_LFGList.RequestAvailableActivities then C_LFGList.RequestAvailableActivities() end
		if not M.db.category then
			local cats = M.GetCategories()
			if cats[1] then M.db.category = cats[1].id end
		end
		-- pick up results from any earlier search
		if #M.entries == 0 then M.RebuildEntries() end
		M.UpdateTopBar()
		M.UpdateFilterBar()
		M.UpdateListingBar()
		M.Refresh()
		if not M.db.tutorialDone and M.StartTour and not M.tourShownThisSession then
			M.tourShownThisSession = true
			C_Timer.After(0.3, function() if f:IsShown() then M.StartTour() end end)
		end
	end)
	f:SetScript("OnHide", function()
		PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_CLOSE or 840)
		GameTooltip:Hide()
	end)

	-- the Who List tab (built last, so its show/hide hooks stay in place)
	if M.CreateTabs then
		M.CreateTabs(f)
		M.WhoApplySize(f.curW, f.curH)
	end

	f:Hide()
end

-- Called whenever the window changes size: stretch columns, add or hide rows.
function M.ApplySize(w, h)
	if not f or not w or not h then return end
	f.curW, f.curH = w, h
	LayoutColumns(w - FRAME_W)
	for i, b in ipairs(headerButtons) do
		local c = COLUMNS[i]
		b:SetSize(c.w + 2, 22)
		b:ClearAllPoints()
		b:SetPoint("BOTTOMLEFT", f.list, "TOPLEFT", c.x, -2)
	end
	local want = math.max(1, math.floor((h - 152 - 46 - 8) / ROW_HEIGHT))
	for i = #rows + 1, want do rows[i] = CreateRow(f.list, i) end
	for i, row in ipairs(rows) do
		PositionRow(row)
		if i > want then row.entry, row.headerKey = nil, nil; row:Hide() end
	end
	visibleRows = want
	M.RefreshRows()
	if M.WhoApplySize then M.WhoApplySize(w, h) end
end

function M.HiddenNames()
	local list = {}
	for name, on in pairs(M.db.hidden) do if on then list[#list + 1] = name end end
	table.sort(list)
	return list
end

function M.UpdateHiddenButton()
	if not f or not f.hiddenBtn then return end
	local n = #M.HiddenNames()
	f.hiddenBtn:SetText(string.format(L["Hidden (%d)"], n))
	f.hiddenBtn:SetEnabled(n > 0)
end

function M.OpenHiddenMenu(owner)
	M.ContextMenu(owner, function(_, root)
		local names = M.HiddenNames()
		root:CreateTitle(L["Click a name to show it again"])
		for _, name in ipairs(names) do
			root:CreateButton(name, function() M.UnhidePlayer(name) end)
		end
		if #names > 1 then
			root:CreateDivider()
			root:CreateButton("|cffffd100" .. L["Show everyone"] .. "|r", function() M.UnhideAll() end)
		end
	end)
end

function M.Show()
	if M.frame and M.FitToScreen then M.FitToScreen() end
	if not f then CreateMainFrame() end
	f:Show()
end

function M.Toggle()
	if f and f:IsShown() then f:Hide() else M.Show() end
end

M.Listen("RESULTS_CHANGED", function() M.Refresh() end)
M.Listen("SEARCH_STARTED", function()
	selectedID = nil
	offset = 0
	M.Refresh()
end)
M.Listen("LISTING_CHANGED", function() M.UpdateListingBar(); M.Refresh() end)
M.Listen("ACTIVITIES_CHANGED", function() M.UpdateTopBar() end)
