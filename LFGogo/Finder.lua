local _, ns = ...
local L = ns.L
local UI, Act, Res = ns.UI, ns.Act, ns.Res

-- The Group Finder tab: search bar, your listing, filters, the result list
-- and the buttons under it.

local Finder = {}
ns.Finder = Finder

local ROW_H = 32
local LIST_TOP, LIST_BOTTOM = 162, 46

local COLUMNS = {
	{ key = "name",     label = L["Name"],     w = 150, grow = 0.25 },
	{ key = "level",    label = L["Lvl"],      w = 32 },
	{ key = "class",    label = L["Class"],    w = 92 },
	{ key = "role",     label = L["Roles"],    w = 96 },
	{ key = "activity", label = L["Activity"], w = 126, grow = 0.25 },
	{ key = "members",  label = L["Group"],    w = 104 },
	{ key = "style",    label = L["Style"],    w = 78 },
	{ key = "note",     label = L["Note"],     w = 200, grow = 0.5, nosort = true },
}
local COL = {}
for _, c in ipairs(COLUMNS) do COL[c.key] = c end

local f, page                 -- the window and this tab's page
local rows, shown = {}, {}    -- row frames; what the list shows: { head = ... } or { entry = e }
local scroll, visible = 0, 0
local selectedID

-- column positions for a window `extra` pixels wider than the default
local function PlaceColumns(extra)
	local x = 6
	for _, c in ipairs(COLUMNS) do
		c.x = x
		c.cw = c.w + math.floor(math.max(0, extra) * (c.grow or 0))
		x = x + c.cw + 2
	end
end
PlaceColumns(0)

function Finder.Selected() return Res.ById(selectedID) end

-------------------------------------------------------------------------------
-- Row tooltip and menu
-------------------------------------------------------------------------------
-- "2 zones from Scarlet Monastery: Graveyard" (a group: its farthest member)
local function DistanceLine(tip, e)
	local d, aid = ns.Nearby.Distance(e, not e.isSolo)
	if d == nil then return end
	local where = aid and Act.Full(aid) or L["the dungeon"]
	local text
	if d == false then text = string.format(L["Far from %s"], where)
	elseif d == 0 then text = string.format(L["At %s"], where)
	elseif d == 1 then text = string.format(L["1 zone from %s"], where)
	else text = string.format(L["%d zones from %s"], d, where) end
	if not e.isSolo then text = text .. " " .. L["(farthest member)"] end
	tip:AddLine(text, ns.Nearby.RGB(d))
end

-- every member of a group to the companion page, side by side (no browser
-- tab per member)
local function LookupGroup(e)
	for _, mem in ipairs(e.members) do
		if mem.name then ns.Export.Lookup(mem.name, mem.class, mem.level, true) end
	end
end

local function EntryTooltip(row, e)
	local tip = GameTooltip
	tip:SetOwner(row, "ANCHOR_RIGHT")
	tip:AddLine(e.name, ns.ClassRGB(e.class))
	if e.delisted then tip:AddLine(L["This listing was removed."], 1, 0.2, 0.2) end
	ns.ContactTooltip(tip, e.name)
	if e.isSolo then
		if e.numFriends > 0 then tip:AddLine(L["Your friend"], 0.4, 0.8, 1) end
		if e.numGuild > 0 then tip:AddLine(L["In your guild"], 0.25, 1, 0.25) end
		tip:AddLine(string.format(L["Level %s %s"], e.level or "?", ns.ClassName(e.class)), 1, 1, 1)
		local can = ns.RoleList(e.roles)
		if can ~= "" then tip:AddLine(L["Can play:"] .. " " .. can, 0.8, 0.8, 0.8) end
		if e.area then tip:AddLine(e.area, 0.6, 0.6, 0.6) end
		DistanceLine(tip, e)
	else
		if e.numFriends > 0 then
			tip:AddLine(string.format(e.numFriends == 1 and L["%d friend in this group"] or L["%d friends in this group"], e.numFriends), 0.4, 0.8, 1)
		end
		if e.numGuild > 0 then
			tip:AddLine(string.format(e.numGuild == 1 and L["%d guild member in this group"] or L["%d guild members in this group"], e.numGuild), 0.25, 1, 0.25)
		end
		tip:AddLine(string.format(L["%d/%d members"], e.numMembers, e.maxPlayers), 1, 1, 1)
		for _, m in ipairs(e.members) do
			local role = m.role and ns.ROLE_NAME[m.role] or ""
			local right = role
			if m.area then
				right = m.area .. (role ~= "" and ("  " .. ns.Color(role, 0.53, 0.53, 0.53)) or "")
				local d = ns.Nearby.AreaDistance(e, m.area)
				local tag = ns.Nearby.Tag(d)
				if tag then right = ns.Color(tag, ns.Nearby.RGB(d)) .. " " .. right end
			end
			local left = (m.isLeader and ns.Gold("*") .. " " or "  ") .. (m.name or "?") .. "  " .. ns.Color(m.level or "", 0.67, 0.67, 0.67)
			local r, g, b = ns.ClassRGB(m.class)
			tip:AddDoubleLine(left, right, r, g, b, 0.7, 0.7, 0.7)
		end
		local need = ns.RoleList(e.needs)
		if need ~= "" then tip:AddLine(L["Needs:"] .. " " .. need, 0.4, 1, 0.4) end
		DistanceLine(tip, e)
	end
	if e.comment ~= "" then
		tip:AddLine(" ")
		tip:AddLine('"' .. e.comment .. '"', 1, 0.82, 0, true)
	end
	tip:AddLine(" ")
	for _, aid in ipairs(e.activityIDs) do
		if ns.db.activities[aid] then
			tip:AddLine(Act.Full(aid), 0.4, 0.8, 1)
		else
			tip:AddLine(Act.Full(aid), 0.6, 0.6, 0.6)
		end
	end
	local style = ns.StyleName(e.playstyle)
	if style ~= "" then tip:AddLine(L["Playstyle:"] .. " " .. style, 0.6, 1, 0.6) end
	if e.npf then tip:AddLine(L["New player friendly"], 0.4, 1, 0.4) end
	local located = ns.Locate.Status(e)
	if located then tip:AddLine(located, 0.55, 0.75, 1) end
	tip:AddLine(string.format(L["Listed %s ago"], ns.Age(Res.AgeOf(e))), 0.5, 0.5, 0.5)
	tip:AddLine(L["Double-click to whisper. Right-click for options."], 0.5, 0.5, 0.5)
	tip:Show()
end

-- a small box at the cursor holding a name, selected, for Ctrl+C
-- (addons cannot write to the clipboard)
local copyBox
function Finder.CopyName(name)
	if not copyBox then
		local p = UI.Panel(UIParent, "panel", "LFGogoCopyName")
		p:SetFrameStrata("FULLSCREEN_DIALOG")
		p:SetSize(240, 58)
		p:SetClampedToScreen(true)
		p:EnableMouse(true)
		p:Hide()
		local label = UI.Text(p, L["Press Ctrl+C to copy"], "GameFontHighlightSmall")
		label:SetPoint("TOPLEFT", 10, -8)
		local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
		close:SetSize(22, 22)
		close:SetPoint("TOPRIGHT", 0, 0)
		local eb = UI.Input(p, 200, 20)
		eb:ClearAllPoints()
		eb:SetPoint("BOTTOMLEFT", 14, 10)
		eb:SetPoint("BOTTOMRIGHT", -10, 10)
		-- whatever is typed, the name stays as it was, selected
		eb:SetScript("OnTextChanged", function(self, user)
			if user then self:SetText(p.name or ""); self:HighlightText() end
		end)
		eb:SetScript("OnKeyDown", function(_, key)
			if key == "C" and (IsControlKeyDown() or (IsMetaKeyDown and IsMetaKeyDown())) then
				C_Timer.After(0.1, function() p:Hide() end)   -- after the copy happened
			end
		end)
		eb:SetScript("OnEnterPressed", function() p:Hide() end)
		eb:SetScript("OnEscapePressed", function() p:Hide() end)
		p.edit = eb
		tinsert(UISpecialFrames, "LFGogoCopyName")
		copyBox = p
	end
	copyBox.name = name or ""
	local x, y = GetCursorPosition()
	local s = UIParent:GetEffectiveScale()
	copyBox:ClearAllPoints()
	copyBox:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
	copyBox:Show()
	copyBox.edit:SetText(copyBox.name)
	copyBox.edit:SetCursorPosition(0)
	copyBox.edit:SetFocus()
	copyBox.edit:HighlightText()
end

local function RowMenu(row, e)
	ns.Menu.Open(row, function(m)
		m:Title(e.name)
		m:Item(L["Whisper"], function() ns.Whisper(e.name) end)
		if ns.CanInvite(e) then m:Item(L["Invite"], function() ns.InviteName(e.name) end) end
		m:Item(L["Copy name"], function() Finder.CopyName(e.name) end)
		if ns.Locate.Can() and not e.isSolo then
			m:Item(L["Check locations"], function() ns.Locate.Check(e) end)
		elseif ns.Locate.Can() and not e.hasSelf then
			m:Item(L["Check location"], function() ns.Locate.Check(e) end)
		end
		if ns.Export.CanLookup() then
			m:Item(L["Armory"], function() ns.Export.Lookup(e.name, e.class, e.level) end)
			if not e.isSolo and #e.members <= 10 then
				m:Item(L["Armory"] .. ": " .. L["compare the whole group"], function() LookupGroup(e) end)
				for _, mem in ipairs(e.members) do
					if mem.name and mem.name ~= e.name then
						m:Item(L["Armory"] .. ": " .. mem.name, function() ns.Export.Lookup(mem.name, mem.class, mem.level) end)
					end
				end
			end
		end
		if not e.hasSelf then
			m:Item(L["Hide for 1 hour"], function() ns.Hide(e.name, ns.HIDE_HOUR) end)
			m:Item(L["Hide for good"], function() ns.Hide(e.name) end)
			m:Item(L["Report..."], function() ns.Blizz.StartReport(e) end)
		end
	end)
end

-------------------------------------------------------------------------------
-- Rows
-------------------------------------------------------------------------------
local function Cell(row, font)
	local fs = UI.Text(row, "", font or "GameFontHighlightSmall")
	fs:SetJustifyH("LEFT")
	fs:SetWordWrap(false)
	return fs
end

local function Icon(row, size)
	local t = row:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	return t
end

-- put a row's cells where the columns are now
local function PlaceRow(row)
	local function at(obj, key, dx, width)
		obj:ClearAllPoints()
		obj:SetPoint("LEFT", COL[key].x + (dx or 0), 0)
		if width then obj:SetWidth(width) end
	end
	row.crown:ClearAllPoints()
	row.crown:SetPoint("LEFT", COL.name.x, 7)
	row.zone:ClearAllPoints()
	row.zone:SetPoint("LEFT", COL.name.x, -8)
	row.zone:SetWidth(COL.name.cw - 40)
	at(row.level, "level", 0, COL.level.cw)
	at(row.classIcon, "class")
	row.className:SetWidth(COL.class.cw - 20)
	for i, t in ipairs(row.roleIcons) do at(t, "role", (i - 1) * 19) end
	at(row.activity, "activity", 0, COL.activity.cw)
	for i, t in ipairs(row.slots) do at(t, "members", (i - 1) * 20) end
	at(row.groupText, "members", 0, COL.members.cw)
	at(row.style, "style", 0, COL.style.cw)
	at(row.note, "note", 0, COL.note.cw)
end

local function NewRow(i)
	local row = CreateFrame("Button", nil, f.list)
	row:SetHeight(ROW_H)
	row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
	row:SetPoint("RIGHT", f.list, "RIGHT", -24, 0)
	row:RegisterForClicks("LeftButtonUp", "RightButtonUp")

	-- soft hover glow, gold selection, faint stripes
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(); hl:SetColorTexture(1, 0.85, 0.45, 0.07)
	row.sel = row:CreateTexture(nil, "BACKGROUND")
	row.sel:SetAllPoints(); row.sel:SetColorTexture(1, 0.8, 0.3, 0.14)
	row.selEdge = row:CreateTexture(nil, "BORDER")
	row.selEdge:SetHeight(1); row.selEdge:SetPoint("BOTTOMLEFT"); row.selEdge:SetPoint("BOTTOMRIGHT")
	row.selEdge:SetColorTexture(1, 0.82, 0.3, 0.5)
	row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
	row.stripe:SetAllPoints(); row.stripe:SetColorTexture(1, 1, 1, 0.022)
	-- class-coloured edge on the left
	row.edge = row:CreateTexture(nil, "ARTWORK")
	row.edge:SetWidth(3); row.edge:SetPoint("TOPLEFT", 0, -3); row.edge:SetPoint("BOTTOMLEFT", 0, 3)

	-- section header parts
	row.bar = row:CreateTexture(nil, "BACKGROUND")
	row.bar:SetPoint("TOPLEFT", 0, -6); row.bar:SetPoint("BOTTOMRIGHT", 0, 2)
	row.bar:SetColorTexture(1, 1, 1, 1)
	row.badge = CreateFrame("Frame", nil, row)
	row.badge.box = UI.Box(row.badge)
	row.badge:SetSize(26, 14)
	row.badge.text = UI.Text(row.badge, "", "GameFontHighlightSmall")
	row.badge.text:SetPoint("CENTER", 0, 0)
	row.toggle = Icon(row, 14)
	row.toggle:SetPoint("LEFT", 4, -2)
	row.headText = UI.Text(row, "", "GameFontNormal")
	row.headText:SetPoint("LEFT", 22, -2)
	row.badge:SetPoint("LEFT", row.headText, "RIGHT", 6, 0)

	-- entry parts
	row.crown = Icon(row, 12)
	row.crown:SetTexture("Interface\\GroupFrame\\UI-Group-LeaderIcon")
	row.name = Cell(row, "GameFontNormal")
	-- small buttons at the right of the name column: armory lookup, hide for an hour
	local function NameButton(texture, title, body, onClick)
		local b = CreateFrame("Button", nil, row)
		b:SetSize(14, 14)
		b.icon = b:CreateTexture(nil, "ARTWORK")
		b.icon:SetAllPoints()
		b.icon:SetTexture(texture)
		b.icon:SetAlpha(0.75)
		b:SetScript("OnEnter", function(self)
			self.icon:SetAlpha(1)
			local e = row.entry
			if not e then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:AddLine(string.format(title, e.name), 1, 0.82, 0)
			GameTooltip:AddLine(type(body) == "function" and body(e) or body, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function(self)
			self.icon:SetAlpha(0.75)
			GameTooltip:Hide()
		end)
		b:SetScript("OnClick", function()
			if row.entry then onClick(row.entry) end
		end)
		return b
	end
	row.armory = NameButton("Interface\\Icons\\INV_Misc_Spyglass_02", L["Armory: %s"],
		function(e)
			return e.isSolo and L["Opens this player in the companion app."]
				or L["Sends the whole group to the companion app, side by side."]
		end,
		function(e)
			if e.isSolo then ns.Export.Lookup(e.name, e.class, e.level) else LookupGroup(e) end
		end)
	row.armory.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	row.hide = NameButton("Interface\\Buttons\\UI-GroupLoot-Pass-Up", L["Hide %s for 1 hour"],
		L["They come back by themselves after an hour. Use Hide ~ at the bottom to hide them for good."],
		function(e)
			if e.id == selectedID then selectedID = nil end
			ns.Hide(e.name, ns.HIDE_HOUR)
		end)
	row.level = Cell(row, "GameFontHighlight")
	row.classIcon = Icon(row, 18)
	row.className = Cell(row, "GameFontHighlight")
	row.className:SetPoint("LEFT", row.classIcon, "RIGHT", 3, 0)
	row.roleIcons, row.slots = {}, {}
	for k = 1, 5 do
		row.roleIcons[k] = Icon(row, 18)
		row.slots[k] = Icon(row, 18)
	end
	row.activity = Cell(row, "GameFontHighlight")
	row.zone = Cell(row, "GameFontHighlightSmall")
	row.groupText = Cell(row)
	row.style = Cell(row)
	row.note = Cell(row)
	row.note:SetWordWrap(true)
	row.note:SetMaxLines(2)
	row.note:SetHeight(28)
	row.note:SetJustifyV("MIDDLE")
	row.entryParts = { row.crown, row.name, row.armory, row.hide, row.level, row.classIcon, row.className, row.activity, row.zone,
		row.groupText, row.style, row.note, row.sel }
	PlaceRow(row)

	row:SetScript("OnClick", function(self, button)
		if self.head then
			ns.db.collapsed[self.head] = not ns.db.collapsed[self.head]
			Finder.Refresh()
			return
		end
		local e = self.entry
		if not e then return end
		ns.Locate.Pump()   -- a click may send the next queued /who
		if button == "RightButton" then
			selectedID = e.id
			Finder.Draw()
			RowMenu(self, e)
		else
			selectedID = selectedID ~= e.id and e.id or nil
			Finder.Draw()
		end
	end)
	row:SetScript("OnDoubleClick", function(self, button)
		-- a right double-click is the menu, not a whisper
		if button == "LeftButton" and self.entry and not self.entry.hasSelf then ns.Whisper(self.entry.name) end
	end)
	row:SetScript("OnEnter", function(self) if self.entry then EntryTooltip(self, self.entry) end end)
	row:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return row
end

local function ClearEntry(row)
	for _, p in ipairs(row.entryParts) do p:Hide() end
	for k = 1, 5 do row.roleIcons[k]:Hide(); row.slots[k]:Hide() end
end

local function DrawHead(row, item)
	ClearEntry(row)
	row.entry, row.head = nil, item.head
	row.stripe:Hide()
	row.bar:Show(); row.toggle:Show(); row.headText:Show(); row.sel:Hide()
	local closed = ns.db.collapsed[item.head]
	row.toggle:SetTexture(closed and "Interface\\Buttons\\UI-PlusButton-Up" or "Interface\\Buttons\\UI-MinusButton-Up")
	row.headText:SetText(item.label)
	row.badge.text:SetText(item.count)
	row.badge:SetWidth(math.max(20, (row.badge.text:GetStringWidth() or 8) + 10))
	row.badge:Show()
	-- the bar and badge take the theme's inset edge colour
	local e = ns.Theme().insetEdge
	row.bar:SetGradient("HORIZONTAL", CreateColor(e[1], e[2], e[3], 0.75), CreateColor(e[1], e[2], e[3], 0))
	row.badge.box:Color({ e[1] * 0.35, e[2] * 0.35, e[3] * 0.35, 1 }, { math.min(1, e[1] * 2), math.min(1, e[2] * 2), math.min(1, e[3] * 2), 1 })
	row.edge:Hide(); row.selEdge:Hide()
end

-- group members for the Group column: leader first, then tank, healer, damage
local function SlotOrder(members)
	local list = {}
	for _, m in ipairs(members) do list[#list + 1] = m end
	table.sort(list, function(a, b)
		if a.isLeader ~= b.isLeader then return a.isLeader end
		return (ns.ROLE_RANK[a.role] or 4) < (ns.ROLE_RANK[b.role] or 4)
	end)
	return list
end

local function DrawEntry(row, e, index)
	row.bar:Hide(); row.toggle:Hide(); row.headText:Hide(); row.badge:Hide()
	row.edge:Show()
	if e.delisted then row.edge:SetColorTexture(0.35, 0.35, 0.35, 1) else
		local cr, cg, cb = ns.ClassRGB(e.class)
		row.edge:SetColorTexture(cr, cg, cb, 0.9)
	end
	row.selEdge:SetShown(e.id == selectedID)
	row.head, row.entry = nil, e
	row.stripe:SetShown(index % 2 == 0)
	row.sel:SetShown(e.id == selectedID)
	local dim = e.delisted

	-- name, with a crown for groups and little marks; small buttons on the right
	local armory = ns.Export.CanLookup()
	local hide = not e.hasSelf
	local nameW = COL.name.cw - ((armory or hide) and 40 or 0)
	row.name:ClearAllPoints()
	if e.isSolo then
		row.crown:Hide()
		row.name:SetPoint("LEFT", COL.name.x, 7)
	else
		row.crown:Show()
		row.name:SetPoint("LEFT", row.crown, "RIGHT", 2, 0)
		nameW = nameW - 14
	end
	row.name:SetWidth(nameW)
	local marks = ""
	if e.numFriends > 0 then marks = marks .. " |TInterface\\FriendsFrame\\UI-Toast-FriendOnlineIcon:14:14|t" end
	if e.numGuild > 0 then marks = marks .. " |TInterface\\GossipFrame\\TabardGossipIcon:13:13|t" end
	marks = marks .. ns.ContactMark(e.name)
	row.name:SetText(e.name .. (e.hasSelf and (" " .. ns.Color(L["(you)"], 0.4, 1, 0.4)) or "") .. marks)
	if dim then row.name:SetTextColor(0.4, 0.4, 0.4) else row.name:SetTextColor(ns.ClassRGB(e.class)) end
	row.name:Show()
	-- buttons sit at the right end of the name column, each in its own slot
	-- so they line up from row to row
	local right = COL.name.x + COL.name.cw - 6
	row.armory:ClearAllPoints()
	row.armory:SetPoint("RIGHT", row, "LEFT", right - 16, 0)
	row.armory:SetShown(armory)
	row.hide:ClearAllPoints()
	row.hide:SetPoint("RIGHT", row, "LEFT", right, 0)
	row.hide:SetShown(hide)

	local lvl = e.level or e.avgLevel
	row.level:SetText(lvl and tostring(lvl) or "")
	row.level:Show()

	UI.ClassIcon(row.classIcon, e.class)
	row.classIcon:SetDesaturated(dim)
	row.className:SetText(ns.ClassName(e.class))
	row.className:Show()

	-- roles: a player's roles, or one icon per group member
	local n = 0
	for _, role in ipairs(ns.ROLES) do
		local times = e.isSolo and (e.roles[role] and 1 or 0) or (e.counts and e.counts[role] or 0)
		for _ = 1, times do
			if n < 5 then
				n = n + 1
				UI.RoleIcon(row.roleIcons[n], role)
				row.roleIcons[n]:SetDesaturated(dim)
			end
		end
	end
	for k = n + 1, 5 do row.roleIcons[k]:Hide() end

	row.activity:SetText(e.activityText)
	local r, g, b = Act.RGB(e.mainActivity)
	if dim then r, g, b = 0.4, 0.4, 0.4 elseif not r then r, g, b = 0.55, 0.75, 1 end
	row.activity:SetTextColor(r, g, b)
	row.activity:Show()

	-- zone, led by how many zones away from the dungeon it is
	local zone = e.area or ""
	local d = ns.Nearby.Distance(e, not e.isSolo)   -- a group: its farthest member
	local tag = ns.Nearby.Tag(d)
	if tag and not dim then
		zone = ns.Color(tag, ns.Nearby.RGB(d)) .. " " .. zone
	elseif tag then
		zone = tag .. " " .. zone
	end
	row.zone:SetText(zone)
	if dim then row.zone:SetTextColor(0.4, 0.4, 0.4) else row.zone:SetTextColor(0.6, 0.6, 0.6) end
	row.zone:Show()

	for k = 1, 5 do row.slots[k]:Hide() end
	row.groupText:Hide()
	if e.isSolo then
		row.groupText:SetText(ns.Color(L["solo"], 0.47, 0.47, 0.47))
		row.groupText:Show()
	elseif e.maxPlayers <= 5 then
		local k = 0
		for _, m in ipairs(SlotOrder(e.members)) do
			if k >= 5 then break end
			k = k + 1
			UI.ClassIcon(row.slots[k], m.class)
			row.slots[k]:SetDesaturated(dim)
		end
		for s = k + 1, math.min(5, e.maxPlayers) do UI.EmptySlot(row.slots[s]) end
	else
		row.groupText:SetText(string.format("%d/%d", e.numMembers, e.maxPlayers))
		row.groupText:Show()
	end

	row.style:SetText(ns.StyleName(e.playstyle))
	if dim then row.style:SetTextColor(0.4, 0.4, 0.4) else row.style:SetTextColor(0.3, 1, 0.3) end
	row.style:Show()

	-- the description, on one line (the tooltip has all of it)
	row.note:SetText((e.comment:gsub("[\r\n]+", " ")))
	if dim then row.note:SetTextColor(0.4, 0.4, 0.4) else row.note:SetTextColor(0.85, 0.78, 0.55) end
	row.note:Show()
end

-- draw the visible rows from `shown`
function Finder.Draw()
	if not f then return end
	local maxScroll = math.max(0, #shown - visible)
	scroll = math.min(scroll, maxScroll)
	f.scrollBar:SetMinMaxValues(0, maxScroll)
	f.scrollBar:SetShown(maxScroll > 0)
	f.scrollBar:SetValue(scroll)
	for i = 1, visible do
		local row, item = rows[i], shown[scroll + i]
		if not item then
			row.entry, row.head = nil, nil
			row:Hide()
		else
			if item.head then DrawHead(row, item) else DrawEntry(row, item.entry, scroll + i) end
			row:Show()
		end
	end
	Finder.UpdateButtons()
end

local function UpdateHeaders()
	for _, h in ipairs(f.headers) do
		if h.key == ns.db.sortKey then h:ShowSort(ns.db.sortAsc and true or false) else h:ShowSort(nil) end
	end
end

-- rebuild `shown` from the results and draw it
function Finder.Refresh()
	if not (f and f:IsShown()) then return end
	local groups, players, filtered = Res.View()
	wipe(shown)

	local sections = {
		{ head = "groups", label = L["Groups"], list = groups },
		{ head = "players", label = L["Players"], list = players },
	}
	-- a group looking to fill wants players first
	if ns.InGroup() then sections[1], sections[2] = sections[2], sections[1] end

	-- your own listing goes above both sections
	for _, sec in ipairs(sections) do
		for i = #sec.list, 1, -1 do
			if sec.list[i].hasSelf then shown[#shown + 1] = { entry = table.remove(sec.list, i) } end
		end
	end
	for _, sec in ipairs(sections) do
		if #sec.list > 0 then
			shown[#shown + 1] = { head = sec.head, label = sec.label, count = #sec.list }
			if not ns.db.collapsed[sec.head] then
				for _, e in ipairs(sec.list) do shown[#shown + 1] = { entry = e } end
			end
		end
	end

	local msg
	if Res.busy then
		msg = L["Searching..."]
	elseif Res.failed then
		msg = ns.Color(L["Search failed. Wait a moment and try again."], 1, 0.33, 0.33)
	elseif #Res.list == 0 then
		msg = Res.sentAt and L["No listings found."] or L["Pick a category and press Search."]
	elseif filtered > 0 then
		msg = L["Your filters hide every listing."]
	else
		msg = L["No listings found."]
	end
	f.empty:SetText(msg)
	f.empty:SetShown(#shown == 0)

	local count = string.format(L["%d groups, %d players"], #groups, #players)
	if filtered > 0 then count = count .. "  " .. ns.Color(string.format(L["(%d filtered)"], filtered), 0.53, 0.53, 0.53) end
	f.count:SetText(count)
	Finder.UpdateHidden()
	UpdateHeaders()
	Finder.Draw()
end

-------------------------------------------------------------------------------
-- Search bar
-------------------------------------------------------------------------------
local function ActivityValue()
	local picked = Act.Picked()
	if #picked == 0 then return L["All activities"] end
	if #picked == 1 then return Act.Short(picked[1]) end
	return string.format(L["%d activities selected"], #picked)
end

function Finder.UpdateSearchBar()
	if not f then return end
	f.catDD:SetValue(ns.db.category and Act.CategoryName(ns.db.category) or L["Category"])
	f.actDD:SetValue(ActivityValue())
end

local function Changed()
	Finder.UpdateSearchBar()
	-- the picked activities filter and label the rows we have at once
	for _, e in ipairs(Res.list) do Res.Label(e) end
	Finder.Refresh()
	Res.AutoSearch()
end
Finder.SearchChanged = Changed   -- the settings window's language choice

local function CategoryMenu(m)
	for _, c in ipairs(Act.Categories()) do
		m:Radio(c.name, function() return ns.db.category == c.id end, function()
			if ns.db.category ~= c.id then
				ns.db.category = c.id
				wipe(ns.db.activities)
			end
			Changed()
		end)
	end
end

local function ActivityMenu(m)
	m:MaxHeight(420)
	local cat = ns.db.category
	if not cat then
		m:Title(L["Pick a category first."])
		return
	end
	if C_LFGList.HasActiveEntryInfo() then
		m:Item(ns.Color(L["Your listing"], 0.2, 1, 0.2), function()
			if Res.FocusOn() then Res.Search() end
		end)
	end
	m:Item(ns.Gold(L["Clear (search all)"]), function()
		wipe(ns.db.activities)
		Changed()
	end)
	m:Check(L["Show all levels"], function() return ns.db.showAllLevels end, function()
		ns.db.showAllLevels = not ns.db.showAllLevels
		f.actDD:Reopen()   -- the list below depends on it
	end)
	m:Line()
	for _, id in ipairs(Act.ForCategory(cat)) do
		m:Check(Act.MenuLabel(id), function() return ns.db.activities[id] end, function()
			ns.db.activities[id] = not ns.db.activities[id] or nil
			Changed()
		end)
	end
end

local function BuildSearchBar()
	f.catDD = UI.Dropdown(page, 130, CategoryMenu)
	-- one framed header panel behind the search row and the filter rows
	local head = UI.Panel(page, "well")
	head:SetPoint("TOPLEFT", 16, -40)
	head:SetPoint("TOPRIGHT", -16, -40)
	head:SetHeight(96)
	head:SetFrameLevel(page:GetFrameLevel())
	local sep = head:CreateTexture(nil, "ARTWORK")
	sep:SetColorTexture(1, 0.82, 0.3, 0.15)
	sep:SetHeight(1); sep:SetPoint("TOPLEFT", 8, -34); sep:SetPoint("TOPRIGHT", -8, -34)
	f.headPanel = head
	f.catDD:SetPoint("TOPLEFT", 26, -47)
	f.actDD = UI.Dropdown(page, 180, ActivityMenu)
	f.actDD:SetPoint("LEFT", f.catDD, "RIGHT", 8, 0)
	f.searchBtn = UI.Button(page, L["Search"], 80, 24)
	f.searchBtn:SetPoint("LEFT", f.actDD, "RIGHT", 10, 0)
	f.searchBtn:SetScript("OnClick", function(self)
		Res.Search()
		self:Disable()
		C_Timer.After(2, function() self:Enable() end)
	end)

	f.status = UI.Text(page, "", "GameFontDisableSmall")
	f.status:SetPoint("LEFT", f.searchBtn, "RIGHT", 10, 0)
	f.status:SetWidth(96)
	f.status:SetJustifyH("LEFT"); f.status:SetWordWrap(false)
end

function Finder.Tick()
	if not f then return end
	if Res.busy then
		f.status:SetText(L["Searching..."])
	elseif Res.stale and not ns.db.autoSearch then
		-- with auto search on, the next key press updates; no need to say so
		f.status:SetText(ns.Color(L["Press Search to update"], 0.2, 1, 0.2))
	elseif Res.gotAt then
		f.status:SetText(string.format(L["Updated %s ago"], ns.Age(GetTime() - Res.gotAt)))
	else
		f.status:SetText("")
	end
	local locating = ns.Locate.Pending()
	if locating > 0 then
		f.status:SetText(f.status:GetText() .. "   " .. ns.Color(string.format(L["Location check: %d left (press any key)"], locating), 0.55, 0.75, 1))
	end
end

-------------------------------------------------------------------------------
-- Your listing
-------------------------------------------------------------------------------
function Finder.UpdateListing()
	if not f then return end
	local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
	if active then
		local ids, names = active.activityIDs or {}, {}
		for i, id in ipairs(ids) do
			if i > 3 then names[#names + 1] = "+" .. (#ids - 3); break end
			names[#names + 1] = Act.Short(id)
		end
		local text = ns.Color(L["Listed:"], 0.4, 1, 0.4) .. " " .. table.concat(names, ", ")
		local r = C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()
		if r and not ns.InGroup() then
			local roles = ns.RoleList({ TANK = r.tank, HEALER = r.healer, DAMAGER = r.dps })
			if roles ~= "" then text = text .. "  " .. ns.Color("(" .. roles .. ")", 0.67, 0.67, 0.67) end
		end
		f.listingText:SetText(text)
		f.listBtn:SetText(L["Edit Listing"])
		f.delistBtn:Show()
		f.delistBtn:SetEnabled(ns.IsLeader())
		f.eye:SetDesaturated(false)
	else
		f.listingText:SetText(ns.Color(L["You are not listed."], 0.67, 0.67, 0.67))
		f.listBtn:SetText(L["List Myself"])
		f.delistBtn:Hide()
		f.eye:SetDesaturated(true)
	end
end

local function BuildListingBar()
	-- your listing sits at the right end of the search row
	local bar = CreateFrame("Frame", nil, page)
	bar:SetPoint("LEFT", f.status, "RIGHT", 8, 0)
	bar:SetPoint("RIGHT", page, "TOPRIGHT", -22, -58)
	bar:SetHeight(26)
	f.listingBar = bar
	f.listingText = UI.Text(bar, "", "GameFontHighlight")
	f.listingText:SetJustifyH("RIGHT"); f.listingText:SetWordWrap(false)

	f.delistBtn = UI.Button(bar, L["Delist"], 80, 22)
	f.delistBtn:SetPoint("RIGHT", -6, 0)
	f.delistBtn:SetScript("OnClick", function()
		ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON", 856)
		if C_LFGList.HasActiveEntryInfo() then
			Finder.delisting = true   -- the sound plays once the game confirms
			C_LFGList.RemoveListing()
		end
	end)
	f.listBtn = UI.Button(bar, L["List Myself"], 110, 22)
	f.listBtn:SetPoint("RIGHT", f.delistBtn, "LEFT", -4, 0)
	f.listBtn:SetScript("OnClick", function() ns.Editor.Toggle() end)
	f.listingText:SetPoint("RIGHT", f.listBtn, "LEFT", -10, 0)
	f.listingText:SetPoint("LEFT", 0, 0)
end

-------------------------------------------------------------------------------
-- Filter bar
-------------------------------------------------------------------------------
local function CountText(set, none, one, many)
	local n, last = 0, nil
	for k, on in pairs(set) do if on then n = n + 1; last = k end end
	if n == 0 then return none end
	if n == 1 then return one(last) end
	return string.format(many, n)
end

function Finder.UpdateFilters()
	if not f then return end
	local fl = ns.db.filters
	f.groupsCheck:SetChecked(fl.groups)
	f.playersCheck:SetChecked(fl.players)
	for _, b in ipairs(f.roleButtons) do
		local on = fl[b.set][b.role] and true or false
		b.icon:SetDesaturated(not on)
		b.icon:SetAlpha(on and 1 or 0.5)
		b.glow:SetShown(on)
	end
	for _, b in ipairs(f.classButtons) do
		local on, no = fl.classes[b.class], fl.noClasses[b.class]
		b.icon:SetDesaturated(not on)
		b.icon:SetAlpha((on or no) and 1 or 0.45)
		b.glow:SetShown(on and true or false)
		b.no:SetShown(no and true or false)
	end
	f.styleDD:SetValue(CountText(fl.styles, L["Any style"], ns.StyleName, L["%d styles"]))
	f.nearbyCheck:SetChecked(fl.nearby)
	f.minLvl:SetText(fl.minLevel and tostring(fl.minLevel) or "")
	f.maxLvl:SetText(fl.maxLevel and tostring(fl.maxLevel) or "")
	if f.findBox:GetText() ~= (fl.find or "") then f.findBox:SetText(fl.find or "") end
	f.resetBtn:SetEnabled(ns.FiltersActive())
	local words = #Res.HideWords()
	f.wordsBtn:SetText(words > 0 and string.format(L["Hide words (%d)"], words) or L["Hide words"])
end

local function FiltersChanged()
	Finder.UpdateFilters()
	Finder.Refresh()
end

local function LevelBox(bar, set)
	local eb = UI.Input(bar, 26, 18)
	eb:SetNumeric(true)
	eb:SetMaxLetters(2)
	eb:SetScript("OnTextChanged", function(self, user)
		if not user then return end
		local n = tonumber(self:GetText())
		set(n and n > 0 and n or false)
		f.resetBtn:SetEnabled(ns.FiltersActive())
		Finder.Refresh()
	end)
	return eb
end

local function BuildWordsPopup(btn)
	local pop = UI.Panel(page, "panel")
	pop:SetFrameStrata("DIALOG")
	pop:SetSize(380, 74)
	pop:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -4)
	pop:EnableMouse(true)
	pop:Hide()
	local text = UI.Text(pop, L["Hide listings that mention any of these words (separate with commas):"], "GameFontHighlightSmall")
	text:SetPoint("TOPLEFT", 10, -8)
	text:SetPoint("RIGHT", -10, 0)
	text:SetJustifyH("LEFT")
	local eb = UI.Input(pop, 300, 20, L["e.g. service, unwanted, wts"])
	eb:ClearAllPoints()
	eb:SetPoint("BOTTOMLEFT", 14, 10)
	eb:SetPoint("BOTTOMRIGHT", -10, 10)
	eb:SetMaxLetters(255)
	eb:SetScript("OnTextChanged", function(self, user)
		if not user then return end
		ns.db.hideWords = self:GetText() or ""
		FiltersChanged()
	end)
	eb:SetScript("OnEnterPressed", function(self) self:ClearFocus(); pop:Hide() end)
	eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); pop:Hide() end)
	pop.edit = eb
	return pop
end

-- a small square toggle button with an icon and a glow when on
local function ToggleButton(parent, size)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b.glow = b:CreateTexture(nil, "OVERLAY")
	b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	b.glow:SetBlendMode("ADD")
	b.glow:SetAllPoints()
	b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
	b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	return b
end

-- Two rows. Top: level, playstyle, nearby, hide words, Find and Reset.
-- Bottom: groups / players, classes, and the Has / Needs roles.
local function BuildFilterBar()
	local fl = ns.db.filters
	local bar = CreateFrame("Frame", nil, page)
	bar:SetPoint("TOPLEFT", 20, -77)
	bar:SetPoint("TOPRIGHT", -20, -77)
	bar:SetHeight(56)
	f.filterBar = bar
	local top = CreateFrame("Frame", nil, bar)
	top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(28)
	local low = CreateFrame("Frame", nil, bar)
	low:SetPoint("BOTTOMLEFT"); low:SetPoint("BOTTOMRIGHT"); low:SetHeight(28)

	-- top row
	local lvl = UI.Text(top, L["Lvl:"])
	lvl:SetPoint("LEFT", 10, 1)
	f.minLvl = LevelBox(top, function(v) fl.minLevel = v end)
	f.minLvl:SetPoint("LEFT", lvl, "RIGHT", 6, 0)
	local dash = UI.Text(top, "-", "GameFontHighlightSmall")
	dash:SetPoint("LEFT", f.minLvl, "RIGHT", 2, 0)
	f.maxLvl = LevelBox(top, function(v) fl.maxLevel = v end)
	f.maxLvl:SetPoint("LEFT", dash, "RIGHT", 6, 0)

	f.styleDD = UI.Dropdown(top, 110, function(m)
		m:Item(ns.Gold(L["Any style"]), function() wipe(fl.styles); FiltersChanged() end)
		m:Line()
		for _, v in ipairs(ns.STYLES) do
			m:Check(ns.StyleName(v), function() return fl.styles[v] end, function()
				fl.styles[v] = not fl.styles[v] or nil
				FiltersChanged()
			end)
		end
	end)
	f.styleDD:SetPoint("LEFT", f.maxLvl, "RIGHT", 24, 0)

	f.nearbyCheck = UI.Check(top, L["Nearby"], function(v) fl.nearby = v; FiltersChanged() end)
	f.nearbyCheck:SetPoint("LEFT", f.styleDD, "RIGHT", 16, 0)
	UI.Tip(f.nearbyCheck, L["Nearby"], L["Only players and groups that are in the dungeon's zone, or one zone away from it (0 or 1 in the Zone column)."])

	f.wordsBtn = UI.Button(top, L["Hide words"], 80, 22)
	f.wordsBtn:SetPoint("LEFT", f.nearbyCheck.label, "RIGHT", 16, -1)
	f.wordsPop = BuildWordsPopup(f.wordsBtn)
	f.wordsBtn:SetScript("OnClick", function()
		local pop = f.wordsPop
		if pop:IsShown() then pop:Hide(); return end
		pop.edit:SetText(ns.db.hideWords or "")
		pop:Show()
		pop.edit:SetFocus()
	end)
	UI.Tip(f.wordsBtn, L["Hide words"], L["Hides players and groups whose description mentions one of your words, like \"service\". Kept until you remove the words."])

	f.resetBtn = UI.Button(top, L["Reset"], 60, 22)
	f.resetBtn:SetPoint("RIGHT", top, "RIGHT", -6, 0)
	f.resetBtn:SetMotionScriptsWhileDisabled(true)
	f.resetBtn:SetScript("OnClick", function()
		ns.ResetFilters()
		f.findBox:ClearFocus()
		FiltersChanged()
	end)
	UI.Tip(f.resetBtn, L["Reset filters"], L["Clears Has, Needs, classes, level, playstyle, Nearby and Find, and shows groups and players again."])

	f.findBox = UI.Input(top, 180, 18, L["Find..."])
	f.findBox:SetPoint("RIGHT", f.resetBtn, "LEFT", -10, 0)
	f.findBox:SetScript("OnTextChanged", function(self, user)
		if not user then return end
		fl.find = self:GetText() or ""
		f.resetBtn:SetEnabled(ns.FiltersActive())
		Finder.Refresh()
	end)

	-- bottom row
	f.groupsCheck = UI.Check(low, L["Groups"], function(v) fl.groups = v; FiltersChanged() end)
	f.groupsCheck:SetPoint("LEFT", 8, 0)
	f.playersCheck = UI.Check(low, L["Players"], function(v) fl.players = v; FiltersChanged() end)
	f.playersCheck:SetPoint("LEFT", f.groupsCheck.label, "RIGHT", 12, -1)

	-- classes: click to show only that class, again to hide it, again for neither
	local classLabel = UI.Text(low, L["Class:"])
	classLabel:SetPoint("LEFT", f.playersCheck.label, "RIGHT", 20, 0)
	f.classButtons = {}
	local prev = classLabel
	for _, class in ipairs(ns.CLASSES) do
		local b = ToggleButton(low, 20)
		b:SetPoint("LEFT", prev, "RIGHT", prev == classLabel and 6 or 3, 0)
		UI.ClassIcon(b.icon, class)
		b.no = b:CreateTexture(nil, "OVERLAY", nil, 1)
		b.no:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
		b.no:SetSize(14, 14)
		b.no:SetPoint("BOTTOMRIGHT", 3, -3)
		b.class = class
		b:SetScript("OnClick", function(_, button)
			if button == "RightButton" then
				fl.classes[class], fl.noClasses[class] = nil, nil
			elseif fl.classes[class] then
				fl.classes[class], fl.noClasses[class] = nil, true
			elseif fl.noClasses[class] then
				fl.noClasses[class] = nil
			else
				fl.classes[class] = true
			end
			FiltersChanged()
		end)
		UI.Tip(b, function() return ns.ClassText(class) end,
			L["Click: show only this class. Again: hide this class. Again: off. Right-click: off.\nA group counts when any member has the class."])
		f.classButtons[#f.classButtons + 1] = b
		prev = b
	end

	-- "Has:" and "Needs:", each with a toggle per role
	f.roleButtons = {}
	local function RoleToggles(anchor, label, set, tip)
		local text = UI.Text(low, label)
		text:SetPoint("LEFT", anchor, "RIGHT", 20, 0)
		local last = text
		for _, role in ipairs(ns.ROLES) do
			local b = ToggleButton(low, 22)
			b:SetPoint("LEFT", last, "RIGHT", last == text and 4 or 2, 0)
			UI.RoleIcon(b.icon, role)
			b.set, b.role = set, role
			b:SetScript("OnClick", function()
				fl[set][role] = not fl[set][role] or nil
				FiltersChanged()
			end)
			UI.Tip(b, label .. " " .. ns.ROLE_NAME[role], tip)
			f.roleButtons[#f.roleButtons + 1] = b
			last = b
		end
		return last
	end
	prev = RoleToggles(prev, L["Has:"], "has",
		L["Groups that already have this role, and players who can play it.\nPick more than one: groups must have them all."])
	RoleToggles(prev, L["Needs:"], "needs",
		L["Groups that still need this role. Players are not affected."])
end

-------------------------------------------------------------------------------
-- List
-------------------------------------------------------------------------------
local function BuildList()
	local list = UI.Panel(page, "inset")
	list:SetPoint("TOPLEFT", 16, -LIST_TOP)
	list:SetPoint("BOTTOMRIGHT", -16, LIST_BOTTOM)
	f.list = list

	f.headers = {}
	for i, c in ipairs(COLUMNS) do
		local h = UI.Header(page, c.label, not c.nosort and function()
			local first = Res.FIRST_ASC[c.key] or false
			if ns.db.sortKey == c.key and (ns.db.sortAsc and true or false) == first then
				ns.db.sortAsc = not first
			elseif ns.db.sortKey == c.key then
				-- a third click: back to the default order, longest listed first
				ns.db.sortKey, ns.db.sortAsc = "age", false
			else
				ns.db.sortKey = c.key
				ns.db.sortAsc = Res.FIRST_ASC[c.key] or false
			end
			Finder.Refresh()
		end)
		h.key = c.key
		f.headers[i] = h
	end

	f.empty = UI.Text(list, "", "GameFontDisable")
	f.empty:SetPoint("CENTER")

	f.scrollBar = UI.ScrollBar(list, function(v)
		if v ~= scroll then scroll = v; Finder.Draw() end
	end)
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		scroll = math.max(0, math.min(math.max(0, #shown - visible), scroll - delta * 3))
		Finder.Draw()
	end)
end

-------------------------------------------------------------------------------
-- Bottom buttons
-------------------------------------------------------------------------------
function Finder.UpdateButtons()
	if not f then return end
	local e = Finder.Selected()
	local other = e ~= nil and not e.hasSelf
	f.whisperBtn:SetEnabled(other)
	f.savedBtn:SetEnabled(other and ns.SavedMessage() ~= "")
	f.inviteBtn:SetEnabled(ns.CanInvite(e))
	f.inviteBtn:SetText(ns.InviteLabel())
	f.hideBtn:SetEnabled(other)
	f.hideForeverBtn:SetEnabled(other)
end

function Finder.UpdateHidden()
	local n = #ns.HiddenList()
	f.hiddenBtn:SetText(string.format(L["Hidden (%d)"], n))
	f.hiddenBtn:SetEnabled(n > 0)
end

local function HiddenMenu(owner)
	ns.Menu.Open(owner, function(m)
		local names = ns.HiddenList()
		m:Title(L["Click a name to show it again"])
		for _, name in ipairs(names) do
			local left = ns.HiddenLeft(name)
			local label = name
			if type(left) == "number" then label = name .. "  " .. ns.Grey(string.format(L["(%s left)"], ns.Age(left))) end
			m:Item(label, function() ns.Unhide(name) end)
		end
		if #names > 1 then
			m:Line()
			m:Item(ns.Gold(L["Show everyone"]), ns.UnhideAll)
		end
	end)
end

local function BuildBottom()
	f.whisperBtn = UI.Button(page, L["Whisper"], 70, 24)
	f.whisperBtn:SetPoint("BOTTOMLEFT", 18, 16)
	f.whisperBtn:SetScript("OnClick", function()
		local e = Finder.Selected()
		if e then ns.Whisper(e.name) end
	end)

	f.savedBtn = UI.Button(page, L["Saved msg"], 76, 24)
	f.savedBtn:SetPoint("LEFT", f.whisperBtn, "RIGHT", 4, 0)
	f.savedBtn:SetMotionScriptsWhileDisabled(true)
	f.savedBtn:SetScript("OnClick", function()
		local e = Finder.Selected()
		if e and ns.SendSavedMessage(e.name) then
			ns.Print(string.format(L["Whispered %s: %s"], e.name, ns.SavedMessage()))
		end
	end)
	UI.Tip(f.savedBtn, L["Send Saved Message"], function()
		local text = ns.SavedMessage()
		if text == "" then return L["Write your saved message in Settings (the gear at the top) first."] end
		return '"' .. text .. '"'
	end)

	f.inviteBtn = UI.Button(page, L["Invite"], 60, 24)
	f.inviteBtn:SetPoint("LEFT", f.savedBtn, "RIGHT", 4, 0)
	f.inviteBtn:SetScript("OnClick", function()
		local e = Finder.Selected()
		if ns.CanInvite(e) then ns.InviteName(e.name) end
	end)
	UI.Tip(f.inviteBtn, function() return ns.InviteAsks() and L["Suggest Invite"] or nil end,
		L["You're not the group leader, so this asks your leader to invite the player."])

	local function HideSelected(seconds)
		local e = Finder.Selected()
		if e then
			selectedID = nil
			ns.Hide(e.name, seconds)
		end
	end
	f.hideBtn = UI.Button(page, L["Hide 1h"], 60, 24)
	f.hideBtn:SetPoint("LEFT", f.inviteBtn, "RIGHT", 4, 0)
	f.hideBtn:SetScript("OnClick", function() HideSelected(ns.HIDE_HOUR) end)
	UI.Tip(f.hideBtn, L["Hide 1h"], L["Hides the selected player for an hour."])

	f.hideForeverBtn = UI.Button(page, L["Hide ~"], 56, 24)
	f.hideForeverBtn:SetPoint("LEFT", f.hideBtn, "RIGHT", 4, 0)
	f.hideForeverBtn:SetScript("OnClick", function() HideSelected(nil) end)
	UI.Tip(f.hideForeverBtn, L["Hide ~"], L["Hides the selected player for good, until you bring them back with the Hidden button."])

	f.hiddenBtn = UI.Button(page, string.format(L["Hidden (%d)"], 0), 70, 24)
	f.hiddenBtn:SetPoint("LEFT", f.hideForeverBtn, "RIGHT", 4, 0)
	f.hiddenBtn:SetScript("OnClick", function(self) HiddenMenu(self) end)
	UI.Tip(f.hiddenBtn, L["Players you hid"], L["Click to see them and bring someone back."])

	f.count = UI.Text(page, "", "GameFontHighlightSmall")
	f.count:SetPoint("LEFT", f.hiddenBtn, "RIGHT", 12, 0)
	f.count:SetPoint("RIGHT", f.blizzBtn, "LEFT", -8, 0)
	f.count:SetJustifyH("LEFT")
	f.count:SetWordWrap(false)
end

-------------------------------------------------------------------------------
-- Build and size
-------------------------------------------------------------------------------
function Finder.Build(window, tabPage)
	f, page = window, tabPage
	BuildSearchBar()
	BuildListingBar()
	BuildFilterBar()
	BuildList()
	BuildBottom()
end

function Finder.Resize(w, h)
	if not f then return end
	PlaceColumns(w - ns.Win.W)
	for i, c in ipairs(COLUMNS) do
		local hb = f.headers[i]
		hb:SetSize(c.cw + 2, 22)
		hb:ClearAllPoints()
		hb:SetPoint("BOTTOMLEFT", f.list, "TOPLEFT", c.x, -2)
	end
	local want = math.max(1, math.floor((h - LIST_TOP - LIST_BOTTOM - 8) / ROW_H))
	for i = #rows + 1, want do rows[i] = NewRow(i) end
	for i, row in ipairs(rows) do
		PlaceRow(row)
		if i > want then
			row.entry, row.head = nil, nil
			row:Hide()
		end
	end
	visible = want
	Finder.Draw()
end

-- everything on this tab, from the saved state
function Finder.Update()
	if not f then return end
	Finder.UpdateSearchBar()
	Finder.UpdateFilters()
	Finder.UpdateListing()
	Finder.Refresh()
	Finder.Tick()
end

ns.Listen("RESULTS", function()
	Finder.Refresh()
	Finder.Tick()
end)
ns.Listen("SEARCHING", function()
	selectedID, scroll = nil, 0
	Finder.Refresh()
	Finder.Tick()
end)
ns.Listen("LISTING", function()
	Finder.UpdateListing()
	Finder.Refresh()
end)
ns.Listen("ACTIVITIES", Finder.UpdateSearchBar)
ns.Listen("MESSAGE", Finder.UpdateButtons)
ns.Listen("THEME", Finder.Refresh)

-- your own listing changed (and the game's delist sound, once confirmed)
local function ListingChanged(event)
	if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" and Finder.delisting and not C_LFGList.HasActiveEntryInfo() then
		Finder.delisting = false
		ns.Sound("LFG_DENIED")
	end
	ns.Emit("LISTING")
end
ns.OnEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE", function() ListingChanged("LFG_LIST_ACTIVE_ENTRY_UPDATE") end)
ns.OnEvent("LFG_LIST_ROLE_UPDATE", function() ListingChanged("LFG_LIST_ROLE_UPDATE") end)
ns.OnEvent("PARTY_LEADER_CHANGED", function() if f and f:IsShown() then Finder.UpdateButtons() end end)
