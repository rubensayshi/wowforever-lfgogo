-- The game's global API and fake game data for the preview stub (stub.lua).
-- Scenes change the data through S (S.activeEntry, S.inGroup, S.results ...).

local S = _G.S
local unpack = unpack or table.unpack

-------------------------------------------------------------------------------
-- Lua extras the client has
-------------------------------------------------------------------------------
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
tinsert, tremove, tContains = table.insert, table.remove, function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
unpack = unpack or table.unpack
format, strfind, strsub, strlen, strlower, strupper, strrep, gsub = string.format, string.find, string.sub, string.len, string.lower, string.upper, string.rep, string.gsub
strbyte, strchar, strmatch, gmatch = string.byte, string.char, string.match, string.gmatch
floor, ceil, abs, max, min, mod = math.floor, math.ceil, math.abs, math.max, math.min, math.fmod
sqrt, sin, cos, random = math.sqrt, math.sin, math.cos, math.random
function strtrim(s) return (s or ""):gsub("^%s+", ""):gsub("%s+$", "") end
function strsplit(sep, s, n)
	local out, pat = {}, "([^" .. sep .. "]*)"
	for piece in ((s or "") .. sep):gmatch(pat .. sep) do out[#out + 1] = piece end
	return unpack(out)
end
function strjoin(sep, ...) return table.concat({ ... }, sep) end
function strlenutf8(s) local _, n = (s or ""):gsub("[^\128-\191]", ""); return n end
function CopyTable(t) local o = {}; for k, v in pairs(t) do o[k] = type(v) == "table" and CopyTable(v) or v end; return o end
function Mixin(o, ...) for i = 1, select("#", ...) do for k, v in pairs(select(i, ...) or {}) do o[k] = v end end return o end
function CreateFromMixins(...) return Mixin({}, ...) end
function issecretvalue() return false end
function issecrettable() return false end
function canaccessvalue() return true end
function securecall(fn, ...) if type(fn) == "string" then fn = _G[fn] end return fn(...) end
function securecallfunction(fn, ...) return fn(...) end
function geterrorhandler() return function(e) io.stderr:write("error: " .. tostring(e) .. "\n") end end
function seterrorhandler() end
function debugstack() return "" end
function hooksecurefunc(a, b, c)
	local tbl, name, fn = _G, a, b
	if type(a) == "table" then tbl, name, fn = a, b, c end
	local orig = tbl[name]
	if type(orig) ~= "function" then
		io.stderr:write("hooksecurefunc: no function " .. tostring(name) .. "\n")
		return
	end
	tbl[name] = function(...)
		local r = { orig(...) }
		fn(...)
		return unpack(r)
	end
end
function print(...)
	local parts = {}
	for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
	local line = table.concat(parts, " ")
	S.prints[#S.prints + 1] = line
end

-------------------------------------------------------------------------------
-- Client constants
-------------------------------------------------------------------------------
RAID_CLASS_COLORS = {}
for k, c in pairs({
	WARRIOR = { 0.78, 0.61, 0.43 }, PALADIN = { 0.96, 0.55, 0.73 }, HUNTER = { 0.67, 0.83, 0.45 },
	ROGUE = { 1, 0.96, 0.41 }, PRIEST = { 1, 1, 1 }, SHAMAN = { 0, 0.44, 0.87 },
	MAGE = { 0.25, 0.78, 0.92 }, WARLOCK = { 0.53, 0.53, 0.93 }, DRUID = { 1, 0.49, 0.04 },
}) do
	RAID_CLASS_COLORS[k] = { r = c[1], g = c[2], b = c[3], colorStr = string.format("ff%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255),
		GetRGB = function(self) return self.r, self.g, self.b end }
end
CLASS_SORT_ORDER = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
LOCALIZED_CLASS_NAMES_MALE = { WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid" }
LOCALIZED_CLASS_NAMES_FEMALE = LOCALIZED_CLASS_NAMES_MALE
CLASS_ICON_TCOORDS = {
	WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
	DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
	PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}
QuestDifficultyColors = {
	impossible = { r = 1, g = 0.1, b = 0.1 }, verydifficult = { r = 1, g = 0.5, b = 0.25 },
	difficult = { r = 1, g = 1, b = 0 }, standard = { r = 0.25, g = 0.75, b = 0.25 },
	trivial = { r = 0.5, g = 0.5, b = 0.5 }, header = { r = 0.7, g = 0.7, b = 0.7 },
}
NORMAL_FONT_COLOR = { r = 1, g = 0.82, b = 0, GetRGB = function() return 1, 0.82, 0 end }
HIGHLIGHT_FONT_COLOR = { r = 1, g = 1, b = 1, GetRGB = function() return 1, 1, 1 end }
GRAY_FONT_COLOR = { r = 0.5, g = 0.5, b = 0.5, GetRGB = function() return 0.5, 0.5, 0.5 end }
ChatTypeInfo = { WHISPER = { r = 1, g = 0.5, b = 1 }, SYSTEM = { r = 1, g = 1, b = 0 } }
SOUNDKIT = setmetatable({}, { __index = function() return 1 end })
Enum = {
	LFGEntryGeneralPlaystyle = { None = 0, Learning = 1, FunRelaxed = 2, FunSerious = 3, Expert = 4 },
	LFGEntryVoiceMode = { None = 0, Discord = 1, Legacy = 2, Custom = 3 },
	SocialWhoOrigin = { Unknown = 0, Social = 1, Chat = 2, Item = 3 },
	VoiceProviderID = { Blizzard = 0, Discord = 1 },
	LFGListFilter = { Recommended = 1, NotRecommended = 2, PvE = 4, PvP = 8 },
}
local PLAYSTYLE_NAMES = { [1] = "Learning/Progression", [2] = "Fun (Relaxed)", [3] = "Fun (Serious)", [4] = "Expert" }
function GetGeneralPlaystyleString(v) return PLAYSTYLE_NAMES[v] or "" end
ROLE_POLL, NONE, VOICE_CHAT = "Role Check", "None", "Voice Chat"
VOICE_CHAT_MODE_NONE, VOICE_CHAT_MODE_DISCORD, VOICE_CHAT_MODE_LEGACY, VOICE_CHAT_MODE_CUSTOM = "None", "Discord", "In-game voice", "Other"
ERR_LFG_ROLE_CHECK_ONLY_LEADER = "Only the group leader can start a role check."
TANK, HEALER, DAMAGER = "Tank", "Healer", "Damage"
OKAY, CANCEL, ACCEPT, DECLINE, CLOSE = "Okay", "Cancel", "Accept", "Decline", "Close"
UISpecialFrames = {}
SlashCmdList = {}
hash_SlashCmdList = {}
BackdropTemplateMixin = {}
BACKDROP_TOOLTIP_16_16_5555 = { bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 }
StaticPopupDialogs = {}
WOW_PROJECT_ID, WOW_PROJECT_CLASSIC, WOW_PROJECT_MAINLINE = 2, 2, 1

function CreateColor(r, g, b, a)
	return { r = r, g = g, b = b, a = a or 1, GetRGB = function(s) return s.r, s.g, s.b end, GetRGBA = function(s) return s.r, s.g, s.b, s.a end }
end
NineSliceUtil = {
	ApplyLayoutByName = function(f, name) f.__nine = name; f.__nineShown = true end,
	ApplyLayout = function(f) f.__nine = "custom"; f.__nineShown = true end,
	ShowLayout = function(f) f.__nineShown = true end,
	HideLayout = function(f) f.__nineShown = false end,
}

-------------------------------------------------------------------------------
-- Player, group, client
-------------------------------------------------------------------------------
S.player = { name = "Testchar", realm = "Soulseeker", level = 30, class = "HUNTER", className = "Hunter", race = "Orc", faction = "Horde" }
S.inGroup, S.isLeader, S.inCombat = false, false, false
S.roles = { tank = false, healer = false, dps = true }
S.locale = "enUS"
function UnitName(u) if u == "player" then return S.player.name, nil end return nil end
function UnitFullName(u) if u == "player" then return S.player.name, S.player.realm end end
function UnitLevel(u) if u == "player" then return S.player.level end return 0 end
function UnitClass(u) if u == "player" then return S.player.className, S.player.class, 3 end end
function UnitRace(u) if u == "player" then return S.player.race, S.player.race end end
function UnitFactionGroup() return S.player.faction, S.player.faction end
function UnitGUID(u) if u == "player" then return "Player-1-0001" end end
function UnitExists(u) return u == "player" end
function UnitIsGroupLeader(u) return u == "player" and S.isLeader end
function UnitIsGroupAssistant() return false end
function UnitInParty(u) return u == "player" end
function UnitIsConnected() return true end
function UnitAffectingCombat() return S.inCombat end
function IsInGroup() return S.inGroup end
function IsInRaid() return false end
function GetNumGroupMembers() return S.inGroup and 2 or 0 end
function InCombatLockdown() return S.inCombat end
function GetRealmName() return S.player.realm end
function GetNormalizedRealmName() return S.player.realm end
function GetLocale() return S.locale end
function GetCurrentRegion() return 1 end
function GetCurrentRegionName() return "US" end
function GetBuildInfo() return "1.15.8", "65000", "Dec 1 2026", 11508 end
function IsInGuild() return false end
function GetGuildInfo() return nil end
function Ambiguate(name, _) return (name or ""):gsub("%-.*$", "") end
function GetBindingKey(cmd) if cmd == "TOGGLEGROUPFINDER" or cmd == "TOGGLELFGPARENT" then return "I" end end
function ClearOverrideBindings() end
function SetOverrideBinding() end
function SetOverrideBindingClick() end
function PlaySound() return true end
function PlaySoundFile() return true end
function StopSound() end
function IsControlKeyDown() return false end
function IsShiftKeyDown() return false end
function IsAltKeyDown() return false end
function IsMetaKeyDown() return false end
function IsModifierKeyDown() return false end
function GetMouseFocus() return S.hovered end
function GetMouseFoci() return { S.hovered } end
function HideUIPanel(f) if f then f:Hide() end end
function ShowUIPanel(f) if f then f:Show() end end
function ToggleFrame(f) if f then f:SetShown(not f:IsShown()) end end
function CloseDropDownMenus() end
function StaticPopup_Show() end
function StaticPopup_Hide() end
function StaticPopup_FindVisible() return nil end
function StaticPopup_Visible() return nil end
function EnumerateFrames(cur)
	if not cur then return S.frames[1] end
	for i, f in ipairs(S.frames) do if f == cur then return S.frames[i + 1] end end
end
function InitiateRolePoll() end
function InviteUnit(n) S.invited = n end
function SendChatMessage(text, kind, _, target) S.sentChat = { text, kind, target } end
function ChatFrame_SendTell(n) S.tellTo = n end
function ChatFrame_OpenChat() end
function ChatFrame_AddMessageEventFilter() end
function ChatFrame_RemoveMessageEventFilter() end
ChatFrameUtil = { SendTell = function(n) S.tellTo = n end, OpenChat = function() end }
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) S.prints[#S.prints + 1] = m end }
function GetRealZoneText() return "Orgrimmar" end
function GetZoneText() return "Orgrimmar" end
function GetSubZoneText() return "" end
function GetScreenWidth() return S.W end
function GetScreenHeight() return S.H end
function GetAddOnMetadata(addon, key) local a = S.addons[addon]; return a and a.meta[key] end
function IsAddOnLoaded(n) return S.addons[n] ~= nil end
function LoadAddOn() return false, "MISSING" end
function GetNumAddOns() return 0 end

C_AddOns = {
	GetAddOnMetadata = GetAddOnMetadata, IsAddOnLoaded = IsAddOnLoaded,
	LoadAddOn = LoadAddOn, GetNumAddOns = GetNumAddOns, EnableAddOn = function() end,
}
C_ChatInfo = { SendChatMessage = SendChatMessage, RegisterAddonMessagePrefix = function() return true end, SendAddonMessage = function() end }
C_PartyInfo = { InviteUnit = InviteUnit, LeaveParty = function() end }
C_Texture = { GetAtlasInfo = function(a) if type(a) == "string" and a ~= "" then return { width = 16, height = 16, file = a } end end }
C_Map = { GetAreaInfo = function() return nil end, GetBestMapForUnit = function() return 1411 end, GetMapInfo = function() return nil end }
C_VoiceChat = { GetActiveChannelID = function() return nil end }
C_GuildInfo = { GetGuildTabardInfo = function() return nil end }
C_Log = { LogMessage = function(msg)
	S.logCount = S.logCount + 1
	if not tostring(msg):match("^~LFGB0") and #S.logLines < 500 then S.logLines[#S.logLines + 1] = msg end
end }
C_CVar = { GetCVar = function() return nil end, SetCVar = function() end, GetCVarBool = function() return false end }
function GetCVar() return nil end
function SetCVar() end
C_Timer = C_Timer
C_BattleNet = { GetFriendAccountInfo = function() return nil end }
function BNGetNumFriends() return 0, 0 end
C_PlayerInfo = { GetClass = function() return "Hunter", "HUNTER", 3 end }

-------------------------------------------------------------------------------
-- Group finder data
-------------------------------------------------------------------------------
local CATS = {
	{ id = 2, name = "Dungeons" }, { id = 114, name = "Raids" }, { id = 116, name = "Quests & Zones" },
}
-- id = { fullName, shortName, min, max, category, mapID, maxPlayers }
local ACT = {
	[801] = { "Ragefire Chasm", "RFC", 13, 18, 2, 389 },
	[802] = { "Wailing Caverns", "WC", 17, 24, 2, 43 },
	[803] = { "The Deadmines", "DM", 17, 26, 2, 36 },
	[804] = { "Shadowfang Keep", "SFK", 22, 30, 2, 33 },
	[805] = { "Blackfathom Deeps", "BFD", 24, 32, 2, 48 },
	[806] = { "The Stockade", "Stocks", 24, 32, 2, 34 },
	[807] = { "Gnomeregan", "Gnomer", 29, 38, 2, 90 },
	[808] = { "Razorfen Kraul", "RFK", 29, 38, 2, 47 },
	[809] = { "Scarlet Monastery: Graveyard", "SM GY", 28, 38, 2, 189 },
	[810] = { "Scarlet Monastery: Library", "SM Lib", 29, 39, 2, 189 },
	[811] = { "Scarlet Monastery: Armory", "SM Arm", 32, 42, 2, 189 },
	[812] = { "Scarlet Monastery: Cathedral", "SM Cath", 35, 45, 2, 189 },
	[813] = { "Razorfen Downs", "RFD", 37, 46, 2, 129 },
	[814] = { "Uldaman", "Ulda", 41, 51, 2, 70 },
	[815] = { "Zul'Farrak", "ZF", 42, 54, 2, 209 },
	[816] = { "Maraudon", "Mara", 46, 55, 2, 349 },
	[817] = { "The Temple of Atal'Hakkar", "ST", 50, 60, 2, 109 },
	[818] = { "Blackrock Depths", "BRD", 52, 60, 2, 230 },
	[819] = { "Lower Blackrock Spire", "LBRS", 55, 60, 2, 229 },
	[820] = { "Dire Maul - East", "DM East", 55, 60, 2, 429 },
	[821] = { "Scholomance", "Scholo", 58, 60, 2, 289 },
	[822] = { "Stratholme", "Strat", 58, 60, 2, 329 },
	[901] = { "Molten Core", "MC", 60, 60, 114, 409, 40 },
	[902] = { "Onyxia's Lair", "Ony", 60, 60, 114, 249, 40 },
	[903] = { "Zul'Gurub", "ZG", 60, 60, 114, 309, 20 },
	[904] = { "Blackwing Lair", "BWL", 60, 60, 114, 469, 40 },
	[905] = { "Ruins of Ahn'Qiraj", "AQ20", 60, 60, 114, 509, 20 },
	[951] = { "Elite quests: The Barrens", "Barrens", 15, 25, 116, nil },
	[952] = { "Elite quests: Stranglethorn Vale", "STV", 30, 45, 116, nil },
	[953] = { "Elite quests: Arathi Highlands", "Arathi", 30, 40, 116, nil },
}
S.activities = ACT

-- results: leader first in members
local function P(name, class, level, role, area, roles)
	return { name = name, class = class, level = level, role = role, area = area, roles = roles }
end
S.resultData = {
	{ id = 1, acts = { 810, 809 }, age = 260, style = 2, comment = "LF2M dps for SM Lib/GY, have tank + heals", members = {
		P("Thrallgar", "WARRIOR", 31, "TANK", "Tirisfal Glades"), P("Mendi", "PRIEST", 30, "HEALER", "Tirisfal Glades"), P("Zapzorp", "MAGE", 29, "DAMAGER", "Undercity") } },
	{ id = 2, acts = { 808 }, age = 95, style = 1, comment = "need tank, first time here", friends = 1, members = {
		P("Felhoof", "DRUID", 33, "HEALER", "The Barrens"), P("Grimtusk", "HUNTER", 32, "DAMAGER", "The Barrens") } },
	{ id = 3, acts = { 805 }, age = 45, style = 2, comment = "rogue lf bfd", members = {
		P("Shadowstep", "ROGUE", 30, nil, "Ashenvale", { dps = true }) } },
	{ id = 4, acts = { 804, 806 }, age = 610, style = 3, comment = "", members = {
		P("Holyfrank", "PALADIN", 29, nil, "Hillsbrad Foothills", { tank = true, healer = true }) } },
	{ id = 5, acts = { 807 }, age = 1250, style = 1, comment = "Gnomer quests, can share Grime-Encrusted Ring", members = {
		P("Sparkplug", "MAGE", 31, nil, "Dun Morogh", { dps = true }) } },
	{ id = 6, acts = { 811 }, age = 180, style = 4, comment = "Armory spam, know the pulls. 1 dps", members = {
		P("Ironbeard", "WARRIOR", 34, "TANK", "Tirisfal Glades"), P("Lightbringer", "PALADIN", 33, "HEALER", "Tirisfal Glades"),
		P("Arrowsmith", "HUNTER", 34, "DAMAGER", "Western Plaguelands"), P("Pyroblast", "MAGE", 33, "DAMAGER", "Tirisfal Glades") } },
	{ id = 7, acts = { 804 }, age = 75, style = 2, comment = "lf group sfk, have summons", members = {
		P("Dotsalot", "WARLOCK", 28, nil, "Silverpine Forest", { dps = true }) } },
	{ id = 8, acts = { 808, 802 }, age = 2100, style = 2, comment = "resto or enh, whatever you need", members = {
		P("Totemtom", "SHAMAN", 30, nil, "The Barrens", { healer = true, dps = true }) } },
	{ id = 9, acts = { 806 }, age = 3900, style = 1, comment = "stocks run", delisted = true, members = {
		P("Oldnews", "PRIEST", 27, nil, "Stormwind City", { healer = true }) } },
	{ id = 10, acts = { 809, 810 }, age = 30, style = 2, comment = "any role, guild run later", guild = 1, members = {
		P("Barkskin", "DRUID", 31, nil, "Tirisfal Glades", { tank = true, healer = true, dps = true }) } },
	{ id = 11, acts = { 809 }, age = 400, style = 2, comment = "", self = true, members = {
		P("Testchar", "HUNTER", 30, nil, "Orgrimmar", { dps = true }) } },
	{ id = 12, acts = { 813, 814 }, age = 820, style = 3, comment = "RFD then Uldaman, need tank + healer", members = {
		P("Stabbystab", "ROGUE", 37, "DAMAGER", "Thousand Needles"), P("Healbot", "PRIEST", 38, "HEALER", "The Barrens") } },
	{ id = 13, acts = { 805, 802 }, age = 150, style = 1, comment = "new to the game, any help welcome", npf = true, members = {
		P("Moonfire", "DRUID", 26, nil, "Stonetalon Mountains", { healer = true, dps = true }) } },
	{ id = 14, acts = { 811, 812 }, age = 55, style = 3, comment = "Tank LF SM Arm/Cath group", members = {
		P("Tankenstein", "WARRIOR", 33, nil, "Tirisfal Glades", { tank = true }) } },
	{ id = 15, acts = { 903 }, age = 5400, style = 3, comment = "ZG fresh, need all, SR mount", members = {
		P("Raidlead", "PRIEST", 60, "HEALER", "Stranglethorn Vale"), P("Gorebash", "WARRIOR", 60, "TANK", "Stranglethorn Vale"),
		P("Hexxa", "WARLOCK", 60, "DAMAGER", "Stranglethorn Vale"), P("Sneakz", "ROGUE", 60, "DAMAGER", "Booty Bay"),
		P("Frostnip", "MAGE", 60, "DAMAGER", "Stranglethorn Vale"), P("Natureboy", "DRUID", 60, "HEALER", "Orgrimmar"),
		P("Earthshock", "SHAMAN", 60, "HEALER", "Stranglethorn Vale"), P("Bowtime", "HUNTER", 60, "DAMAGER", "Stranglethorn Vale") } },
	{ id = 16, acts = { 816 }, age = 330, style = 2, comment = "Mara princess run", members = {
		P("Kalimdorian", "HUNTER", 47, nil, "Desolace", { dps = true }) } },
}

S.activeEntry = { activityIDs = { 809 }, generalPlaystyle = 2, newPlayerFriendly = false, voiceMode = 0 }
S.searches = {}

local function resultById(id)
	for _, r in ipairs(S.resultData) do if r.id == id then return r end end
end

C_LFGList = {}
function C_LFGList.GetAvailableCategories() local out = {}; for _, c in ipairs(CATS) do out[#out + 1] = c.id end; return out end
function C_LFGList.GetLfgCategoryInfo(id) for _, c in ipairs(CATS) do if c.id == id then return { name = c.name, searchPromptOverride = nil } end end end
function C_LFGList.GetCategoryInfo(id) local c = C_LFGList.GetLfgCategoryInfo(id); return c and c.name end
function C_LFGList.GetAvailableActivities(cat)
	local out = {}
	for id, a in pairs(ACT) do if not cat or a[5] == cat then out[#out + 1] = id end end
	table.sort(out)
	return out
end
function C_LFGList.GetActivityInfoTable(id)
	local a = ACT[id]
	if not a then return nil end
	return { fullName = a[1], shortName = a[2], minLevelSuggestion = a[3], maxLevelSuggestion = a[4], minLevel = a[3],
		categoryID = a[5], mapID = a[6], maxNumPlayers = a[7] or 5, isMythicPlusActivity = false }
end
function C_LFGList.GetActivityFullName(id) local a = ACT[id]; return a and a[1] end
function C_LFGList.RequestAvailableActivities() end
function C_LFGList.HasActiveEntryInfo() return S.activeEntry ~= nil end
function C_LFGList.GetActiveEntryInfo() return S.activeEntry end
function C_LFGList.Search(cat, a, b, langs, c, d, acts) S.searches[#S.searches + 1] = { cat = cat, langs = langs, acts = acts } end
function C_LFGList.GetFilteredSearchResults()
	local ids = {}
	for _, r in ipairs(S.resultData) do ids[#ids + 1] = r.id end
	return #ids, ids
end
C_LFGList.GetSearchResults = C_LFGList.GetFilteredSearchResults
function C_LFGList.GetSearchResultInfo(id)
	local r = resultById(id)
	if not r then return nil end
	return { searchResultID = id, leaderName = r.members[1].name, numMembers = #r.members, hasSelf = r.self or false,
		isDelisted = r.delisted or false, age = r.age, comment = r.comment, activityIDs = r.acts, generalPlaystyle = r.style,
		newPlayerFriendly = r.npf or false, numBNetFriends = 0, numCharFriends = r.friends or 0, numGuildMates = r.guild or 0,
		voiceChat = "", isWarMode = false, autoAccept = false, requiredItemLevel = 0 }
end
local function rolesOf(m) local r = m.roles or {}; return { tank = r.tank or false, healer = r.healer or false, dps = r.dps or false } end
function C_LFGList.GetSearchResultLeaderInfo(id)
	local r = resultById(id)
	if not r then return nil end
	local m = r.members[1]
	return { name = m.name, classFilename = m.class, className = LOCALIZED_CLASS_NAMES_MALE[m.class], level = m.level,
		areaName = m.area, lfgRoles = rolesOf(m), isLeader = true }
end
function C_LFGList.GetSearchResultPlayerInfo(id, i)
	local r = resultById(id)
	local m = r and r.members[i]
	if not m then return nil end
	return { name = m.name, classFilename = m.class, className = LOCALIZED_CLASS_NAMES_MALE[m.class], level = m.level,
		assignedRole = m.role or (#r.members == 1 and nil) or "DAMAGER", isLeader = i == 1, areaName = m.area, lfgRoles = rolesOf(m) }
end
function C_LFGList.GetSearchResultMemberInfo(id, i)
	local p = C_LFGList.GetSearchResultPlayerInfo(id, i)
	if p then return p.assignedRole, p.classFilename, p.className, nil, p.level, p.areaName end
end
function C_LFGList.GetSearchResultMemberCounts(id)
	local r = resultById(id)
	if not r then return nil end
	local c = { TANK = 0, HEALER = 0, DAMAGER = 0 }
	for _, m in ipairs(r.members) do local role = m.role or "DAMAGER"; c[role] = c[role] + 1 end
	local max = (ACT[r.acts[1]] and ACT[r.acts[1]][7]) or 5
	if max <= 5 then
		c.TANK_REMAINING = math.max(0, 1 - c.TANK)
		c.HEALER_REMAINING = math.max(0, 1 - c.HEALER)
		c.DAMAGER_REMAINING = math.max(0, 3 - c.DAMAGER)
	else
		c.TANK_REMAINING, c.HEALER_REMAINING, c.DAMAGER_REMAINING = 2, 3, max - #r.members - 5
	end
	return c
end
function C_LFGList.CreateListing(t) S.activeEntry = { activityIDs = t.activityIDs, generalPlaystyle = t.generalPlaystyle, newPlayerFriendly = t.newPlayerFriendly, voiceMode = t.voiceMode }; return true end
function C_LFGList.UpdateListing(t) if S.activeEntry then for k, v in pairs(t) do S.activeEntry[k] = v end end; return true end
function C_LFGList.RemoveListing() S.activeEntry = nil end
function C_LFGList.ApplyToGroup() end
function C_LFGList.CancelApplication() end
function C_LFGList.GetApplications() return {} end
function C_LFGList.ClearSearchResults() end
function C_LFGList.GetSearchResultEncounterInfo() return nil end
function C_LFGList.ReportSearchResult() end
function C_LFGList.GetLanguageSearchFilter() return { enUS = true } end
function C_LFGList.SaveLanguageSearchFilter() end
function C_LFGList.GetAvailableLanguageSearchFilter() return { "enUS", "deDE", "frFR", "esES", "ruRU" } end
function C_LFGList.GetDefaultLanguageSearchFilter() return { enUS = true } end
function C_LFGList.CanCreateQuestGroup() return false end
function C_LFGList.IsLookingForGroupEnabled() return true end

C_LFGListRoles = {
	GetRoles = function() return { tank = S.roles.tank, healer = S.roles.healer, dps = S.roles.dps } end,
	SetRoles = function(t) S.roles = { tank = t.tank, healer = t.healer, dps = t.dps } end,
}
function GetLFGRoles() return false, S.roles.tank, S.roles.healer, S.roles.dps end
function SetLFGRoles() end

-- Fires the "search finished" event: the addon then reads the results above.
function S.results()
	S.fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	S.flush(0)
end

-------------------------------------------------------------------------------
-- Who list data
-------------------------------------------------------------------------------
local function W(name, guild, level, race, class, file, area)
	return { fullName = name, fullGuildName = guild, level = level, raceStr = race, classStr = class, filename = file, area = area }
end
S.whoData = {
	W("Thrallgar", "Blood and Thunder", 31, "Orc", "Warrior", "WARRIOR", "Tirisfal Glades"),
	W("Mendi", "Blood and Thunder", 30, "Undead", "Priest", "PRIEST", "Tirisfal Glades"),
	W("Zapzorp", "", 29, "Troll", "Mage", "MAGE", "Undercity"),
	W("Shadowstep", "Knives Out", 30, "Undead", "Rogue", "ROGUE", "Ashenvale"),
	W("Totemtom", "", 30, "Tauren", "Shaman", "SHAMAN", "The Barrens"),
	W("Dotsalot", "Fel Good Inc", 28, "Orc", "Warlock", "WARLOCK", "Silverpine Forest"),
	W("Felhoof", "Mulgore Milk Co", 33, "Tauren", "Druid", "DRUID", "The Barrens"),
	W("Grimtusk", "Mulgore Milk Co", 32, "Orc", "Hunter", "HUNTER", "The Barrens"),
	W("Benjamin Netanyahoo", "Extremely Long Guild Name Of Doom", 34, "Troll", "Hunter", "HUNTER", "Stranglethorn Vale"),
	W("Healbot", "", 38, "Undead", "Priest", "PRIEST", "The Barrens"),
	W("Ironbeard", "Blood and Thunder", 34, "Orc", "Warrior", "WARRIOR", "Tirisfal Glades"),
	W("Pyroblast", "", 33, "Undead", "Mage", "MAGE", "Tirisfal Glades"),
}
S.whoToUi = false
C_FriendList = {
	GetNumWhoResults = function() return #S.whoData, #S.whoData end,
	GetWhoInfo = function(i) return S.whoData[i] end,
	SendWho = function(text, origin)
		S.lastWho = text
		C_Timer.After(0.2, function() S.fire("WHO_LIST_UPDATE") end)
	end,
	SetWhoToUi = function(v) S.whoToUi = v end,
	AddFriend = function(n) S.friendAdded = n end,
	GetNumFriends = function() return 0 end,
	GetNumOnlineFriends = function() return 0 end,
	IsFriend = function() return false end,
	SortWho = function() end,
}
function SendWho(t) C_FriendList.SendWho(t) end
function SetWhoToUI(v) S.whoToUi = v end

-------------------------------------------------------------------------------
-- Blizzard frames an LFG addon reaches into
-------------------------------------------------------------------------------
-- The invite popup with role choices (Blizzard_GroupFinder_VanillaStyle).
LFGInvitePopup = CreateFrame("Frame", "LFGInvitePopup", UIParent, "BackdropTemplate")
LFGInvitePopup:SetFrameStrata("DIALOG")
LFGInvitePopup:SetSize(320, 132)
LFGInvitePopup:SetPoint("TOP", UIParent, "TOP", 0, -135)
LFGInvitePopup:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
	tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 } })
do
	local p = LFGInvitePopup
	p.Text = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	p.Text:SetPoint("TOP", 0, -18)
	p.Text:SetWidth(280)
	p.roles = {}
	for i, role in ipairs({ "TANK", "HEALER", "DAMAGER" }) do
		local c = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
		c:SetSize(24, 24)
		c:SetPoint("TOPLEFT", 40 + (i - 1) * 90, -46)
		local icon = c:CreateTexture(nil, "ARTWORK")
		icon:SetSize(20, 20)
		icon:SetPoint("LEFT", c, "RIGHT", 2, 0)
		icon:SetAtlas(({ TANK = "groupfinder-icon-role-large-tank", HEALER = "groupfinder-icon-role-large-heal", DAMAGER = "groupfinder-icon-role-large-dps" })[role])
		p.roles[role] = c
	end
	p.AcceptButton = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
	p.AcceptButton:SetSize(110, 22); p.AcceptButton:SetPoint("BOTTOMRIGHT", p, "BOTTOM", -6, 18); p.AcceptButton:SetText("Accept")
	p.DeclineButton = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
	p.DeclineButton:SetSize(110, 22); p.DeclineButton:SetPoint("BOTTOMLEFT", p, "BOTTOM", 6, 18); p.DeclineButton:SetText("Decline")
	p:Hide()
end
function LFGInvitePopup_Update(inviter, tank, healer, dps)
	local p = LFGInvitePopup
	p.Text:SetText(string.format("%s invites you to a group.", inviter or "?"))
	p.roles.TANK:SetEnabled(tank); p.roles.HEALER:SetEnabled(healer); p.roles.DAMAGER:SetEnabled(dps)
	p.roles.DAMAGER:SetChecked(dps)
end
-- A group invite arrives: Blizzard's popup shows, then the event fires.
function S.partyInvite(inviter, tank, healer, dps)
	LFGInvitePopup:Show()
	LFGInvitePopup_Update(inviter, tank, healer, dps)
	S.fire("PARTY_INVITE_REQUEST", inviter, false, false, false, false, false)
	S.flush(1)
end

-- Blizzard's group description box, which only Blizzard's code may submit.
LFGListingComment = CreateFrame("Frame", "LFGListingComment", UIParent)
LFGListingComment:SetSize(300, 80)
LFGListingComment:Hide()
LFGListingComment.EditBox = CreateFrame("EditBox", nil, LFGListingComment, "InputBoxTemplate")
LFGListingComment.EditBox:SetMultiLine(true)
LFGListingComment.EditBox:SetAllPoints(LFGListingComment)
LFGListingComment.EditBox:SetText("Chill SM runs, LF healer and 1 dps. Will do GY then Lib.")

-------------------------------------------------------------------------------
-- Undefined globals: nil like the client, but remembered for the report
-------------------------------------------------------------------------------
setmetatable(_G, { __index = function(_, k)
	if type(k) == "string" then S.missingGlobals[k] = true end
	return nil
end })
