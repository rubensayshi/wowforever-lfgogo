local _, ns = ...
local L = ns.L
local UI, Act = ns.UI, ns.Act

-- "List Myself" / "Edit Listing": a solid page over the result list where
-- you pick activities, roles, playstyle and voice, and write your saved message.

local Editor = {}
ns.Editor = Editor

local ROW_H = 20
local RIGHT = 420            -- x of the right-hand column

local page                   -- the editor frame
local draft = { category = nil, activities = {}, roles = {}, style = nil, npf = false, voice = nil }
local actRows, actIDs, actScroll = {}, {}, 0

-------------------------------------------------------------------------------
-- Voice chat
-------------------------------------------------------------------------------
local VOICE = Enum and Enum.LFGEntryVoiceMode

local function VoiceModes()
	if not VOICE then return {} end
	local out = {}
	for _, m in ipairs({ VOICE.None, VOICE.Discord, VOICE.Legacy, VOICE.Custom }) do
		local discordOk = C_Discord and C_Discord.IsVoiceEnabled and C_Discord.IsVoiceEnabled()
		if m ~= VOICE.Discord or discordOk then out[#out + 1] = m end
	end
	return out
end

local function VoiceName(m)
	if not VOICE then return "" end
	if m == VOICE.Discord then return VOICE_CHAT_MODE_DISCORD or "Discord" end
	if m == VOICE.Legacy then return VOICE_CHAT_MODE_LEGACY or L["In-game voice"] end
	if m == VOICE.Custom then return VOICE_CHAT_MODE_CUSTOM or L["Other"] end
	return VOICE_CHAT_MODE_NONE or NONE or L["None"]
end

-- the voice mode that matches the channel you are in right now
local function CurrentVoice()
	if not VOICE then return nil end
	if C_VoiceChat and C_VoiceChat.GetActiveChannelID and C_VoiceChat.GetActiveChannelID() then
		local discord = Enum.VoiceProviderID and C_VoiceChat.GetActiveVoiceProviderID
			and C_VoiceChat.GetActiveVoiceProviderID() == Enum.VoiceProviderID.Discord
		return discord and VOICE.Discord or VOICE.Legacy
	end
	return VOICE.None
end

-------------------------------------------------------------------------------
-- Activity list
-------------------------------------------------------------------------------
local function VisibleRows()
	local h = page and page.actBox:GetHeight()
	if not h or h <= 0 then return math.min(10, #actRows) end
	return math.max(1, math.min(#actRows, math.floor((h - 8) / ROW_H)))
end

local function DrawActivities()
	local n = VisibleRows()
	local maxScroll = math.max(0, #actIDs - n)
	actScroll = math.min(actScroll, maxScroll)
	for i, row in ipairs(actRows) do
		local id = i <= n and actIDs[actScroll + i]
		row.id = id or nil
		if id then
			row.label:SetText(Act.MenuLabel(id))
			row:SetChecked(draft.activities[id] and true or false)
			row:Show()
		else
			row:Hide()
		end
	end
	page.more:SetShown(maxScroll > 0)
end

local function LoadActivities()
	actIDs = Act.ForCategory(draft.category)
	actScroll = 0
	DrawActivities()
end

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------
local function Update()
	local listed = C_LFGList.HasActiveEntryInfo()
	page.title:SetText(listed and L["Edit Your Listing"] or L["List Yourself"])
	page.submit:SetText(listed and L["Update"] or L["List Me"])
	page.submit:SetEnabled(ns.IsLeader())
	page.catDD:SetValue(draft.category and Act.CategoryName(draft.category) or L["Category"])

	local inGroup = ns.InGroup()
	for role, c in pairs(page.roleChecks) do
		c:SetChecked(draft.roles[role] and true or false)
		c:SetShown(not inGroup)
	end
	page.roleCheckBtn:SetShown(inGroup)
	if inGroup then page.roleCheckBtn:SetEnabled(ns.IsLeaderOrAssist()) end

	-- the playstyle can only be picked for a new listing
	for _, c in ipairs(page.styleChecks) do
		c:SetChecked(draft.style == c.value)
		c:SetEnabled(not listed)
		c.label:SetFontObject(listed and "GameFontDisableSmall" or "GameFontHighlightSmall")
	end
	page.styleNote:SetShown(listed)
	page.npf:SetChecked(draft.npf)
	if page.voiceDD then page.voiceDD:SetValue(VoiceName(draft.voice)) end

	local n = ns.CountSet(draft.activities)
	page.count:SetText(n == 0 and ns.Color(L["No activity selected"], 1, 0.4, 0.4) or string.format(L["%d selected"], n))
end

-- start from your listing, or from what you are searching for
local function Load()
	wipe(draft.activities)
	draft.category = ns.db.category
	draft.style = ns.STYLES[2]
	draft.npf = false
	draft.voice = CurrentVoice()
	local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
	if active then
		for _, id in ipairs(active.activityIDs or {}) do
			draft.activities[id] = true
			local i = Act.Info(id)
			if i and i.categoryID then draft.category = i.categoryID end
		end
		draft.style = active.generalPlaystyle or draft.style
		draft.npf = active.newPlayerFriendly and true or false
		if active.voiceMode ~= nil then draft.voice = active.voiceMode end
	else
		for id, on in pairs(ns.db.activities) do
			if on then draft.activities[id] = true end
		end
	end
	local r = (C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()) or {}
	draft.roles = { TANK = r.tank and true or false, HEALER = r.healer and true or false, DAMAGER = r.dps and true or false }
end

local function Submit()
	if not ns.IsLeader() then
		ns.Print(L["Only the group leader can change the listing."])
		return
	end
	local ids = {}
	for id, on in pairs(draft.activities) do if on then ids[#ids + 1] = id end end
	table.sort(ids)
	if #ids == 0 then
		ns.Print(L["Pick at least one activity."])
		return
	end
	local r = draft.roles
	if not ns.InGroup() and not (r.TANK or r.HEALER or r.DAMAGER) then
		ns.Print(L["Pick at least one role."])
		return
	end
	if C_LFGListRoles and C_LFGListRoles.SetRoles then
		C_LFGListRoles.SetRoles({ tank = r.TANK and true or false, healer = r.HEALER and true or false, dps = r.DAMAGER and true or false })
	end
	ns.SetSavedMessage(page.message:GetText())
	if C_LFGList.HasActiveEntryInfo() then
		C_LFGList.UpdateListing({ activityIDs = ids, newPlayerFriendly = draft.npf, voiceMode = draft.voice })
	else
		C_LFGList.CreateListing({ activityIDs = ids, newPlayerFriendly = draft.npf, generalPlaystyle = draft.style, voiceMode = draft.voice })
	end
	page:Hide()
	-- this click was spent on the listing: the search itself needs another
	if ns.Res.FocusOn(ids) then ns.Res.stale = true end
end

-------------------------------------------------------------------------------
-- Description: the game only takes it from Blizzard's own box, which addons
-- can't type into. While the editor is open we borrow that box and show it
-- in our page, and give it back when the editor closes.
-------------------------------------------------------------------------------
local borrowed, placing, hooked

local function DescriptionBox()
	if not LFGListingComment and C_AddOns and C_AddOns.LoadAddOn then
		pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
	end
	return LFGListingComment
end

local function PlaceBox()
	local box = LFGListingComment
	if not (box and borrowed and page) or placing then return end
	placing = true
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", page.descWell, "TOPLEFT", 6, -6)
	box:SetPoint("BOTTOMRIGHT", page.descWell, "BOTTOMRIGHT", -6, 6)
	if box.EditBox then box.EditBox:SetWidth(math.max(150, (page:GetWidth() or 868) - RIGHT - 34) - 18) end
	placing = false
end

local function Borrow()
	local box = DescriptionBox()
	if not box then page.descTitle:Hide(); page.descWell:Hide(); return end
	if not hooked and hooksecurefunc then
		-- Blizzard re-anchors the box on some events; put it back each time
		hooked = true
		local again = function() if borrowed and not placing then PlaceBox() end end
		hooksecurefunc(box, "SetPoint", again)
		hooksecurefunc(box, "SetHeight", again)
		hooksecurefunc(box, "SetSize", again)
	end
	if not borrowed then
		local w, h = box:GetSize()
		borrowed = { parent = box:GetParent(), points = {}, w = w, h = h,
			strata = box:GetFrameStrata(), level = box:GetFrameLevel() }
		for i = 1, (box:GetNumPoints() or 0) do borrowed.points[i] = { box:GetPoint(i) } end
	end
	box:SetParent(page)
	PlaceBox()
	box:SetFrameLevel(page:GetFrameLevel() + 5)
	box:Show()
	page.descTitle:Show()
	page.descWell:Show()
end

local function GiveBack()
	local box, b = LFGListingComment, borrowed
	if not (box and b) then return end
	if box.EditBox and box.EditBox.ClearFocus then box.EditBox:ClearFocus() end
	borrowed = nil
	box:SetParent(b.parent)
	box:ClearAllPoints()
	for _, p in ipairs(b.points) do box:SetPoint(unpack(p)) end
	box:SetSize(b.w, b.h)
	if box.EditBox then box.EditBox:SetWidth(b.w - 18) end
	box:SetFrameStrata(b.strata)
	box:SetFrameLevel(b.level)
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function BuildLeft()
	page.catDD = UI.Dropdown(page, 170, function(m)
		for _, c in ipairs(Act.Categories()) do
			m:Radio(c.name, function() return draft.category == c.id end, function()
				if draft.category ~= c.id then
					draft.category = c.id
					wipe(draft.activities)
					LoadActivities()
				end
				Update()
			end)
		end
	end)
	page.catDD:SetPoint("TOPLEFT", 30, -40)

	page.allLevels = UI.Check(page, L["All levels"], function(v)
		ns.db.showAllLevels = v
		LoadActivities()
	end)
	page.allLevels:SetPoint("LEFT", page.catDD, "RIGHT", 24, 0)

	local box = UI.Panel(page, "well")
	box:SetPoint("TOPLEFT", 12, -72)
	box:SetPoint("BOTTOMLEFT", 12, 66)
	box:SetWidth(390)
	box:EnableMouseWheel(true)
	box:SetScript("OnMouseWheel", function(_, delta)
		actScroll = math.max(0, math.min(math.max(0, #actIDs - VisibleRows()), actScroll - delta * 3))
		DrawActivities()
	end)
	box:SetScript("OnSizeChanged", function() if page then DrawActivities() end end)
	page.actBox = box

	for i = 1, 20 do
		local c = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
		c:SetSize(22, 22)
		c:SetPoint("TOPLEFT", 6, -4 - (i - 1) * ROW_H)
		c.label = UI.Text(c, "", "GameFontHighlightSmall")
		c.label:SetPoint("LEFT", c, "RIGHT", 2, 1)
		c.label:SetWidth(340)
		c.label:SetJustifyH("LEFT")
		c.label:SetWordWrap(false)
		c:SetHitRectInsets(0, -340, 0, 0)
		c:SetScript("OnClick", function(self)
			if not self.id then return end
			draft.activities[self.id] = self:GetChecked() and true or nil
			Update()
		end)
		actRows[i] = c
	end
	page.more = UI.Text(box, L["scroll for more"], "GameFontDisableSmall")
	page.more:SetPoint("BOTTOMRIGHT", -8, 6)

	page.count = UI.Text(page, "", "GameFontHighlightSmall")
	page.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -6)

	-- the saved message (per character), whispered from the main window
	local label = UI.Text(page, L["Message Template"], "GameFontNormal")
	label:SetPoint("BOTTOMLEFT", 16, 18)
	local msg = UI.Input(page, 200, 22, string.format(L["e.g. %s"], '"' .. L["Hi level 44 balance druid"] .. '"'))
	msg:ClearAllPoints()
	msg:SetPoint("LEFT", label, "RIGHT", 12, 0)
	msg:SetPoint("RIGHT", box, "BOTTOMRIGHT", -2, 0)
	msg:SetMaxLetters(255)
	msg.placeholder:SetTextColor(0.38, 0.38, 0.38)
	msg:SetScript("OnTextChanged", function(self, user)
		if user then ns.SetSavedMessage(self:GetText()) end
	end)
	msg:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Message Template"])
		GameTooltip:AddLine(L["Saved for this character. Send Saved Message whispers it to the selected player or group leader."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	msg:SetScript("OnLeave", function() GameTooltip:Hide() end)
	page.message = msg
end

local function BuildRight()
	local roles = UI.Text(page, L["Your roles"], "GameFontNormal")
	roles:SetPoint("TOPLEFT", RIGHT, -72)
	page.roleChecks = {}
	for i, role in ipairs(ns.ROLES) do
		local c = UI.Check(page, ns.ROLE_NAME[role], function(v) draft.roles[role] = v; Update() end)
		c:SetPoint("TOPLEFT", RIGHT + (i - 1) * 112, -90)
		local icon = c:CreateTexture(nil, "ARTWORK")
		icon:SetSize(18, 18)
		icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
		UI.RoleIcon(icon, role)
		c.label:ClearAllPoints()
		c.label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
		c:SetHitRectInsets(0, -90, 0, 0)
		page.roleChecks[role] = c
	end
	-- in a group the leader starts a role check instead
	page.roleCheckBtn = UI.Button(page, ROLE_POLL or L["Role Check"], 120, 22)
	page.roleCheckBtn:SetPoint("TOPLEFT", RIGHT, -88)
	page.roleCheckBtn:SetMotionScriptsWhileDisabled(true)
	page.roleCheckBtn:SetScript("OnClick", function() if InitiateRolePoll then InitiateRolePoll() end end)
	UI.Tip(page.roleCheckBtn, function(self)
		if self:IsEnabled() then return nil end
		return ERR_LFG_ROLE_CHECK_ONLY_LEADER or L["Only the group leader can start a role check."]
	end, nil, "ANCHOR_RIGHT")
	page.roleCheckBtn:Hide()

	local style = UI.Text(page, L["Playstyle"], "GameFontNormal")
	style:SetPoint("TOPLEFT", RIGHT, -124)
	page.styleChecks = {}
	for i, value in ipairs(ns.STYLES) do
		local c = UI.Check(page, ns.StyleName(value), function()
			draft.style = value
			Update()
		end)
		c.value = value
		c:SetPoint("TOPLEFT", RIGHT + (i > 2 and 150 or 0), -142 - ((i - 1) % 2) * 24)
		page.styleChecks[i] = c
	end
	page.styleNote = UI.Text(page, ns.Color(L["Set when the listing is created."], 0.67, 0.67, 0.67), "GameFontHighlightSmall")
	page.styleNote:SetPoint("LEFT", style, "RIGHT", 10, 0)

	page.npf = UI.Check(page, L["New player friendly"], function(v) draft.npf = v end)
	page.npf:SetPoint("TOPLEFT", RIGHT, -194)

	if VOICE then
		page.voiceDD = UI.Dropdown(page, 150, function(m)
			for _, mode in ipairs(VoiceModes()) do
				m:Radio(VoiceName(mode), function() return draft.voice == mode end, function()
					draft.voice = mode
					page.voiceDD:SetValue(VoiceName(mode))
				end)
			end
		end)
		page.voiceDD:SetPoint("TOPRIGHT", -24, -196)
		local vl = UI.Text(page, VOICE_CHAT or L["Voice Chat"], "GameFontNormalSmall")
		vl:SetPoint("RIGHT", page.voiceDD, "LEFT", -18, 0)
	end

	page.descTitle = UI.Text(page, L["Description"], "GameFontNormal")
	page.descTitle:SetPoint("TOPLEFT", RIGHT, -232)
	-- a framed well behind Blizzard's box, so its edges read in every theme
	page.descWell = UI.Panel(page, "well")
	page.descWell:SetPoint("TOPLEFT", page.descTitle, "BOTTOMLEFT", 0, -4)
	page.descWell:SetPoint("BOTTOMRIGHT", page, "BOTTOMRIGHT", -16, 42)

	page.submit = UI.Button(page, L["List Me"], 110, 24)
	page.submit:SetPoint("BOTTOMRIGHT", -126, 10)
	page.submit:SetScript("OnClick", Submit)
	page.cancel = UI.Button(page, L["Cancel"], 100, 24)
	page.cancel:SetPoint("BOTTOMRIGHT", -14, 10)
	page.cancel:SetScript("OnClick", function() page:Hide() end)
	local x = CreateFrame("Button", nil, page, "UIPanelCloseButton")
	x:SetPoint("TOPRIGHT", -4, -4)
	x:SetScript("OnClick", function() page:Hide() end)
end

local function Build()
	local f = ns.Win.frame
	-- covers the filter bar and column headers too; they don't apply here
	page = UI.Panel(f.list, "panel")
	page:SetPoint("TOPLEFT", f.list, "TOPLEFT", 0, 52)
	page:SetPoint("BOTTOMRIGHT", f.list, "BOTTOMRIGHT", 0, 0)
	page:SetFrameLevel(f.list:GetFrameLevel() + 20)
	page:EnableMouse(true)
	page:EnableMouseWheel(true)
	Editor.frame = page

	page.title = UI.Text(page, "", "GameFontNormalLarge")
	page.title:SetPoint("TOPLEFT", 14, -12)
	BuildLeft()
	BuildRight()

	page:SetScript("OnShow", function()
		f.listBtn:Hide()
		f.empty:SetAlpha(0)
		page.message:SetText(ns.SavedMessage())
		Load()
		page.allLevels:SetChecked(ns.db.showAllLevels)
		LoadActivities()
		Update()
		Borrow()
	end)
	page:SetScript("OnHide", function()
		page.message:ClearFocus()
		f.listBtn:Show()
		f.empty:SetAlpha(1)
		GiveBack()
	end)
	page:Hide()
end

function Editor.Toggle()
	if not ns.Win.frame then return end
	if not page then Build() end
	page:SetShown(not page:IsShown())
end

function Editor.Close()
	if page then page:Hide() end
end

function Editor.IsShown()
	return page ~= nil and page:IsShown()
end

ns.Listen("LISTING", function() if Editor.IsShown() then Update() end end)
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM" }) do
	ns.OnEvent(e, function() if Editor.IsShown() then Update() end end)
end
