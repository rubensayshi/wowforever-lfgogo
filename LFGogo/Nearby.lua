local _, ns = ...

local Nearby = {}
ns.Nearby = Nearby

-------------------------------------------------------------------------------
-- Nearby: is a listed player close to the dungeon they are listed for?
--
-- "Close" means standing in the zone the dungeon's entrance is in (or inside
-- the dungeon itself), or in a zone that borders it on foot.
--
-- The game only tells us a player's zone as text in the client's language,
-- so zones are kept by area id here and their names are asked from the game;
-- the English names are the fallback when the game does not answer.
-------------------------------------------------------------------------------

-- [areaID] = { English name, zones you can walk to from there... }
local ZONES = {
	-- Eastern Kingdoms
	[1]    = { "Dun Morogh", 1537, 38 },
	[3]    = { "Badlands", 38, 51 },
	[4]    = { "Blasted Lands", 8 },
	[8]    = { "Swamp of Sorrows", 41, 4 },
	[10]   = { "Duskwood", 12, 40, 44, 33, 41 },
	[11]   = { "Wetlands", 45, 38 },
	[12]   = { "Elwynn Forest", 1519, 40, 44, 10 },
	[25]   = { "Blackrock Mountain", 51, 46 },
	[28]   = { "Western Plaguelands", 85, 36, 139, 47 },
	[33]   = { "Stranglethorn Vale", 10 },
	[36]   = { "Alterac Mountains", 267, 28 },
	[38]   = { "Loch Modan", 11, 1, 3 },
	[40]   = { "Westfall", 12, 10 },
	[41]   = { "Deadwind Pass", 10, 8 },
	[44]   = { "Redridge Mountains", 46, 12, 10 },
	[45]   = { "Arathi Highlands", 267, 11 },
	[46]   = { "Burning Steppes", 25, 51, 44 },
	[47]   = { "The Hinterlands", 267, 28 },
	[51]   = { "Searing Gorge", 25, 46, 3 },
	[85]   = { "Tirisfal Glades", 1497, 130, 28 },
	[130]  = { "Silverpine Forest", 85, 267 },
	[139]  = { "Eastern Plaguelands", 28 },
	[267]  = { "Hillsbrad Foothills", 130, 36, 45, 47 },
	[1497] = { "Undercity", 85 },
	[1519] = { "Stormwind City", 12 },
	[1537] = { "Ironforge", 1 },
	-- Kalimdor
	[14]   = { "Durotar", 1637, 17 },
	[15]   = { "Dustwallow Marsh", 17 },
	[16]   = { "Azshara", 331 },
	[17]   = { "The Barrens", 14, 215, 331, 406, 15, 400 },
	[141]  = { "Teldrassil", 1657 },
	[148]  = { "Darkshore", 331 },
	[215]  = { "Mulgore", 1638, 17 },
	[331]  = { "Ashenvale", 17, 406, 148, 361, 16 },
	[357]  = { "Feralas", 405, 400 },
	[361]  = { "Felwood", 331, 618, 493 },
	[400]  = { "Thousand Needles", 17, 357, 440 },
	[405]  = { "Desolace", 406, 357 },
	[406]  = { "Stonetalon Mountains", 17, 331, 405 },
	[440]  = { "Tanaris", 400, 490 },
	[490]  = { "Un'Goro Crater", 440, 1377 },
	[493]  = { "Moonglade", 361 },
	[618]  = { "Winterspring", 361 },
	[1377] = { "Silithus", 490 },
	[1637] = { "Orgrimmar", 14 },
	[1638] = { "Thunder Bluff", 215 },
	[1657] = { "Darnassus", 141 },
}

-- [instance map id] = { zones = where the entrance is, English names... }
-- Blackrock Mountain sits between two zones and is tiny, so its dungeons
-- count as being in all three.
local BLACKROCK = { 25, 46, 51 }
local DUNGEONS = {
	[389] = { zones = { 1637 }, "Ragefire Chasm" },
	[43]  = { zones = { 17 },   "Wailing Caverns" },
	[36]  = { zones = { 40 },   "The Deadmines", "Deadmines" },
	[33]  = { zones = { 130 },  "Shadowfang Keep" },
	[48]  = { zones = { 331 },  "Blackfathom Deeps" },
	[34]  = { zones = { 1519 }, "The Stockade", "Stormwind Stockade", "Stockade" },
	[90]  = { zones = { 1 },    "Gnomeregan" },
	[47]  = { zones = { 17 },   "Razorfen Kraul" },
	[189] = { zones = { 85 },   "Scarlet Monastery" },
	[129] = { zones = { 17 },   "Razorfen Downs" },
	[70]  = { zones = { 3 },    "Uldaman" },
	[209] = { zones = { 440 },  "Zul'Farrak" },
	[349] = { zones = { 405 },  "Maraudon" },
	[109] = { zones = { 8 },    "The Temple of Atal'Hakkar", "Temple of Atal'Hakkar", "Sunken Temple" },
	[230] = { zones = BLACKROCK, "Blackrock Depths" },
	[229] = { zones = BLACKROCK, "Blackrock Spire" },
	[289] = { zones = { 28 },   "Scholomance" },
	[329] = { zones = { 139 },  "Stratholme" },
	[429] = { zones = { 357 },  "Dire Maul" },
	-- raids
	[409] = { zones = BLACKROCK, "Molten Core" },
	[469] = { zones = BLACKROCK, "Blackwing Lair" },
	[249] = { zones = { 15 },   "Onyxia's Lair" },
	[309] = { zones = { 33 },   "Zul'Gurub" },
	[509] = { zones = { 1377 }, "Ruins of Ahn'Qiraj", "Ahn'Qiraj Ruins" },
	[531] = { zones = { 1377 }, "Temple of Ahn'Qiraj", "Ahn'Qiraj Temple", "Ahn'Qiraj" },
	[533] = { zones = { 139 },  "Naxxramas" },
}

-------------------------------------------------------------------------------
-- Names -> places. A place is a list of zone ids: one for a zone, the
-- entrance zone(s) for a dungeon.
-------------------------------------------------------------------------------
local byName          -- [lower-case name] = place
local nameList        -- the same names, longest first
local byInstance      -- [instance map id] = place

local function AddName(name, place)
	if type(name) ~= "string" or name == "" then return end
	name = name:lower()
	if not byName[name] then
		byName[name] = place
		nameList[#nameList + 1] = name
	end
end

local function GameName(fn, id)
	if not fn then return nil end
	local ok, name = pcall(fn, id)
	return ok and type(name) == "string" and name ~= "" and name or nil
end

local function BuildIndex()
	byName, nameList, byInstance = {}, {}, {}
	local areaName = C_Map and C_Map.GetAreaInfo
	-- only trust the game's instance names if it really answers per instance
	-- (and not with the zone you are standing in, whatever is asked)
	local instanceName = GetRealZoneText
	if GameName(instanceName, 389) == GameName(instanceName, 43) then instanceName = nil end
	-- dungeons first: their names win when a zone would also fit
	for instanceID, d in pairs(DUNGEONS) do
		byInstance[instanceID] = d.zones
		AddName(GameName(instanceName, instanceID), d.zones)
		for _, name in ipairs(d) do AddName(name, d.zones) end
	end
	for areaID, z in pairs(ZONES) do
		local place = { areaID }
		AddName(GameName(areaName, areaID), place)
		AddName(z[1], place)
	end
	table.sort(nameList, function(a, b)
		if #a ~= #b then return #a > #b end
		return a < b
	end)
end

-- the place a zone text ("The Barrens", "Wailing Caverns") stands for
local function PlaceOfArea(area)
	if not area or area == "" then return nil end
	if not byName then BuildIndex() end
	return byName[area:lower()]
end

-- the place an activity is about: a dungeon's entrance, or a zone
local activityPlace = {}
local function PlaceOfActivity(activityID)
	local place = activityPlace[activityID]
	if place ~= nil then return place or nil end
	if not byName then BuildIndex() end
	local info = ns.Act.Info(activityID)
	place = info and info.mapID and byInstance[info.mapID]
	if not place and info then
		-- "Scarlet Monastery: Library", "Dire Maul - East": the longest name found in it
		for _, text in ipairs({ info.fullName, info.shortName }) do
			if type(text) == "string" and text ~= "" then
				text = text:lower()
				for _, name in ipairs(nameList) do
					if text:find(name, 1, true) then place = byName[name]; break end
				end
			end
			if place then break end
		end
	end
	activityPlace[activityID] = place or false
	return place or nil
end

-- [zone id] = how many zone borders you cross from there to reach the
-- dungeon's zone(s): 0 for the zone itself, 1 for a bordering zone, and so on.
-- Walks the border lists outward from the dungeon. Zones on another
-- continent are not in it.
local hopCache = setmetatable({}, { __mode = "k" })
local function Hops(place)
	local hops = hopCache[place]
	if hops then return hops end
	hops = {}
	local queue = {}
	for _, id in ipairs(place) do
		if hops[id] == nil then
			hops[id] = 0
			queue[#queue + 1] = id
		end
	end
	local i = 1
	while queue[i] do
		local id = queue[i]
		local z = ZONES[id]
		if z then
			for k = 2, #z do
				local next = z[k]
				if hops[next] == nil then
					hops[next] = hops[id] + 1
					queue[#queue + 1] = next
				end
			end
		end
		i = i + 1
	end
	hopCache[place] = hops
	return hops
end

-- hops from a zone text to the dungeon: a number, false when the zone is
-- known but can't be reached on foot (another continent), nil when unknown
local function AreaHops(area, hops)
	local place = PlaceOfArea(area)
	if not place then return nil end
	local best = false
	for _, id in ipairs(place) do
		local h = hops[id]
		if h and (not best or h < best) then best = h end
	end
	return best
end

local function Closer(a, b)
	if a == nil then return b end
	if b == nil then return a end
	if a == false then return b end
	if b == false then return a end
	return math.min(a, b)
end

-- the farther of two distances; unknown (nil) counts as nothing,
-- another continent (false) as the farthest
local function Farther(a, b)
	if a == nil then return b end
	if b == nil then return a end
	if a == false or b == false then return false end
	return math.max(a, b)
end

-- The activities to measure against: the ones you search for when the
-- listing has some of those, all of its activities otherwise.
local function EachPlace(e, fn)
	local picked
	for _, id in ipairs(e.activityIDs) do
		if ns.db.activities[id] then picked = true; break end
	end
	for _, id in ipairs(e.activityIDs) do
		if not picked or ns.db.activities[id] then
			local place = PlaceOfActivity(id)
			if place then fn(id, Hops(place)) end
		end
	end
end

-- Runs measure(hops) per activity and keeps the closest result.
local function Best(e, measure)
	local best, bestActivity
	EachPlace(e, function(id, hops)
		local d = measure(hops)
		local was = best
		best = Closer(best, d)
		if best ~= was or not bestActivity then bestActivity = id end
	end)
	return best, bestActivity
end

-- How far is this listing from what it is listed for, in zone borders?
-- A player: where they are. A group: its closest member, or with
-- farthest = true its farthest one. Returns the hops (a number; false =
-- known zone but not reachable on foot; nil = unknown) and the activity.
function Nearby.Distance(e, farthest)
	local pick = farthest and Farther or Closer
	return Best(e, function(hops)
		local d = AreaHops(e.area, hops)
		for _, m in ipairs(e.members) do d = pick(d, AreaHops(m.area, hops)) end
		return d
	end)
end

-- How far one zone text (a group member's) is from what the listing is for.
function Nearby.AreaDistance(e, area)
	return (Best(e, function(hops) return AreaHops(area, hops) end))
end

-- Colour for a distance: green next to the dungeon, through yellow and
-- orange to red when it's far or on another continent.
local SHADES = {
	[0] = { 0.25, 1, 0.25 },
	[1] = { 0.6, 1, 0.3 },
	[2] = { 1, 0.9, 0.2 },
	[3] = { 1, 0.6, 0.15 },
}
function Nearby.RGB(d)
	local c = type(d) == "number" and (SHADES[d] or { 1, 0.35, 0.25 }) or { 1, 0.35, 0.25 }
	return c[1], c[2], c[3]
end

-- Short tag for the Zone column: "0", "1", "2"... up to "9+" (also for
-- another continent), nil when the zone or the dungeon's place is unknown.
function Nearby.Tag(d)
	if type(d) == "number" and d < 9 then return tostring(d) end
	if d ~= nil then return "9+" end
end

-- Nearby: in the dungeon's zone, or one zone away from it.
function Nearby.Is(e)
	local d = Nearby.Distance(e)
	return type(d) == "number" and d <= 1
end
