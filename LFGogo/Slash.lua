local _, ns = ...
local L = ns.L

-- /lfgo and /lfgogo

local HELP = {
	{ "", L["open or close the window"] },
	{ "replace", L["turn replacing Blizzard's LFG window on or off"] },
	{ "blizzard", L["open Blizzard's window once"] },
	{ "settings", L["open the settings"] },
	{ "tour", L["show the tutorial again"] },
	{ "unhide", L["show players you hid"] },
	{ "resetwindow", L["put the window back in the middle at its normal size"] },
	{ "version", L["show which version you have"] },
	{ "export on|off|pump", L["the log export for the companion app"] },
}

local COMMANDS = {
	replace = function()
		ns.db.replaceBlizzard = not ns.db.replaceBlizzard
		ns.Print(ns.db.replaceBlizzard and L["LFGogo now replaces Blizzard's LFG window."] or L["LFGogo no longer replaces Blizzard's LFG window."])
		ns.Blizz.UpdateBinding()
	end,
	blizzard = function() ns.Blizz.Open() end,
	tour = function()
		ns.Win.Show()
		ns.Tour.Start()
	end,
	settings = function() ns.Settings.Toggle() end,
	unhide = function() ns.UnhideAll() end,
	resetwindow = function() ns.Win.ResetPosition() end,
	version = function() ns.Print(string.format(L["Version %s"], ns.version)) end,
	help = function()
		for _, h in ipairs(HELP) do
			ns.Print("/lfgo" .. (h[1] ~= "" and (" " .. h[1]) or "") .. " - " .. h[2])
		end
	end,
}
COMMANDS.tutorial = COMMANDS.tour
COMMANDS.options = COMMANDS.settings
COMMANDS.config = COMMANDS.settings
COMMANDS.reset = COMMANDS.resetwindow
COMMANDS.v = COMMANDS.version

SLASH_LFGOGO1 = "/lfgo"
SLASH_LFGOGO2 = "/lfgogo"
SlashCmdList.LFGOGO = function(msg)
	msg = ns.Trim(msg):lower()
	local cmd, rest = msg:match("^(%S*)%s*(.-)$")
	if cmd == "export" then return ns.Export.Command(rest or "") end
	local fn = COMMANDS[cmd]
	if fn then fn() else ns.Win.Toggle() end
end
