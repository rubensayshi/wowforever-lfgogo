-- The non-widget half of the WoW API: game state, constants and the server
-- calls (group finder, /who, chat). All of it answers from preview/fixtures.lua.

local js = require "js"
local host = js.global.__wowhost
local W = WowShim
local FX = W.fixtures
local P = FX.player

-------------------------------------------------------------------------------
-- Chat, sound, misc
-------------------------------------------------------------------------------
function print(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
	host:chat(table.concat(parts, " "))
end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) host:chat(tostring(msg)) end }
ChatFrame1 = DEFAULT_CHAT_FRAME
local function note(msg) host:chat("|cff888888[preview] " .. msg .. "|r") end
W.note = note

SOUNDKIT = setmetatable({}, { __index = function(_, k) return k end })
function PlaySound(id) host:sound(tostring(id)) end
function PlaySoundFile() end
function StopSound() end

function GetLocale() return W.locale or "enUS" end
function GetRealmName() return P.realm end
function GetCurrentRegion() return P.region or 1 end   -- 1 us, 3 eu
function GetNormalizedRealmName() return (P.realm:gsub("%s", "")) end
function GetBuildInfo() return W.toc.Version or "1.0.0", "0", "", tonumber(W.toc.Interface) or 0 end
function InCombatLockdown() return P.inCombat and true or false end
function UnitAffectingCombat() return P.inCombat and true or false end
function GetBindingKey() return "I" end
function SetOverrideBindingClick() end
function SetOverrideBinding() end
function ClearOverrideBindings() end
function SetBindingClick() end
function IsShiftKeyDown() return W.shift or false end
function IsControlKeyDown() return W.ctrl or false end
function IsAltKeyDown() return W.alt or false end
function IsModifierKeyDown() return W.shift or W.ctrl or W.alt or false end
function Ambiguate(name) return (tostring(name):gsub("%-.*$", "")) end
function StaticPopup_Show(which) note("StaticPopup_Show(" .. tostring(which) .. ")") end
function StaticPopup_Hide() end
function StaticPopup_FindVisible() return nil end
StaticPopupDialogs = {}
SlashCmdList = {}

-------------------------------------------------------------------------------
-- Units
-------------------------------------------------------------------------------
local CLASS_NAMES = {
	WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}
LOCALIZED_CLASS_NAMES_MALE, LOCALIZED_CLASS_NAMES_FEMALE = CLASS_NAMES, CLASS_NAMES
CLASS_SORT_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
RAID_CLASS_COLORS = {}
for class, c in pairs({
	WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
	ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 }, MAGE = { 0.25, 0.78, 0.92 },
	WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 },
}) do
	local color = CreateColor(c[1], c[2], c[3], 1)
	color.colorStr = color:GenerateHexColor()
	RAID_CLASS_COLORS[class] = color
end
CLASS_ICON_TCOORDS = {
	WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
	DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
	PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 },
	PALADIN = { 0, 0.25, 0.5, 0.75 },
}
QuestDifficultyColors = {
	impossible = { r = 1, g = 0.1, b = 0.1 }, verydifficult = { r = 1, g = 0.5, b = 0.25 },
	difficult = { r = 1, g = 1, b = 0 }, standard = { r = 0.25, g = 0.75, b = 0.25 },
	trivial = { r = 0.5, g = 0.5, b = 0.5 }, header = { r = 0.7, g = 0.7, b = 0.7 },
}
ChatTypeInfo = setmetatable({
	WHISPER = { r = 1, g = 0.5, b = 1 }, SAY = { r = 1, g = 1, b = 1 }, PARTY = { r = 0.67, g = 0.67, b = 1 },
	GUILD = { r = 0.25, g = 1, b = 0.25 }, SYSTEM = { r = 1, g = 1, b = 0 },
}, { __index = function() return { r = 1, g = 1, b = 1 } end })

function UnitName(unit) if unit == "player" then return P.name, nil end end
function UnitFullName(unit) if unit == "player" then return P.name, GetNormalizedRealmName() end end
function GetUnitName(unit) return (UnitName(unit)) end
function UnitLevel(unit) if unit == "player" then return P.level end return 0 end
function UnitClass(unit) if unit == "player" then return CLASS_NAMES[P.class], P.class end end
function UnitClassBase(unit) if unit == "player" then return P.class end end
function UnitFactionGroup(unit) if unit == "player" then return P.faction, P.faction end end
function UnitGUID(unit) if unit == "player" then return "Player-1-00000001" end end
function UnitExists(unit) return unit == "player" end
function UnitIsUnit(a, b) return a == b end
function UnitIsGroupLeader(unit) return unit == "player" and P.inGroup and P.isLeader or false end
function UnitIsGroupAssistant() return false end
function UnitInParty() return P.inGroup and true or false end
function UnitInRaid() return nil end
function IsInGroup() return P.inGroup and true or false end
function IsInRaid() return false end
function IsInGuild() return P.guild ~= nil and P.guild ~= "" end
function GetGuildInfo(unit) if unit == "player" and IsInGuild() then return P.guild, "Member", 3 end end
function GetNumGroupMembers() return P.inGroup and 3 or 0 end
function GetNumSubgroupMembers() return P.inGroup and 2 or 0 end

-------------------------------------------------------------------------------
-- Namespaces
-------------------------------------------------------------------------------
Enum = {
	LFGEntryGeneralPlaystyle = { None = 0, Learning = 1, FunRelaxed = 2, FunSerious = 3, Expert = 4 },
	LFGEntryVoiceMode = { None = 0, Discord = 1, Legacy = 2, Custom = 3 },
	SocialWhoOrigin = { Unknown = 0, Social = 1, Chat = 2, Item = 3 },
	VoiceProviderID = { Legacy = 0, Discord = 1 },
}

C_AddOns = {
	GetAddOnMetadata = function(_, field) return W.toc[field] end,
	IsAddOnLoaded = function(name) return name == W.addonName, name == W.addonName end,
	LoadAddOn = function(name) note("LoadAddOn(" .. tostring(name) .. "): not available in the preview"); return false, "MISSING" end,
	GetNumAddOns = function() return 1 end,
}
GetAddOnMetadata = C_AddOns.GetAddOnMetadata
IsAddOnLoaded = C_AddOns.IsAddOnLoaded

C_Texture = { GetAtlasInfo = function() return nil end }
C_Discord = { IsVoiceEnabled = function() return false end }
C_VoiceChat = { GetActiveChannelID = function() return nil end, GetActiveVoiceProviderID = function() return 0 end }
C_GuildInfo = { GetGuildTabardInfo = function() return nil end }
C_PartyInfo = { InviteUnit = function(name) note("Invite sent to " .. tostring(name)) end }

-- The game writes these to Logs\General.log for the companion app. Here an
-- Armory lookup shows up in chat; padding and search results are dropped.
C_Log = {
	LogMessage = function(line)
		line = tostring(line)
		if line:find('"t":"lookup"', 1, true) then
			local name = line:match('"name":"([^"]*)"') or "?"
			note("Armory lookup for " .. name .. " (written to the log for the companion)")
		end
	end,
}
InviteUnit = C_PartyInfo.InviteUnit

local function whisper(text, chatType, _, target)
	note("To [" .. tostring(target or chatType) .. "]: " .. tostring(text))
	if chatType == "WHISPER" and target then
		C_Timer.After(0, function() W.fire("CHAT_MSG_WHISPER_INFORM", text, target) end)
	end
end
C_ChatInfo = { SendChatMessage = whisper }
SendChatMessage = whisper
function ChatFrame_SendTell(name) note("A whisper to " .. tostring(name) .. " would open in the chat box") end
ChatFrameUtil = { SendTell = ChatFrame_SendTell }

-------------------------------------------------------------------------------
-- Group finder
-------------------------------------------------------------------------------
local activities, byCategory = {}, {}
for _, a in ipairs(FX.activities) do
	activities[a.id] = {
		fullName = a.name, shortName = a.short or a.name, categoryID = a.category,
		minLevelSuggestion = a.min or 0, maxLevelSuggestion = a.max or 0, minLevel = a.min or 0, maxLevel = a.max or 0,
		maxNumPlayers = a.players or 5, displayType = 1, orderIndex = a.id,
	}
	byCategory[a.category] = byCategory[a.category] or {}
	table.insert(byCategory[a.category], a.id)
end

-- small repeatable random generator, so the list is the same after every reload
-- (kept small: Fengari integers are 32 bit)
local seed = 4242
local function rnd(n)
	seed = (seed * 75 + 74) % 65537
	return seed % n + 1
end
local function pick(list) return list[rnd(#list)] end

local ROLE_FOR = {
	WARRIOR = { "TANK", "DAMAGER" }, PALADIN = { "HEALER", "TANK", "DAMAGER" }, HUNTER = { "DAMAGER" }, ROGUE = { "DAMAGER" },
	PRIEST = { "HEALER", "DAMAGER" }, SHAMAN = { "HEALER", "DAMAGER" }, MAGE = { "DAMAGER" }, WARLOCK = { "DAMAGER" },
	DRUID = { "HEALER", "TANK", "DAMAGER" },
}
local HORDE = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local ALLIANCE = { "WARRIOR", "HUNTER", "ROGUE", "PRIEST", "PALADIN", "MAGE", "WARLOCK", "DRUID" }
local function lfgRoles(list)
	local r = { tank = false, healer = false, dps = false }
	for _, role in ipairs(list) do
		if role == "TANK" then r.tank = true elseif role == "HEALER" then r.healer = true else r.dps = true end
	end
	return r
end

local listings = {}
local function addListing(l)
	l.id = #listings + 1
	listings[l.id] = l
end
for _, l in ipairs(FX.listings or {}) do
	local members = l.members or { { name = l.name, class = l.class, level = l.level, zone = l.zone } }
	members[1].leader = true
	for _, m in ipairs(members) do m.lfg = m.lfg or l.roles or lfgRoles(ROLE_FOR[m.class] or { "DAMAGER" }) end
	addListing({
		members = members, activities = l.activities or {}, comment = l.comment or "", age = l.age or 0,
		playstyle = l.playstyle or 0, delisted = l.delisted, friends = l.friends or 0, guild = l.guild or 0,
		newPlayerFriendly = l.newPlayerFriendly,
	})
end
do
	local classes = P.faction == "Alliance" and ALLIANCE or HORDE
	local used = {}
	local function member(level)
		local class = pick(classes)
		local name
		repeat name = pick(FX.names) .. (rnd(4) == 1 and pick({ "x", "qt", "jr", "lol" }) or "") until not used[name]
		used[name] = true
		local roles = ROLE_FOR[class]
		local can = { roles[1] }
		if #roles > 1 and rnd(2) == 1 then can[2] = roles[2] end
		return { name = name, class = class, level = level, zone = pick(FX.zones), role = can[1], lfg = lfgRoles(can) }
	end
	for _ = 1, FX.randomListings or 0 do
		local act = FX.activities[rnd(#FX.activities)]
		local lo, hi = act.min or 1, act.max or 60
		local size = rnd(3) == 1 and (1 + rnd(math.min(4, (act.players or 5) - 1))) or 1
		local members = {}
		for i = 1, size do members[i] = member(lo + rnd(math.max(1, hi - lo + 1)) - 1) end
		members[1].leader = true
		local acts = { act.id }
		if rnd(3) == 1 then
			local other = byCategory[act.category][rnd(#byCategory[act.category])]
			if other ~= act.id then acts[2] = other end
		end
		addListing({
			members = members, activities = acts, comment = pick(FX.comments), age = rnd(1500),
			playstyle = rnd(5) - 1, friends = rnd(14) == 1 and 1 or 0, guild = rnd(11) == 1 and 1 or 0,
			newPlayerFriendly = rnd(6) == 1,
		})
	end
end

local active, lastSearch = nil, nil
local SELF_ID = 100000

local function selfListing()
	if not active then return nil end
	return {
		id = SELF_ID, hasSelf = true, activities = active.activityIDs, comment = active.comment or "", age = math.floor(W.now - active.at),
		playstyle = active.generalPlaystyle or 0, friends = 0, guild = 0, newPlayerFriendly = active.newPlayerFriendly,
		members = { { name = P.name, class = P.class, level = P.level, zone = "Orgrimmar", leader = true, lfg = P.roles } },
	}
end
local function getListing(id)
	if id == SELF_ID then return selfListing() end
	return listings[id]
end

local function playerInfo(m)
	return {
		name = m.name, classFilename = m.class, className = CLASS_NAMES[m.class], level = m.level, areaName = m.zone or "",
		assignedRole = m.role or "NONE", isLeader = m.leader or false, lfgRoles = m.lfg,
	}
end

C_LFGList = {}
function C_LFGList.GetAvailableCategories()
	local out = {}
	for _, c in ipairs(FX.categories) do out[#out + 1] = c.id end
	return out
end
function C_LFGList.GetLfgCategoryInfo(id)
	for _, c in ipairs(FX.categories) do
		if c.id == id then return { name = c.name, separateRecommended = false, autoChooseActivity = false } end
	end
end
function C_LFGList.GetAvailableActivities(categoryID)
	local out = {}
	for _, id in ipairs(byCategory[categoryID] or {}) do out[#out + 1] = id end
	return out
end
function C_LFGList.GetActivityInfoTable(id) return activities[id] end
function C_LFGList.RequestAvailableActivities()
	C_Timer.After(0.1, function() W.fire("LFG_LIST_AVAILABILITY_UPDATE") end)
end
function C_LFGList.Search(categoryID, _, _, _, _, _, activityIDs)
	lastSearch = { category = categoryID, activities = {} }
	for _, id in ipairs(activityIDs or {}) do lastSearch.activities[id] = true end
	C_Timer.After(FX.searchDelay or 0.5, function() W.fire("LFG_LIST_SEARCH_RESULTS_RECEIVED") end)
end
function C_LFGList.GetFilteredSearchResults()
	local out = {}
	if not lastSearch then return 0, out end
	local function wanted(l)
		for _, id in ipairs(l.activities) do
			local a = activities[id]
			if a and a.categoryID == lastSearch.category and (next(lastSearch.activities) == nil or lastSearch.activities[id]) then return true end
		end
		return false
	end
	local mine = selfListing()
	if mine and wanted(mine) then out[#out + 1] = SELF_ID end
	for id, l in ipairs(listings) do
		if wanted(l) then out[#out + 1] = id end
	end
	return #out, out
end
C_LFGList.GetSearchResults = C_LFGList.GetFilteredSearchResults
function C_LFGList.GetSearchResultInfo(id)
	local l = getListing(id)
	if not l then return nil end
	local leader = l.members[1]
	return {
		searchResultID = id, leaderName = leader.name, numMembers = #l.members, hasSelf = l.hasSelf or false,
		isDelisted = l.delisted or false, age = l.age, comment = l.comment, activityIDs = l.activities,
		generalPlaystyle = l.playstyle, newPlayerFriendly = l.newPlayerFriendly or false,
		numBNetFriends = 0, numCharFriends = l.friends, numGuildMates = l.guild, requiredItemLevel = 0,
	}
end
function C_LFGList.GetSearchResultLeaderInfo(id)
	local l = getListing(id)
	return l and playerInfo(l.members[1])
end
function C_LFGList.GetSearchResultPlayerInfo(id, i)
	local l = getListing(id)
	return l and l.members[i] and playerInfo(l.members[i])
end
function C_LFGList.GetSearchResultMemberCounts(id)
	local l = getListing(id)
	if not l then return nil end
	local c = { TANK = 0, HEALER = 0, DAMAGER = 0, NOROLE = 0 }
	for _, m in ipairs(l.members) do
		local role = m.role or "NOROLE"
		c[role] = (c[role] or 0) + 1
	end
	c.TANK_REMAINING = math.max(0, 1 - c.TANK)
	c.HEALER_REMAINING = math.max(0, 1 - c.HEALER)
	c.DAMAGER_REMAINING = math.max(0, 3 - c.DAMAGER)
	return c
end
function C_LFGList.HasActiveEntryInfo() return active ~= nil end
function C_LFGList.GetActiveEntryInfo()
	if not active then return nil end
	return {
		activityIDs = active.activityIDs, newPlayerFriendly = active.newPlayerFriendly, generalPlaystyle = active.generalPlaystyle,
		voiceMode = active.voiceMode, comment = active.comment or "", duration = 1800, autoAccept = false, privateGroup = false,
		questID = nil, requiredItemLevel = 0,
	}
end
local function listingChanged(created)
	C_Timer.After(0.1, function() W.fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", created) end)
end
function C_LFGList.CreateListing(info)
	active = { at = W.now }
	for k, v in pairs(info) do active[k] = v end
	listingChanged(true)
	return true
end
function C_LFGList.UpdateListing(info)
	if not active then return false end
	for k, v in pairs(info) do active[k] = v end
	listingChanged(false)
	return true
end
function C_LFGList.RemoveListing()
	active = nil
	listingChanged(false)
end

C_LFGListRoles = {}
function C_LFGListRoles.GetRoles() return { tank = P.roles.tank, healer = P.roles.healer, dps = P.roles.dps } end
function C_LFGListRoles.SetRoles(r)
	P.roles = { tank = r.tank and true or false, healer = r.healer and true or false, dps = r.dps and true or false }
	C_Timer.After(0.05, function() W.fire("LFG_LIST_ROLE_UPDATE") end)
	return true
end
function GetLFGRoles() return false, P.roles.tank, P.roles.healer, P.roles.dps end

-------------------------------------------------------------------------------
-- /who
-------------------------------------------------------------------------------
local whoResults = {}
C_FriendList = {}
function C_FriendList.SetWhoToUi() end
function C_FriendList.SendWho(text)
	text = tostring(text or ""):lower()
	local lo, hi = text:match("(%d+)%-(%d+)")
	lo, hi = tonumber(lo), tonumber(hi)
	local words = {}
	local rest = text:gsub("%d+%-%d+", ""):gsub('%a%-"([^"]*)"', function(w) words[#words + 1] = w; return "" end)
	for w in rest:gmatch("%S+") do words[#words + 1] = w end
	whoResults = {}
	for _, p in ipairs(FX.who or {}) do
		local hay = (p.name .. " " .. (p.guild or "") .. " " .. (p.zone or "") .. " " .. (CLASS_NAMES[p.class] or "") .. " " .. (p.race or "")):lower()
		local ok = not lo or (p.level >= lo and p.level <= hi)
		for _, w in ipairs(words) do
			if not hay:find(w, 1, true) then ok = false end
		end
		if ok then whoResults[#whoResults + 1] = p end
	end
	C_Timer.After(0.4, function() W.fire("WHO_LIST_UPDATE") end)
end
function C_FriendList.GetNumWhoResults() return #whoResults, #whoResults end
function C_FriendList.GetWhoInfo(i)
	local p = whoResults[i]
	if not p then return nil end
	return {
		fullName = p.name, fullGuildName = p.guild or "", level = p.level, raceStr = p.race or "",
		classStr = CLASS_NAMES[p.class] or "", filename = p.class, area = p.zone or "", gender = 2,
	}
end
function C_FriendList.AddFriend(name) note(tostring(name) .. " added to friends") end
function C_FriendList.GetNumFriends() return 0 end
SendWho = C_FriendList.SendWho

-------------------------------------------------------------------------------
-- Preview controls (the toolbar on the page calls these)
-------------------------------------------------------------------------------
function W.setState(key, value)
	if key == "inGroup" then
		P.inGroup = value
		W.fire("GROUP_ROSTER_UPDATE")
		W.fire("PARTY_LEADER_CHANGED")
	elseif key == "isLeader" then
		P.isLeader = value
		W.fire("PARTY_LEADER_CHANGED")
		W.fire("GROUP_ROSTER_UPDATE")
	elseif key == "inCombat" then
		P.inCombat = value
		W.fire(value and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
	end
	W.touch()
end
