local ADDON, ns = ...
local L = ns.L

-- Shared helpers: game events, an internal message bus, colours, classes,
-- roles, playstyles and small text helpers.

LFGogo = ns
ns.addon = ADDON
ns.version = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"

-------------------------------------------------------------------------------
-- Game events: any number of handlers per event, registered on first use.
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

function ns.OnEvent(event, fn)
	local list = eventHandlers[event]
	if not list then
		list = {}
		eventHandlers[event] = list
		-- unknown events (other client versions) are skipped, not an error
		pcall(eventFrame.RegisterEvent, eventFrame, event)
	end
	list[#list + 1] = fn
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
	for _, fn in ipairs(eventHandlers[event] or {}) do fn(...) end
end)

-------------------------------------------------------------------------------
-- Internal bus between the addon's own parts.
--   RESULTS    the entry list or something shown in it changed
--   SEARCHING  a search was sent
--   SNAPSHOT   a new full result set was read
--   ENTRY      one entry was read again (arg: result id)
--   LISTING    your own listing changed
--   ACTIVITIES the available activities changed
--   MESSAGE    your saved message changed
--   THEME      the theme changed
-------------------------------------------------------------------------------
local listeners = {}

function ns.Listen(topic, fn)
	listeners[topic] = listeners[topic] or {}
	table.insert(listeners[topic], fn)
end

function ns.Emit(topic, ...)
	for _, fn in ipairs(listeners[topic] or {}) do fn(...) end
end

-------------------------------------------------------------------------------
-- Text and colour
-------------------------------------------------------------------------------
function ns.Print(msg)
	print("|cff4fc3f7LFG|r|cffffd100ogo|r: " .. tostring(msg))
end

local function byte(v) return math.floor(math.max(0, math.min(1, v or 0)) * 255 + 0.5) end

function ns.Hex(r, g, b)
	return string.format("ff%02x%02x%02x", byte(r), byte(g), byte(b))
end

-- text in a colour, as a |c escape
function ns.Color(text, r, g, b)
	return "|c" .. ns.Hex(r, g, b) .. tostring(text) .. "|r"
end

ns.GOLD = { 1, 0.82, 0 }
ns.GREY = { 0.6, 0.6, 0.6 }
ns.DIM = { 0.4, 0.4, 0.4 }

function ns.Gold(text) return ns.Color(text, 1, 0.82, 0) end
function ns.Grey(text) return ns.Color(text, 0.6, 0.6, 0.6) end
function ns.Green(text) return ns.Color(text, 0.4, 1, 0.4) end

function ns.Trim(s)
	return ((s or ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

function ns.IsSecret(v)
	return issecretvalue ~= nil and issecretvalue(v) or false
end

-- "Name-Realm" -> "name": how we key people we whispered or got invited by
function ns.BareName(name)
	if type(name) ~= "string" or name == "" or ns.IsSecret(name) then return nil end
	if Ambiguate then name = Ambiguate(name, "short") end
	return (name:match("^[^-]+") or name):lower()
end

-- short display name (realm dropped when it is your own)
function ns.ShowName(name)
	if not name then return "?" end
	return Ambiguate and Ambiguate(name, "short") or name
end

function ns.Age(sec)
	sec = math.max(0, math.floor(sec or 0))
	if sec < 60 then return string.format(L["%ds"], sec) end
	if sec < 3600 then return string.format(L["%dm"], math.floor(sec / 60)) end
	return string.format(L["%dh %dm"], math.floor(sec / 3600), math.floor(sec % 3600 / 60))
end

function ns.Sound(kit, fallback)
	local id = SOUNDKIT and SOUNDKIT[kit] or fallback
	if id and PlaySound then PlaySound(id) end
end

-- the number of true values in a set
function ns.CountSet(set)
	local n = 0
	for _, on in pairs(set or {}) do if on then n = n + 1 end end
	return n
end

-------------------------------------------------------------------------------
-- Classes
-------------------------------------------------------------------------------
ns.CLASSES = (CLASS_SORT_ORDER and #CLASS_SORT_ORDER > 0) and CLASS_SORT_ORDER
	or { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }

function ns.ClassName(file)
	if not file then return "" end
	local names = LOCALIZED_CLASS_NAMES_MALE
	return (names and names[file]) or (file:sub(1, 1) .. file:sub(2):lower())
end

function ns.ClassRGB(file)
	local c = file and RAID_CLASS_COLORS and RAID_CLASS_COLORS[file]
	if c then return c.r, c.g, c.b end
	return 1, 0.82, 0
end

function ns.ClassText(file, text)
	return ns.Color(text or ns.ClassName(file), ns.ClassRGB(file))
end

-------------------------------------------------------------------------------
-- Roles
-------------------------------------------------------------------------------
ns.ROLES = { "TANK", "HEALER", "DAMAGER" }
ns.ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
ns.ROLE_NAME = { TANK = L["Tank"], HEALER = L["Healer"], DAMAGER = L["Damage"] }

-- "Tank, Healer" for the roles that are true in a set
function ns.RoleList(set)
	local out = {}
	for _, role in ipairs(ns.ROLES) do
		if set and set[role] then out[#out + 1] = ns.ROLE_NAME[role] end
	end
	return table.concat(out, ", ")
end

-------------------------------------------------------------------------------
-- Playstyles
-------------------------------------------------------------------------------
do
	local e = Enum and Enum.LFGEntryGeneralPlaystyle
	ns.STYLES = e and { e.Learning, e.FunRelaxed, e.FunSerious, e.Expert } or { 1, 2, 3, 4 }
end
local STYLE_FALLBACK = { L["Learning"], L["Relaxed"], L["Competitive"], L["Expert"] }

function ns.StyleName(value)
	if not value or value == 0 then return "" end
	if GetGeneralPlaystyleString then
		local ok, s = pcall(GetGeneralPlaystyleString, value)
		if ok and type(s) == "string" and s ~= "" then return s end
	end
	for i, v in ipairs(ns.STYLES) do
		if v == value then return STYLE_FALLBACK[i] end
	end
	return ""
end

-------------------------------------------------------------------------------
-- Group state
-------------------------------------------------------------------------------
function ns.InGroup() return IsInGroup and IsInGroup() or false end

function ns.IsLeader()
	return not ns.InGroup() or (UnitIsGroupLeader and UnitIsGroupLeader("player")) or false
end

function ns.IsLeaderOrAssist()
	return ns.IsLeader() or (UnitIsGroupAssistant and UnitIsGroupAssistant("player")) or false
end
