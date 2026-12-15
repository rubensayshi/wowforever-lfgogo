local _, ns = ...
local L = ns.L
local UI = ns.UI

-- A short guided tour: a pulsing gold outline around one part of the window
-- and a callout box beside it with Previous, Skip and Next.

local Tour = {}
ns.Tour = Tour

local outline, box
local steps, step = nil, 0

-- an invisible frame spanning from one widget to another, to outline a group
local function Span(key, from, to)
	local f = ns.Win.frame
	f.spans = f.spans or {}
	if not f.spans[key] then
		local s = CreateFrame("Frame", nil, f)
		s:SetPoint("TOPLEFT", from, "TOPLEFT")
		s:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT")
		f.spans[key] = s
	end
	return f.spans[key]
end

local function White(t) return ns.Color(t, 1, 1, 1) end

local function Steps()
	local f = ns.Win.frame
	return {
		{ title = L["Welcome to LFGogo"], center = true, at = function() return f end,
		  text = L["A better Looking For Group window."] .. "\n\n" .. L["This short tour shows you how it works."] },
		{ title = L["Search"], at = function() return Span("search", f.catDD, f.searchBtn) end,
		  text = string.format(L["Pick a category and a dungeon, then press %s to see who's looking for a group."], White(L["Search"]))
			.. "\n\n" .. L["Choose which languages to search in the language menu next to it."]
			.. "\n" .. L["While it's open, it searches again by itself about every 5 seconds as you play."]
			.. " " .. L["You can turn it off with the box next to Search."] },
		{ title = L["Your listing"], at = function() return f.listingBar end,
		  text = string.format(L["%s puts you in the list so groups can find you."], White(L["List Myself"]))
			.. "\n" .. string.format(L["%s takes you out again."], White(L["Delist"]))
			.. "\n\n" .. L["In a group, the leader can start a Role Check from there."] },
		{ title = L["Filters"], at = function() return f.filterBar end,
		  text = L["Show only what you need: groups or players, a role, classes, a level range or a playstyle."]
			.. "\n\n" .. string.format(L["%s searches names, comments and zones."], White(L["Find"]))
			.. "\n" .. string.format(L["%s clears all filters."], White(L["Reset"])) },
		{ title = L["Sorting"], at = function() return Span("headers", f.headers[1], f.headers[#f.headers]) end,
		  text = L["Click a column name to sort by it."] .. "\n" .. L["Click it again to flip the order."] },
		{ title = L["The list"], at = function() return f.list end,
		  text = L["Put your mouse on a listing to see who's in it."]
			.. "\n" .. L["Roles: what a player can play. For a group, one icon per member, so you see right away which role is missing."]
			.. "\n\n" .. White(L["Double-click"]) .. "  -  " .. L["whisper"]
			.. "\n" .. White(L["Right-click"]) .. "  -  " .. L["invite or hide a player"]
			.. "\n\n" .. L["Drag the bottom-right corner to make the window bigger."] },
		{ title = L["The buttons"], at = function() return Span("buttons", f.whisperBtn, f.hiddenBtn) end,
		  text = L["These work on the listing you clicked."]
			.. "\n\n" .. White(L["Send Saved Message"]) .. "  -  " .. L["whisper the message you saved in List Myself"]
			.. "\n" .. White(L["Hide"]) .. "  -  " .. L["never show this player again"]
			.. "\n" .. White(L["Hidden"]) .. "  -  " .. L["bring hidden players back"]
			.. "\n\n" .. string.format(L["Press %s at the top to see this tour again."], White("?")) },
		{ title = L["Who List"], at = function() return Span("tabs", f.tabs[1], f.tabs[2]) end,
		  text = L["Switch to the Who List to look up players by name, guild, zone or level."] },
	}
end

local function Build()
	outline = CreateFrame("Frame", "LFGogoTourOutline", UIParent, "BackdropTemplate")
	outline:SetFrameStrata("FULLSCREEN_DIALOG")
	outline:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
	outline:SetBackdropBorderColor(1, 0.82, 0, 1)
	outline:EnableMouse(false)
	outline:Hide()
	local t = 0
	outline:SetScript("OnUpdate", function(self, dt)
		t = t + dt
		self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(t * 3)))
	end)

	box = UI.Panel(UIParent, "window", "LFGogoTourBox")
	box:SetFrameStrata("FULLSCREEN_DIALOG")
	box:SetFrameLevel(outline:GetFrameLevel() + 5)
	box:SetWidth(300)
	box:EnableMouse(true)
	box:SetClampedToScreen(true)
	box:Hide()
	box:SetScript("OnUpdate", function()
		if not ns.Win.IsShown() then Tour.Stop(false) end
	end)

	box.count = UI.Text(box, "", "GameFontDisableSmall")
	box.count:SetPoint("TOPRIGHT", -18, -18)
	box.title = UI.Text(box, "", "GameFontNormalLarge")
	box.title:SetPoint("TOPLEFT", 18, -16)
	box.title:SetPoint("RIGHT", box.count, "LEFT", -6, 0)
	box.title:SetJustifyH("LEFT")
	box.text = UI.Text(box, "", "GameFontHighlight")
	box.text:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -8)
	box.text:SetWidth(264)
	box.text:SetJustifyH("LEFT")
	box.text:SetSpacing(2)

	box.prev = UI.Button(box, L["Previous"], 80, 22)
	box.prev:SetPoint("BOTTOMLEFT", 16, 42)
	box.prev:SetScript("OnClick", function() Tour.Go(-1) end)
	box.skip = UI.Button(box, L["Skip"], 64, 22)
	box.skip:SetPoint("BOTTOM", 0, 42)
	box.skip:SetScript("OnClick", function() Tour.Stop(false) end)
	box.next = UI.Button(box, L["Next"], 80, 22)
	box.next:SetPoint("BOTTOMRIGHT", -16, 42)
	box.next:SetScript("OnClick", function() Tour.Go(1) end)
	box.never = UI.Check(box, L["Don't show this again"], function(v) ns.db.tourDone = v end)
	box.never:SetPoint("BOTTOMLEFT", 14, 14)
end

local function Show(s, frame)
	box.title:SetText(s.title)
	box.text:SetText(s.text)
	box.count:SetText(step .. " / " .. #steps)
	box.prev:SetEnabled(step > 1)
	box.next:SetText(step >= #steps and L["Finish"] or L["Next"])
	box:SetHeight(math.max(150, 48 + (box.text:GetStringHeight() or 60) + 90))

	outline:ClearAllPoints()
	box:ClearAllPoints()
	if s.center then
		outline:Hide()
		box:SetPoint("CENTER", frame, "CENTER")
		return
	end
	outline:SetPoint("TOPLEFT", frame, "TOPLEFT", -6, 6)
	outline:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 6, -6)
	outline:Show()
	-- beside the window, on the side with room
	local f = ns.Win.frame
	local screenW = UIParent:GetWidth() or 0
	local right, left = f:GetRight(), f:GetLeft()
	if right and screenW - right > 320 then
		box:SetPoint("TOPLEFT", f, "TOPRIGHT", 12, 0)
	elseif left and left > 320 then
		box:SetPoint("TOPRIGHT", f, "TOPLEFT", -12, 0)
	else
		box:SetPoint("TOP", frame, "BOTTOM", 0, -14)
	end
end

function Tour.Start()
	if not ns.Win.frame then return end
	if not box then Build() end
	ns.Editor.Close()
	if ns.Win.tab ~= 1 then ns.Win.SelectTab(1) end
	steps, step = Steps(), 0
	box.never:SetChecked(ns.db.tourDone and true or false)
	box:Show()
	Tour.Go(1)
end

-- move by `dir`, skipping steps whose part of the window isn't showing
function Tour.Go(dir)
	local i = step + dir
	while steps and steps[i] do
		local frame = steps[i].at()
		if frame and frame:IsVisible() then
			step = i
			return Show(steps[i], frame)
		end
		i = i + dir
	end
	if dir > 0 then Tour.Stop(true) end
end

function Tour.Stop(finished)
	if finished then ns.db.tourDone = true end
	if box then box:Hide() end
	if outline then outline:Hide() end
	if finished then ns.Print(L["Tour finished. Press ? or type /lfgo tour to see it again."]) end
end

function Tour.Current() return step, steps and #steps or 0, box ~= nil and box:IsShown() end
