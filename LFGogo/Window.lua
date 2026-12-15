local _, ns = ...
local L = ns.L
local UI = ns.UI

-- The main window: frame, title area, tabs, resize grip, and the pieces that
-- belong to both tabs. The tabs' own contents are built by Finder.lua (tab 1)
-- and WhoTab.lua (tab 2) into the pages made here.

local Win = { tab = 1 }
ns.Win = Win

Win.W, Win.H = 960, 560          -- default and minimum width, default height
Win.MIN_H, Win.MAX_W, Win.MAX_H = 420, 1600, 1200

local f

local function SavePosition()
	local p, _, rp, x, y = f:GetPoint()
	if p then ns.db.point = { p, rp, x, y } end
end

-- the largest size that fits the screen with a margin, within the hard limits
local function Bounds()
	local sw = (UIParent:GetWidth() or Win.MAX_W) - 20
	local sh = (UIParent:GetHeight() or Win.MAX_H) - 20
	return math.max(Win.W, math.min(Win.MAX_W, sw)), math.max(Win.MIN_H, math.min(Win.MAX_H, sh))
end

function Win.FitScreen()
	if not f then return end
	local maxW, maxH = Bounds()
	if f.SetResizeBounds then
		f:SetResizeBounds(Win.W, Win.MIN_H, maxW, maxH)
	elseif f.SetMinResize then
		f:SetMinResize(Win.W, Win.MIN_H)
		f:SetMaxResize(maxW, maxH)
	end
	local w, h = f:GetSize()
	if w and h and (w > maxW or h > maxH) then
		f:SetSize(math.min(w, maxW), math.min(h, maxH))
		ns.db.size = { math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
	end
end

local function Resized(w, h)
	f.w, f.h = w, h
	if ns.Finder and ns.Finder.Resize then ns.Finder.Resize(w, h) end
	if ns.WhoTab and ns.WhoTab.Resize then ns.WhoTab.Resize(w, h) end
end

local function BuildChrome()
	local top = ns.TopLayer(f)
	f.top = top

	local plaque = top:CreateTexture(nil, "ARTWORK")
	plaque:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Header")
	plaque:SetSize(300, 64)
	plaque:SetPoint("TOP", 0, 12)
	ns.Skin(plaque, "plaque")
	local bar = f:CreateTexture(nil, "BORDER")
	bar:SetPoint("TOPLEFT", 1, -1); bar:SetPoint("TOPRIGHT", -1, -1); bar:SetHeight(36)
	ns.Skin(bar, "titlebar")
	f.title = UI.Text(top, L["Looking For Group"], "GameFontNormal")
	f.title.lfgoPlaque, f.title.lfgoWindow = plaque, f
	ns.Skin(f.title, "title")

	f.closeBtn = CreateFrame("Button", nil, top, "UIPanelCloseButton")
	f.closeBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -6)
	f.closeBtn:SetScript("OnClick", function() f:Hide() end)

	f.gear = CreateFrame("Button", nil, top)
	f.gear:SetSize(18, 18)
	f.gear:SetPoint("RIGHT", f.closeBtn, "LEFT", -2, 0)
	f.gear:SetNormalTexture("Interface\\Buttons\\UI-OptionsButton")
	f.gear:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	f.gear:SetScript("OnClick", function() ns.Settings.Toggle() end)
	UI.Tip(f.gear, L["Settings"], nil, "ANCHOR_BOTTOM")

	f.helpBtn = UI.Button(top, "?", 22, 20)
	f.helpBtn:SetPoint("RIGHT", f.gear, "LEFT", -4, 0)
	f.helpBtn:SetScript("OnClick", function() ns.Tour.Start() end)
	UI.Tip(f.helpBtn, L["Show the tutorial"])

	-- the LFG eye, lit while you are listed
	f.eye = f:CreateTexture(nil, "ARTWORK")
	f.eye:SetTexture("Interface\\LFGFrame\\LFG-Eye")
	f.eye:SetTexCoord(0, 0.125, 0, 0.25)
	f.eye:SetSize(28, 28)
	f.eye:SetPoint("TOPLEFT", 16, -6)
	f.eye:SetDesaturated(true)

	-- a faint faction crest in the Horde and Alliance themes
	f.crest = f:CreateTexture(nil, "BORDER", nil, 1)
	f.crest:SetSize(110, 110)
	f.crest:SetPoint("TOPRIGHT", -70, -10)
	f.crest:SetAlpha(0.15)
	ns.Skin(f.crest, "crest")
end

local function BuildBottom()
	-- opens Blizzard's own window once (Blizzard.lua does the clicking)
	f.blizzBtn = UI.Button(f, L["Blizzard UI"], 96, 22)
	f.blizzBtn:SetPoint("BOTTOMRIGHT", -30, 17)

	f.grip = CreateFrame("Button", nil, f)
	f.grip:SetSize(16, 16)
	f.grip:SetPoint("BOTTOMRIGHT", -8, 8)
	f.grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	f.grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	f.grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	f.grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
	f.grip:SetScript("OnMouseUp", function()
		f:StopMovingOrSizing()
		ns.db.size = { math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
		SavePosition()
	end)
	UI.Tip(f.grip, L["Drag to resize"])

	f.tabs = {
		UI.Tab(f, L["Group Finder"], function() Win.SelectTab(1) end),
		UI.Tab(f, L["Who List"], function() Win.SelectTab(2) end),
	}
	-- the old tab art overlaps, flat tabs sit side by side
	local function PlaceTabs()
		local flat = ns.Theme().flat
		f.tabs[1]:ClearAllPoints(); f.tabs[2]:ClearAllPoints()
		f.tabs[1]:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 16, flat and 1 or 6)
		f.tabs[2]:SetPoint("LEFT", f.tabs[1], "RIGHT", flat and 4 or -14, 0)
	end
	PlaceTabs()
	ns.Listen("THEME", PlaceTabs)
end

-- While the window is open, any key press may search again (the game only
-- allows searches from a key press or click). Keys are passed on untouched;
-- in combat the game won't pass them on, so the listener is off then.
local function BuildKeyListener()
	local kb = CreateFrame("Frame", nil, f)
	kb:SetAllPoints(f)
	local function Arm()
		if kb.armed or InCombatLockdown() then return end
		kb:SetPropagateKeyboardInput(true)
		kb:EnableKeyboard(true)
		kb.armed = true
	end
	kb:SetScript("OnKeyDown", function()
		if Win.tab ~= 1 or (ns.Editor and ns.Editor.IsShown()) then return end
		-- one key press sends one thing: a queued location /who first
		if ns.Locate.Pump() then return end
		ns.Res.AutoSearch(5)
	end)
	kb:RegisterEvent("PLAYER_REGEN_DISABLED")
	kb:RegisterEvent("PLAYER_REGEN_ENABLED")
	kb:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_DISABLED" then
			kb:Hide()
		else
			Arm()
			kb:Show()
		end
	end)
	Arm()
	if InCombatLockdown() then kb:Hide() end
	f.keys = kb
end

local function Build()
	f = CreateFrame("Frame", "LFGogoFrame", UIParent, "BackdropTemplate")
	Win.frame = f
	f:SetSize(Win.W, Win.H)
	f:SetFrameStrata("HIGH")
	f:SetToplevel(true)
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:SetResizable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		SavePosition()
	end)
	local p = ns.db.point
	if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("CENTER") end
	ns.Skin(f, "window")
	tinsert(UISpecialFrames, "LFGogoFrame")

	BuildChrome()
	BuildBottom()

	-- one page per tab, covering the window
	f.pages = {}
	for i = 1, 2 do
		local page = CreateFrame("Frame", nil, f)
		page:SetAllPoints()
		f.pages[i] = page
	end
	ns.Finder.Build(f, f.pages[1])
	ns.WhoTab.Build(f, f.pages[2])
	if ns.Blizz and ns.Blizz.Attach then ns.Blizz.Attach(f) end
	BuildKeyListener()

	f:SetScript("OnSizeChanged", function(_, w, h) Resized(w, h) end)
	local fits = CreateFrame("Frame")
	for _, e in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do pcall(fits.RegisterEvent, fits, e) end
	fits:SetScript("OnEvent", Win.FitScreen)

	local maxW, maxH = Bounds()
	local s = ns.db.size
	local w = math.max(Win.W, math.min(maxW, s and s[1] or Win.W))
	local h = math.max(Win.MIN_H, math.min(maxH, s and s[2] or Win.H))
	Win.FitScreen()
	f:SetSize(w, h)
	Resized(w, h)

	-- once a second: the "updated" line and the listing ages
	local acc = 0
	f:SetScript("OnUpdate", function(_, dt)
		acc = acc + dt
		if acc < 1 then return end
		acc = 0
		if ns.Finder.Tick then ns.Finder.Tick() end
	end)

	f:SetScript("OnShow", function()
		ns.Sound("IG_CHARACTER_INFO_OPEN", 839)
		if C_LFGList.RequestAvailableActivities then C_LFGList.RequestAvailableActivities() end
		if not ns.db.category then
			local cats = ns.Act.Categories()
			if cats[1] then ns.db.category = cats[1].id end
		end
		-- results of an earlier search (made elsewhere) are picked up too
		if #ns.Res.list == 0 then ns.Res.Reload() end
		if Win.tab == 2 and C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(true) end
		ns.Finder.Update()
		if not ns.db.tourDone and not Win.touredThisSession then
			Win.touredThisSession = true
			C_Timer.After(0.3, function() if f:IsShown() then ns.Tour.Start() end end)
		end
	end)
	f:SetScript("OnHide", function()
		ns.Sound("IG_CHARACTER_INFO_CLOSE", 840)
		GameTooltip:Hide()
		ns.Menu.Close()
		ns.Locate.Clear()
		if Win.tab == 2 and C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(false) end
	end)

	Win.SelectTab(1, true)
	f:Hide()
end

function Win.SelectTab(id, quiet)
	if not f then return end
	Win.tab = id
	for i, page in ipairs(f.pages) do page:SetShown(i == id) end
	for i, t in ipairs(f.tabs) do t:SetActive(i == id) end
	if id == 2 and ns.Editor then ns.Editor.Close() end
	-- while the Who List shows, /who results come to the UI instead of chat
	if not quiet and C_FriendList and C_FriendList.SetWhoToUi then C_FriendList.SetWhoToUi(id == 2) end
	if id == 2 then ns.WhoTab.Update() else ns.Finder.Update() end
end

function Win.IsShown() return f ~= nil and f:IsShown() end

function Win.Show()
	if not f then Build() else Win.FitScreen() end
	f:Show()
end

function Win.Hide()
	if f then f:Hide() end
end

function Win.Toggle()
	if Win.IsShown() then Win.Hide() else Win.Show() end
end

function Win.ResetPosition()
	ns.db.point, ns.db.size = false, false
	if not f then return end
	f:ClearAllPoints()
	f:SetPoint("CENTER")
	f:SetSize(Win.W, Win.H)
end
