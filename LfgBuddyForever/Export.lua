local ADDON, M = ...

-------------------------------------------------------------------------------
-- Log export: writes the group finder results to Logs\General.log so a
-- companion app on the same machine can follow them by tailing that file.
--
-- Every line this file writes looks like (after the client's own prefix,
-- "M/D HH:MM:SS.mmm [N][Lua] "):
--
--     ~LFGB1 <msgId> <part>/<parts> <data>
--
-- Join the <data> of all parts of one <msgId> (in order) to get one JSON
-- object. Its "t" field says what it is:
--
--     hello           once per login / reload: a new session starts, msgId
--                     and seq start again from 1
--     snapshot_begin  a search finished; "count" entry messages follow
--     entry           one listing of that snapshot ("seq" ties them together)
--     snapshot_end    the snapshot is complete: it replaces the previous one
--     update          one listing changed since the last snapshot
--     search_failed   the search failed, the last snapshot is still the latest
--     lookup          "Armory" was clicked on a player: show their profile
--
-- Lines starting with ~LFGB0 are padding and must be ignored: the client only
-- writes its log to disk about every 50 KB, so after real data we push that
-- much filler through to make the data show up right away.
-------------------------------------------------------------------------------
local PREFIX = "~LFGB1"
local PAD_PREFIX = "~LFGB0"
local PROTOCOL = 1
local MAX_CHUNK = 1500          -- bytes of data per line (lines over ~4 KB get cut)
local PUMP_BYTES = 66 * 1024    -- has to be more than the client's log buffer
local PUMP_GAP = 1              -- seconds between two pumps at most
local UPDATE_DELAY = 1          -- changed listings are collected this long

local DEFAULTS = { enabled = true, pump = true }

local logMessage = C_Log and C_Log.LogMessage

local function Cfg()
	local db = M.db
	if not db then return nil end
	if type(db.export) ~= "table" then db.export = {} end
	for k, v in pairs(DEFAULTS) do
		if db.export[k] == nil then db.export[k] = v end
	end
	return db.export
end

local function Enabled()
	local cfg = logMessage and Cfg()
	return cfg and cfg.enabled or false
end

-------------------------------------------------------------------------------
-- JSON
-------------------------------------------------------------------------------
local ARRAY = {}
local function arr(t) return setmetatable(t or {}, ARRAY) end

-- | and % are escaped too: both have a meaning of their own to the client
local ESC = {
	['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t",
	["|"] = "\\u007c", ["%"] = "\\u0025",
}
local function EscapeChar(c)
	return ESC[c] or string.format("\\u%04x", c:byte())
end

local function Encode(v)
	if v == nil or (issecretvalue and issecretvalue(v)) then return "null" end
	local t = type(v)
	if t == "boolean" then
		return v and "true" or "false"
	elseif t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then return "null" end
		if v == math.floor(v) then return string.format("%d", v) end
		return string.format("%.14g", v)
	elseif t == "string" then
		return '"' .. (v:gsub('[%c"\\|%%]', EscapeChar)) .. '"'
	elseif t == "table" then
		local out = {}
		if getmetatable(v) == ARRAY then
			for i = 1, #v do out[i] = Encode(v[i]) end
			return "[" .. table.concat(out, ",") .. "]"
		end
		local keys = {}
		for k in pairs(v) do keys[#keys + 1] = tostring(k) end
		table.sort(keys)   -- a fixed order, so equal tables give equal text
		for _, k in ipairs(keys) do
			local val = v[k]
			if val == nil then val = v[tonumber(k)] end
			out[#out + 1] = Encode(k) .. ":" .. Encode(val)
		end
		return "{" .. table.concat(out, ",") .. "}"
	end
	return "null"
end

-------------------------------------------------------------------------------
-- Writing
-------------------------------------------------------------------------------
local msgId = 0
local lastPump, pumpPending = 0, false
local padLine

local function Pump()
	pumpPending = false
	lastPump = GetTime()
	padLine = padLine or (PAD_PREFIX .. " " .. string.rep(".", 1000))
	for _ = 1, math.ceil(PUMP_BYTES / #padLine) do logMessage(padLine) end
end

local function RequestPump(force)
	local cfg = Cfg()
	if pumpPending or not (force or (cfg and cfg.pump)) then return end
	pumpPending = true
	C_Timer.After(math.max(0.05, PUMP_GAP - (GetTime() - lastPump)), Pump)
end

local function Send(msg, forcePump)
	local json = Encode(msg)
	local len = #json
	local parts, pos = {}, 1
	while pos <= len do
		local stop = math.min(pos + MAX_CHUNK - 1, len)
		-- never cut a UTF-8 character in two
		while stop < len and stop > pos do
			local b = json:byte(stop + 1)
			if b < 128 or b > 191 then break end
			stop = stop - 1
		end
		parts[#parts + 1] = json:sub(pos, stop)
		pos = stop + 1
	end
	msgId = msgId + 1
	for i, part in ipairs(parts) do
		logMessage(string.format("%s %d %d/%d ", PREFIX, msgId, i, #parts) .. part)
	end
	RequestPump(forcePump)
end

-------------------------------------------------------------------------------
-- Entries
-------------------------------------------------------------------------------
local function ExportEntry(e)
	local activities = arr()
	for _, id in ipairs(e.activityIDs or {}) do
		activities[#activities + 1] = { id = id, name = M.ActivityFullName(id) }
	end
	local members = arr()
	for _, m in ipairs(e.members or {}) do
		local r = m.lfgRoles
		members[#members + 1] = {
			name = m.name, class = m.class, level = m.level, role = m.role, area = m.area,
			leader = m.isLeader and true or nil,
			lfgRoles = r and { tank = r.tank and true or false, healer = r.healer and true or false, dps = r.dps and true or false } or nil,
		}
	end
	return {
		id = e.id, leader = e.name, class = e.class, level = e.level, area = e.area,
		solo = e.isSolo, numMembers = e.numMembers, maxPlayers = e.maxPlayers,
		delisted = e.delisted, hasSelf = e.hasSelf, comment = e.comment,
		playstyle = e.playstyle, newPlayerFriendly = e.newPlayerFriendly,
		activities = activities, roles = e.roles, needs = e.needs, counts = e.counts,
		members = members,
	}
end

local seq = 0
local sent = {}      -- [id] = the JSON last written for that listing (without its age)
local dirty = {}     -- [id] = true: changed since then
local flushPending = false

local function SendSnapshot()
	if not Enabled() then return end
	seq = seq + 1
	wipe(sent)
	wipe(dirty)
	Send({ t = "snapshot_begin", seq = seq, count = #M.entries, category = M.db.category, time = time() })
	for _, e in ipairs(M.entries) do
		local data = ExportEntry(e)
		sent[e.id] = Encode(data)
		Send({ t = "entry", seq = seq, age = e.age, e = data })
	end
	Send({ t = "snapshot_end", seq = seq })
end

local function FlushUpdates()
	flushPending = false
	if not Enabled() then wipe(dirty); return end
	for _, e in ipairs(M.entries) do
		if dirty[e.id] then
			local data = ExportEntry(e)
			local sig = Encode(data)
			if sig ~= sent[e.id] then   -- the game reports "updated" far more often than anything changes
				sent[e.id] = sig
				Send({ t = "update", seq = seq, age = e.age, e = data })
			end
		end
	end
	wipe(dirty)
end

local function Safe(fn, ...)
	local ok, err = pcall(fn, ...)
	if not ok and not M.exportErrorShown then
		M.exportErrorShown = true
		M.Print("log export failed: " .. tostring(err))
	end
end

-- Core's event handler looks these up on M each time, so wrapping them here
-- is enough and Core.lua stays as it came.
local RebuildEntries, UpdateEntry = M.RebuildEntries, M.UpdateEntry

function M.RebuildEntries(...)
	RebuildEntries(...)
	Safe(SendSnapshot)
end

function M.UpdateEntry(id, ...)
	UpdateEntry(id, ...)
	if not Enabled() then return end
	dirty[id] = true
	if not flushPending then
		flushPending = true
		C_Timer.After(UPDATE_DELAY, function() Safe(FlushUpdates) end)
	end
end

-- "us", "kr", ...: the armory keeps its characters per region
local REGIONS = { "us", "kr", "eu", "tw", "cn" }
local function Region()
	local ok, id = pcall(GetCurrentRegion)
	return ok and REGIONS[id] or nil
end

-- Asks the companion app to show this player's armory profile. A click asks
-- for this, so it is written (and pushed out) even when the export of search
-- results is turned off.
function M.CanArmoryLookup()
	return logMessage ~= nil
end

-- quiet: only add them to the companion page, do not open a browser tab
function M.ArmoryLookup(name, class, level, quiet)
	if not logMessage or type(name) ~= "string" or name == "" then return end
	Safe(Send, {
		t = "lookup", name = name, class = class, level = level,
		region = Region(), realm = GetRealmName and GetRealmName() or nil, time = time(),
		open = not quiet,
	}, true)
end

local function SendHello()
	if not Enabled() then return end
	Send({
		t = "hello", protocol = PROTOCOL, addon = M.VERSION, region = Region(),
		session = string.format("%d-%d", time(), math.random(100000, 999999)),
		player = UnitName("player"), realm = GetRealmName and GetRealmName() or nil,
		locale = GetLocale and GetLocale() or nil, time = time(),
	})
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("LFG_LIST_SEARCH_FAILED")
ev:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_LOGIN" then
		Safe(SendHello)
	elseif Enabled() then
		Safe(Send, { t = "search_failed", seq = seq, time = time() })
	end
end)

-------------------------------------------------------------------------------
-- /lfgb export [on|off|pump]
-------------------------------------------------------------------------------
local slash = SlashCmdList.LFGBUDDY
SlashCmdList.LFGBUDDY = function(msg)
	local arg = (msg or ""):lower():match("^%s*export%s*(.-)%s*$")
	if not arg then return slash(msg) end
	local cfg = Cfg()
	if not logMessage then
		M.Print("log export is not possible: this client has no C_Log.LogMessage.")
		return
	end
	if not cfg then return end
	if arg == "on" or arg == "off" then
		cfg.enabled = arg == "on"
		if cfg.enabled then
			Safe(SendHello)
			Safe(SendSnapshot)
		end
	elseif arg == "pump" then
		cfg.pump = not cfg.pump
	elseif arg ~= "" then
		M.Print("/lfgb export on | off - write search results to Logs\\General.log or not")
		M.Print("/lfgb export pump - turn the padding that makes the log show up right away on or off")
		return
	end
	M.Print(string.format("log export is %s, instant writing (about 66 KB of padding per update) is %s.",
		cfg.enabled and "on" or "off", cfg.pump and "on" or "off"))
end
