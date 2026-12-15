local _, ns = ...
local L = ns.L
local UI = ns.UI

-- The Who List tab: the server's /who search (at most 50 results) in a
-- sortable list.

local WhoTab = {}
ns.WhoTab = WhoTab

local ROW_H = 20
local SERVER_MAX = 50
local LIST_TOP, LIST_BOTTOM = 102, 46

local COLUMNS = {
	{ key = "name",  label = L["Name"],  w = 228 },   -- Forever names can be long
	{ key = "level", label = L["Lvl"],   w = 36 },
	{ key = "class", label = L["Class"], w = 84 },
	{ key = "race",  label = L["Race"],  w = 84 },
	{ key = "guild", label = L["Guild"], w = 160 },
	{ key = "zone",  label = L["Zone"],  w = 0 },     -- the rest of the row
}
do
	local x = 6
	for _, c in ipairs(COLUMNS) do c.x = x; x = x + c.w + 4 end
end

local SORT = {
	name = function(r) return (r.name or ""):lower() end,
	level = function(r) return r.level or 0 end,
	class = function(r) return (r.class or ""):lower() end,
	race = function(r) return (r.race or ""):lower() end,
	guild = function(r) return r.guild == "" and "\255" or r.guild:lower() end,
	zone = function(r) return (r.zone or ""):lower() end,
}

local f, page
local results, sorted, rows = {}, {}, {}
local total, scroll, visible = 0, 0, 0
local sortKey, sortAsc = "level", false
local selected            -- name of the selected row
local busy, asked = false, false
local ownSearch = false   -- our own SendWho is running (not a /who from chat)
local chatText            -- a /who from chat waiting for its results

local function Read()
	wipe(results)
	total = 0
	if not (C_FriendList and C_FriendList.GetNumWhoResults) then return end
	local num, all = C_FriendList.GetNumWhoResults()
	total = all or num or 0
	for i = 1, num or 0 do
		local w = C_FriendList.GetWhoInfo(i)
		if w then
			results[#results + 1] = {
				name = w.fullName, guild = w.fullGuildName or "", level = w.level,
				race = w.raceStr, class = w.classStr, classFile = w.filename, zone = w.area,
			}
		end
	end
end

local function Sort()
	wipe(sorted)
	for _, r in ipairs(results) do sorted[#sorted + 1] = r end
	local get = SORT[sortKey]
	table.sort(sorted, function(a, b)
		local va, vb = get(a), get(b)
		if va ~= vb then
			if sortAsc then return va < vb end
			return va > vb
		end
		return (a.name or "") < (b.name or "")
	end)
end

local function Selected()
	if not selected then return nil end
	for _, r in ipairs(results) do
		if r.name == selected then return r end
	end
end

-------------------------------------------------------------------------------
-- Searching
-------------------------------------------------------------------------------
function WhoTab.Search(text)
	if not (C_FriendList and C_FriendList.SendWho) then return end
	text = text or page.box:GetText() or ""
	busy, asked, selected = true, true, nil
	ns.whoSentAt = GetTime()
	local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social or 1
	ownSearch = true
	C_FriendList.SendWho(text, origin)
	ownSearch = false
	WhoTab.Update()
end

-- show a /who typed in chat here, as if typed in our box
local function ShowChatWho(text)
	if not ns.Win.IsShown() then ns.Win.Show() end
	if ns.Win.tab ~= 2 then ns.Win.SelectTab(2) end
	if text then
		page.box:SetText(text)
		page.box:ClearFocus()
	end
	scroll, selected = 0, nil
	WhoTab.Update()
end

-- Only a /who typed in chat is taken over; other addons send hidden /who
-- searches of their own, those must stay hidden.
local function HookChatWho()
	if WhoTab.hooked or not (C_FriendList and C_FriendList.SendWho and hooksecurefunc) then return end
	WhoTab.hooked = true
	hooksecurefunc(C_FriendList, "SendWho", function(text, origin)
		ns.whoSentAt = GetTime()
		if ownSearch or not (ns.db and ns.db.replaceBlizzard) then return end
		local chat = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Chat
		if origin ~= chat then
			ns.whoSentAt = nil
			return
		end
		chatText = text or ""
		busy, asked = true, true
		if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
		ShowChatWho(chatText)
	end)
end

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------
local function RowMenu(row, r)
	ns.Menu.Open(row, function(m)
		m:Title(r.name)
		m:Item(L["Whisper"], function() ns.Whisper(r.name) end)
		m:Item(ns.InviteAsks() and L["Suggest Invite"] or L["Invite"], function() ns.InviteName(r.name) end)
		m:Item(L["Add Friend"], function() ns.AddFriend(r.name) end)
		if ns.Export.CanLookup() then
			m:Item(L["Armory"], function() ns.Export.Lookup(r.name, r.classFile, r.level) end)
		end
	end)
end

local function NewRow(i)
	local row = CreateFrame("Button", nil, page.list)
	row:SetHeight(ROW_H)
	row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
	row:SetPoint("RIGHT", page.list, "RIGHT", -24, 0)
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

	row.icon = row:CreateTexture(nil, "ARTWORK")
	row.icon:SetSize(16, 16)
	row.icon:SetPoint("LEFT", COLUMNS[1].x, 0)
	row.cells = {}
	for _, c in ipairs(COLUMNS) do
		local fs = UI.Text(row, "", c.key == "name" and "GameFontNormal" or "GameFontHighlightSmall")
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		if c.key == "name" then
			fs:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
			fs:SetWidth(c.w - 20)
		else
			fs:SetPoint("LEFT", c.x, 0)
			if c.w > 0 then fs:SetWidth(c.w) else fs:SetPoint("RIGHT", row, "RIGHT", -4, 0) end
		end
		row.cells[c.key] = fs
	end

	row:SetScript("OnClick", function(self, button)
		local r = self.data
		if not r then return end
		selected = r.name
		WhoTab.Draw()
		if button == "RightButton" then RowMenu(self, r) end
	end)
	row:SetScript("OnDoubleClick", function(self, button)
		if button == "LeftButton" and self.data then ns.Whisper(self.data.name) end
	end)
	row:SetScript("OnEnter", function(self)
		local r = self.data
		if not r then return end
		local tip = GameTooltip
		tip:SetOwner(self, "ANCHOR_RIGHT")
		tip:AddLine(r.name, ns.ClassRGB(r.classFile))
		tip:AddLine(string.format(L["Level %s %s"], r.level or "?", (r.race or "") .. " " .. (r.class or "")), 1, 1, 1)
		if r.guild ~= "" then tip:AddLine("<" .. r.guild .. ">", 0.25, 1, 0.25) end
		if r.zone and r.zone ~= "" then tip:AddLine(r.zone, 0.7, 0.7, 0.7) end
		ns.ContactTooltip(tip, r.name)
		tip:AddLine(L["Double-click to whisper. Right-click for options."], 0.5, 0.5, 0.5)
		tip:Show()
	end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

function WhoTab.Draw()
	if not (page and page.ready) then return end
	local maxScroll = math.max(0, #sorted - visible)
	scroll = math.min(scroll, maxScroll)
	page.scrollBar:SetMinMaxValues(0, maxScroll)
	page.scrollBar:SetShown(maxScroll > 0)
	page.scrollBar:SetValue(scroll)
	for i = 1, visible do
		local row, r = rows[i], sorted[scroll + i]
		row.data = r
		if r then
			row.stripe:SetShown((scroll + i) % 2 == 0)
			row.sel:SetShown(r.name == selected)
			UI.ClassIcon(row.icon, r.classFile)
			row.cells.name:SetText((r.name or "?") .. ns.ContactMark(r.name))
			row.cells.name:SetTextColor(ns.ClassRGB(r.classFile))
			row.cells.level:SetText(r.level or "")
			row.cells.class:SetText(r.class or "")
			row.cells.race:SetText(r.race or "")
			row.cells.guild:SetText(r.guild ~= "" and ("<" .. r.guild .. ">") or "")
			row.cells.zone:SetText(r.zone or "")
			row:Show()
		else
			row:Hide()
		end
	end
	local sel = Selected() ~= nil
	page.whisperBtn:SetEnabled(sel)
	page.inviteBtn:SetEnabled(sel)
	page.inviteBtn:SetText(ns.InviteLabel())
	page.friendBtn:SetEnabled(sel)
end

function WhoTab.Update()
	if not (page and page:IsShown()) then return end
	Read()
	Sort()
	for _, h in ipairs(page.headers) do
		if h.key == sortKey then h:ShowSort(sortAsc) else h:ShowSort(nil) end
	end
	if #results == 0 then
		if busy then
			page.empty:SetText(L["Searching..."])
		else
			page.empty:SetText(asked and L["No players found."] or L["Type a name, guild, zone or level and press Who."])
		end
	end
	page.empty:SetShown(#results == 0)
	if total > SERVER_MAX then
		page.count:SetText(string.format(L["%d players found (showing %d)"], total, #results))
	else
		page.count:SetText(string.format(L["%d players found"], total))
	end
	WhoTab.Draw()
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
function WhoTab.Build(window, tabPage)
	f, page = window, tabPage

	-- one framed panel behind the search row, like the Group Finder's
	local head = UI.Panel(page, "well")
	head:SetPoint("TOPLEFT", 16, -40)
	head:SetPoint("TOPRIGHT", -16, -40)
	head:SetHeight(36)
	page.box = UI.Input(page, 320, 20, L["Name, guild, zone or level (like 30-40)"])
	page.box:SetPoint("TOPLEFT", 32, -48)
	page.box:SetScript("OnEnterPressed", function(self)
		WhoTab.Search(self:GetText())
		self:ClearFocus()
	end)

	page.whoBtn = UI.Button(page, L["Who"], 80, 24)
	page.whoBtn:SetPoint("LEFT", page.box, "RIGHT", 10, 0)
	page.whoBtn:SetScript("OnClick", function()
		WhoTab.Search(page.box:GetText())
		page.box:ClearFocus()
	end)

	local tip = UI.Text(page, L["Tip: g-Guild, z-Zone, c-Class, r-Race, or a level like 25-30"], "GameFontDisableSmall")
	tip:SetPoint("LEFT", page.whoBtn, "RIGHT", 12, 0)
	tip:SetPoint("RIGHT", page, "RIGHT", -28, 0)
	tip:SetJustifyH("LEFT")
	tip:SetWordWrap(false)

	local list = UI.Panel(page, "inset")
	list:SetPoint("TOPLEFT", 16, -LIST_TOP)
	list:SetPoint("BOTTOMRIGHT", -16, LIST_BOTTOM)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		scroll = math.max(0, math.min(math.max(0, #sorted - visible), scroll - delta * 3))
		WhoTab.Draw()
	end)
	page.list = list

	page.headers = {}
	for i, c in ipairs(COLUMNS) do
		local h = UI.Header(page, c.label, function()
			if sortKey == c.key then
				sortAsc = not sortAsc
			else
				sortKey, sortAsc = c.key, c.key ~= "level"
			end
			WhoTab.Update()
		end)
		h:SetPoint("BOTTOMLEFT", list, "TOPLEFT", c.x, -2)
		if c.w > 0 then h:SetWidth(c.w + 2) else h:SetPoint("RIGHT", list, "RIGHT", -22, 0) end
		h.key = c.key
		page.headers[i] = h
	end

	page.empty = UI.Text(list, "", "GameFontDisable")
	page.empty:SetPoint("CENTER")
	page.scrollBar = UI.ScrollBar(list, function(v)
		if v ~= scroll then scroll = v; WhoTab.Draw() end
	end)

	page.whisperBtn = UI.Button(page, L["Whisper"], 70, 24)
	page.whisperBtn:SetPoint("BOTTOMLEFT", 18, 16)
	page.whisperBtn:SetScript("OnClick", function() local r = Selected(); if r then ns.Whisper(r.name) end end)
	page.inviteBtn = UI.Button(page, L["Invite"], 60, 24)
	page.inviteBtn:SetPoint("LEFT", page.whisperBtn, "RIGHT", 4, 0)
	page.inviteBtn:SetScript("OnClick", function() local r = Selected(); if r then ns.InviteName(r.name) end end)
	page.friendBtn = UI.Button(page, L["Add Friend"], 96, 24)
	page.friendBtn:SetPoint("LEFT", page.inviteBtn, "RIGHT", 4, 0)
	page.friendBtn:SetScript("OnClick", function() local r = Selected(); if r then ns.AddFriend(r.name) end end)
	page.count = UI.Text(page, "", "GameFontHighlightSmall")
	page.count:SetPoint("LEFT", page.friendBtn, "RIGHT", 12, 0)
	page.count:SetPoint("RIGHT", f.blizzBtn, "LEFT", -8, 0)
	page.count:SetJustifyH("LEFT")
	page.count:SetWordWrap(false)

	page:HookScript("OnShow", WhoTab.Update)
	page.ready = true
end

function WhoTab.Resize(_, h)
	if not (page and page.ready) then return end
	local want = math.max(1, math.floor((h - LIST_TOP - LIST_BOTTOM - 8) / ROW_H))
	for i = #rows + 1, want do rows[i] = NewRow(i) end
	for i, row in ipairs(rows) do
		if i > want then row.data = nil; row:Hide() end
	end
	visible = want
	WhoTab.Draw()
end

ns.OnEvent("PLAYER_LOGIN", HookChatWho)
ns.OnEvent("WHO_LIST_UPDATE", function()
	busy = false
	if chatText then
		local text = chatText
		chatText = nil
		ShowChatWho(text)
		return
	end
	if ns.Win.IsShown() and ns.Win.tab == 2 then
		scroll = 0
		WhoTab.Update()
	end
end)
ns.Listen("RESULTS", function() if page and page:IsShown() then WhoTab.Draw() end end)
