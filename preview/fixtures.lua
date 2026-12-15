-- Fake game data for the preview. Edit freely: the page reloads on save.
-- Everything the addon would normally get from the game server comes from here.

return {
	player = {
		name = "Previewer", realm = "Forever", class = "SHAMAN", level = 32, faction = "Horde",
		guild = "Preview Guild",
		inGroup = false,     -- true: you are in a party
		isLeader = true,     -- only matters when inGroup is true
		inCombat = false,
		roles = { tank = false, healer = true, dps = true },   -- your LFG roles
	},

	categories = {
		{ id = 2, name = "Dungeons" },
		{ id = 114, name = "Raids" },
		{ id = 116, name = "Quests & Zones" },
	},

	-- min/max are the suggested levels; players is the group size
	activities = {
		{ id = 801, category = 2, name = "Ragefire Chasm", short = "RFC", min = 13, max = 18 },
		{ id = 802, category = 2, name = "Wailing Caverns", short = "WC", min = 17, max = 24 },
		{ id = 803, category = 2, name = "The Deadmines", short = "DM", min = 17, max = 26 },
		{ id = 804, category = 2, name = "Shadowfang Keep", short = "SFK", min = 22, max = 30 },
		{ id = 805, category = 2, name = "Blackfathom Deeps", short = "BFD", min = 24, max = 32 },
		{ id = 806, category = 2, name = "The Stockade", short = "Stocks", min = 24, max = 32 },
		{ id = 807, category = 2, name = "Gnomeregan", short = "Gnomer", min = 29, max = 38 },
		{ id = 808, category = 2, name = "Razorfen Kraul", short = "RFK", min = 29, max = 38 },
		{ id = 809, category = 2, name = "Scarlet Monastery: Graveyard", short = "SM GY", min = 28, max = 38 },
		{ id = 810, category = 2, name = "Scarlet Monastery: Library", short = "SM Lib", min = 31, max = 40 },
		{ id = 811, category = 2, name = "Scarlet Monastery: Armory", short = "SM Arm", min = 34, max = 42 },
		{ id = 812, category = 2, name = "Scarlet Monastery: Cathedral", short = "SM Cath", min = 36, max = 45 },
		{ id = 813, category = 2, name = "Razorfen Downs", short = "RFD", min = 37, max = 46 },
		{ id = 814, category = 2, name = "Uldaman", short = "Ulda", min = 41, max = 51 },
		{ id = 815, category = 2, name = "Zul'Farrak", short = "ZF", min = 44, max = 54 },
		{ id = 816, category = 2, name = "Maraudon", short = "Mara", min = 46, max = 55 },
		{ id = 817, category = 2, name = "Sunken Temple", short = "ST", min = 50, max = 56 },
		{ id = 818, category = 2, name = "Blackrock Depths", short = "BRD", min = 52, max = 60 },
		{ id = 819, category = 2, name = "Scholomance", short = "Scholo", min = 58, max = 60 },
		{ id = 820, category = 2, name = "Stratholme", short = "Strat", min = 58, max = 60 },
		{ id = 901, category = 114, name = "Molten Core", short = "MC", min = 60, max = 60, players = 40 },
		{ id = 902, category = 114, name = "Onyxia's Lair", short = "Ony", min = 60, max = 60, players = 40 },
		{ id = 903, category = 114, name = "Zul'Gurub", short = "ZG", min = 60, max = 60, players = 20 },
		{ id = 951, category = 116, name = "Stranglethorn Vale", short = "STV", min = 30, max = 45 },
		{ id = 952, category = 116, name = "Desolace", short = "Deso", min = 30, max = 40 },
		{ id = 953, category = 116, name = "Hillsbrad Foothills", short = "Hillsbrad", min = 20, max = 30 },
	},

	-- Hand-written listings, shown as written. `members` makes it a group
	-- (the first member is the leader); without it the listing is one player.
	listings = {
		{ name = "Grommash", class = "WARRIOR", level = 33, zone = "Orgrimmar", activities = { 807, 809 },
			comment = "Tank LF healer + dps, have the prequest, full clear", playstyle = 2, age = 95, guild = 1,
			members = {
				{ name = "Grommash", class = "WARRIOR", level = 33, role = "TANK", zone = "Orgrimmar" },
				{ name = "Zappy", class = "MAGE", level = 31, role = "DAMAGER", zone = "The Barrens" },
				{ name = "Stabbs", class = "ROGUE", level = 34, role = "DAMAGER", zone = "Orgrimmar" },
			} },
		{ name = "Moonwhisper", class = "DRUID", level = 30, zone = "Thunder Bluff", activities = { 808 },
			comment = "healer here, can also tank if needed :)", roles = { tank = true, healer = true }, age = 40, friends = 1 },
		{ name = "Oldlisting", class = "HUNTER", level = 36, zone = "Hillsbrad Foothills", activities = { 810 },
			comment = "this one was removed while you were looking", roles = { dps = true }, age = 1300, delisted = true },
		{ name = "Goldseller", class = "MAGE", level = 60, zone = "Orgrimmar", activities = { 807, 808, 809, 810 },
			comment = "WTS boost service cheap gold fast delivery, whisper me for prices and a very long description that should be cut off", roles = { dps = true }, age = 12 },
	},

	-- On top of those, this many random listings are generated (same every reload).
	randomListings = 45,
	names = {
		"Thokk", "Zuljin", "Varimathras", "Sylvanas", "Rexxar", "Rokhan", "Senjin", "Drekthar", "Nazgrel", "Saurfang",
		"Kargath", "Garona", "Durotan", "Orgrim", "Guldan", "Cairne", "Baine", "Hamuul", "Magatha", "Voljin",
		"Zalazane", "Gazlowe", "Mokvar", "Eitrigg", "Jorin", "Krenna", "Lantresor", "Mogor", "Nekros", "Zaela",
		"Blackhand", "Rend", "Maim", "Dalrend", "Griselda", "Tagar", "Utvoch", "Shagara", "Belgrom", "Zor",
		"Kazkaz", "Runthak", "Molthor", "Sharlindra", "Faranell", "Lilian", "Bethor", "Gunther", "Thule", "Vorrel",
	},
	zones = { "Orgrimmar", "The Barrens", "Thunder Bluff", "Undercity", "Stonetalon Mountains", "Ashenvale",
		"Hillsbrad Foothills", "Thousand Needles", "Desolace", "Stranglethorn Vale", "Arathi Highlands", "Tirisfal Glades" },
	comments = {
		"", "", "", "LFM need tank", "need healer then go", "LF1M dps", "chill run, first time here", "quest run, all quests",
		"fast run, know the fights", "LFG any role", "Can summon", "need 2 more, have warlock", "spellcleave, mages pref",
		"lf tank and healer!!", "full run + quests", "Whisper me your level and class", "going now",
	},

	-- /who results
	who = {
		{ name = "Thokk", guild = "Preview Guild", level = 32, race = "Orc", class = "WARRIOR", zone = "Orgrimmar" },
		{ name = "Moonwhisper", guild = "", level = 30, race = "Tauren", class = "DRUID", zone = "Thunder Bluff" },
		{ name = "Zappy", guild = "Sparks", level = 31, race = "Troll", class = "MAGE", zone = "The Barrens" },
		{ name = "Stabbs", guild = "Sparks", level = 34, race = "Undead", class = "ROGUE", zone = "Orgrimmar" },
		{ name = "Lilian", guild = "Forsaken Few", level = 29, race = "Undead", class = "PRIEST", zone = "Tirisfal Glades" },
		{ name = "Rexxar", guild = "", level = 35, race = "Orc", class = "HUNTER", zone = "Desolace" },
		{ name = "Guldan", guild = "Shadow Council", level = 33, race = "Orc", class = "WARLOCK", zone = "Ashenvale" },
		{ name = "Cairne", guild = "Preview Guild", level = 36, race = "Tauren", class = "SHAMAN", zone = "Thousand Needles" },
	},
}
