local _, ns = ...
local L = ns.L

-- Check location: ask /who where a listing's leader and members are right
-- now. A search result's zone can be old or missing; /who gives the live one.
--
-- The game only sends a /who from a click or key press, and the server
-- throttles them, so names wait in a queue: every click on a row and every
-- key press while the window is open sends the next one, at most one per
-- GAP seconds. A zone found this way stands in for the search result's zone
-- for KEEP seconds.

local Locate = { GAP = 10, KEEP = 600, WAIT = 8 }
ns.Locate = Locate

local queue = {}     -- names waiting, in order
local queued = {}    -- [key] = true while in the queue
local seen = {}      -- [key] = { area = zone or nil, at = GetTime() }
local waiting        -- { key, name, at }: the /who on its way
local lastAt         -- GetTime() of the last /who we sent

local function Key(name) return ns.BareName(name) end

function Locate.Can()
	return C_FriendList ~= nil and C_FriendList.SendWho ~= nil
end

-- a /who for one of ours is on its way (its results are not for the Who List)
function Locate.Waiting()
	if waiting and GetTime() - waiting.at > Locate.WAIT then waiting = nil end
	return waiting ~= nil
end

function Locate.Pending() return #queue + (Locate.Waiting() and 1 or 0) end

-- what we found for a name, while still fresh
local function Fresh(key)
	local s = key and seen[key]
	if s and GetTime() - s.at <= Locate.KEEP then return s end
end

-- Sends the next /who when one is allowed. Call it only from a click or a
-- key press. Returns true when it sent one.
function Locate.Pump()
	if #queue == 0 or Locate.Waiting() or not Locate.Can() then return false end
	if lastAt and GetTime() - lastAt < Locate.GAP then return false end
	if InCombatLockdown and InCombatLockdown() then return false end
	local name = table.remove(queue, 1)
	local key = Key(name)
	queued[key] = nil
	waiting = { key = key, name = name, at = GetTime() }
	lastAt = GetTime()
	-- results to the UI, not to chat (Blizzard.lua keeps its window shut)
	if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
	local origin = Enum and Enum.SocialWhoOrigin and Enum.SocialWhoOrigin.Social or 1
	C_FriendList.SendWho('n-"' .. (Ambiguate and Ambiguate(name, "short") or name) .. '"', origin)
	ns.Emit("RESULTS")
	return true
end

-- queue the leader and members of a listing, then send the first if allowed
function Locate.Check(e)
	if not (e and Locate.Can()) then return end
	local me = Key(UnitName("player"))
	local names = { e.name }
	for _, m in ipairs(e.members) do
		if m.name and Key(m.name) ~= Key(e.name) then names[#names + 1] = m.name end
	end
	for _, name in ipairs(names) do
		local key = Key(name)
		local recent = seen[key] and GetTime() - seen[key].at < 30
		if key and key ~= me and not queued[key] and not recent and not (waiting and waiting.key == key) then
			queue[#queue + 1] = name
			queued[key] = true
		end
	end
	if not Locate.Pump() then ns.Emit("RESULTS") end
end

-- put the zones found by /who into a listing (called when it is read)
function Locate.Apply(e)
	local s = Fresh(Key(e.name))
	if s then
		e.area, e.located = s.area, s.at
	end
	for _, m in ipairs(e.members) do
		s = Fresh(Key(m.name))
		if s then m.area, m.located = s.area, s.at end
	end
end

-- one line for the row tooltip, or nil when nothing was asked
function Locate.Status(e)
	local names = { e.name }
	for _, m in ipairs(e.members) do names[#names + 1] = m.name end
	local left, newest, missing = 0, nil, 0
	for _, name in ipairs(names) do
		local key = Key(name)
		if key and (queued[key] or (waiting and waiting.key == key)) then left = left + 1 end
		local s = Fresh(key)
		if s then
			newest = math.max(newest or 0, s.at)
			if not s.area then missing = missing + 1 end
		end
	end
	if left > 0 then
		local wait = lastAt and math.max(0, Locate.GAP - (GetTime() - lastAt)) or 0
		if wait > 0 then
			return string.format(L["Checking location: %d to go, next in %ds (press any key)"], left, math.ceil(wait))
		end
		return string.format(L["Checking location: %d to go (press any key)"], left)
	end
	if newest then
		local text = string.format(L["Location checked %s ago"], ns.Age(GetTime() - newest))
		if missing > 0 then text = text .. ", " .. string.format(L["%d not found (offline?)"], missing) end
		return text
	end
end

ns.OnEvent("WHO_LIST_UPDATE", function()
	if not waiting then return end
	local w, area = waiting, nil
	waiting = nil
	-- a Who List search went out after ours: these results are its
	if ns.whoSentAt and ns.whoSentAt > w.at then return end
	local num = C_FriendList.GetNumWhoResults and C_FriendList.GetNumWhoResults() or 0
	for i = 1, num or 0 do
		local info = C_FriendList.GetWhoInfo(i)
		if info and Key(info.fullName) == w.key then
			area = info.area ~= "" and info.area or nil
			break
		end
	end
	seen[w.key] = { area = area, at = GetTime() }
	-- who results go back to the UI only while our Who List shows
	if C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(ns.Win.IsShown() and ns.Win.tab == 2) end
	for _, e in ipairs(ns.Res.list) do Locate.Apply(e) end
	ns.Emit("RESULTS")
end)

-- names left in the queue are dropped when the window closes
function Locate.Clear()
	wipe(queue)
	wipe(queued)
end
