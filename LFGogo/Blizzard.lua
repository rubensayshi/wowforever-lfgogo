local _, ns = ...
local L = ns.L

-- Standing in for Blizzard's Looking For Group window: the LFG key opens
-- ours, Blizzard's window is caught when it opens anyway, the "Blizzard UI"
-- button opens it once, and the Report guide points at Blizzard's report menu.

local Blizz = {}
ns.Blizz = Blizz

Blizz.allowOnce = false   -- the next time Blizzard's window opens, let it

function Blizz.Open()
	Blizz.allowOnce = true
	if not LFGVanilla_ShowFrame and GroupFinderVanillaStyle_LoadUI then GroupFinderVanillaStyle_LoadUI() end
	if LFGVanilla_ShowFrame then LFGVanilla_ShowFrame() end
end

-------------------------------------------------------------------------------
-- The LFG key: an override binding that clicks a hidden button of ours, so
-- Blizzard's window never opens and it works in combat.
-------------------------------------------------------------------------------
local keyButton = CreateFrame("Button", "LFGogoKeyButton", UIParent)
keyButton:SetScript("OnClick", function()
	ns.Win.Toggle()
	if ns.Win.IsShown() and ns.Win.tab == 1 then ns.Res.AutoSearch(5) end
end)
local bindingOwner = CreateFrame("Frame")
local boundKeys, bindLater = "", false

function Blizz.UpdateBinding()
	if not ns.db then return end
	if InCombatLockdown() then bindLater = true; return end
	bindLater = false
	local keys = {}
	if ns.db.replaceBlizzard then
		for _, key in ipairs({ GetBindingKey("TOGGLEGROUPFINDER") }) do
			if key then keys[#keys + 1] = key end
		end
	end
	-- changing bindings fires UPDATE_BINDINGS again: only act on a change
	local sig = table.concat(keys, ",")
	if sig == boundKeys then return end
	boundKeys = sig
	ClearOverrideBindings(bindingOwner)
	for _, key in ipairs(keys) do SetOverrideBindingClick(bindingOwner, false, key, "LFGogoKeyButton") end
end

ns.OnEvent("UPDATE_BINDINGS", Blizz.UpdateBinding)
ns.OnEvent("PLAYER_REGEN_ENABLED", function() if bindLater then Blizz.UpdateBinding() end end)

-------------------------------------------------------------------------------
-- Blizzard's window opening anyway (micro button, minimap): hide it at once,
-- close it on the next frame and toggle ours instead. When it popped up for
-- who results, show ours on the Who List.
-------------------------------------------------------------------------------
local function HookWindow()
	if Blizz.hooked or not LFGParentFrame then return end
	Blizz.hooked = true
	LFGParentFrame:HookScript("OnShow", function(frame)
		if Blizz.allowOnce or not ns.db.replaceBlizzard then return end
		frame:SetAlpha(0)
		-- it opened for a Check location /who: just close it again
		if ns.Locate.Waiting() then
			C_Timer.After(0, function()
				if InCombatLockdown() then frame:Hide() else HideUIPanel(frame) end
				frame:SetAlpha(1)
			end)
			return
		end
		local wasOpen = ns.Win.IsShown()
		local forWho = ns.Win.tab == 2 or (ns.whoSentAt and GetTime() - ns.whoSentAt < 10) or frame.selectedTab == 3
		C_Timer.After(0, function()
			if InCombatLockdown() then frame:Hide() else HideUIPanel(frame) end
			frame:SetAlpha(1)
			if forWho then
				if not wasOpen then ns.Win.Show() end
				if ns.Win.tab ~= 2 then ns.Win.SelectTab(2) end
			elseif wasOpen then
				ns.Win.Hide()
			else
				ns.Win.Show()
			end
		end)
	end)
	LFGParentFrame:HookScript("OnHide", function() Blizz.allowOnce = false end)
end

ns.OnEvent("PLAYER_LOGIN", function()
	Blizz.UpdateBinding()
	HookWindow()
end)

-------------------------------------------------------------------------------
-- The "Blizzard UI" button. Opened from addon code, Blizzard's window would
-- count as tainted and its own search after listing would be blocked. So a
-- secure button over ours clicks Blizzard's minimap LFG button, exactly as
-- if you clicked that yourself.
-------------------------------------------------------------------------------
local win

local function MinimapLFGButton()
	if _G.LFGMinimapFrame then return _G.LFGMinimapFrame end
	if not (LFGMinimapMixin and EnumerateFrames) then return nil end
	local fr = EnumerateFrames()
	while fr do
		if fr.OnClick == LFGMinimapMixin.OnClick then return fr end
		fr = EnumerateFrames(fr)
	end
end

function Blizz.SetupSecureButton()
	if not win or win.blizzSecure or InCombatLockdown() then return end
	local target = MinimapLFGButton()
	if not target then return end
	local btn = win.blizzBtn
	local sb = CreateFrame("Button", "LFGogoBlizzardButton", btn, "SecureActionButtonTemplate")
	sb:SetAllPoints(btn)
	sb:SetFrameLevel(btn:GetFrameLevel() + 2)
	sb:RegisterForClicks("LeftButtonUp")
	sb:SetAttribute("type", "click")
	sb:SetAttribute("clickbutton", target)
	sb:SetScript("PreClick", function()
		if not (LFGParentFrame and LFGParentFrame:IsShown()) then Blizz.allowOnce = true end
		ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON", 856)
	end)
	sb:SetScript("OnEnter", function() btn:LockHighlight(); btn:GetScript("OnEnter")(btn) end)
	sb:SetScript("OnLeave", function() btn:UnlockHighlight(); GameTooltip:Hide() end)
	sb:SetScript("OnMouseDown", function() btn:SetButtonState("PUSHED") end)
	sb:SetScript("OnMouseUp", function() btn:SetButtonState("NORMAL") end)
	win.blizzSecure = sb
end

ns.OnEvent("ADDON_LOADED", function(name)
	if name ~= "Blizzard_GroupFinder_VanillaStyle" then return end
	HookWindow()
	Blizz.SetupSecureButton()
end)

-------------------------------------------------------------------------------
-- Report guide. Addons can't report players, and opening Blizzard's window
-- from addon code would break it, so we only point the way: the Blizzard UI
-- button pulses, then Blizzard's Browse tab and the listing's row get a
-- gold outline. Blizzard's frames are only read, never changed.
-------------------------------------------------------------------------------
local glow, mark, markTip, markedOn
local target   -- { id, name, started, seen }

local function Outline(frame, text)
	if markedOn ~= frame then
		mark:ClearAllPoints()
		mark:SetPoint("TOPLEFT", frame, "TOPLEFT", -3, 3)
		mark:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 3, -3)
		markedOn = frame
	end
	markTip.text:SetText(text)
	markTip:SetSize((markTip.text:GetStringWidth() or 100) + 12, 20)
	mark:Show()
end

local function NoOutline()
	mark:Hide()
	markedOn = nil
end

local function BlizzardRowFor(id)
	local box = LFGBrowseFrame and LFGBrowseFrame.ScrollBox
	local inner = box and box.ScrollTarget
	if not (inner and inner.GetChildren) then return nil end
	for _, fr in ipairs({ inner:GetChildren() }) do
		if fr.resultID == id and fr:IsVisible() then return fr end
	end
end

function Blizz.StopReport()
	target = nil
	if glow then glow:Hide(); NoOutline() end
end

local function ReportStep()
	if not target then glow:Hide(); NoOutline(); return end
	if GetTime() - target.started > 180 then Blizz.StopReport(); return end
	if not (LFGParentFrame and LFGParentFrame:IsShown()) then
		if target.seen then Blizz.StopReport(); return end   -- you closed Blizzard's window
		glow:SetShown(win:IsShown())
		glow:SetAlpha(0.55 + 0.45 * math.sin(GetTime() * 5))
		NoOutline()
		return
	end
	target.seen = true
	glow:Hide()
	if not (LFGBrowseFrame and LFGBrowseFrame:IsShown()) then
		if LFGParentFrameTab2 then Outline(LFGParentFrameTab2, L["Click the Browse tab"]) else NoOutline() end
		return
	end
	local row = BlizzardRowFor(target.id)
	if row then
		Outline(row, L["Right-click, then Report"])
	elseif LFGBrowseFrame.ScrollBox then
		Outline(LFGBrowseFrame.ScrollBox, string.format(L["Scroll to find %s"], target.name))
	else
		NoOutline()
	end
end

function Blizz.StartReport(e)
	if not glow then return end
	target = { id = e.id, name = e.name, started = GetTime() }
	ns.Print(string.format(L["Click Blizzard UI, then right-click %s there and choose Report. Addons aren't allowed to report."], e.name))
	ReportStep()
end

local function BuildReportGuide()
	local btn = win.blizzBtn
	glow = btn:CreateTexture(nil, "OVERLAY")
	glow:SetTexture("Interface\\Buttons\\UI-Panel-Button-Highlight")
	glow:SetTexCoord(0, 0.625, 0, 0.6875)
	glow:SetBlendMode("ADD")
	glow:SetPoint("TOPLEFT", -4, 4)
	glow:SetPoint("BOTTOMRIGHT", 4, -4)
	glow:Hide()

	local layer = CreateFrame("Frame", nil, UIParent)
	layer:SetFrameStrata("DIALOG")
	layer:SetAllPoints(UIParent)
	layer:EnableMouse(false)   -- clicks go through to Blizzard's window
	mark = CreateFrame("Frame", nil, layer)
	mark:EnableMouse(false)
	mark:Hide()
	local function Edge(p1, p2, w, h)
		local t = mark:CreateTexture(nil, "OVERLAY")
		t:SetColorTexture(1, 0.82, 0, 1)
		t:SetPoint(p1)
		t:SetPoint(p2)
		if w then t:SetWidth(w) else t:SetHeight(h) end
	end
	Edge("TOPLEFT", "TOPRIGHT", nil, 2)
	Edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
	Edge("TOPLEFT", "BOTTOMLEFT", 2)
	Edge("TOPRIGHT", "BOTTOMRIGHT", 2)
	markTip = CreateFrame("Frame", nil, mark, "BackdropTemplate")
	if not markTip.SetBackdrop and BackdropTemplateMixin then Mixin(markTip, BackdropTemplateMixin) end
	markTip:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
	markTip:SetBackdropColor(0, 0, 0, 0.85)
	markTip:SetPoint("BOTTOMLEFT", mark, "TOPLEFT", 0, 2)
	markTip.text = markTip:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	markTip.text:SetPoint("LEFT", 6, 0)

	local acc = 0
	layer:SetScript("OnUpdate", function(_, dt)
		if not target then return end
		acc = acc + dt
		if acc < 0.05 then return end
		acc = 0
		ReportStep()
	end)
	layer:RegisterEvent("REPORT_PLAYER_RESULT")
	layer:SetScript("OnEvent", Blizz.StopReport)
end

-- called by the window once it is built
function Blizz.Attach(f)
	win = f
	local btn = f.blizzBtn
	btn:SetScript("OnClick", function()   -- when the secure route isn't there
		if LFGParentFrame and LFGParentFrame:IsShown() then HideUIPanel(LFGParentFrame) else Blizz.Open() end
	end)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Open Blizzard's original window this once."])
		GameTooltip:AddLine(L["Type /lfgo replace to stop LFGogo replacing it."], 1, 1, 1)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	Blizz.SetupSecureButton()
	BuildReportGuide()
end
