-- Entry point: loads the shim, then the addon's files in .toc order, then
-- fires the login events, like the game does.

local js = require "js"
local host = js.global.__wowhost

local function loadFile(path, ...)
	local src = host:readFile(path)
	if src == nil then error("preview: missing file " .. path) end
	local fn, err = load(src, "@" .. path)
	if not fn then error(err, 0) end
	return fn(...)
end

loadFile("shim/compat.lua")
loadFile("shim/widgets.lua")
local W = WowShim

W.addonName = host.addonName
W.locale = host.locale
W.toc = {}
for line in tostring(host:tocFields()):gmatch("[^\n]+") do
	local k, v = line:match("^(.-)=(.*)$")
	if k then W.toc[k] = v end
end

loadFile("shim/templates.lua")
W.fixtures = loadFile("fixtures.lua")
loadFile("shim/api.lua")

-- Globals the addon asks for that the shim doesn't have (shown in the browser console).
local asked = {}
setmetatable(_G, { __index = function(_, k)
	if type(k) == "string" and not asked[k] then
		asked[k] = true
		host:missing(k)
	end
end })

-------------------------------------------------------------------------------
-- SavedVariables: kept in the browser's localStorage as Lua source
-------------------------------------------------------------------------------
local savedNames = {}
for name in (W.toc.SavedVariables or ""):gmatch("[%w_]+") do savedNames[#savedNames + 1] = name end
for name in (W.toc.SavedVariablesPerCharacter or ""):gmatch("[%w_]+") do savedNames[#savedNames + 1] = name end

local function serialize(v, indent, seen)
	local t = type(v)
	if t == "string" then return string.format("%q", v)
	elseif t == "number" or t == "boolean" or t == "nil" then return tostring(v)
	elseif t ~= "table" or seen[v] then return "nil" end
	seen[v] = true
	local keys = {}
	for k in pairs(v) do
		if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end
	end
	table.sort(keys, function(a, b)
		if type(a) == type(b) then return a < b end
		return type(a) == "number"
	end)
	local pad = indent .. "\t"
	local parts = {}
	for _, k in ipairs(keys) do
		local ks = type(k) == "string" and string.format("[%q]", k) or ("[" .. tostring(k) .. "]")
		parts[#parts + 1] = pad .. ks .. " = " .. serialize(v[k], pad, seen) .. ","
	end
	seen[v] = nil
	if #parts == 0 then return "{}" end
	return "{\n" .. table.concat(parts, "\n") .. "\n" .. indent .. "}"
end

function W.saved()
	local parts = {}
	for _, name in ipairs(savedNames) do
		local v = rawget(_G, name)
		if v ~= nil then parts[#parts + 1] = name .. " = " .. serialize(v, "", {}) end
	end
	return table.concat(parts, "\n")
end

do
	local src = host:loadSaved()
	if src and src ~= "" then
		local fn, err = load(src, "=SavedVariables")
		if fn then W.call(fn) else host:error("SavedVariables: " .. tostring(err)) end
	end
end

-------------------------------------------------------------------------------
-- Slash commands
-------------------------------------------------------------------------------
function W.slash(text)
	text = tostring(text or ""):gsub("^%s+", "")
	local cmd, rest = text:match("^(/%S+)%s*(.*)$")
	if not cmd then
		print(text)
		return
	end
	cmd = cmd:lower()
	if cmd == "/reload" or cmd == "/rl" then host:reload(); return end
	if cmd == "/run" or cmd == "/script" then
		local fn, err = load(rest, "=/run")
		if fn then W.call(fn) else host:error(tostring(err)) end
		return
	end
	if cmd == "/dump" then
		local fn, err = load("return " .. rest, "=/dump")
		if fn then W.call(function() print(rest .. " = " .. serialize(fn(), "", {})) end) else host:error(tostring(err)) end
		return
	end
	for name, handler in pairs(SlashCmdList) do
		local i = 1
		while true do
			local alias = rawget(_G, "SLASH_" .. name .. i)
			if not alias then break end
			if alias:lower() == cmd then
				W.call(handler, rest)
				return
			end
			i = i + 1
		end
	end
	print("|cffff6060Unknown command: " .. cmd .. "|r")
end

-------------------------------------------------------------------------------
-- Load the addon
-------------------------------------------------------------------------------
local namespace = {}
for path in tostring(host:addonFiles()):gmatch("[^\n]+") do
	local src = host:readFile("addon/" .. path)
	if src == nil then
		host:error("File listed in the .toc was not found: " .. path)
	elseif path:lower():match("%.xml$") then
		host:warn("XML files are not loaded by the preview: " .. path)
	else
		local fn, err = load(src, "@" .. path)
		if not fn then
			host:error(tostring(err))
		else
			W.call(fn, W.addonName, namespace)
		end
	end
end

W.fire("ADDON_LOADED", W.addonName)
W.fire("PLAYER_LOGIN")
W.fire("PLAYER_ENTERING_WORLD", true, false)
W.fire("UPDATE_BINDINGS")

for cmd in tostring(host:startup()):gmatch("[^\n]+") do W.slash(cmd) end

-- Functions the page calls. Fengari passes JavaScript's `this` first.
host:ready(
	function(_, now, mx, my, sw, sh) W.tick(now, mx, my, sw, sh) end,
	function(_, kind, id, a) W.dispatch(kind, id, a) end,
	function(_, text) W.slash(text); W.touch() end,
	function(_, key, value) W.call(W.setState, key, value) end,
	function() return W.saved() end,
	function(_, event, a, b, c) W.fire(event, a, b, c); W.touch() end
)
