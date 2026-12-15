-- Lua 5.1 + WoW flavoured globals on top of Fengari's Lua 5.3.
-- WoW runs Lua 5.1; the differences that matter for addons are patched here.

unpack = table.unpack
loadstring = function(src, name) return load(src, name) end
table.getn = function(t) return #t end
table.maxn = function(t)
	local n = 0
	for k in pairs(t) do if type(k) == "number" and k > n then n = k end end
	return n
end
string.gfind = string.gmatch
math.mod = math.fmod
math.pow = function(a, b) return a ^ b end

-- 5.3 keeps integers and floats apart ("5.0"); 5.1 has one number type ("5").
local function int(v)
	if math.type(v) == "float" and v == math.floor(v) and v > -2 ^ 53 and v < 2 ^ 53 then
		return math.tointeger(v)
	end
	return v
end

local rawtostring = tostring
function tostring(v)
	return rawtostring(int(v))
end

local mrandom = math.random
math.random = function(a, b)
	if a and b then return mrandom(math.floor(a), math.floor(b)) end
	if a then return mrandom(math.floor(a)) end
	return mrandom()
end

-- string.format: 5.1 truncates floats for %d/%x (5.3 raises an error), and
-- WoW adds positional arguments ("%2$s").
local sfmt = string.format
__rawformat = sfmt
local INTEGER = { d = true, i = true, u = true, x = true, X = true, c = true, o = true }
string.format = function(fmt, ...)
	local args = { ... }
	local out, n, idx = {}, 0, 0
	local nf = fmt:gsub("%%([^%a%%]*)([%a%%])", function(mods, conv)
		if conv == "%" then return "%%" end
		local p, rest = mods:match("^(%d+)%$(.*)$")
		local ai
		if p then ai = tonumber(p); mods = rest else idx = idx + 1; ai = idx end
		local v = args[ai]
		if INTEGER[conv] then
			local num = tonumber(v)
			if num then
				num = num >= 0 and math.floor(num) or math.ceil(num)
				v = math.tointeger(num) or 0
			end
			if conv == "u" then conv = "d" end
		elseif conv == "s" then
			v = tostring(v)
		end
		n = n + 1
		out[n] = v
		return "%" .. mods .. conv
	end)
	return sfmt(nf, unpack(out, 1, n))
end

-- bit library (Lua 5.1 addons use bit.band etc.)
bit = load([[
	return {
		band = function(a, b) return a & b end,
		bor = function(a, b) return a | b end,
		bxor = function(a, b) return a ~ b end,
		bnot = function(a) return ~a end,
		lshift = function(a, n) return a << n end,
		rshift = function(a, n) return a >> n end,
	}
]])()

-- WoW's global aliases
format = string.format
strsub, strlen, strlower, strupper = string.sub, string.len, string.lower, string.upper
strfind, strmatch, strrep, strbyte, strchar = string.find, string.match, string.rep, string.byte, string.char
gsub, gmatch, strrev = string.gsub, string.gmatch, string.reverse
tinsert, tremove, sort, tconcat = table.insert, table.remove, table.sort, table.concat
floor, ceil, abs, min, max, sqrt, random = math.floor, math.ceil, math.abs, math.min, math.max, math.sqrt, math.random
mod = function(a, b) return a % b end
time = os.time
date = os.date

function wipe(t)
	for k in pairs(t) do t[k] = nil end
	return t
end
table.wipe = wipe

function tContains(t, v)
	for _, x in pairs(t) do if x == v then return true end end
	return false
end

function strtrim(s, chars)
	if chars then
		local set = "[" .. chars:gsub("[%]%^%-%%]", "%%%0") .. "]"
		return (s:gsub("^" .. set .. "+", ""):gsub(set .. "+$", ""))
	end
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function strsplit(sep, s, limit)
	local out, pos, n = {}, 1, 0
	local set = "[" .. sep:gsub("[%]%^%-%%]", "%%%0") .. "]"
	while true do
		n = n + 1
		local a = (not limit or n < limit) and s:find(set, pos)
		if not a then out[n] = s:sub(pos); break end
		out[n] = s:sub(pos, a - 1)
		pos = a + 1
	end
	return unpack(out, 1, n)
end
string.split = strsplit

function strjoin(sep, ...)
	return table.concat({ ... }, sep)
end
string.join = strjoin
string.trim = strtrim

function Mixin(obj, ...)
	for i = 1, select("#", ...) do
		local mixin = select(i, ...)
		if mixin then for k, v in pairs(mixin) do obj[k] = v end end
	end
	return obj
end

function CreateFromMixins(...)
	return Mixin({}, ...)
end

function hooksecurefunc(a, b, c)
	local t, name, hook = _G, a, b
	if type(a) == "table" then t, name, hook = a, b, c end
	local orig = t[name]
	if type(orig) ~= "function" then
		error("hooksecurefunc: " .. tostring(name) .. " is not a function", 2)
	end
	t[name] = function(...)
		local r = table.pack(orig(...))
		hook(...)
		return unpack(r, 1, r.n)
	end
end

function securecall(fn, ...)
	if type(fn) == "string" then fn = _G[fn] end
	return fn(...)
end
securecallfunction = securecall

function issecurevariable() return true end
function issecure() return true end
function debugstack() return debug.traceback() end
function debugprofilestop() return os.clock() * 1000 end
function GetTimePreciseSec() return os.clock() end
function nop() end

local ColorMixin = {}
ColorMixin.__index = ColorMixin
function ColorMixin:GetRGB() return self.r, self.g, self.b end
function ColorMixin:GetRGBA() return self.r, self.g, self.b, self.a end
function ColorMixin:SetRGBA(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a or 1 end
function ColorMixin:SetRGB(r, g, b) self.r, self.g, self.b = r, g, b end
function ColorMixin:GenerateHexColor()
	return string.format("ff%02x%02x%02x", self.r * 255, self.g * 255, self.b * 255)
end
function ColorMixin:WrapTextInColorCode(text)
	return "|c" .. self:GenerateHexColor() .. text .. "|r"
end
function CreateColor(r, g, b, a)
	return setmetatable({ r = r, g = g, b = b, a = a or 1 }, ColorMixin)
end
