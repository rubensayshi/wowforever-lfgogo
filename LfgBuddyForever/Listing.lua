local ADDON, M = ...
local L = M.L

-- The "List Myself" / "Edit Listing" panel. It covers the result list while open.

local ROW_H = 20
local ed            -- the editor frame
local state = { category = nil, activities = {}, roles = {}, playstyle = nil, npf = false, voice = nil }

-- Voice chat modes, same order and (game-translated) names as Blizzard's window
local VM = Enum and Enum.LFGEntryVoiceMode
local function VoiceModes()
	if not VM then return {} end
	local out = {}
	for _, m in ipairs({ VM.None, VM.Discord, VM.Legacy, VM.Custom }) do
		if m ~= VM.Discord or (C_Discord and C_Discord.IsVoiceEnabled and C_Discord.IsVoiceEnabled()) then
			out[#out + 1] = m
		end
	end
	return out
end
local function VoiceName(m)
	if not VM then return "" end
	if m == VM.Discord then return VOICE_CHAT_MODE_DISCORD or "Discord"
	elseif m == VM.Legacy then return VOICE_CHAT_MODE_LEGACY or "In-game voice"
	elseif m == VM.Custom then return VOICE_CHAT_MODE_CUSTOM or "Other"
	end
	return VOICE_CHAT_MODE_NONE or NONE or "None"
end
local function DefaultVoice()
	if not VM then return nil end
	if C_VoiceChat and C_VoiceChat.GetActiveChannelID and C_VoiceChat.GetActiveChannelID() then
		local discord = Enum.VoiceProviderID and C_VoiceChat.GetActiveVoiceProviderID
			and C_VoiceChat.GetActiveVoiceProviderID() == Enum.VoiceProviderID.Discord
		return discord and VM.Discord or VM.Legacy
	end
	return VM.None
end
local actRows, actList, actOffset = {}, {}, 0

local function CanEdit()
	return not IsInGroup() or UnitIsGroupLeader("player")
end

-- as many rows as fit in the box (the page grows with the window)
local function VisibleRows()
	local h = ed and ed.actBox and ed.actBox:GetHeight()
	if not h or h <= 0 then return math.min(10, #actRows) end
	return math.max(1, math.min(#actRows, math.floor((h - 8) / ROW_H)))
end

local function RefreshActivityRows()
	local visible = VisibleRows()
	for i = visible + 1, #actRows do actRows[i].id = nil; actRows[i]:Hide() end
	local maxOffset = math.max(0, #actList - visible)
	actOffset = math.min(actOffset, maxOffset)
	for i = 1, visible do
		local row = actRows[i]
		local id = actList[actOffset + i]
		if id then
			local info = M.ActivityInfo(id)
			local label = M.ColorActivity(id, info and info.fullName or "?")
			if info and info.minLevelSuggestion and info.minLevelSuggestion > 0 then
				label = string.format("%s |cff888888(%d-%d)|r", label, info.minLevelSuggestion, info.maxLevelSuggestion or 60)
			end
			row.label:SetText(label)
			row:SetChecked(state.activities[id] and true or false)
			row.id = id
			row:Show()
		else
			row.id = nil
			row:Hide()
		end
	end
	ed.actScrollHint:SetShown(maxOffset > 0)
end

local function LoadActivities()
	actList = state.category and M.GetActivities(state.category) or {}
	actOffset = 0
	RefreshActivityRows()
end

local function UpdateEditor()
	local active = C_LFGList.HasActiveEntryInfo()
	ed.title:SetText(active and L["Edit Your Listing"] or L["List Yourself"])
	ed.submit:SetText(active and L["Update"] or L["List Me"])
	ed.submit:SetEnabled(CanEdit())
	ed.catDD:SetText((function()
		for _, c in ipairs(M.GetCategories()) do if c.id == state.category then return c.name end end
		return L["Category"]
	end)())
	for role, c in pairs(ed.roleChecks) do c:SetChecked(state.roles[role] and true or false) end
	for _, c in ipairs(ed.styleChecks) do
		c:SetChecked(state.playstyle == c.value)
		c:SetEnabled(not active)
		c.label:SetFontObject(active and "GameFontDisableSmall" or "GameFontHighlightSmall")
	end
	ed.styleNote:SetShown(active)
	ed.npf:SetChecked(state.npf)
	if ed.voiceDD then ed.voiceDD:SetText(VoiceName(state.voice)) end
	-- solo: pick the roles you sign up with; in a group (like Blizzard's
	-- window): Role Check for the leader/assistant
	local inGroup = IsInGroup()
	for _, c in pairs(ed.roleChecks) do c:SetShown(not inGroup) end
	ed.roleNote:SetText("")
	ed.rolePoll:SetShown(inGroup)
	if inGroup then
		ed.rolePoll:SetEnabled(UnitIsGroupLeader("player") or UnitIsGroupAssistant("player"))
	end
	local n = 0
	for _, on in pairs(state.activities) do if on then n = n + 1 end end
	ed.count:SetText(n == 0 and ("|cffff6666" .. L["No activity selected"] .. "|r") or string.format(L["%d selected"], n))
end

local function LoadState()
	wipe(state.activities)
	local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
	state.category = M.db.category
	state.playstyle = M.PLAYSTYLES[2]
	state.npf = false
	state.voice = DefaultVoice()
	if active then
		if active.voiceMode ~= nil then state.voice = active.voiceMode end
		for _, id in ipairs(active.activityIDs or {}) do
			state.activities[id] = true
			local info = M.ActivityInfo(id)
			if info and info.categoryID then state.category = info.categoryID end
		end
		state.playstyle = active.generalPlaystyle or state.playstyle
		state.npf = active.newPlayerFriendly and true or false
	else
		-- start from what you are searching for
		for id, on in pairs(M.db.activities) do if on then state.activities[id] = true end end
	end
	local r = (C_LFGListRoles and C_LFGListRoles.GetRoles and C_LFGListRoles.GetRoles()) or {}
	state.roles.TANK, state.roles.HEALER, state.roles.DAMAGER = r.tank, r.healer, r.dps
end

local function Submit()
	if not CanEdit() then
		M.Print(L["Only the group leader can change the listing."])
		return
	end
	local ids = {}
	for id, on in pairs(state.activities) do if on then ids[#ids + 1] = id end end
	if #ids == 0 then
		M.Print(L["Pick at least one activity."])
		return
	end
	if not IsInGroup() and not (state.roles.TANK or state.roles.HEALER or state.roles.DAMAGER) then
		M.Print(L["Pick at least one role."])
		return
	end
	if C_LFGListRoles and C_LFGListRoles.SetRoles then
		C_LFGListRoles.SetRoles({
			tank = state.roles.TANK and true or false,
			healer = state.roles.HEALER and true or false,
			dps = state.roles.DAMAGER and true or false,
		})
	end
	M.SetQuickWhisper(ed.whisper:GetText())
	if C_LFGList.HasActiveEntryInfo() then
		C_LFGList.UpdateListing({ activityIDs = ids, newPlayerFriendly = state.npf, voiceMode = state.voice })
	else
		C_LFGList.CreateListing({ activityIDs = ids, newPlayerFriendly = state.npf, generalPlaystyle = state.playstyle, voiceMode = state.voice })
	end
	ed:Hide()
	-- point the search at what you just listed for; the Search itself needs
	-- its own click (this one was spent on the listing)
	if M.PointSearchAtListing(ids) then M.searchStale = true end
end

-------------------------------------------------------------------------------
-- Description box
-- The game only takes the group description from Blizzard's own box
-- (LFGListingComment, which addons can't type into or copy). So while our
-- editor is open we borrow that box and put it back when the editor closes.
-------------------------------------------------------------------------------
local borrowed
local PlaceComment

local function CommentBox()
	if not LFGListingComment and C_AddOns and C_AddOns.LoadAddOn then
		pcall(C_AddOns.LoadAddOn, "Blizzard_GroupFinder_VanillaStyle")
	end
	return LFGListingComment
end

-- Blizzard's own code re-anchors this box on some events (to the bottom of
-- whatever it's parented to), so while we hold it we put it straight back.
local placing, hooked
PlaceComment = function()
	local box = LFGListingComment
	if not (box and borrowed and ed) or placing then return end
	placing = true
	box:ClearAllPoints()
	box:SetPoint("TOPLEFT", ed.descTitle, "BOTTOMLEFT", 6, -10)
	box:SetPoint("BOTTOMRIGHT", ed, "BOTTOMRIGHT", -22, 48)
	local w = math.max(150, (ed:GetWidth() or 868) - ed.descLeft - 34)
	if box.EditBox then box.EditBox:SetWidth(w - 18) end
	placing = false
end

local function HookComment(box)
	if hooked or not hooksecurefunc then return end
	hooked = true
	local again = function() if borrowed and not placing then PlaceComment() end end
	hooksecurefunc(box, "SetPoint", again)
	hooksecurefunc(box, "SetHeight", again)
	hooksecurefunc(box, "SetSize", again)
end

local function BorrowComment()
	local box = CommentBox()
	if not box then ed.descTitle:Hide(); return end
	HookComment(box)
	if not borrowed then
		local bw, bh = box:GetSize()
		borrowed = { parent = box:GetParent(), points = {}, w = bw, h = bh,
			strata = box:GetFrameStrata(), level = box:GetFrameLevel() }
		for i = 1, (box:GetNumPoints() or 0) do borrowed.points[i] = { box:GetPoint(i) } end
	end
	box:SetParent(ed)
	PlaceComment()
	box:SetFrameLevel(ed:GetFrameLevel() + 5)
	box:Show()
	ed.descTitle:Show()
end

local function ReturnComment()
	local box = LFGListingComment
	if not (box and borrowed) then return end
	if box.EditBox and box.EditBox.ClearFocus then box.EditBox:ClearFocus() end
	local b = borrowed
	borrowed = nil
	box:SetParent(b.parent)
	box:ClearAllPoints()
	for _, p in ipairs(b.points) do box:SetPoint(unpack(p)) end
	box:SetSize(b.w, b.h)
	if box.EditBox then box.EditBox:SetWidth(b.w - 18) end
	box:SetFrameStrata(b.strata)
	box:SetFrameLevel(b.level)
end

M.SavedMessageBox = function() return ed and ed.whisper end
M.ListingEditorShown = function() return ed ~= nil and ed:IsShown() end
M.BorrowComment, M.ReturnComment = function() if ed then BorrowComment() end end, ReturnComment

local function CreateEditor()
	local list = M.frame.list
	ed = CreateFrame("Frame", nil, list, "BackdropTemplate")
	-- covers the filter row and column headers too; they don't apply while editing
	ed:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 52)
	ed:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
	ed:SetFrameLevel(list:GetFrameLevel() + 20)
	ed:EnableMouse(true)
	ed:EnableMouseWheel(true)
	if not ed.SetBackdrop then Mixin(ed, BackdropTemplateMixin) end
	M.Skin(ed, "panel")   -- solid in every theme, so the list never shows through

	ed.title = M.Label(ed, "", "GameFontNormalLarge")
	ed.title:SetPoint("TOPLEFT", 14, -12)

	-- left side: category + activities
	ed.catDD = M.Dropdown(ed, 170, function(root)
		for _, c in ipairs(M.GetCategories()) do
			root:CreateRadio(c.name, function() return state.category == c.id end, function()
				if state.category ~= c.id then
					state.category = c.id
					wipe(state.activities)
					LoadActivities()
				end
				UpdateEditor()
			end)
		end
	end)
	ed.catDD:SetPoint("TOPLEFT", 30, -40)

	local showAll = M.Check(ed, L["All levels"], function(v)
		M.db.showAllLevels = v
		LoadActivities()
	end)
	showAll:SetPoint("LEFT", ed.catDD, "RIGHT", 24, 0)
	ed.showAll = showAll

	local box = CreateFrame("Frame", nil, ed, "BackdropTemplate")
	if not box.SetBackdrop then Mixin(box, BackdropTemplateMixin) end
	M.Skin(box, "well")
	ed.actBox = box
	box:SetScript("OnSizeChanged", function() RefreshActivityRows() end)
	box:SetPoint("TOPLEFT", 12, -72)
	box:SetPoint("BOTTOMLEFT", 12, 66)
	box:SetWidth(390)
	box:EnableMouseWheel(true)
	box:SetScript("OnMouseWheel", function(_, delta)
		local maxOffset = math.max(0, #actList - VisibleRows())
		actOffset = math.max(0, math.min(maxOffset, actOffset - delta * 3))
		RefreshActivityRows()
	end)

	for i = 1, 20 do
		local c = CreateFrame("CheckButton", nil, box, "UICheckButtonTemplate")
		c:SetSize(22, 22)
		c:SetPoint("TOPLEFT", 6, -4 - (i - 1) * ROW_H)
		c.label = M.Label(c, "", "GameFontHighlightSmall")
		c.label:SetPoint("LEFT", c, "RIGHT", 2, 1)
		c.label:SetWidth(340); c.label:SetJustifyH("LEFT"); c.label:SetWordWrap(false)
		c:SetHitRectInsets(0, -340, 0, 0)
		c:SetScript("OnClick", function(self)
			if self.id then
				state.activities[self.id] = self:GetChecked() and true or nil
				UpdateEditor()
			end
		end)
		actRows[i] = c
	end
	ed.actScrollHint = M.Label(box, L["scroll for more"], "GameFontDisableSmall")
	ed.actScrollHint:SetPoint("BOTTOMRIGHT", -8, 6)

	ed.count = M.Label(ed, "", "GameFontHighlightSmall")
	ed.count:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 4, -6)

	-- quick whisper: saved per character, sent from the main window
	local wl = M.Label(ed, L["Message Template"], "GameFontNormal")
	wl:SetPoint("BOTTOMLEFT", 16, 18)
	ed.whisper = CreateFrame("EditBox", nil, ed, "InputBoxTemplate")
	ed.whisper:SetAutoFocus(false)
	ed.whisper:SetMaxLetters(255)
	ed.whisper:SetHeight(22)
	ed.whisper:SetPoint("LEFT", wl, "RIGHT", 12, 0)
	ed.whisper:SetPoint("RIGHT", box, "BOTTOMRIGHT", -2, 0)
	ed.whisper:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	ed.whisper:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	ed.whisper:SetScript("OnTextChanged", function(self, user)
		ed.whisperHint:SetShown(self:GetText() == "" and not self:HasFocus())
		if user then M.SetQuickWhisper(self:GetText()) end
	end)
	ed.whisper:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L["Message Template"])
		GameTooltip:AddLine(L["Saved for this character. Send Saved Message whispers it to the selected player or group leader."], 1, 1, 1, true)
		GameTooltip:Show()
	end)
	ed.whisper:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- placeholder: dim, italic-looking "e.g." text that goes away when you click in
	ed.whisperHint = M.Label(ed.whisper, string.format(L["e.g. %s"], '"' .. L["Hi level 44 balance druid"] .. '"'), "GameFontDisableSmall")
	ed.whisperHint:SetPoint("LEFT", 2, 0)
	ed.whisperHint:SetTextColor(0.38, 0.38, 0.38)
	ed.whisper:SetScript("OnEditFocusGained", function() ed.whisperHint:Hide() end)
	ed.whisper:SetScript("OnEditFocusLost", function(self) ed.whisperHint:SetShown(self:GetText() == "") end)

	-- right side: roles, playstyle, options
	local right = 420
	local rolesTitle = M.Label(ed, L["Your roles"], "GameFontNormal")
	rolesTitle:SetPoint("TOPLEFT", right, -72)
	ed.roleChecks = {}
	for i, role in ipairs(M.ROLES) do
		local c = M.Check(ed, "", function(v) state.roles[role] = v; UpdateEditor() end)
		c:SetPoint("TOPLEFT", right + (i - 1) * 112, -90)
		local icon = c:CreateTexture(nil, "ARTWORK")
		icon:SetSize(18, 18)
		icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
		M.SetRoleIcon(icon, role)
		c.label:ClearAllPoints()
		c.label:SetPoint("LEFT", icon, "RIGHT", 4, 0)
		c.label:SetText(M.ROLE_LABEL[role])
		c:SetHitRectInsets(0, -90, 0, 0)
		ed.roleChecks[role] = c
	end
	ed.rolePoll = M.Button(ed, ROLE_POLL or "Role Check", 120, 22)
	ed.rolePoll:SetPoint("TOPLEFT", right, -88)
	ed.rolePoll:SetMotionScriptsWhileDisabled(true)
	ed.rolePoll:SetScript("OnClick", function()
		if InitiateRolePoll then InitiateRolePoll() end
	end)
	ed.rolePoll:SetScript("OnEnter", function(self)
		if not self:IsEnabled() then
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(ERR_LFG_ROLE_CHECK_ONLY_LEADER or "Only the group leader can start a role check.", nil, nil, nil, nil, true)
			GameTooltip:Show()
		end
	end)
	ed.rolePoll:SetScript("OnLeave", function() GameTooltip:Hide() end)
	ed.rolePoll:Hide()
	ed.roleNote = M.Label(ed, "", "GameFontHighlightSmall")
	ed.roleNote:SetPoint("LEFT", rolesTitle, "RIGHT", 10, 0)
	ed.roleNote:SetWidth(330); ed.roleNote:SetJustifyH("LEFT"); ed.roleNote:SetWordWrap(false)

	local styleTitle = M.Label(ed, L["Playstyle"], "GameFontNormal")
	styleTitle:SetPoint("TOPLEFT", right, -124)
	ed.styleChecks = {}
	for i, value in ipairs(M.PLAYSTYLES) do
		local c = M.Check(ed, M.PlaystyleName(value), function()
			state.playstyle = value
			UpdateEditor()
		end)
		c.value = value
		c:SetPoint("TOPLEFT", right + (i > 2 and 150 or 0), -142 - ((i - 1) % 2) * 24)
		ed.styleChecks[i] = c
	end
	ed.styleNote = M.Label(ed, "|cffaaaaaa" .. L["Set when the listing is created."] .. "|r", "GameFontHighlightSmall")
	ed.styleNote:SetPoint("LEFT", styleTitle, "RIGHT", 10, 0)

	ed.npf = M.Check(ed, L["New player friendly"], function(v) state.npf = v end)
	ed.npf:SetPoint("TOPLEFT", right, -194)

	ed.descLeft = right
	ed.descTitle = M.Label(ed, L["Description"], "GameFontNormal")
	ed.descTitle:SetPoint("TOPLEFT", right, -232)
	-- an outlined well behind Blizzard's description box, so its edges show in every theme
	local well = CreateFrame("Frame", nil, ed, "BackdropTemplate")
	if not well.SetBackdrop then Mixin(well, BackdropTemplateMixin) end
	well:SetPoint("TOPLEFT", ed.descTitle, "BOTTOMLEFT", 0, -4)
	well:SetPoint("BOTTOMRIGHT", ed, "BOTTOMRIGHT", -16, 42)
	M.Skin(well, "well")
	ed.descWell = well


	if VM then
		ed.voiceDD = M.Dropdown(ed, 150, function(root)
			for _, m in ipairs(VoiceModes()) do
				root:CreateRadio(VoiceName(m), function() return state.voice == m end, function()
					state.voice = m
					ed.voiceDD:SetText(VoiceName(m))
				end)
			end
		end)
		ed.voiceDD:SetPoint("TOPRIGHT", -24, -196)
		ed.voiceLabel = M.Label(ed, VOICE_CHAT or "Voice Chat", "GameFontNormalSmall")
		ed.voiceLabel:SetPoint("RIGHT", ed.voiceDD, "LEFT", -18, 0)
	end

	-- buttons
	ed.submit = M.Button(ed, L["List Me"], 110, 24)
	ed.submit:SetPoint("BOTTOMRIGHT", -126, 10)
	ed.submit:SetScript("OnClick", Submit)
	local cancel = M.Button(ed, L["Cancel"], 100, 24)
	cancel:SetPoint("BOTTOMRIGHT", -14, 10)
	cancel:SetScript("OnClick", function() ed:Hide() end)
	ed.cancel = cancel
	-- an X in the top right corner, same as Cancel
	local x = CreateFrame("Button", nil, ed, "UIPanelCloseButton")
	x:SetPoint("TOPRIGHT", -4, -4)
	x:SetScript("OnClick", function() cancel:Click() end)
	ed.closeX = x

	ed:SetScript("OnShow", function()
		ed.whisper:SetText(M.GetQuickWhisper())
		ed.whisperHint:SetShown(M.GetQuickWhisper() == "")
		if M.frame.listBtn then M.frame.listBtn:Hide() end
		LoadState()
		showAll:SetChecked(M.db.showAllLevels)
		LoadActivities()
		UpdateEditor()
		BorrowComment()
		if M.frame.empty then M.frame.empty:SetAlpha(0) end
	end)
	ed:SetScript("OnHide", function()
		ed.whisper:ClearFocus()
		if M.frame.listBtn then M.frame.listBtn:Show() end
		ReturnComment()
		if M.frame.empty then M.frame.empty:SetAlpha(1) end
	end)
	ed:Hide()
end

function M.CloseListingEditor()
	if ed then ed:Hide() end
end

function M.ToggleListingEditor()
	if not M.frame then return end
	if not ed then CreateEditor() end
	ed:SetShown(not ed:IsShown())
end

M.Listen("LISTING_CHANGED", function()
	if ed and ed:IsShown() then UpdateEditor() end
end)

-- keep the in-group role controls current
local roleEvents = CreateFrame("Frame")
for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM" }) do
	pcall(roleEvents.RegisterEvent, roleEvents, e)
end
roleEvents:SetScript("OnEvent", function()
	if ed and ed:IsShown() then UpdateEditor() end
end)
