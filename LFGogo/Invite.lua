local _, ns = ...
local L = ns.L
local UI, Act = ns.UI, ns.Act

-- When someone invites you while you are listed, a panel under Blizzard's
-- invite popup shows who is in that group. The game only says who invited
-- you, so the members come from your last search. The panel only reads
-- Blizzard's popup: it never accepts, declines or clicks anything.

local Invite = {}
ns.Invite = Invite

local MAX_ROWS, ROW_H = 8, 18
local panel
local shown = { host = nil, name = nil, needs = nil }

-- the inviter's listing in your last search: their group, or them alone
function Invite.FindGroup(name)
	local who = ns.BareName(name)
	if not who then return nil end
	local best
	for _, e in ipairs(ns.Res.list) do
		local hit = ns.BareName(e.name) == who
		if not hit then
			for _, m in ipairs(e.members) do
				if ns.BareName(m.name) == who then hit = true; break end
			end
		end
		-- a real group beats a solo listing, a live listing beats a removed one
		if hit and (not best or (best.isSolo and not e.isSolo) or (best.delisted and not e.delisted)) then best = e end
	end
	return best
end

local function Build()
	panel = UI.Panel(UIParent, "window", "LFGogoInvitePanel")
	panel:SetFrameStrata("DIALOG")
	panel:Hide()
	panel.title = UI.Text(panel, "", "GameFontNormal")
	panel.title:SetPoint("TOPLEFT", 18, -16)
	panel.title:SetPoint("RIGHT", -18, 0)
	panel.title:SetJustifyH("LEFT")
	panel.title:SetWordWrap(false)
	panel.activity = UI.Text(panel, "", "GameFontHighlightSmall")
	panel.activity:SetPoint("TOPLEFT", panel.title, "BOTTOMLEFT", 0, -3)
	panel.activity:SetPoint("RIGHT", -18, 0)
	panel.activity:SetJustifyH("LEFT")
	panel.activity:SetWordWrap(false)
	panel.rows = {}
	for i = 1, MAX_ROWS do
		local r = CreateFrame("Frame", nil, panel)
		r:SetHeight(ROW_H)
		r:SetPoint("TOPLEFT", 18, -48 - (i - 1) * ROW_H)
		r:SetPoint("RIGHT", -18, 0)
		r.role = r:CreateTexture(nil, "ARTWORK")
		r.role:SetSize(14, 14); r.role:SetPoint("LEFT", 0, 0)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(14, 14); r.icon:SetPoint("LEFT", 18, 0)
		r.name = UI.Text(r, "", "GameFontNormalSmall")
		r.name:SetPoint("LEFT", r.icon, "RIGHT", 4, 0)
		r.name:SetWidth(120); r.name:SetJustifyH("LEFT"); r.name:SetWordWrap(false)
		r.level = UI.Text(r, "", "GameFontHighlightSmall")
		r.level:SetPoint("LEFT", r.name, "RIGHT", 4, 0)
		r.level:SetWidth(26); r.level:SetJustifyH("LEFT")
		r.zone = UI.Text(r, "", "GameFontDisableSmall")
		r.zone:SetPoint("LEFT", r.level, "RIGHT", 4, 0)
		r.zone:SetPoint("RIGHT", 0, 0)
		r.zone:SetJustifyH("LEFT"); r.zone:SetWordWrap(false)
		panel.rows[i] = r
	end
	panel.needs = UI.Text(panel, "", "GameFontHighlightSmall")
	panel.needs:SetJustifyH("LEFT")
	panel.needs:SetTextColor(0.4, 1, 0.4)
	panel.note = UI.Text(panel, "", "GameFontDisableSmall")
	panel.note:SetJustifyH("LEFT")
	panel.note:SetWordWrap(true)
	-- it goes away with the popup it belongs to
	panel:SetScript("OnUpdate", function(self)
		if not (shown.host and shown.host:IsShown()) then
			shown.host, shown.name, shown.needs = nil, nil, nil
			self:Hide()
		end
	end)
end

local function FillRow(r, m, withRole)
	if withRole and m.role then UI.RoleIcon(r.role, m.role) else r.role:Hide() end
	UI.ClassIcon(r.icon, m.class)
	r.name:SetText((m.isLeader and ns.Gold("*") or "") .. ns.ShowName(m.name))
	r.name:SetTextColor(ns.ClassRGB(m.class))
	r.level:SetText(m.level or "")
	r.zone:SetText(m.area or "")
	r:Show()
end

function Invite.Update()
	if not panel then Build() end
	local host = shown.host
	if not (host and host:IsShown() and shown.name) then panel:Hide(); return end

	for _, r in ipairs(panel.rows) do r:Hide() end
	panel.activity:SetText("")
	panel.note:SetText("")
	local e = Invite.FindGroup(shown.name)
	local y = -48

	if e and not e.isSolo then
		panel.title:SetText(string.format(L["Group of %s"], ns.ShowName(shown.name))
			.. "  " .. ns.Color(string.format("%d/%d", e.numMembers, e.maxPlayers), 0.67, 0.67, 0.67))
		panel.activity:SetText(e.activityText)
		local r, g, b = Act.RGB(e.mainActivity)
		panel.activity:SetTextColor(r or 0.55, g or 0.75, b or 1)
		local members = {}
		for _, m in ipairs(e.members) do members[#members + 1] = m end
		table.sort(members, function(a, b)
			if a.isLeader ~= b.isLeader then return a.isLeader end
			return (ns.ROLE_RANK[a.role] or 4) < (ns.ROLE_RANK[b.role] or 4)
		end)
		local n = math.min(#members, MAX_ROWS)
		for i = 1, n do FillRow(panel.rows[i], members[i], true) end
		y = y - n * ROW_H
		if #members > MAX_ROWS then panel.note:SetText("+" .. (#members - MAX_ROWS)) end
	elseif e then
		panel.title:SetText(string.format(L["%s is not in a group yet."], ns.ShowName(e.name)))
		FillRow(panel.rows[1], { name = e.name, class = e.class, level = e.level, area = e.area }, false)
		y = y - ROW_H
	else
		panel.title:SetText(string.format(L["Group of %s"], ns.ShowName(shown.name)))
		y = -42
		panel.note:SetText(L["This group wasn't in your last search, so its members aren't known."])
	end

	local need = shown.needs and ns.RoleList(shown.needs) or ""
	panel.needs:SetText(need ~= "" and (L["Needs:"] .. " " .. need) or "")
	panel.needs:ClearAllPoints()
	panel.needs:SetPoint("TOPLEFT", 18, y - 6)
	local gap = need ~= "" and 24 or 6
	panel.note:ClearAllPoints()
	panel.note:SetPoint("TOPLEFT", 18, y - gap)
	panel.note:SetPoint("RIGHT", -18, 0)
	local noteH = panel.note:GetText() ~= "" and 28 or 0

	panel:SetHeight(-y + gap + noteH + 18)
	panel:SetWidth(math.max(320, host:GetWidth() or 320))
	panel:ClearAllPoints()
	panel:SetPoint("TOP", host, "BOTTOM", 0, 4)
	panel:Show()
end

-- only while you are listed: then an invite most likely comes from that
local function Wanted()
	return ns.db ~= nil and C_LFGList.HasActiveEntryInfo() and true or false
end

function Invite.Attach(host, name, needs)
	if not host then return end
	shown.host, shown.name, shown.needs = host, name, needs
	Invite.Update()
end

-- Blizzard's popup with role choices: follow its update, so a second invite
-- that replaces the first is followed too
local function HookRolePopup()
	if Invite.hooked or not LFGInvitePopup_Update then return end
	Invite.hooked = true
	hooksecurefunc("LFGInvitePopup_Update", function(inviter, tank, healer, dps)
		if Wanted() then Invite.Attach(LFGInvitePopup, inviter, { TANK = tank, HEALER = healer, DAMAGER = dps }) end
	end)
end

ns.OnEvent("PLAYER_LOGIN", HookRolePopup)
ns.OnEvent("ADDON_LOADED", HookRolePopup)
ns.OnEvent("PARTY_INVITE_REQUEST", function(name)
	if not Wanted() then return end
	-- a plain invite uses a normal dialog; it shows on the next frame
	C_Timer.After(0, function()
		if LFGInvitePopup and LFGInvitePopup:IsShown() then return end
		local dialog = StaticPopup_FindVisible and (StaticPopup_FindVisible("PARTY_INVITE") or StaticPopup_FindVisible("PARTY_INVITE_XREALM"))
		if dialog then Invite.Attach(dialog, name, nil) end
	end)
end)
ns.Listen("RESULTS", function() if panel and panel:IsShown() then Invite.Update() end end)
