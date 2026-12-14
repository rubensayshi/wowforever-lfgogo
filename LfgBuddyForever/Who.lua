local ADDON, M = ...
local L = M.L

-- The Who List tab: look up players by name, guild, zone, class or level.
-- Uses the same server search as Blizzard's /who (max 50 results per search).

local ROW_HEIGHT = 20
local MAX_FROM_SERVER = 50

local COLS = {
	-- Forever names are long ("Benjamin Netanyahoo"): Name gets the most room
	{ key = "name",  label = L["Name"],  w = 228 },
	{ key = "level", label = L["Lvl"],   w = 36 },
	{ key = "class", label = L["Class"], w = 84 },
	{ key = "race",  label = L["Race"],  w = 84 },
	{ key = "guild", label = L["Guild"], w = 160 },
	{ key = "zone",  label = L["Zone"],  w = 0 },   -- takes the remaining width
}

local f, panel
local rows, results, display = {}, {}, {}
local offset, visibleRows, selected = 0, 0, nil
local sortKey, sortAsc = "level", false
local totalFound = 0

-------------------------------------------------------------------------------
-- Tabs under the window (vanilla style)
-------------------------------------------------------------------------------
local function MakeTab(parent, text, id)
	local t = CreateFrame("Button", nil, parent)
	t:SetHeight(32)
	local tex = "Interface\\PaperDollInfoFrame\\UI-Character-InActiveTab"
	t.l = t:CreateTexture(nil, "BACKGROUND"); t.l:SetSize(20, 32); t.l:SetPoint("TOPLEFT")
	t.r = t:CreateTexture(nil, "BACKGROUND"); t.r:SetSize(20, 32); t.r:SetPoint("TOPRIGHT")
	t.m = t:CreateTexture(nil, "BACKGROUND"); t.m:SetPoint("TOPLEFT", t.l, "TOPRIGHT"); t.m:SetPoint("BOTTOMRIGHT", t.r, "BOTTOMLEFT")
	-- Forever has no "active tab" art, so both tabs use the same texture:
	-- the selected one is bright and sits a little higher, the other is dimmed.
	for _, piece in ipairs({ t.l, t.m, t.r }) do piece:SetTexture(tex) end
	t.l:SetTexCoord(0, 0.15625, 0, 1)
	t.m:SetTexCoord(0.15625, 0.84375, 0, 1)
	t.r:SetTexCoord(0.84375, 1, 0, 1)
	function t:SetActive(active)
		local c = active and 1 or 0.55
		for _, piece in ipairs({ t.l, t.m, t.r }) do piece:SetVertexColor(c, c, c) end
		t.text:SetFontObject(active and "GameFontHighlightSmall" or "GameFontNormalSmall")
		t.text:ClearAllPoints()
		t.text:SetPoint("CENTER", 0, active and 4 or 2)
		t:SetFrameLevel(parent:GetFrameLevel() + (active and 3 or 1))
		t.active = active
	end
	t.text = M.Label(t, text, "GameFontNormalSmall")
	t:SetWidth(math.max(90, (t.text:GetStringWidth() or 60) + 40))
	t:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
	t.tabID = id
	t:SetScript("OnClick", function()
		PlaySound(SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB or 841)
		M.SelectTab(id)
	end)
	return t
end

-- everything that belongs to the Group Finder tab
local function GroupParts()
	return {
		f.catDD, f.actDD, f.langDD, f.searchBtn, f.updated,
		f.listBtn:GetParent(), f.groupsCheck:GetParent(), f.list,
		f.whisperBtn, f.quickBtn, f.inviteBtn, f.hideBtn, f.hiddenBtn, f.count,
		unpack(f.headers),
	}
end

function M.SelectTab(id)
	if not f then return end
	M.activeTab = id
	local onWho = id == 2
	for _, part in ipairs(GroupParts()) do part:SetShown(not onWho) end
	panel:SetShown(onWho)
	f.tabGroups:SetActive(not onWho)
	f.tabWho:SetActive(onWho)
	if M.CloseListingEditor and onWho then M.CloseListingEditor() end
	-- while the Who List is open, /who results come here instead of chat
	if C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(onWho) end
	if onWho then M.WhoRefresh() else M.Refresh() end
end

-------------------------------------------------------------------------------
-- Data
-------------------------------------------------------------------------------
local SORT = {
	name  = function(r) return (r.name or ""):lower() end,
	level = function(r) return r.level or 0 end,
	class = function(r) return (r.class or ""):lower() end,
	race  = function(r) return (r.race or ""):lower() end,
	guild = function(r) return r.guild == "" and "~" or (r.guild or "~"):lower() end,
	zone  = function(r) return (r.zone or ""):lower() end,
}

local function ReadResults()
	wipe(results)
	if not (C_FriendList and C_FriendList.GetNumWhoResults) then return end
	local num, total = C_FriendList.GetNumWhoResults()
	totalFound = total or num or 0
	for i = 1, num or 0 do
		local info = C_FriendList.GetWhoInfo(i)
		if info then
			results[#results + 1] = {
				name = info.fullName, guild = info.fullGuildName or "", level = info.level,
				race = info.raceStr, class = info.classStr, classFile = info.filename, zone = info.area,
			}
		end
	end
end

local function Sorted()
	wipe(display)
	for _, r in ipairs(results) do display[#display + 1] = r end
	local get = SORT[sortKey]
	table.sort(display, function(a, b)
		local va, vb = get(a), get(b)
		if va ~= vb then if sortAsc then return va < vb else return va > vb end end
		return (a.name or "") < (b.name or "")
	end)
	return display
end

-------------------------------------------------------------------------------
-- Actions
-------------------------------------------------------------------------------
function M.WhoPanel() return panel end

function M.WhoSearch(text)
	if not (C_FriendList and C_FriendList.SendWho) then return end
	text = text or (panel and panel.box:GetText()) or ""
	M.whoSearching = true
	M.whoSentAt = GetTime()
	selected = nil
	local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social or 1
	M.ownWho = true
	C_FriendList.SendWho(text, origin)
	M.ownWho = false
	M.WhoRefresh()
end

-- /who typed in chat: show it in our Who List, as if typed in our search box
function M.ShowWhoFromChat(text)
	if not M.frame or not M.frame:IsShown() then M.Show() end
	if M.SelectTab and M.activeTab ~= 2 then M.SelectTab(2) end
	if panel and text then panel.box:SetText(text); panel.box:ClearFocus() end
	offset, selected = 0, nil
	M.WhoRefresh()
end

local function HookChatWho()
	if M.whoHooked or not (C_FriendList and C_FriendList.SendWho and hooksecurefunc) then return end
	M.whoHooked = true
	hooksecurefunc(C_FriendList, "SendWho", function(text, origin)
		M.whoSentAt = GetTime()
		if M.ownWho or not (M.db and M.db.replaceBlizzard) then return end
		-- only a /who typed in chat: other addons (layer swappers, guild
		-- tools...) send hidden /who searches that must stay hidden
		local chat = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Chat
		if origin ~= chat then M.whoSentAt = nil; return end
		-- a /who from chat: results go to our window instead of chat
		M.chatWho = text or ""
		M.whoSearching = true
		if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
		M.ShowWhoFromChat(M.chatWho)
	end)
end

local function SelectedRow()
	if not selected then return nil end
	for _, r in ipairs(results) do if r.name == selected then return r end end
end

local function AddFriend(name)
	if C_FriendList and C_FriendList.AddFriend then C_FriendList.AddFriend(name) end
end

local function InviteName(name)
	if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(name)
	elseif InviteUnit then InviteUnit(name) end
end

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------
local function ColumnX()
	-- positions follow the column widths; Zone fills the rest of the row
	local xs, x = {}, 6
	for i, c in ipairs(COLS) do xs[i] = x; x = x + c.w + 4 end
	return xs
end

local function LayoutRow(row)
	local xs = ColumnX()
	row.icon:ClearAllPoints(); row.icon:SetPoint("LEFT", xs[1], 0)
	row.cells.name:ClearAllPoints(); row.cells.name:SetPoint("LEFT", row.icon, "RIGHT", 4, 0); row.cells.name:SetWidth(COLS[1].w - 20)
	for i = 2, #COLS do
		local cell = row.cells[COLS[i].key]
		cell:ClearAllPoints()
		cell:SetPoint("LEFT", xs[i], 0)
		if COLS[i].w > 0 then cell:SetWidth(COLS[i].w) else cell:SetPoint("RIGHT", row, "RIGHT", -4, 0) end
	end
end

local function CreateWhoRow(i)
	local row = CreateFrame("Button", nil, panel.list)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_HEIGHT)
	row:SetPoint("RIGHT", panel.list, "RIGHT", -24, 0)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight"); hl:SetBlendMode("ADD"); hl:SetAllPoints(); hl:SetAlpha(0.5)
	row.sel = row:CreateTexture(nil, "BACKGROUND")
	row.sel:SetTexture("Interface\\QuestFrame\\UI-QuestLogTitleHighlight"); row.sel:SetBlendMode("ADD"); row.sel:SetAllPoints()
	row.sel:SetVertexColor(1, 0.82, 0, 0.45)
	row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.stripe:SetAllPoints(); row.stripe:SetColorTexture(1, 1, 1, 0.03)
	row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(16, 16)
	row.cells = {}
	for _, c in ipairs(COLS) do
		local fs = M.Label(row, "", c.key == "name" and "GameFontNormal" or "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT"); fs:SetWordWrap(false)
		row.cells[c.key] = fs
	end
	LayoutRow(row)
	-- anything cut off (a very long name or guild) shows in full on hover
	row:SetScript("OnEnter", function(self)
		local r = self.data
		if not r then return end
		local cut = self.cells.name:IsTruncated() or self.cells.guild:IsTruncated() or self.cells.zone:IsTruncated()
		if not cut then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		local cr, cg, cb = M.ClassColor(r.classFile)
		GameTooltip:AddLine(r.name, cr, cg, cb)
		if r.guild and r.guild ~= "" then GameTooltip:AddLine("<" .. r.guild .. ">", 0.25, 1, 0.25) end
		if r.zone and r.zone ~= "" then GameTooltip:AddLine(r.zone, 1, 1, 1) end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	row:SetScript("OnClick", function(self, button)
		local r = self.data
		if not r then return end
		selected = r.name
		M.WhoRefreshRows()
		if button == "RightButton" then
			M.ContextMenu(self, function(_, root)
				root:CreateTitle(r.name)
				root:CreateButton(L["Whisper"], function() M.Whisper(r.name) end)
				root:CreateButton(M.InviteIsRequest() and L["Suggest Invite"] or L["Invite"], function() InviteName(r.name) end)
				root:CreateButton(L["Add Friend"], function() AddFriend(r.name) end)
				if M.CanArmoryLookup and M.CanArmoryLookup() then
					root:CreateButton(L["Armory"], function() M.ArmoryLookup(r.name, r.classFile, r.level) end)
				end
			end)
		end
	end)
	row:SetScript("OnDoubleClick", function(self, button)
		if button == "LeftButton" and self.data then M.Whisper(self.data.name) end
	end)
	row:SetScript("OnEnter", function(self)
		local r = self.data
		if not r then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(r.name, M.ClassColor(r.classFile))
		GameTooltip:AddLine(string.format(L["Level %s %s"], r.level or "?", (r.race or "") .. " " .. (r.class or "")), 1, 1, 1)
		if r.guild ~= "" then GameTooltip:AddLine("<" .. r.guild .. ">", 0.25, 1, 0.25) end
		if r.zone and r.zone ~= "" then GameTooltip:AddLine(r.zone, 0.7, 0.7, 0.7) end
		GameTooltip:AddLine(L["Double-click to whisper. Right-click for options."], 0.5, 0.5, 0.5)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

function M.WhoRefreshRows()
	-- a resize can fire while the panel is still being built (SetBackdrop
	-- measures the frame); the builder sizes it once it's done
	if not (panel and panel.ready) then return end
	local list = display
	local maxOffset = math.max(0, #list - visibleRows)
	offset = math.min(offset, maxOffset)
	panel.scroll:SetMinMaxValues(0, maxOffset)
	panel.scroll:SetShown(maxOffset > 0)
	panel.scroll:SetValue(offset)
	for i = 1, visibleRows do
		local row, r = rows[i], list[offset + i]
		if r then
			row.data = r
			row.stripe:SetShown((offset + i) % 2 == 0)
			row.sel:SetShown(r.name == selected)
			M.SetClassIcon(row.icon, r.classFile)
			row.cells.name:SetText((r.name or "?") .. (M.WhisperTag and M.WhisperTag(r.name) or ""))
			row.cells.name:SetTextColor(M.ClassColor(r.classFile))
			row.cells.level:SetText(r.level or "")
			row.cells.class:SetText(r.class or "")
			row.cells.race:SetText(r.race or "")
			row.cells.guild:SetText(r.guild ~= "" and ("<" .. r.guild .. ">") or "")
			row.cells.zone:SetText(r.zone or "")
			row:Show()
		else
			row.data = nil
			row:Hide()
		end
	end
	local r = SelectedRow()
	panel.whisperBtn:SetEnabled(r ~= nil)
	panel.inviteBtn:SetEnabled(r ~= nil)
	panel.inviteBtn:SetText(M.InviteLabel())
	panel.friendBtn:SetEnabled(r ~= nil)
end

function M.WhoRefresh()
	if not panel or not panel:IsShown() then return end
	ReadResults()
	Sorted()
	for _, b in ipairs(panel.headers) do
		if b.key == sortKey then
			b.arrow:Show(); b.arrow:SetTexCoord(0, 0.5625, sortAsc and 1 or 0, sortAsc and 0 or 1)
			b.text:SetTextColor(1, 1, 1)
		else
			b.arrow:Hide(); b.text:SetTextColor(1, 0.82, 0)
		end
	end
	if M.whoSearching and #results == 0 then
		panel.empty:SetText(L["Searching..."])
	elseif #results == 0 then
		panel.empty:SetText(M.whoSentAt and L["No players found."] or L["Type a name, guild, zone or level and press Who."])
	end
	panel.empty:SetShown(#results == 0)
	if totalFound > MAX_FROM_SERVER then
		panel.count:SetText(string.format(L["%d players found (showing %d)"], totalFound, #results))
	else
		panel.count:SetText(string.format(L["%d players found"], totalFound))
	end
	M.WhoRefreshRows()
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
function M.WhoApplySize(w, h)
	if not (panel and panel.ready) then return end
	local want = math.max(1, math.floor((h - 112 - 46 - 8) / ROW_HEIGHT))
	for i = #rows + 1, want do rows[i] = CreateWhoRow(i) end
	for i, row in ipairs(rows) do if i > want then row.data = nil; row:Hide() end end
	visibleRows = want
	M.WhoRefreshRows()
end

function M.CreateTabs(frame)
	f = frame
	-- the panel shown on the Who List tab
	panel = CreateFrame("Frame", nil, f)
	panel:SetAllPoints(f)
	panel:Hide()
	f.whoPanel = panel

	local box = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
	box:SetSize(320, 20); box:SetAutoFocus(false)
	box:SetPoint("TOPLEFT", 82, -38)
	box:SetScript("OnEnterPressed", function(self) M.WhoSearch(self:GetText()); self:ClearFocus() end)
	box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	panel.box = box
	local ph = M.Label(box, L["Name, guild, zone or level (like 30-40)"], "GameFontDisableSmall")
	ph:SetPoint("LEFT", 2, 0)
	box:HookScript("OnTextChanged", function(self) ph:SetShown(self:GetText() == "") end)

	panel.whoBtn = M.Button(panel, L["Who"], 96, 24)
	panel.whoBtn:SetPoint("LEFT", box, "RIGHT", 12, 0)
	panel.whoBtn:SetScript("OnClick", function() M.WhoSearch(box:GetText()); box:ClearFocus() end)

	local hint = M.Label(panel, L["Tip: g-Guild, z-Zone, c-Class, r-Race, or a level like 25-30"], "GameFontDisableSmall")
	hint:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -4, -8)
	hint:SetPoint("RIGHT", panel, "RIGHT", -24, 0)
	hint:SetJustifyH("LEFT"); hint:SetWordWrap(false)

	local list = CreateFrame("Frame", nil, panel, "BackdropTemplate")
	M.ClassicBackdrop(list, true)
	list:SetPoint("TOPLEFT", 16, -112)
	list:SetPoint("BOTTOMRIGHT", -16, 46)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		local maxOffset = math.max(0, #display - visibleRows)
		offset = math.max(0, math.min(maxOffset, offset - delta * 3))
		M.WhoRefreshRows()
	end)
	panel.list = list

	-- column headers, same style as the Group Finder
	panel.headers = {}
	local xs = ColumnX()
	for i, c in ipairs(COLS) do
		local b = CreateFrame("Button", nil, panel)
		b:SetHeight(22)
		b:SetPoint("BOTTOMLEFT", list, "TOPLEFT", xs[i], -2)
		if c.w > 0 then b:SetWidth(c.w + 2) else b:SetPoint("RIGHT", list, "RIGHT", -22, 0) end
		local bg = b:CreateTexture(nil, "BACKGROUND")
		bg:SetTexture("Interface\\FriendsFrame\\WhoFrame-ColumnTabs")
		bg:SetTexCoord(0.078125, 0.90625, 0, 0.75); bg:SetAllPoints()
		b.text = M.Label(b, c.label, "GameFontHighlightSmall")
		b.text:SetPoint("LEFT", 8, 0)
		b.arrow = b:CreateTexture(nil, "OVERLAY")
		b.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow"); b.arrow:SetSize(9, 8)
		b.arrow:SetPoint("LEFT", b.text, "RIGHT", 3, -1)
		b:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
		b.key = c.key
		b:SetScript("OnClick", function()
			if sortKey == c.key then sortAsc = not sortAsc else sortKey = c.key; sortAsc = c.key ~= "level" end
			M.WhoRefresh()
		end)
		panel.headers[i] = b
	end

	panel.empty = M.Label(list, "", "GameFontDisable")
	panel.empty:SetPoint("CENTER")

	local sb = CreateFrame("Slider", nil, list, "BackdropTemplate")
	sb:SetOrientation("VERTICAL"); sb:SetWidth(16)
	sb:SetPoint("TOPRIGHT", -4, -6); sb:SetPoint("BOTTOMRIGHT", -4, 6)
	sb:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
		tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
	sb:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
	sb:SetValueStep(1); sb:SetObeyStepOnDrag(true)
	sb:SetScript("OnValueChanged", function(_, v)
		v = math.floor(v + 0.5)
		if v ~= offset then offset = v; M.WhoRefreshRows() end
	end)
	panel.scroll = sb

	panel.whisperBtn = M.Button(panel, L["Send Message"], 116, 24)
	panel.whisperBtn:SetPoint("BOTTOMLEFT", 18, 16)
	panel.whisperBtn:SetScript("OnClick", function() local r = SelectedRow(); if r then M.Whisper(r.name) end end)
	panel.inviteBtn = M.Button(panel, L["Group Invite"], 106, 24)
	panel.inviteBtn:SetPoint("LEFT", panel.whisperBtn, "RIGHT", 4, 0)
	panel.inviteBtn:SetScript("OnClick", function() local r = SelectedRow(); if r then InviteName(r.name) end end)
	panel.friendBtn = M.Button(panel, L["Add Friend"], 96, 24)
	panel.friendBtn:SetPoint("LEFT", panel.inviteBtn, "RIGHT", 4, 0)
	panel.friendBtn:SetScript("OnClick", function() local r = SelectedRow(); if r then AddFriend(r.name) end end)
	panel.count = M.Label(panel, "", "GameFontHighlightSmall")
	panel.count:SetPoint("LEFT", panel.friendBtn, "RIGHT", 12, 0)
	panel.count:SetPoint("RIGHT", f.blizzBtn, "LEFT", -8, 0)
	panel.count:SetJustifyH("LEFT"); panel.count:SetWordWrap(false)

	-- the two tabs under the window
	f.tabGroups = MakeTab(f, L["Group Finder"], 1)
	f.tabGroups:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 16, 6)
	f.tabWho = MakeTab(f, L["Who List"], 2)
	f.tabWho:SetPoint("LEFT", f.tabGroups, "RIGHT", -14, 0)
	f.tabGroups:SetActive(true)
	f.tabWho:SetActive(false)
	M.activeTab = 1

	f:HookScript("OnHide", function()
		if M.activeTab == 2 and C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(false) end
	end)
	f:HookScript("OnShow", function()
		if M.activeTab == 2 and C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
	end)
	panel.ready = true
end

-- results arrive
local ev = CreateFrame("Frame")
ev:RegisterEvent("WHO_LIST_UPDATE")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then HookChatWho(); return end
	M.whoSearching = false
	if M.chatWho then
		local text = M.chatWho
		M.chatWho = nil
		M.ShowWhoFromChat(text)
		return
	end
	-- a /who typed in chat while the Who List is open also lands here
	if panel and M.frame and M.frame:IsShown() and M.activeTab == 2 then
		offset = 0
		M.WhoRefresh()
	end
end)
