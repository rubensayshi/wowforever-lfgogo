local ADDON, M = ...
local L = M.L

-- Short guided tour: a gold highlight around one part of the window,
-- and a box next to it with Previous / Next / Skip. Same idea as Trackster's.

local TOUR
local hl, c          -- highlight frame and callout box
local index = 0

-- invisible frame covering several widgets, so one step can highlight a group
local function span(name, fromW, toW)
	local f = M.frame
	f.spans = f.spans or {}
	if not f.spans[name] then
		local r = CreateFrame("Frame", nil, f)
		r:SetPoint("TOPLEFT", fromW, "TOPLEFT", 0, 0)
		r:SetPoint("BOTTOMRIGHT", toW, "BOTTOMRIGHT", 0, 0)
		f.spans[name] = r
	end
	return f.spans[name]
end

local function BuildTour()
	local f = M.frame
	-- white text for names of buttons inside the tour text
	local function w(t) return "|cffffffff" .. t .. "|r" end
	return {
		{ title = L["Welcome to LfgBuddy"],
		  text = L["A better Looking For Group window."] .. "\n\n" .. L["This short tour shows you how it works."],
		  target = function() return f end, center = true },
		{ title = L["Search"],
		  text = string.format(L["Pick a category and a dungeon, then press %s to see who's looking for a group."], w(L["Search"])) .. "\n\n" .. L["Choose which languages to search in the language menu next to it."] .. "\n" .. L["While it's open, it searches again by itself about every 5 seconds as you play."] .. " " .. L["You can turn it off with the box next to Search."],
		  target = function() return span("search", f.catDD, f.searchBtn) end },
		{ title = L["Your listing"],
		  text = string.format(L["%s puts you in the list so groups can find you."], w(L["List Myself"])) .. "\n" .. string.format(L["%s takes you out again."], w(L["Delist"])) .. "\n\n" .. L["In a group, the leader can start a Role Check from there."],
		  target = function() return f.listBtn:GetParent() end },
		{ title = L["Filters"],
		  text = L["Show only what you need: groups or players, a role, classes, a level range or a playstyle."] .. "\n\n" .. string.format(L["%s searches names, comments and zones."], w(L["Find"])) .. "\n" .. string.format(L["%s clears all filters."], w(L["Reset"])),
		  target = function() return f.groupsCheck:GetParent() end },
		{ title = L["Sorting"],
		  text = L["Click a column name to sort by it."] .. "\n" .. L["Click it again to flip the order."],
		  target = function() return span("headers", f.headers[1], f.headers[#f.headers]) end },
		{ title = L["The list"],
		  text = L["Put your mouse on a listing to see who's in it."] .. "\n" .. L["Roles: what a player can play. For a group, one icon per member, so you see right away which role is missing."] .. "\n\n" .. w(L["Double-click"]) .. "  -  " .. L["whisper"] .. "\n" .. w(L["Right-click"]) .. "  -  " .. L["invite or hide a player"] .. "\n\n" .. L["Drag the bottom-right corner to make the window bigger."],
		  target = function() return f.list end },
		{ title = L["The buttons"],
		  text = L["These work on the listing you clicked."] .. "\n\n" .. w(L["Send Saved Message"]) .. "  -  " .. L["whisper the message you saved in List Myself"] .. "\n" .. w(L["Hide"]) .. "  -  " .. L["never show this player again"] .. "\n" .. w(L["Hidden"]) .. "  -  " .. L["bring hidden players back"] .. "\n\n" .. string.format(L["Press %s at the top to see this tour again."], w("?")),
		  target = function() return span("buttons", f.whisperBtn, f.hiddenBtn) end },
		{ title = L["Who List"],
		  text = L["Switch to the Who List to look up players by name, guild, zone or level."],
		  target = function() return span("tabs", f.tabGroups, f.tabWho) end },
	}
end

local function CreateTourFrames()
	hl = CreateFrame("Frame", "LfgBuddyTourHighlight", UIParent, "BackdropTemplate")
	hl:SetFrameStrata("FULLSCREEN_DIALOG")
	hl:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
	hl:SetBackdropBorderColor(1, 0.82, 0, 1)
	hl:EnableMouse(false)
	hl:Hide()
	local t = 0
	hl:SetScript("OnUpdate", function(self, dt)
		t = t + dt
		self:SetAlpha(0.55 + 0.45 * math.abs(math.sin(t * 3)))
	end)

	c = CreateFrame("Frame", "LfgBuddyTourCallout", UIParent, "BackdropTemplate")
	c:SetFrameStrata("FULLSCREEN_DIALOG")
	c:SetFrameLevel(hl:GetFrameLevel() + 5)
	c:SetWidth(300)
	M.ClassicBackdrop(c)
	c:EnableMouse(true)
	c:SetClampedToScreen(true)
	c:Hide()
	-- if the LFG window gets closed, end the tour
	c:SetScript("OnUpdate", function()
		if not (M.frame and M.frame:IsShown()) then M.EndTour(false) end
	end)

	c.step = M.Label(c, "", "GameFontDisableSmall")
	c.step:SetPoint("TOPRIGHT", -18, -18)
	c.title = M.Label(c, "", "GameFontNormalLarge")
	c.title:SetPoint("TOPLEFT", 18, -16)
	c.title:SetPoint("RIGHT", c.step, "LEFT", -6, 0)
	c.title:SetJustifyH("LEFT")
	c.text = M.Label(c, "", "GameFontHighlight")
	c.text:SetPoint("TOPLEFT", c.title, "BOTTOMLEFT", 0, -8)
	c.text:SetWidth(264)
	c.text:SetJustifyH("LEFT")
	c.text:SetSpacing(2)

	c.prev = M.Button(c, L["Previous"], 80, 22)
	c.prev:SetPoint("BOTTOMLEFT", 16, 42)
	c.prev:SetScript("OnClick", function() M.TourGo(-1) end)
	c.next = M.Button(c, L["Next"], 80, 22)
	c.next:SetPoint("BOTTOMRIGHT", -16, 42)
	c.next:SetScript("OnClick", function() M.TourGo(1) end)
	c.skip = M.Button(c, L["Skip"], 64, 22)
	c.skip:SetPoint("BOTTOM", 0, 42)
	c.skip:SetScript("OnClick", function() M.EndTour(false) end)

	c.never = M.Check(c, L["Don't show this again"], function(v) M.db.tutorialDone = v end)
	c.never:SetPoint("BOTTOMLEFT", 14, 14)
end

local function ShowStep(st, target)
	c.title:SetText(st.title)
	c.text:SetText(st.text)
	c.step:SetText(index .. " / " .. #TOUR)
	c.prev:SetEnabled(index > 1)
	c.next:SetText(index >= #TOUR and L["Finish"] or L["Next"])
	c:SetHeight(math.max(150, 16 + 24 + 8 + (c.text:GetStringHeight() or 60) + 90))

	hl:ClearAllPoints()
	c:ClearAllPoints()
	if st.center then
		hl:Hide()
		c:SetPoint("CENTER", target, "CENTER", 0, 0)
		return
	end
	hl:SetPoint("TOPLEFT", target, "TOPLEFT", -6, 6)
	hl:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 6, -6)
	hl:Show()
	-- put the box beside the window, on the side with more room
	local f = M.frame
	local sw = UIParent:GetWidth() or 0
	local right, left = f:GetRight(), f:GetLeft()
	if right and (sw - right) > 320 then
		c:SetPoint("TOPLEFT", f, "TOPRIGHT", 12, 0)
	elseif left and left > 320 then
		c:SetPoint("TOPRIGHT", f, "TOPLEFT", -12, 0)
	else
		c:SetPoint("TOP", target, "BOTTOM", 0, -14)
	end
end

function M.StartTour()
	if not M.frame then return end
	if not c then CreateTourFrames() end
	if M.CloseListingEditor then M.CloseListingEditor() end
	if M.SelectTab and M.activeTab ~= 1 then M.SelectTab(1) end
	TOUR = BuildTour()
	index = 0
	c.never:SetChecked(M.db.tutorialDone and true or false)
	c:Show()
	M.TourGo(1)
end

-- move a step, skipping any step whose part of the window isn't showing
function M.TourGo(dir)
	local i = index + dir
	while TOUR and TOUR[i] do
		local st = TOUR[i]
		local target = st.target()
		if target and target:IsVisible() then
			index = i
			return ShowStep(st, target)
		end
		i = i + dir
	end
	if dir > 0 then M.EndTour(true) end
end

function M.EndTour(finished)
	if finished then M.db.tutorialDone = true end
	if c then c:Hide() end
	if hl then hl:Hide() end
	if finished then M.Print(L["Tour finished. Press ? or type /lfgb tour to see it again."]) end
end

function M.TourStep() return index, TOUR and #TOUR or 0, c and c:IsShown() end
