local ADDON, M = ...
local L = M.L

-- When someone invites you to a group, show who is already in that group
-- (class, level, role, zone) in a panel under Blizzard's invite popup.
--
-- The game only says WHO invited you, so the members come from your latest
-- Group Finder search. Blizzard's popup keeps doing everything else (roles,
-- Accept, Decline, timeout); this panel only shows information and never
-- accepts or declines anything itself.

local MAX_ROWS = 8
local ROW_H = 18

local panel
local current = { name = nil, guid = nil, roles = nil, host = nil }

local function Short(name)
	if not name then return nil end
	if Ambiguate then name = Ambiguate(name, "short") end
	return (name:gsub("%-.*$", "")):lower()
end

-- Find the inviter's listing in the last search: their own group, or them as a solo player.
function M.FindGroupOf(name)
	local n = Short(name)
	if not n then return nil end
	local best
	for _, e in ipairs(M.entries or {}) do
		local hit = Short(e.name) == n
		if not hit then
			for _, m in ipairs(e.members) do
				if Short(m.name) == n then hit = true; break end
			end
		end
		-- prefer a real group over a solo listing, and a live listing over a removed one
		if hit and (not best or (best.isSolo and not e.isSolo) or (best.delisted and not e.delisted)) then
			best = e
		end
	end
	return best
end

local function CreatePanel()
	panel = CreateFrame("Frame", "LfgBuddyInvitePanel", UIParent, "BackdropTemplate")
	panel:SetFrameStrata("DIALOG")
	M.ClassicBackdrop(panel)
	panel:Hide()
	panel.title = M.Label(panel, "", "GameFontNormal")
	panel.title:SetPoint("TOPLEFT", 18, -16)
	panel.title:SetPoint("RIGHT", -18, 0)
	panel.title:SetJustifyH("LEFT"); panel.title:SetWordWrap(false)
	panel.activity = M.Label(panel, "", "GameFontHighlightSmall")
	panel.activity:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -3)
	panel.activity:SetPoint("RIGHT", -18, 0)
	panel.activity:SetJustifyH("LEFT"); panel.activity:SetWordWrap(false)
	panel.activity:SetTextColor(0.55, 0.75, 1)
	panel.rows = {}
	for i = 1, MAX_ROWS do
		local r = CreateFrame("Frame", nil, panel)
		r:SetHeight(ROW_H)
		r:SetPoint("TOPLEFT", 18, -48 - (i - 1) * ROW_H)
		r:SetPoint("RIGHT", -18, 0)
		r.role = r:CreateTexture(nil, "ARTWORK"); r.role:SetSize(14, 14); r.role:SetPoint("LEFT", 0, 0)
		r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(14, 14); r.icon:SetPoint("LEFT", 18, 0)
		r.name = M.Label(r, "", "GameFontNormalSmall")
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0); r.name:SetWidth(120)
		r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
		r.level = M.Label(r, "", "GameFontHighlightSmall")
		r.level:SetPoint("LEFT", r.name, "RIGHT", 4, 0); r.level:SetWidth(26); r.level:SetJustifyH("LEFT")
		r.zone = M.Label(r, "", "GameFontDisableSmall")
		r.zone:SetPoint("LEFT", r.level, "RIGHT", 4, 0); r.zone:SetPoint("RIGHT", 0, 0)
		r.zone:SetJustifyH("LEFT"); r.zone:SetWordWrap(false)
		panel.rows[i] = r
	end
	panel.footer = M.Label(panel, "", "GameFontHighlightSmall")
	panel.footer:SetJustifyH("LEFT")
	panel.note = M.Label(panel, "", "GameFontDisableSmall")
	panel.note:SetJustifyH("LEFT"); panel.note:SetWordWrap(true)
end

local function RoleLine(roles)
	if not roles then return nil end
	local need = {}
	for _, role in ipairs(M.ROLES) do if roles[role] then need[#need + 1] = M.ROLE_LABEL[role] end end
	if #need == 0 then return nil end
	return L["Needs:"] .. " " .. table.concat(need, ", ")
end

-- Fill the panel for the invite that is on screen right now.
function M.UpdateInvitePanel()
	if not panel then CreatePanel() end
	local host = current.host
	if not (host and host:IsShown() and current.name) then panel:Hide(); return end

	local e = M.FindGroupOf(current.name)
	local shown = 0
	local y = -48
	for _, r in ipairs(panel.rows) do r:Hide() end
	panel.activity:SetText("")

	if e and not e.isSolo then
		panel.title:SetText(string.format(L["Group of %s"], Ambiguate and Ambiguate(current.name, "short") or current.name)
			.. string.format("  |cffaaaaaa%d/%d|r", e.numMembers, e.maxPlayers))
		panel.activity:SetText(e.activityText or "")
		local ar, ag, ab = M.ActivityColor(e.mainActivity)
		if ar then panel.activity:SetTextColor(ar, ag, ab) else panel.activity:SetTextColor(0.55, 0.75, 1) end
		local list = {}
		for _, m in ipairs(e.members) do list[#list + 1] = m end
		table.sort(list, function(a, b)
			if a.isLeader ~= b.isLeader then return a.isLeader end
			return (M.ROLE_RANK[a.role] or 4) < (M.ROLE_RANK[b.role] or 4)
		end)
		for i, m in ipairs(list) do
			if i > MAX_ROWS then break end
			local r = panel.rows[i]
			if M.ROLE_ATLAS[m.role] then M.SetRoleIcon(r.role, m.role) else r.role:Hide() end
			M.SetClassIcon(r.icon, m.class)
			r.name:SetText((m.isLeader and "|cffffd100*|r" or "") .. (m.name and (Ambiguate and Ambiguate(m.name, "short") or m.name) or "?"))
			r.name:SetTextColor(M.ClassColor(m.class))
			r.level:SetText(m.level or "")
			r.zone:SetText(m.area or "")
			r:Show()
			shown = i
		end
		y = -48 - shown * ROW_H
		panel.note:SetText(#list > MAX_ROWS and string.format("+%d", #list - MAX_ROWS) or "")
	elseif e and e.isSolo then
		panel.title:SetText(string.format(L["%s is not in a group yet."], Ambiguate and Ambiguate(e.name, "short") or e.name))
		local r = panel.rows[1]
		r.role:Hide()
		M.SetClassIcon(r.icon, e.class)
		r.name:SetText(e.name); r.name:SetTextColor(M.ClassColor(e.class))
		r.level:SetText(e.level or ""); r.zone:SetText(e.area or "")
		r:Show()
		shown = 1
		y = -48 - ROW_H
		panel.note:SetText("")
	else
		panel.title:SetText(string.format(L["Group of %s"], Ambiguate and Ambiguate(current.name, "short") or current.name))
		y = -42
		panel.note:SetText(L["This group wasn't in your last search, so its members aren't known."])
	end

	panel.footer:ClearAllPoints()
	panel.footer:SetPoint("TOPLEFT", 18, y - 6)
	local need = RoleLine(current.roles)
	panel.footer:SetText(need or "")
	panel.footer:SetTextColor(0.4, 1, 0.4)
	panel.note:ClearAllPoints()
	panel.note:SetPoint("TOPLEFT", 18, y - (need and 24 or 6))
	panel.note:SetPoint("RIGHT", -18, 0)

	local noteH = (panel.note:GetText() or "") ~= "" and 28 or 0
	panel:SetHeight(math.abs(y) + (need and 24 or 6) + noteH + 18)
	panel:ClearAllPoints()
	panel:SetPoint("TOP", host, "BOTTOM", 0, 4)
	panel:SetWidth(math.max(320, host:GetWidth() or 320))
	panel:Show()
end

-- Only while you're listed in the group finder (an invite then most likely
-- comes from your listing).
function M.InvitePanelWanted()
	if not M.db or M.db.invitePanel == false then return false end
	return C_LFGList and C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo() and true or false
end

-- Follow the host popup: when it closes, the panel goes with it. We only look
-- at it (no hooks on Blizzard's pop-ups: they're shared with the logout and
-- quit dialogs, and an addon hooking them breaks those).
local function Attach(host, name, roles)
	if not host then return end
	current.host, current.name, current.roles = host, name, roles
	M.UpdateInvitePanel()
	if panel and not panel.__watching then
		panel.__watching = true
		panel:HookScript("OnUpdate", function(self)
			local h = current.host
			if not (h and h:IsShown()) then
				current.host, current.name, current.roles = nil, nil, nil
				self:Hide()
			end
		end)
	end
end

-- Blizzard's popup with role buttons: hook its update so we always show the
-- invite that is on screen, also when a second invite replaces the first.
local function HookRolePopup()
	if M.inviteHooked or not LFGInvitePopup_Update then return end
	M.inviteHooked = true
	hooksecurefunc("LFGInvitePopup_Update", function(inviter, tank, healer, dps)
		if not M.InvitePanelWanted() then return end
		Attach(LFGInvitePopup, inviter, { TANK = tank, HEALER = healer, DAMAGER = dps })
	end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PARTY_INVITE_REQUEST")
ev:SetScript("OnEvent", function(_, event, arg1)
	if event == "PLAYER_LOGIN" or event == "ADDON_LOADED" then
		HookRolePopup()
	elseif event == "PARTY_INVITE_REQUEST" then
		if not M.InvitePanelWanted() then return end
		local name = arg1
		-- plain invites (no role choice) use a normal dialog instead; wait one frame for it
		C_Timer.After(0, function()
			if LFGInvitePopup and LFGInvitePopup:IsShown() then return end   -- handled by the hook
			local dialog = StaticPopup_FindVisible and (StaticPopup_FindVisible("PARTY_INVITE") or StaticPopup_FindVisible("PARTY_INVITE_XREALM"))
			if dialog then Attach(dialog, name, nil) end
		end)
	end
end)

-- New search results can fill in a group we didn't know yet.
M.Listen("RESULTS_CHANGED", function()
	if panel and panel:IsShown() then M.UpdateInvitePanel() end
end)
