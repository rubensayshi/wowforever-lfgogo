local _, ns = ...
local L = ns.L

-- Talking to people: whispers, the saved message, whisper marks, invites and
-- the hidden-players list.

-------------------------------------------------------------------------------
-- Whisper and invite
-------------------------------------------------------------------------------
function ns.Whisper(name)
	if not name then return end
	if ChatFrameUtil and ChatFrameUtil.SendTell then
		ChatFrameUtil.SendTell(name)
	elseif ChatFrame_SendTell then
		ChatFrame_SendTell(name)
	end
end

-- in a group without lead or assist, an invite asks the leader instead
function ns.InviteAsks()
	return ns.InGroup() and not ns.IsLeaderOrAssist()
end

function ns.InviteLabel()
	return ns.InviteAsks() and L["Suggest Invite"] or L["Group Invite"]
end

local function Send(text, name)
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	send(text, "WHISPER", nil, name)
end

-- invites `name`, and whispers them your invite message when that is on
-- (not when it only asks your leader to invite them)
function ns.InviteName(name)
	if not name then return end
	local asks = ns.InviteAsks()
	if C_PartyInfo and C_PartyInfo.InviteUnit then
		C_PartyInfo.InviteUnit(name)
	elseif InviteUnit then
		InviteUnit(name)
	end
	local w = ns.db.inviteWhisper
	if w.on and (w.text or "") ~= "" and not asks then Send(w.text, name) end
end

-- only single players can be invited from a listing
function ns.CanInvite(e)
	return e ~= nil and e.isSolo and not e.hasSelf and not e.delisted
end

function ns.AddFriend(name)
	if name and C_FriendList and C_FriendList.AddFriend then C_FriendList.AddFriend(name) end
end

-------------------------------------------------------------------------------
-- Saved message: one per character, whispered with one click.
-------------------------------------------------------------------------------
local function CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end

function ns.SavedMessage()
	return ns.db.whispers[CharKey()] or ""
end

function ns.SetSavedMessage(text)
	text = ns.Trim(text)
	ns.db.whispers[CharKey()] = text ~= "" and text or nil
	ns.Emit("MESSAGE")
end

function ns.SendSavedMessage(name)
	local text = ns.SavedMessage()
	if not name or text == "" then return false end
	Send(text, name)
	return true
end

-------------------------------------------------------------------------------
-- Whisper marks: who you whispered, and who answered, in the last 3 hours.
-------------------------------------------------------------------------------
local MARK_TIME = 3 * 3600

function ns.Contact(name)
	local key = ns.BareName(name)
	local c = key and ns.db and ns.db.contacted[key]
	if not c or not c.sent then return nil end
	if time() - c.sent > MARK_TIME then
		ns.db.contacted[key] = nil
		return nil
	end
	return c
end

local function Note(name, field)
	local key = ns.BareName(name)
	if not key or not ns.db then return end
	local c = ns.db.contacted[key] or {}
	c[field] = time()
	ns.db.contacted[key] = c
	ns.Emit("RESULTS")
end

ns.OnEvent("CHAT_MSG_WHISPER_INFORM", function(_, target)
	pcall(Note, target, "sent")
end)

ns.OnEvent("CHAT_MSG_WHISPER", function(_, sender)
	-- an answer only counts from someone you whispered
	local ok, c = pcall(ns.Contact, sender)
	if ok and c then pcall(Note, sender, "replied") end
end)

-- a speech bubble after the name, in your whisper colour; "!" once answered
function ns.ContactMark(name)
	local c = ns.Contact(name)
	if not c then return "" end
	local w = ChatTypeInfo and ChatTypeInfo.WHISPER
	local r, g, b = w and w.r or 1, w and w.g or 0.5, w and w.b or 1
	local icon = string.format(" |TInterface\\GossipFrame\\GossipGossipIcon:13:13:0:0:16:16:0:16:0:16:%d:%d:%d|t",
		math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
	return icon .. (c.replied and ns.Color("!", 0.4, 1, 0.4) or "")
end

function ns.ContactTooltip(tip, name)
	local c = ns.Contact(name)
	if not c then return end
	tip:AddLine(string.format(L["You whispered them %s ago"], ns.Age(time() - c.sent)), 0.6, 0.8, 1)
	if c.replied then
		tip:AddLine(string.format(L["They answered %s ago"], ns.Age(time() - c.replied)), 0.4, 1, 0.4)
	end
end

-------------------------------------------------------------------------------
-- Hidden players
-------------------------------------------------------------------------------
-- ns.db.hidden[name] = true (for good) or the time() it ends at
ns.HIDE_HOUR = 3600

-- hide a player; `seconds` for a while, nil for good
function ns.Hide(name, seconds)
	if not name then return end
	if seconds then
		ns.db.hidden[name] = time() + seconds
		ns.Print(string.format(L["%s is hidden for an hour. Use the Hidden button to bring them back sooner."], name))
		-- show them again when it runs out, if the window is still up
		C_Timer.After(seconds + 1, function()
			if ns.HiddenLeft(name) == nil then ns.Emit("RESULTS") end
		end)
	else
		ns.db.hidden[name] = true
		ns.Print(string.format(L["%s is hidden. Use the Hidden button to bring them back."], name))
	end
	ns.Emit("RESULTS")
end

-- true when hidden for good, seconds left when hidden for a while, nil when
-- not hidden (an entry that ran out is removed)
function ns.HiddenLeft(name)
	local v = name and ns.db.hidden[name]
	if v == true then return true end
	if type(v) == "number" then
		local left = v - time()
		if left > 0 then return left end
		ns.db.hidden[name] = nil
	end
	return nil
end

function ns.IsHidden(name)
	return ns.HiddenLeft(name) ~= nil
end

function ns.Unhide(name)
	if not (name and ns.db.hidden[name]) then return end
	ns.db.hidden[name] = nil
	ns.Print(string.format(L["%s is shown again."], name))
	ns.Emit("RESULTS")
end

function ns.UnhideAll()
	wipe(ns.db.hidden)
	ns.Print(L["All hidden players are shown again."])
	ns.Emit("RESULTS")
end

function ns.HiddenList()
	local out = {}
	local names = {}
	for name in pairs(ns.db.hidden) do names[#names + 1] = name end
	for _, name in ipairs(names) do
		if ns.IsHidden(name) then out[#out + 1] = name end
	end
	table.sort(out)
	return out
end

ns.OnEvent("GROUP_ROSTER_UPDATE", function() ns.Emit("RESULTS") end)
