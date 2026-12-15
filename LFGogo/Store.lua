local ADDON, ns = ...

-- Saved settings (LFGogoDB). Missing keys are filled from DEFAULTS on load;
-- ns.db is the live table. "READY" is emitted once it is there.

ns.LANGUAGES = {
	{ "enUS", "English" }, { "deDE", "Deutsch" }, { "frFR", "Français" },
	{ "esES", "Español (EU)" }, { "esMX", "Español (AL)" }, { "ptBR", "Português" },
	{ "itIT", "Italiano" }, { "ruRU", "Русский" }, { "koKR", "한국어" },
	{ "zhCN", "简体中文" }, { "zhTW", "繁體中文" },
}

local DEFAULTS = {
	theme = "modern",
	sortKey = "age",
	sortAsc = false,
	replaceBlizzard = true,
	showAllLevels = false,
	autoSearch = true,
	hideWords = "",
	languages = false,        -- false until the first load fills it in
	category = false,
	activities = {},          -- [activityID] = true: what you search for
	hidden = {},              -- [leader name] = true
	contacted = {},           -- [bare name] = { sent = t, replied = t }
	whispers = {},            -- ["Name-Realm"] = saved message
	collapsed = {},           -- groups / players = true
	filters = {
		groups = true,
		players = true,
		has = {},             -- [ROLE] = true: groups that have it, players who can play it
		needs = {},           -- [ROLE] = true: groups that still need it
		classes = {},         -- [CLASS] = true: only these
		noClasses = {},       -- [CLASS] = true: not these
		minLevel = false,
		maxLevel = false,
		styles = {},          -- [playstyle] = true
		nearby = false,
		find = "",
		hideDelisted = true,
	},
	point = false,
	size = false,
	tourDone = false,
	export = { enabled = true, pump = true },
	inviteWhisper = { on = false, text = "" },   -- whisper players you invite
}

local function Fill(target, defaults)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(target[k]) ~= "table" then target[k] = {} end
			Fill(target[k], v)
		elseif target[k] == nil then
			target[k] = v
		end
	end
	return target
end

function ns.MyLanguage()
	local loc = GetLocale and GetLocale() or "enUS"
	if loc == "enGB" then loc = "enUS" end
	return loc
end

function ns.AllLanguages()
	local set = {}
	for _, l in ipairs(ns.LANGUAGES) do set[l[1]] = true end
	return set
end

ns.OnEvent("ADDON_LOADED", function(name)
	if name ~= ADDON then return end
	if type(LFGogoDB) ~= "table" then LFGogoDB = {} end
	ns.db = Fill(LFGogoDB, DEFAULTS)
	ns.db.filters.roles = nil   -- before Has / Needs, one role filter
	if ns.db.sortKey == "zone" then ns.db.sortKey, ns.db.sortAsc = "age", false end   -- no Zone column any more
	if not ns.db.languages then ns.db.languages = ns.AllLanguages() end
	ns.Emit("READY")
end)

-- the filter state back to "show everything" (hide words and hidden players stay)
function ns.ResetFilters()
	local f = ns.db.filters
	f.groups, f.players = true, true
	wipe(f.has)
	wipe(f.needs)
	wipe(f.classes)
	wipe(f.noClasses)
	wipe(f.styles)
	f.minLevel, f.maxLevel = false, false
	f.nearby = false
	f.find = ""
	f.hideDelisted = true
end

function ns.FiltersActive()
	local f = ns.db.filters
	return not f.groups or not f.players
		or next(f.has) ~= nil or next(f.needs) ~= nil or next(f.classes) ~= nil or next(f.noClasses) ~= nil or next(f.styles) ~= nil
		or (f.minLevel and true or false) or (f.maxLevel and true or false)
		or f.nearby or (f.find or "") ~= ""
end
