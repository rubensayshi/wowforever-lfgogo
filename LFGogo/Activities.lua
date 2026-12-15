local _, ns = ...
local L = ns.L

-- Group Finder categories and activities, with a quest-style difficulty colour
-- for each activity's suggested level range.

local Act = {}
ns.Act = Act

local info = {}   -- [id] = info table, or false when the game had none

function Act.Info(id)
	if not id then return nil end
	local i = info[id]
	if i == nil then
		i = C_LFGList.GetActivityInfoTable(id) or false
		info[id] = i
	end
	return i or nil
end

function Act.Short(id)
	local i = Act.Info(id)
	if not i then return "?" end
	if i.shortName and i.shortName ~= "" then return i.shortName end
	return i.fullName or "?"
end

function Act.Full(id)
	local i = Act.Info(id)
	return i and i.fullName or "?"
end

function Act.Range(id)
	local i = Act.Info(id)
	local lo = i and i.minLevelSuggestion or 0
	if lo <= 0 then return nil end
	local hi = i.maxLevelSuggestion or 0
	if hi < lo then hi = lo end
	return lo, hi
end

local FALLBACK = {
	impossible = { r = 1, g = 0.1, b = 0.1 },
	verydifficult = { r = 1, g = 0.5, b = 0.25 },
	difficult = { r = 1, g = 1, b = 0 },
	standard = { r = 0.25, g = 0.75, b = 0.25 },
	trivial = { r = 0.5, g = 0.5, b = 0.5 },
}

function Act.Difficulty(id)
	local lo, hi = Act.Range(id)
	if not lo then return nil end
	local me = UnitLevel("player") or 1
	if me > hi then return "trivial" end
	if me < lo - 2 then return "impossible" end
	if me < lo then return "verydifficult" end
	if me < (lo + hi) / 2 then return "difficult" end
	return "standard"
end

function Act.RGB(id)
	local d = Act.Difficulty(id)
	if not d then return nil end
	local c = (QuestDifficultyColors and QuestDifficultyColors[d]) or FALLBACK[d]
	return c.r, c.g, c.b
end

function Act.Tint(id, text)
	local r, g, b = Act.RGB(id)
	if not r then return text end
	return ns.Color(text, r, g, b)
end

-- "Scarlet Monastery (26-45)" in its colour, for menus and the editor
function Act.MenuLabel(id)
	local text = Act.Tint(id, Act.Full(id))
	local i = Act.Info(id)
	if i and i.minLevelSuggestion and i.minLevelSuggestion > 0 then
		text = text .. " " .. ns.Color(string.format("(%d-%d)", i.minLevelSuggestion, i.maxLevelSuggestion or 60), 0.53, 0.53, 0.53)
	end
	return text
end

function Act.MaxPlayers(id)
	local i = Act.Info(id)
	return i and i.maxNumPlayers or 0
end

-- the ids of your active listing, as a set
function Act.Listed()
	local set = {}
	local active = C_LFGList.HasActiveEntryInfo() and C_LFGList.GetActiveEntryInfo()
	for _, id in ipairs(active and active.activityIDs or {}) do set[id] = true end
	return set
end

-- a category's activities by level, then name; out-of-level ones left out
-- unless "Show all levels" is on (or you are listed for them)
function Act.ForCategory(cat, anyLevel)
	local out = {}
	if not cat then return out end
	local me = UnitLevel("player") or 1
	local listed = Act.Listed()
	for _, id in ipairs(C_LFGList.GetAvailableActivities(cat) or {}) do
		local i = Act.Info(id)
		if i then
			local lo, hi = i.minLevelSuggestion or 0, i.maxLevelSuggestion or 0
			local fits = (lo <= 0 or lo <= me) and (hi <= 0 or hi >= me)
			if anyLevel or ns.db.showAllLevels or listed[id] or fits then out[#out + 1] = id end
		end
	end
	table.sort(out, function(a, b)
		local ia, ib = Act.Info(a), Act.Info(b)
		local la, lb = ia.minLevelSuggestion or 0, ib.minLevelSuggestion or 0
		if la ~= lb then return la < lb end
		return (ia.fullName or "") < (ib.fullName or "")
	end)
	return out
end

function Act.Categories()
	local out = {}
	for _, id in ipairs(C_LFGList.GetAvailableCategories() or {}) do
		local ci = C_LFGList.GetLfgCategoryInfo(id)
		out[#out + 1] = { id = id, name = ci and ci.name or (L["Category"] .. " " .. id) }
	end
	return out
end

function Act.CategoryName(cat)
	for _, c in ipairs(Act.Categories()) do
		if c.id == cat then return c.name end
	end
	return L["Category"]
end

-- the activity ids you search for
function Act.Picked()
	local out = {}
	for id, on in pairs(ns.db.activities) do
		if on then out[#out + 1] = id end
	end
	table.sort(out)
	return out
end

ns.OnEvent("LFG_LIST_AVAILABILITY_UPDATE", function()
	wipe(info)
	ns.Emit("ACTIVITIES")
end)
