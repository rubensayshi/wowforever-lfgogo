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

-- [zone id] = true for the dungeon's zone(s) and everything bordering them
local nearCache = setmetatable({}, { __mode = "k" })
local function NearSet(place)
	local set = nearCache[place]
	if not set then
		set = {}
		for _, id in ipairs(place) do
			set[id] = true
			local z = ZONES[id]
			if z then for i = 2, #z do set[z[i]] = true end end
		end
		nearCache[place] = set
	end
	return set
end

local function AreaIsNear(area, near)
	local place = PlaceOfArea(area)
	if not place then return false end
	for _, id in ipairs(place) do
		if near[id] then return true end
	end
	return false
end

-- Is this listing near what it is listed for? A player: where they are.
-- A group: where any of its members is. Looks at the activities you search
-- for when the listing has some of those, at all of its activities otherwise.
-- Listings without a known place or zone are not nearby.
function Nearby.Is(e)
	local picked
	for _, id in ipairs(e.activityIDs) do
		if ns.db.activities[id] then picked = true; break end
	end
	for _, id in ipairs(e.activityIDs) do
		if not picked or ns.db.activities[id] then
			local place = PlaceOfActivity(id)
			if place then
				local near = NearSet(place)
				if AreaIsNear(e.area, near) then return true end
				for _, m in ipairs(e.members) do
					if AreaIsNear(m.area, near) then return true end
				end
			end
		end
	end
	return false
end
