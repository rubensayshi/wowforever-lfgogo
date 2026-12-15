-- Adapter for the original LfgBuddyForever: maps the scene calls onto its code.
-- See README.md for what each function must do.
local M = LfgBuddy
local A = {}

function A.setup()
	LfgBuddyDB.tutorialDone = true    -- no first-run tour in every scene
end
function A.open() M.Show() end
function A.frame() return M.frame end

function A.setFilters(t)
	local fl = M.db.filters
	for k, v in pairs(t.roles or {}) do fl.roles[k] = v end
	for k, v in pairs(t.classes or {}) do fl.classes[k] = v or nil end
	for k, v in pairs(t.playstyles or {}) do fl.playstyles[k] = v or nil end
	if t.text then fl.text = t.text end
	if t.minLevel then fl.minLevel = t.minLevel end
	if t.maxLevel then fl.maxLevel = t.maxLevel end
	if t.showGroups ~= nil then fl.showGroups = t.showGroups end
	if t.showPlayers ~= nil then fl.showPlayers = t.showPlayers end
	if t.nearby ~= nil then fl.nearby = t.nearby end
	M.UpdateFilterBar()
	M.Refresh()
end

function A.openActivityMenu() M.frame.actDD:OpenMenu() end
function A.openLanguageMenu() M.frame.langDD:OpenMenu() end

function A.row(name)
	for _, c in ipairs({ M.frame.list:GetChildren() }) do
		if c.entry and c.entry.name == name and c:IsShown() then return c end
	end
	error("no row for " .. name)
end
function A.hoverRow(name) S.enter(A.row(name)) end
function A.rightClickRow(name) S.click(A.row(name), "RightButton") end
function A.selectRow(name) S.click(A.row(name)) end

function A.openListingEditor() M.ToggleListingEditor() end
function A.showWho(query) M.SelectTab(2); M.WhoSearch(query) end
function A.startTour(step)
	M.StartTour()
	for _ = 2, step or 1 do M.TourGo(1) end
end
function A.openHideWords(words)
	M.db.hideWords = words
	M.UpdateHideWordsButton()
	M.Refresh()
	M.frame.hideWordsBtn:Click()
end
function A.hidePlayers(names) for _, n in ipairs(names) do M.HidePlayer(n) end end
function A.openHiddenMenu()
	S.cursorAt(M.frame.hiddenBtn, 0.5, 1)
	M.OpenHiddenMenu(M.frame.hiddenBtn)
end
function A.setTheme(id) M.ApplyTheme(id) end
function A.resize(w, h) M.frame:SetSize(w, h) end

return A
