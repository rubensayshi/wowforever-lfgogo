-- Adapter for LFGogo: maps the scene calls onto its code (see README.md).
local ns = LFGogo
local A = {}

function A.setup() ns.db.tourDone = true end
function A.open() ns.Win.Show() end
function A.frame() return ns.Win.frame end

function A.setFilters(t)
	local fl = ns.db.filters
	for k, v in pairs(t.roles or {}) do fl.needs[k] = v or nil end
	for k, v in pairs(t.has or {}) do fl.has[k] = v or nil end
	for k, v in pairs(t.classes or {}) do fl.classes[k] = v or nil end
	for k, v in pairs(t.playstyles or {}) do fl.styles[k] = v or nil end
	if t.text then fl.find = t.text end
	if t.minLevel then fl.minLevel = t.minLevel end
	if t.maxLevel then fl.maxLevel = t.maxLevel end
	if t.showGroups ~= nil then fl.groups = t.showGroups end
	if t.showPlayers ~= nil then fl.players = t.showPlayers end
	if t.nearby ~= nil then fl.nearby = t.nearby end
	ns.Finder.UpdateFilters()
	ns.Finder.Refresh()
end

function A.openActivityMenu() ns.Win.frame.actDD:Open() end
function A.openSettings() if not ns.Settings.IsShown() then ns.Settings.Toggle() end end
function A.openLanguageMenu()
	A.openSettings()
	ns.Settings.frame.langDD:Open()
end

function A.row(name)
	for _, c in ipairs({ ns.Win.frame.list:GetChildren() }) do
		if c.entry and c.entry.name == name and c:IsShown() then return c end
	end
	error("no row for " .. name)
end
function A.hoverRow(name) S.enter(A.row(name)) end
function A.rightClickRow(name) S.click(A.row(name), "RightButton") end
function A.selectRow(name) S.click(A.row(name)) end

function A.openListingEditor() ns.Editor.Toggle() end
function A.showWho(query) ns.Win.SelectTab(2); ns.WhoTab.Search(query) end
function A.startTour(step)
	ns.Tour.Start()
	for _ = 2, step or 1 do ns.Tour.Go(1) end
end
function A.openHideWords(words)
	ns.db.hideWords = words
	ns.Finder.UpdateFilters()
	ns.Finder.Refresh()
	ns.Win.frame.wordsBtn:Click()
end
function A.hidePlayers(names) for _, n in ipairs(names) do ns.Hide(n) end end
function A.openHiddenMenu()
	local b = ns.Win.frame.hiddenBtn
	S.cursorAt(b, 0.5, 1)
	b:Click()
end
function A.setTheme(id) ns.SetTheme(id) end
function A.checkLocation(name)
	for _, e in ipairs(ns.Res.list) do
		if e.name == name then ns.Locate.Check(e) end
	end
end
function A.resize(w, h) ns.Win.frame:SetSize(w, h) end

return A
