local _, ns = ...
local L = ns.L
local Act = ns.Act

-- Search results: reading them into entries, filtering, sorting and searching.

local Res = {
	list = {},        -- entries of the last search
	busy = false,     -- a search is on its way
	failed = false,
	stale = false,    -- a newer search was wanted but not allowed yet
	sentAt = nil,     -- GetTime() of the last search
	gotAt = nil,      -- GetTime() the last results came in
}
ns.Res = Res

-------------------------------------------------------------------------------
-- Reading
-------------------------------------------------------------------------------
local function Zone(z)
	if type(z) == "string" and z ~= "" then return z end
	return nil
end

local function ReadMember(id, i)
	local p = C_LFGList.GetSearchResultPlayerInfo(id, i)
	if not p then return nil end
	return {
		name = p.name, class = p.classFilename, level = p.level, role = p.assignedRole,
		isLeader = p.isLeader and true or false, lfgRoles = p.lfgRoles, area = Zone(p.areaName),
	}
end

-- the activities you search for go first in the activity text
function Res.Label(e)
	local mine, rest = {}, {}
	for _, aid in ipairs(e.activityIDs) do
		if ns.db.activities[aid] then mine[#mine + 1] = aid else rest[#rest + 1] = aid end
	end
	local shown = #mine > 0 and mine or rest
	e.mainActivity = shown[1]
	if #shown == 0 then
		e.activityText = ""
	elseif #shown == 1 then
		e.activityText = Act.Short(shown[1])
	else
		e.activityText = Act.Short(shown[1]) .. " +" .. (#shown - 1)
	end
end

local function Read(id)
	local r = C_LFGList.GetSearchResultInfo(id)
	if not r then return nil end
	local size = r.numMembers or 1

	local e = {
		id = id,
		name = r.leaderName or "?",
		numMembers = size,
		isSolo = size <= 1,
		hasSelf = r.hasSelf and true or false,
		delisted = r.isDelisted and true or false,
		age = r.age or 0,
		comment = r.comment or "",
		activityIDs = r.activityIDs or {},
		playstyle = r.generalPlaystyle or 0,
		npf = r.newPlayerFriendly and true or false,
		numFriends = (r.numBNetFriends or 0) + (r.numCharFriends or 0),
		numGuild = r.numGuildMates or 0,
		members = {},
		classes = {},
		roles = {},
	}

	local leader = C_LFGList.GetSearchResultLeaderInfo and C_LFGList.GetSearchResultLeaderInfo(id)
	if leader then
		e.name = leader.name or e.name
		e.class, e.level, e.area = leader.classFilename, leader.level, Zone(leader.areaName)
	end

	local sum, n = 0, 0
	for i = 1, math.min(size, 40) do
		local m = ReadMember(id, i)
		if m then
			e.members[#e.members + 1] = m
			if m.class then e.classes[m.class] = true end
			if m.level then sum, n = sum + m.level, n + 1 end
			if m.isLeader or (e.isSolo and i == 1) then
				e.class = e.class or m.class
				e.level = e.level or m.level
				e.area = e.area or m.area
			end
		end
	end
	if e.class then e.classes[e.class] = true end
	e.avgLevel = n > 0 and math.floor(sum / n + 0.5) or e.level

	if e.isSolo then
		local lr = (e.members[1] and e.members[1].lfgRoles) or (leader and leader.lfgRoles) or {}
		e.roles = { TANK = lr.tank and true or false, HEALER = lr.healer and true or false, DAMAGER = lr.dps and true or false }
	else
		local c = C_LFGList.GetSearchResultMemberCounts(id) or {}
		e.counts = c
		e.roles = { TANK = (c.TANK or 0) > 0, HEALER = (c.HEALER or 0) > 0, DAMAGER = (c.DAMAGER or 0) > 0 }
		e.needs = { TANK = (c.TANK_REMAINING or 0) > 0, HEALER = (c.HEALER_REMAINING or 0) > 0, DAMAGER = (c.DAMAGER_REMAINING or 0) > 0 }
	end

	e.social = e.numFriends > 0 or e.numGuild > 0
	e.roleRank = 9
	for _, role in ipairs(ns.ROLES) do
		if e.roles[role] then e.roleRank = ns.ROLE_RANK[role]; break end
	end

	ns.Locate.Apply(e)   -- zones from a recent Check location
	Res.Label(e)

	local cap = 5
	for _, aid in ipairs(e.activityIDs) do cap = math.max(cap, Act.MaxPlayers(aid)) end
	e.maxPlayers = cap
	e.openSlots = math.max(0, cap - size)
	return e
end

function Res.Reload()
	wipe(Res.list)
	local _, ids = C_LFGList.GetFilteredSearchResults()
	for _, id in ipairs(ids or {}) do
		local ok, e = pcall(Read, id)
		if ok and e then Res.list[#Res.list + 1] = e end
	end
	ns.Emit("SNAPSHOT")
end

function Res.ReadOne(id)
	for i, old in ipairs(Res.list) do
		if old.id == id then
			local ok, e = pcall(Read, id)
			if ok and e then Res.list[i] = e end
			ns.Emit("ENTRY", id)
			return
		end
	end
end

function Res.ById(id)
	if not id then return nil end
	for _, e in ipairs(Res.list) do
		if e.id == id then return e end
	end
end

-- seconds since the listing went up, counting from when the results came in
function Res.AgeOf(e)
	return e.age + (Res.gotAt and (GetTime() - Res.gotAt) or 0)
end

-------------------------------------------------------------------------------
-- Hide words: "service, wts" hides listings whose description or leader
-- name contains one of them.
-------------------------------------------------------------------------------
local wordSource, words = nil, {}

function Res.HideWords()
	local src = ns.db.hideWords or ""
	if src ~= wordSource then
		wordSource, words = src, {}
		for raw in src:gmatch("[^,;\n]+") do
			local w = ns.Trim(raw):lower()
			if w ~= "" then words[#words + 1] = w end
		end
	end
	return words
end

function Res.WordHit(e)
	local list = Res.HideWords()
	if #list == 0 then return nil end
	local text = (e.comment .. " " .. e.name):lower()
	for _, w in ipairs(list) do
		if text:find(w, 1, true) then return w end
	end
end

-------------------------------------------------------------------------------
-- Filtering
-------------------------------------------------------------------------------
local function Contains(text, needle)
	return type(text) == "string" and text:lower():find(needle, 1, true) ~= nil
end

local function FindMatch(e, needle)
	if Contains(e.name, needle) or Contains(e.comment, needle) or Contains(e.activityText, needle) or Contains(e.area, needle) then
		return true
	end
	for _, m in ipairs(e.members) do
		if Contains(m.name, needle) or Contains(m.area, needle) then return true end
	end
	return false
end

function Res.Passes(e)
	if e.hasSelf then return true end
	local f = ns.db.filters
	if ns.IsHidden(e.name) then return false end
	if Res.WordHit(e) then return false end
	if f.hideDelisted and e.delisted then return false end
	if e.isSolo and not f.players then return false end

	-- picked activities apply at once, also to rows from an older search
	-- (the game only lets us search again from a click or key press)
	if next(ns.db.activities) then
		local hit = false
		for _, aid in ipairs(e.activityIDs) do
			if ns.db.activities[aid] then hit = true; break end
		end
		if not hit then return false end
	end
	if not e.isSolo and not f.groups then return false end

	-- Has: a player who can play any of the roles, a group that has all of them
	if next(f.has) then
		if e.isSolo then
			local hit = false
			for role in pairs(f.has) do
				if e.roles[role] then hit = true; break end
			end
			if not hit then return false end
		else
			for role in pairs(f.has) do
				if not e.roles[role] then return false end
			end
		end
	end
	-- Needs: a group that still needs any of the roles (players pass)
	if next(f.needs) and not e.isSolo then
		local hit = false
		for role in pairs(f.needs) do
			if e.needs and e.needs[role] then hit = true; break end
		end
		if not hit then return false end
	end

	if next(f.classes) then
		local hit = false
		for class in pairs(e.classes) do
			if f.classes[class] then hit = true; break end
		end
		if not hit then return false end
	end
	if next(f.noClasses) then
		for class in pairs(e.classes) do
			if f.noClasses[class] then return false end
		end
	end

	local lvl = e.level or e.avgLevel
	if lvl then
		if f.minLevel and lvl < f.minLevel then return false end
		if f.maxLevel and lvl > f.maxLevel then return false end
	end

	if next(f.styles) and not f.styles[e.playstyle] then return false end
	if f.nearby and ns.Nearby and not ns.Nearby.Is(e) then return false end

	local needle = (f.find or ""):lower()
	if needle ~= "" and not FindMatch(e, needle) then return false end
	return true
end

-------------------------------------------------------------------------------
-- Sorting
-------------------------------------------------------------------------------
Res.SORT_KEYS = {
	name = function(e) return e.name:lower() end,
	level = function(e) return e.level or e.avgLevel or 0 end,
	class = function(e) return ns.ClassName(e.class) end,
	role = function(e) return e.roleRank end,
	activity = function(e) return e.activityText:lower() end,
	zone = function(e) return e.area and e.area:lower() or "\255" end,   -- unknown last
	members = function(e) return e.numMembers end,
	style = function(e) return ns.StyleName(e.playstyle) end,
	age = function(e) return e.age end,
}

-- which way a column sorts on its first click
Res.FIRST_ASC = { name = true, class = true, role = true, activity = true, style = true, zone = true }

function Res.Sort(list)
	local key = Res.SORT_KEYS[ns.db.sortKey] and ns.db.sortKey or "age"
	local get, asc = Res.SORT_KEYS[key], ns.db.sortAsc
	table.sort(list, function(a, b)
		if a.hasSelf ~= b.hasSelf then return a.hasSelf end
		if a.delisted ~= b.delisted then return b.delisted end
		if a.social ~= b.social then return a.social end
		local va, vb = get(a), get(b)
		if va ~= vb then
			if asc then return va < vb end
			return va > vb
		end
		if a.age ~= b.age then return a.age > b.age end
		return a.id < b.id
	end)
	return list
end

-- groups, players (both filtered and sorted) and how many the filters hid
function Res.View()
	local groups, players, hidden = {}, {}, 0
	for _, e in ipairs(Res.list) do
		if not Res.Passes(e) then
			hidden = hidden + 1
		elseif e.isSolo then
			players[#players + 1] = e
		else
			groups[#groups + 1] = e
		end
	end
	return Res.Sort(groups), Res.Sort(players), hidden
end

-------------------------------------------------------------------------------
-- Searching. The game only lets addons search from a click or key press, so
-- these must be called from one.
-------------------------------------------------------------------------------
function Res.SearchLanguages()
	local set, any = {}, false
	for loc, on in pairs(ns.db.languages or {}) do
		if on then set[loc] = true; any = true end
	end
	if not any then set[ns.MyLanguage()] = true end
	return set
end

function Res.Search()
	local cat = ns.db.category
	if not cat then
		ns.Print(L["Pick a category first."])
		return false
	end
	local ids = Act.Picked()
	if #ids == 0 then ids = Act.ForCategory(cat) end
	C_LFGList.Search(cat, 0, 0, Res.SearchLanguages(), false, nil, ids)
	Res.busy, Res.failed, Res.stale = true, false, false
	Res.sentAt = GetTime()
	ns.Emit("SEARCHING")
	return true
end

-- search again if the last one is at least `gap` seconds old, else mark stale
function Res.AutoSearch(gap)
	if not ns.db.category then return end
	if not ns.db.autoSearch or Res.busy or (Res.sentAt and GetTime() - Res.sentAt < (gap or 3)) then
		Res.stale = true
		return
	end
	Res.Search()
end

-- point the search filter at activities you are listed for (or `ids`)
function Res.FocusOn(ids)
	if not ids then
		local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
		ids = active and active.activityIDs
	end
	if not ids or #ids == 0 then return false end
	local i = Act.Info(ids[1])
	if i and i.categoryID then ns.db.category = i.categoryID end
	wipe(ns.db.activities)
	for _, id in ipairs(ids) do ns.db.activities[id] = true end
	ns.Emit("ACTIVITIES")
	return true
end

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
ns.OnEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED", function()
	Res.busy, Res.failed = false, false
	Res.gotAt = GetTime()
	Res.Reload()
	ns.Emit("RESULTS")
end)

ns.OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED", function(id)
	Res.ReadOne(id)
	ns.Emit("RESULTS")
end)

ns.OnEvent("LFG_LIST_SEARCH_FAILED", function()
	Res.busy, Res.failed = false, true
	ns.Emit("RESULTS")
end)

ns.OnEvent("PLAYER_LOGIN", function()
	if C_LFGList.RequestAvailableActivities then C_LFGList.RequestAvailableActivities() end
end)
