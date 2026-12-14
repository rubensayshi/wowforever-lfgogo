local ADDON, M = ...
local L = M.L
_G.LfgBuddy = M

M.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"

-------------------------------------------------------------------------------
-- Saved settings
-------------------------------------------------------------------------------
local DEFAULTS = {
	theme = "classic",
	sortKey = "age",
	sortAsc = false,
	replaceBlizzard = true,
	showAllLevels = false,
	hideWords = "",           -- listings whose description has any of these words are hidden
	autoSearch = true,        -- search again on key presses / when opening (at most every 5 s)
	languages = nil,          -- [locale] = true: languages to search; nil until first set up
	category = nil,
	activities = {},          -- [activityID] = true, the search filter
	hidden = {},              -- [playerName] = true, players you hid
	contacted = {},           -- [name] = { sent = time(), replied = time() }: whispers in the last hours
	whispers = {},            -- ["Name-Realm"] = your quick whisper text, per character
	collapsed = {},           -- ["groups"|"players"] = true
	filters = {
		showGroups = true,
		showPlayers = true,
		roles = { TANK = false, HEALER = false, DAMAGER = false },
		classes = {},         -- [CLASSFILE] = true; empty means all classes
		minLevel = nil,
		maxLevel = nil,
		playstyles = {},      -- [playstyle] = true; empty means any style
		nearby = false,       -- only listings near the dungeon they are for (Nearby.lua)
		text = "",
		hideDelisted = true,
	},
	point = nil,
	size = nil,               -- { width, height } after resizing
	tutorialDone = false,
}

local function CopyDefaults(src, dst)
	if type(dst) ~= "table" then dst = {} end
	for k, v in pairs(src) do
		if type(v) == "table" then
			dst[k] = CopyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

function M.Print(msg)
	print("|cff33ccffLfgBuddy|r: " .. tostring(msg))
end

-------------------------------------------------------------------------------
-- Static data
-------------------------------------------------------------------------------
M.ROLES = { "TANK", "HEALER", "DAMAGER" }
M.ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
M.ROLE_LABEL = { TANK = L["Tank"], HEALER = L["Healer"], DAMAGER = L["Damage"] }
M.ROLE_ATLAS = {
	TANK = "groupfinder-icon-role-large-tank",
	HEALER = "groupfinder-icon-role-large-heal",
	DAMAGER = "groupfinder-icon-role-large-dps",
}

M.CLASSES = (CLASS_SORT_ORDER and #CLASS_SORT_ORDER > 0) and CLASS_SORT_ORDER
	or { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function M.ClassName(classFile)
	if not classFile then return "" end
	local list = LOCALIZED_CLASS_NAMES_MALE
	return (list and list[classFile]) or (classFile:sub(1, 1) .. classFile:sub(2):lower())
end

function M.ClassColor(classFile)
	local c = classFile and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
	if c then return c.r, c.g, c.b end
	return 1, 0.82, 0
end

local function PlaystyleEnum()
	local e = Enum and Enum.LFGEntryGeneralPlaystyle
	if e then
		return { e.Learning, e.FunRelaxed, e.FunSerious, e.Expert }
	end
	return { 1, 2, 3, 4 }
end
M.PLAYSTYLES = PlaystyleEnum()

function M.PlaystyleName(value)
	if not value or value == 0 then return "" end
	if GetGeneralPlaystyleString then
		local ok, s = pcall(GetGeneralPlaystyleString, value)
		if ok and s and s ~= "" then return s end
	end
	local fallback = { L["Learning"], L["Relaxed"], L["Competitive"], L["Expert"] }
	for i, v in ipairs(M.PLAYSTYLES) do
		if v == value then return fallback[i] end
	end
	return ""
end

-------------------------------------------------------------------------------
-- Activities
-------------------------------------------------------------------------------
local activityCache = {}

function M.ActivityInfo(activityID)
	local info = activityCache[activityID]
	if info == nil then
		info = C_LFGList.GetActivityInfoTable(activityID) or false
		activityCache[activityID] = info
	end
	return info or nil
end

function M.ActivityShortName(activityID)
	local info = M.ActivityInfo(activityID)
	if not info then return "?" end
	if info.shortName and info.shortName ~= "" then return info.shortName end
	return info.fullName or "?"
end

-- Dungeon difficulty colors, like quest colors: red = too high for you,
-- orange = a bit high, yellow = right at the start, green = good, grey = too low.
local DIFF_FALLBACK = {
	impossible = { r = 1, g = 0.1, b = 0.1 }, verydifficult = { r = 1, g = 0.5, b = 0.25 },
	difficult = { r = 1, g = 1, b = 0 }, standard = { r = 0.25, g = 0.75, b = 0.25 },
	trivial = { r = 0.5, g = 0.5, b = 0.5 },
}
function M.ActivityDifficulty(activityID)
	local info = M.ActivityInfo(activityID)
	local lo = info and info.minLevelSuggestion or 0
	if lo <= 0 then return nil end
	local hi = info.maxLevelSuggestion or 0
	if hi < lo then hi = lo end
	local p = UnitLevel("player") or 1
	if p > hi then return "trivial" end
	if p < lo - 2 then return "impossible" end
	if p < lo then return "verydifficult" end
	if p < (lo + hi) / 2 then return "difficult" end
	return "standard"
end

function M.ActivityColor(activityID)
	local d = M.ActivityDifficulty(activityID)
	if not d then return nil end
	local c = (QuestDifficultyColors and QuestDifficultyColors[d]) or DIFF_FALLBACK[d]
	return c.r, c.g, c.b
end

-- text wrapped in the activity's difficulty color (unchanged if it has no level range)
function M.ColorActivity(activityID, text)
	local r, g, b = M.ActivityColor(activityID)
	if not r then return text end
	return string.format("|cff%02x%02x%02x%s|r", r * 255, g * 255, b * 255, text)
end

function M.ActivityFullName(activityID)
	local info = M.ActivityInfo(activityID)
	return info and info.fullName or "?"
end

-- Available activities for a category, sorted by suggested level.
-- Activities outside your level are left out unless showAllLevels is on
-- or they are part of your own listing.
function M.GetActivities(categoryID, ignoreLevel)
	local list = C_LFGList.GetAvailableActivities(categoryID) or {}
	local out = {}
	local level = UnitLevel("player")
	local active = C_LFGList.GetActiveEntryInfo()
	local mine = {}
	if active and active.activityIDs then
		for _, id in ipairs(active.activityIDs) do mine[id] = true end
	end
	for _, id in ipairs(list) do
		local info = M.ActivityInfo(id)
		if info then
			local keep = true
			if not ignoreLevel and not M.db.showAllLevels and not mine[id] then
				local lo, hi = info.minLevelSuggestion or 0, info.maxLevelSuggestion or 0
				if (lo > 0 and lo > level) or (hi > 0 and hi < level) then keep = false end
			end
			if keep then out[#out + 1] = id end
		end
	end
	table.sort(out, function(a, b)
		local ia, ib = M.ActivityInfo(a), M.ActivityInfo(b)
		local la, lb = ia.minLevelSuggestion or 0, ib.minLevelSuggestion or 0
		if la ~= lb then return la < lb end
		return (ia.fullName or "") < (ib.fullName or "")
	end)
	return out
end

function M.GetCategories()
	local out = {}
	for _, id in ipairs(C_LFGList.GetAvailableCategories() or {}) do
		local info = C_LFGList.GetLfgCategoryInfo(id)
		out[#out + 1] = { id = id, name = info and info.name or ("Category " .. id) }
	end
	return out
end

function M.SelectedActivityList()
	local out = {}
	for id, on in pairs(M.db.activities) do
		if on then out[#out + 1] = id end
	end
	return out
end

-------------------------------------------------------------------------------
-- Search results -> entries
-------------------------------------------------------------------------------
M.entries = {}
M.searching = false
M.searchFailed = false
M.lastSearch = nil

local function BuildEntry(id)
	local info = C_LFGList.GetSearchResultInfo(id)
	if not info then return nil end

	local numMembers = info.numMembers or 1
	local e = {
		id = id,
		name = info.leaderName or "?",
		numMembers = numMembers,
		isSolo = numMembers <= 1,
		hasSelf = info.hasSelf and true or false,
		delisted = info.isDelisted and true or false,
		age = info.age or 0,
		comment = info.comment or "",
		activityIDs = info.activityIDs or {},
		playstyle = info.generalPlaystyle or 0,
		newPlayerFriendly = info.newPlayerFriendly and true or false,
		numFriends = (info.numBNetFriends or 0) + (info.numCharFriends or 0),
		numGuild = info.numGuildMates or 0,
		members = {},
		roles = { TANK = false, HEALER = false, DAMAGER = false },
		classes = {},
	}

	local leader = C_LFGList.GetSearchResultLeaderInfo and C_LFGList.GetSearchResultLeaderInfo(id)
	if leader then
		if leader.name then e.name = leader.name end
		e.class = leader.classFilename
		e.level = leader.level
		e.area = leader.areaName ~= "" and leader.areaName or nil
	end

	local levelSum, levelCount = 0, 0
	for i = 1, math.min(numMembers, 40) do
		local p = C_LFGList.GetSearchResultPlayerInfo(id, i)
		if p then
			e.members[#e.members + 1] = {
				name = p.name, class = p.classFilename, level = p.level,
				role = p.assignedRole, isLeader = p.isLeader, lfgRoles = p.lfgRoles,
				area = (p.areaName and p.areaName ~= "") and p.areaName or nil,
			}
			if p.classFilename then e.classes[p.classFilename] = true end
			if p.level then levelSum = levelSum + p.level; levelCount = levelCount + 1 end
			if p.isLeader or (numMembers <= 1 and i == 1) then
				e.class = e.class or p.classFilename
				e.level = e.level or p.level
				e.area = e.area or ((p.areaName and p.areaName ~= "") and p.areaName or nil)
			end
		end
	end
	if e.class then e.classes[e.class] = true end
	e.avgLevel = levelCount > 0 and math.floor(levelSum / levelCount + 0.5) or e.level

	if e.isSolo then
		local r = (e.members[1] and e.members[1].lfgRoles) or (leader and leader.lfgRoles) or {}
		e.roles.TANK, e.roles.HEALER, e.roles.DAMAGER = r.tank and true or false, r.healer and true or false, r.dps and true or false
	else
		local c = C_LFGList.GetSearchResultMemberCounts(id) or {}
		e.counts = c
		-- groups: the Roles column shows what the group already HAS (like a
		-- player's row shows what that player plays); what it still needs is
		-- kept separately for the role filter and the tooltip
		e.roles.TANK = (c.TANK or 0) > 0
		e.roles.HEALER = (c.HEALER or 0) > 0
		e.roles.DAMAGER = (c.DAMAGER or 0) > 0
		e.needs = {
			TANK = (c.TANK_REMAINING or 0) > 0,
			HEALER = (c.HEALER_REMAINING or 0) > 0,
			DAMAGER = (c.DAMAGER_REMAINING or 0) > 0,
		}
	end

	-- friends and guild members are listed first
	e.social = e.numFriends > 0 or e.numGuild > 0

	-- Best role rank, used for sorting by role (tank first)
	e.roleRank = 9
	for _, role in ipairs(M.ROLES) do
		if e.roles[role] then e.roleRank = M.ROLE_RANK[role]; break end
	end

	-- Activity text: prefer activities you filtered for
	local shown = {}
	for _, aid in ipairs(e.activityIDs) do
		if M.db.activities[aid] then shown[#shown + 1] = aid end
	end
	if #shown == 0 then shown = e.activityIDs end
	e.mainActivity = shown[1]
	if #shown == 1 then
		e.activityText = M.ActivityShortName(shown[1])
	elseif #shown > 1 then
		e.activityText = M.ActivityShortName(shown[1]) .. " +" .. (#shown - 1)
	else
		e.activityText = ""
	end

	local maxPlayers = 5
	for _, aid in ipairs(e.activityIDs) do
		local a = M.ActivityInfo(aid)
		if a and a.maxNumPlayers and a.maxNumPlayers > maxPlayers then maxPlayers = a.maxNumPlayers end
	end
	e.maxPlayers = maxPlayers
	e.openSlots = math.max(0, maxPlayers - numMembers)

	return e
end

function M.RebuildEntries()
	wipe(M.entries)
	local _, results = C_LFGList.GetFilteredSearchResults()
	for _, id in ipairs(results or {}) do
		local ok, e = pcall(BuildEntry, id)
		if ok and e then M.entries[#M.entries + 1] = e end
	end
end

function M.UpdateEntry(id)
	for i, old in ipairs(M.entries) do
		if old.id == id then
			local ok, e = pcall(BuildEntry, id)
			if ok and e then M.entries[i] = e end
			return
		end
	end
end

-------------------------------------------------------------------------------
-- Filtering
-------------------------------------------------------------------------------
local function AnyKey(t)
	for _, v in pairs(t) do if v then return true end end
	return false
end

function M.PassesFilters(e)
	if e.hasSelf then return true end
	local f = M.db.filters

	if M.db.hidden[e.name] then return false end
	if M.HiddenByWord(e) then return false end
	if f.hideDelisted and e.delisted then return false end
	if e.isSolo and not f.showPlayers then return false end
	if not e.isSolo and not f.showGroups then return false end

	-- Roles: players who can play one of the roles, groups that still need one
	if AnyKey(f.roles) then
		local match = false
		for role, on in pairs(f.roles) do
			if on and (e.needs or e.roles)[role] then match = true; break end
		end
		if not match then return false end
	end

	-- Classes: a player's class, or any class present in a group
	if AnyKey(f.classes) then
		local match = false
		for class in pairs(e.classes) do
			if f.classes[class] then match = true; break end
		end
		if not match then return false end
	end

	local lvl = e.level or e.avgLevel   -- the leader's level, also for groups
	if f.minLevel and lvl and lvl < f.minLevel then return false end
	if f.maxLevel and lvl and lvl > f.maxLevel then return false end

	if next(f.playstyles) and not f.playstyles[e.playstyle] then return false end

	if f.nearby and M.IsNearby and not M.IsNearby(e) then return false end

	if f.text and f.text ~= "" then
		local needle = f.text:lower()
		local hay = (e.name .. " " .. e.comment .. " " .. (e.activityText or "") .. " " .. (e.area or "")):lower()
		if not hay:find(needle, 1, true) then
			local found = false
			for _, m in ipairs(e.members) do
				if m.name and m.name:lower():find(needle, 1, true) then found = true; break end
				if m.area and m.area:lower():find(needle, 1, true) then found = true; break end
			end
			if not found then return false end
		end
	end
	return true
end

-------------------------------------------------------------------------------
-- Sorting
-------------------------------------------------------------------------------
local SORTERS = {
	name     = function(e) return e.name:lower() end,
	level    = function(e) return (e.level or e.avgLevel) or 0 end,
	class    = function(e) return M.ClassName(e.class) end,
	role     = function(e) return e.roleRank end,
	activity = function(e) return (e.activityText or ""):lower() end,
	members  = function(e) return e.numMembers end,
	style    = function(e) return M.PlaystyleName(e.playstyle) end,
	-- players with no known zone go last
	zone     = function(e) return e.area and e.area:lower() or "~" end,
	age      = function(e) return e.age end,
}
M.SORTERS = SORTERS

function M.SortEntries(list)
	local key = SORTERS[M.db.sortKey] and M.db.sortKey or "age"
	local get, asc = SORTERS[key], M.db.sortAsc
	table.sort(list, function(a, b)
		if a.hasSelf ~= b.hasSelf then return a.hasSelf end
		if a.delisted ~= b.delisted then return b.delisted end
		if a.social ~= b.social then return a.social end
		local va, vb = get(a), get(b)
		if va ~= vb then
			if asc then return va < vb else return va > vb end
		end
		if a.age ~= b.age then return a.age > b.age end
		return a.id < b.id
	end)
end

-- Returns two sorted, filtered lists plus how many entries the filters hid
function M.GetView()
	local groups, players, filtered = {}, {}, 0
	for _, e in ipairs(M.entries) do
		if M.PassesFilters(e) then
			if e.isSolo then players[#players + 1] = e else groups[#groups + 1] = e end
		else
			filtered = filtered + 1
		end
	end
	M.SortEntries(groups)
	M.SortEntries(players)
	return groups, players, filtered
end

-------------------------------------------------------------------------------
-- Actions (call these only from a click: Search needs a hardware event)
-------------------------------------------------------------------------------
-- every language the group finder knows about
-- Languages the group finder knows, shown with their own (native) names.
M.LANGUAGES = {
	{ "enUS", "English" }, { "deDE", "Deutsch" }, { "frFR", "Français" },
	{ "esES", "Español (EU)" }, { "esMX", "Español (AL)" }, { "ptBR", "Português" },
	{ "itIT", "Italiano" }, { "ruRU", "Русский" }, { "koKR", "한국어" },
	{ "zhCN", "简体中文" }, { "zhTW", "繁體中文" },
}

function M.AllLanguages()
	local t = {}
	for _, l in ipairs(M.LANGUAGES) do t[l[1]] = true end
	return t
end

function M.MyLanguage()
	local loc = GetLocale and GetLocale() or "enUS"
	if loc == "enGB" then loc = "enUS" end
	return loc
end

-- Languages to send with a search: never empty (falls back to your own language).
function M.SearchLanguages()
	local t, any = {}, false
	for loc, on in pairs(M.db.languages or {}) do
		if on then t[loc] = true; any = true end
	end
	if not any then t[M.MyLanguage()] = true end
	return t
end

function M.Search()
	local categoryID = M.db.category
	if not categoryID then
		M.Print(L["Pick a category first."])
		return
	end
	local activityIDs = M.SelectedActivityList()
	if #activityIDs == 0 then
		activityIDs = M.GetActivities(categoryID)
	end
	C_LFGList.Search(categoryID, 0, 0, M.SearchLanguages(), false, nil, activityIDs)
	M.searching = true
	M.searchStale = false
	M.searchFailed = false
	M.lastSearch = GetTime()
	M.Fire("SEARCH_STARTED")
end

-- Like Blizzard's window: point the search filter at the dungeons you are
-- listed for. The game allows one protected call per click, so after List Me
-- (which already used it on CreateListing) we only set the filter and ask the
-- player to press Search; from the dungeon menu we can search right away.
function M.PointSearchAtListing(ids)
	if not ids then
		local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
		ids = active and active.activityIDs
	end
	if not ids or #ids == 0 then return false end
	local info = M.ActivityInfo(ids[1])
	if info and info.categoryID then M.db.category = info.categoryID end
	wipe(M.db.activities)
	for _, id in ipairs(ids) do M.db.activities[id] = true end
	if M.UpdateTopBar then M.UpdateTopBar() end
	return true
end

-- Auto refresh. The game only lets an addon search from a click or key
-- press, so this runs from those: opening the window with your LFG key and
-- changing the category, dungeon or language. Too soon after the last search
-- it only shows "Press Search to update".
function M.AutoSearch(minGap)
	if not M.db.category then return end
	if M.db.autoSearch == false then M.searchStale = true; return end
	if M.searching or (M.lastSearch and GetTime() - M.lastSearch < (minGap or 3)) then
		M.searchStale = true
		return
	end
	M.Search()
end

function M.SearchMyListing()
	if M.PointSearchAtListing() then M.Search() end
end

-- Reset every filter to its default, in place
-- Hide words: "service, unwanted, wts" hides every listing whose description
-- or leader name contains one of them (any case, part of a word counts too).
-- Kept between sessions and not cleared by Reset.
local wordCache, wordSrc = {}, nil
function M.HideWordList()
	local src = M.db.hideWords or ""
	if src ~= wordSrc then
		wordSrc = src
		wordCache = {}
		for w in src:gmatch("[^,;\n]+") do
			w = w:gsub("^%s+", ""):gsub("%s+$", ""):lower()
			if w ~= "" then wordCache[#wordCache + 1] = w end
		end
	end
	return wordCache
end

function M.HiddenByWord(e)
	local words = M.HideWordList()
	if #words == 0 then return nil end
	local hay = ((e.comment or "") .. " " .. (e.name or "")):lower()
	for _, w in ipairs(words) do
		if hay:find(w, 1, true) then return w end
	end
end

function M.ResetFilters()
	local fl = M.db.filters
	fl.showGroups, fl.showPlayers = true, true
	for role in pairs(fl.roles) do fl.roles[role] = false end
	wipe(fl.classes)
	fl.minLevel, fl.maxLevel = nil, nil
	wipe(fl.playstyles)
	fl.nearby = false
	fl.text = ""
	fl.hideDelisted = true
end

function M.FiltersActive()
	local fl = M.db.filters
	if not fl.showGroups or not fl.showPlayers then return true end
	for _, on in pairs(fl.roles) do if on then return true end end
	if next(fl.classes) then return true end
	if fl.minLevel or fl.maxLevel then return true end
	if next(fl.playstyles) then return true end
	if fl.nearby then return true end
	if (fl.text or "") ~= "" then return true end
	return false
end

-- Quick whisper: a short message you save per character in the listing
-- editor ("Hi, level 29 rogue with the prequest") and send with one click.
local function CharKey()
	return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
end
function M.GetQuickWhisper()
	return (M.db.whispers or {})[CharKey()] or ""
end
function M.SetQuickWhisper(text)
	M.db.whispers = M.db.whispers or {}
	text = (text or ""):gsub("^%s+", ""):gsub("%s+$", "")
	M.db.whispers[CharKey()] = text ~= "" and text or nil
	M.Fire("WHISPER_CHANGED")
end
function M.SendQuickWhisper(name)
	local text = M.GetQuickWhisper()
	if not name or text == "" then return false end
	local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
	send(text, "WHISPER", nil, name)
	return true
end

-- Whisper marks: who you whispered (and who answered) in the last 3 hours,
-- shown as a speech bubble next to their name. Kept across /reload.
local CONTACT_TTL = 3 * 60 * 60
local function ContactKey(name)
	if type(name) ~= "string" or name == "" then return nil end
	if issecretvalue and issecretvalue(name) then return nil end   -- chat can be secret in combat
	return (name:match("^[^-]+") or name):lower()
end

function M.NoteWhisper(name, kind)
	local key = ContactKey(name)
	if not key or not M.db then return end
	local c = M.db.contacted[key] or {}
	c[kind] = time()
	M.db.contacted[key] = c
	M.Fire("RESULTS_CHANGED")
end

-- returns { sent = t, replied = t } or nil when you haven't whispered them lately
function M.WhisperState(name)
	local key = ContactKey(name)
	local c = key and M.db and M.db.contacted[key]
	if not c or not c.sent then return nil end
	if time() - c.sent > CONTACT_TTL then M.db.contacted[key] = nil; return nil end
	return c
end

function M.Whisper(name)
	if not name then return end
	if ChatFrameUtil and ChatFrameUtil.SendTell then
		ChatFrameUtil.SendTell(name)
	elseif ChatFrame_SendTell then
		ChatFrame_SendTell(name)
	end
end

function M.CanInvite(e)
	if not e or not e.isSolo or e.hasSelf or e.delisted then return false end
	return true
end

-- In a group without lead/assist, an invite becomes a request to the leader
-- (the game shows the leader "X suggests inviting Y" to accept or decline).
function M.InviteIsRequest()
	return IsInGroup() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player"))
end
function M.InviteLabel()
	return M.InviteIsRequest() and L["Suggest Invite"] or L["Group Invite"]
end

function M.Invite(e)
	if not M.CanInvite(e) then return end
	if C_PartyInfo and C_PartyInfo.InviteUnit then
		C_PartyInfo.InviteUnit(e.name)
	elseif InviteUnit then
		InviteUnit(e.name)
	end
end

function M.HidePlayer(name)
	if not name then return end
	M.db.hidden[name] = true
	M.Print(string.format(L["%s is hidden. Use the Hidden button to bring them back."], name))
	M.Fire("RESULTS_CHANGED")
end

function M.UnhidePlayer(name)
	if not name or not M.db.hidden[name] then return end
	M.db.hidden[name] = nil
	M.Print(string.format(L["%s is shown again."], name))
	M.Fire("RESULTS_CHANGED")
end

function M.UnhideAll()
	wipe(M.db.hidden)
	M.Print(L["All hidden players are shown again."])
	M.Fire("RESULTS_CHANGED")
end

-------------------------------------------------------------------------------
-- Internal callbacks
-------------------------------------------------------------------------------
local listeners = {}
function M.Listen(name, fn)
	listeners[name] = listeners[name] or {}
	table.insert(listeners[name], fn)
end
function M.Fire(name, ...)
	for _, fn in ipairs(listeners[name] or {}) do fn(...) end
end

-------------------------------------------------------------------------------
-- Taking over Blizzard's window
-------------------------------------------------------------------------------
M.allowBlizzard = false

function M.OpenBlizzard()
	M.allowBlizzard = true
	if LFGVanilla_ShowFrame then
		LFGVanilla_ShowFrame()
	elseif GroupFinderVanillaStyle_LoadUI then
		GroupFinderVanillaStyle_LoadUI()
		if LFGVanilla_ShowFrame then LFGVanilla_ShowFrame() end
	end
end

-- 1) The Looking For Group key (I by default) is taken over directly: it clicks
--    our own button, so Blizzard's window never opens and it works in combat.
-- 2) Anything else that opens Blizzard's window (like its micro button) is caught
--    when it shows: it is made invisible at once and closed, and ours toggles instead.
local toggleButton = CreateFrame("Button", "LfgBuddyToggleButton", UIParent)
toggleButton:SetScript("OnClick", function()
	M.Toggle()
	-- your LFG key opened the window: fresh results if the last ones are old
	if M.frame and M.frame:IsShown() and M.activeTab ~= 2 then M.AutoSearch(5) end
end)
local bindingOwner = CreateFrame("Frame")
local appliedKeys = ""

function M.UpdateKeyBinding()
	if not M.db then return end
	if InCombatLockdown() then
		M.bindingPending = true   -- bindings can't change in combat; redo after
		return
	end
	M.bindingPending = false
	local keys = {}
	if M.db.replaceBlizzard then
		for _, key in ipairs({ GetBindingKey("TOGGLEGROUPFINDER") }) do
			if key then keys[#keys + 1] = key end
		end
	end
	local sig = table.concat(keys, ",")
	-- changing override bindings fires UPDATE_BINDINGS again: only act on real changes
	if sig == appliedKeys then return end
	appliedKeys = sig
	ClearOverrideBindings(bindingOwner)
	for _, key in ipairs(keys) do
		SetOverrideBindingClick(bindingOwner, false, key, "LfgBuddyToggleButton")
	end
end

local function HookBlizzard()
	if M.hooked or not LFGParentFrame then return end
	M.hooked = true
	LFGParentFrame:HookScript("OnShow", function(frame)
		if M.allowBlizzard or not M.db.replaceBlizzard then return end
		frame:SetAlpha(0)   -- never visible, not even for a moment
		local wasOpen = M.frame and M.frame:IsShown()
		-- Blizzard's window also pops up by itself when Who results arrive: then just
		-- make sure our window is open on the Who List, never close it.
		local fromWho = M.activeTab == 2 or (M.whoSentAt and GetTime() - M.whoSentAt < 10)
			or frame.selectedTab == 3
		C_Timer.After(0, function()
			if InCombatLockdown() then frame:Hide() else HideUIPanel(frame) end
			frame:SetAlpha(1)
			if fromWho then
				if not wasOpen then M.Show() end
				if M.SelectTab and M.activeTab ~= 2 then M.SelectTab(2) end
			elseif wasOpen then
				M.frame:Hide()
			else
				M.Show()
			end
		end)
	end)
	LFGParentFrame:HookScript("OnHide", function()
		M.allowBlizzard = false
	end)
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED")
ev:RegisterEvent("LFG_LIST_SEARCH_RESULT_UPDATED")
ev:RegisterEvent("LFG_LIST_SEARCH_FAILED")
ev:RegisterEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE")
ev:RegisterEvent("LFG_LIST_AVAILABILITY_UPDATE")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
ev:RegisterEvent("CHAT_MSG_WHISPER")
ev:RegisterEvent("UPDATE_BINDINGS")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
pcall(ev.RegisterEvent, ev, "LFG_LIST_ROLE_UPDATE")

ev:SetScript("OnEvent", function(_, event, arg1, arg2)
	if event == "ADDON_LOADED" then
		if arg1 == ADDON then
			LfgBuddyDB = CopyDefaults(DEFAULTS, LfgBuddyDB)
			M.db = LfgBuddyDB
			-- the style filter used to hold a single playstyle (0 = any)
			local oldStyle = M.db.filters.playstyle
			if type(oldStyle) == "number" and oldStyle ~= 0 then M.db.filters.playstyles[oldStyle] = true end
			M.db.filters.playstyle = nil
			-- first run of v1.5.0: turn the old all-or-nothing switch into a language list
			if M.db.languages == nil then
				if M.db.allLanguages == false then
					M.db.languages = { [M.MyLanguage()] = true }
				else
					M.db.languages = M.AllLanguages()
				end
			end
			M.db.allLanguages = nil
		elseif arg1 == "Blizzard_GroupFinder_VanillaStyle" then
			HookBlizzard()
			if M.SetupSecureBlizzButton then M.SetupSecureBlizzButton() end
		end
	elseif event == "UPDATE_BINDINGS" then
		M.UpdateKeyBinding()
	elseif event == "PLAYER_REGEN_ENABLED" then
		if M.bindingPending then M.UpdateKeyBinding() end
	elseif event == "PLAYER_LOGIN" then
		M.UpdateKeyBinding()
		HookBlizzard()
		if C_LFGList.RequestAvailableActivities then C_LFGList.RequestAvailableActivities() end
	elseif event == "LFG_LIST_SEARCH_RESULTS_RECEIVED" then
		M.searching = false
		M.searchFailed = false
		M.lastResults = GetTime()
		M.RebuildEntries()
		M.Fire("RESULTS_CHANGED")
	elseif event == "LFG_LIST_SEARCH_RESULT_UPDATED" then
		M.UpdateEntry(arg1)
		M.Fire("RESULTS_CHANGED")
	elseif event == "LFG_LIST_SEARCH_FAILED" then
		M.searching = false
		M.searchFailed = true
		M.Fire("RESULTS_CHANGED")
	elseif event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" or event == "LFG_LIST_ROLE_UPDATE" then
		-- same sound as Blizzard's window when you delist yourself
		if event == "LFG_LIST_ACTIVE_ENTRY_UPDATE" and M.pendingDelist and not C_LFGList.HasActiveEntryInfo() then
			M.pendingDelist = false
			if SOUNDKIT and SOUNDKIT.LFG_DENIED then PlaySound(SOUNDKIT.LFG_DENIED) end
		end
		M.Fire("LISTING_CHANGED")
	elseif event == "LFG_LIST_AVAILABILITY_UPDATE" then
		wipe(activityCache)
		M.Fire("ACTIVITIES_CHANGED")
	elseif event == "CHAT_MSG_WHISPER_INFORM" then
		pcall(M.NoteWhisper, arg2, "sent")
	elseif event == "CHAT_MSG_WHISPER" then
		-- only counts as an answer from someone you whispered
		local ok, c = pcall(M.WhisperState, arg2)
		if ok and c then pcall(M.NoteWhisper, arg2, "replied") end
	elseif event == "GROUP_ROSTER_UPDATE" then
		M.Fire("RESULTS_CHANGED")
	end
end)

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
SLASH_LFGBUDDY1 = "/lfgbuddy"
SLASH_LFGBUDDY2 = "/lfgb"
SlashCmdList.LFGBUDDY = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if msg == "blizzard" then
		M.OpenBlizzard()
	elseif msg == "replace" then
		M.db.replaceBlizzard = not M.db.replaceBlizzard
		M.Print(M.db.replaceBlizzard and L["LfgBuddy now replaces Blizzard's LFG window."] or L["LfgBuddy no longer replaces Blizzard's LFG window."])
		M.UpdateKeyBinding()
	elseif msg == "unhide" then
		M.UnhideAll()
	elseif msg == "tour" or msg == "tutorial" then
		M.Show()
		if M.StartTour then M.StartTour() end
	elseif msg == "reset" or msg == "resetwindow" then
		M.db.point = nil
		M.db.size = nil
		if M.frame then
			M.frame:ClearAllPoints()
			M.frame:SetPoint("CENTER")
			M.frame:SetSize(880, 560)
		end
	elseif msg == "version" or msg == "v" then
		local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
		local v = get and get(ADDON, "Version") or "?"
		M.Print(string.format(L["Version %s"], v or "?"))
	elseif msg == "help" then
		M.Print("/lfgb - " .. L["open or close the window"])
		M.Print("/lfgb replace - " .. L["turn replacing Blizzard's LFG window on or off"])
		M.Print("/lfgb blizzard - " .. L["open Blizzard's window once"])
		M.Print("/lfgb tour - " .. L["show the tutorial again"])
		M.Print("/lfgb unhide - " .. L["show players you hid"])
		M.Print("/lfgb resetwindow - " .. L["put the window back in the middle at its normal size"])
		M.Print("/lfgb version - " .. L["show which version you have"])
	else
		M.Toggle()
	end
end
