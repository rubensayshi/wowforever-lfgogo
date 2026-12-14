local ADDON, M = ...

-- LfgBuddy's own small menu. We used to open Blizzard's menus
-- (MenuUtil.CreateContextMenu), but those frames are shared with the rest of
-- the UI: once our code had opened one, Blizzard's own menus (unit right-click
-- and others) ran tainted and broke on the game's secret values. This menu
-- uses only our own frames, so nothing of Blizzard's is touched.
--
-- Same calls as Blizzard's menu description:
--   root:CreateTitle(text)
--   root:CreateButton(text, onClick)
--   root:CreateCheckbox(text, isSelected, onToggle)
--   root:CreateRadio(text, isSelected, onSelect)
--   root:CreateDivider()
--   root:SetScrollMode(maxHeight)
--   root:AddMenuReleasedCallback(fn)

local ROW_H = 16
local PAD = 10
local MIN_W = 120

local Root = {}
Root.__index = Root
local function add(kind)
	return function(self, text, a, b)
		self.items[#self.items + 1] = { kind = kind, text = text, a = a, b = b }
		return self
	end
end
Root.CreateButton = add("button")
Root.CreateCheckbox = add("check")
Root.CreateRadio = add("radio")
Root.CreateTitle = add("title")
Root.CreateDivider = add("divider")
function Root:SetScrollMode(h) self.maxHeight = h end
function Root:AddMenuReleasedCallback(fn) self.released[#self.released + 1] = fn end

local menu -- the one menu frame, reused

local function Released()
	local root = menu and menu.root
	if not root then return end
	menu.root = nil
	for _, fn in ipairs(root.released) do pcall(fn) end
end

local function CreateMenuFrame()
	local m = CreateFrame("Frame", "LfgBuddyMenu", UIParent, "BackdropTemplate")
	m:SetFrameStrata("FULLSCREEN_DIALOG")
	m:SetClampedToScreen(true)
	m:EnableMouse(true)
	m:Hide()
	-- solid in every theme (Theme.lua), so the list never shows through the menu
	if not m.SetBackdrop and BackdropTemplateMixin then Mixin(m, BackdropTemplateMixin) end
	if M.Skin then M.Skin(m, "panel") end

	m.scroll = CreateFrame("ScrollFrame", nil, m)
	m.scroll:SetPoint("TOPLEFT", 6, -6)
	m.scroll:SetPoint("BOTTOMRIGHT", -6, 6)
	m.content = CreateFrame("Frame", nil, m.scroll)
	m.content:SetSize(1, 1)
	m.scroll:SetScrollChild(m.content)
	m.scroll:EnableMouseWheel(true)
	m.scroll:SetScript("OnMouseWheel", function(self, delta)
		local maxS = math.max(0, (m.contentH or 0) - (self:GetHeight() or 0))
		local v = (self:GetVerticalScroll() or 0) - delta * ROW_H * 3
		self:SetVerticalScroll(math.max(0, math.min(maxS, v)))
	end)

	m.rows = {}
	m:SetScript("OnHide", Released)
	m:RegisterEvent("GLOBAL_MOUSE_DOWN")
	m:SetScript("OnEvent", function(self)
		if self:IsShown() and not self:IsMouseOver() then self:Hide() end
	end)
	function m:Close() self:Hide() end
	if UISpecialFrames then tinsert(UISpecialFrames, "LfgBuddyMenu") end
	return m
end

local function GetRow(i)
	local row = menu.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, menu.content)
	row:SetHeight(ROW_H)
	row:RegisterForClicks("LeftButtonUp")
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	hl:SetBlendMode("ADD"); hl:SetAllPoints()
	row.hl = hl
	row.check = row:CreateTexture(nil, "ARTWORK")
	row.check:SetSize(14, 14); row.check:SetPoint("LEFT", 2, 0)
	row.text = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.text:SetJustifyH("LEFT"); row.text:SetWordWrap(false)
	row.line = row:CreateTexture(nil, "ARTWORK")
	row.line:SetHeight(1); row.line:SetPoint("LEFT", 4, 0); row.line:SetPoint("RIGHT", -4, 0)
	row.line:SetColorTexture(0.6, 0.5, 0.3, 0.6)
	row:SetScript("OnClick", function(self)
		local it = self.item
		if not it then return end
		PlaySound(SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON or 1115)
		if it.kind == "button" then
			menu:Hide()
			if it.a then it.a() end
		elseif it.kind == "radio" then
			menu:Hide()
			if it.b then it.b() end
		elseif it.kind == "check" then
			if it.b then it.b() end
			-- the callback may have closed or reopened the menu
			if menu:IsShown() and menu.Refresh then menu:Refresh() end
		end
	end)
	menu.rows[i] = row
	return row
end

local function Selected(it)
	if type(it.a) ~= "function" then return false end
	local ok, v = pcall(it.a)
	return ok and v and true or false
end

local function Layout()
	local root = menu.root
	local width = MIN_W
	local y = 0
	for i, it in ipairs(root.items) do
		local row = GetRow(i)
		row.item = it
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", menu.content, "RIGHT")
		row.line:Hide(); row.check:Hide(); row.text:Show(); row.hl:Show()
		local h = ROW_H
		if it.kind == "divider" then
			h = 9
			row.text:Hide(); row.line:Show(); row.hl:Hide()
			row:EnableMouse(false)
		else
			local indent = (it.kind == "check" or it.kind == "radio") and 20 or 6
			row.text:ClearAllPoints()
			row.text:SetPoint("LEFT", indent, 0)
			row.text:SetPoint("RIGHT", -4, 0)
			row.text:SetText(it.text or "")
			if it.kind == "title" then
				row.text:SetFontObject("GameFontNormalSmall")
				row:EnableMouse(false); row.hl:Hide()
			else
				row.text:SetFontObject("GameFontHighlightSmall")
				row:EnableMouse(true)
			end
			width = math.max(width, (row.text:GetStringWidth() or 0) + indent + PAD)
		end
		row:SetHeight(h)
		row:Show()
		y = y + h
	end
	for i = #root.items + 1, #menu.rows do menu.rows[i]:Hide(); menu.rows[i].item = nil end
	menu.contentH = y
	return width, y
end

local function Refresh()
	for _, row in ipairs(menu.rows) do
		local it = row.item
		if row:IsShown() and it and (it.kind == "check" or it.kind == "radio") then
			local on = Selected(it)
			if it.kind == "check" then
				row.check:SetTexture(on and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
				row.check:SetTexCoord(0, 1, 0, 1)
			else
				row.check:SetTexture("Interface\\Buttons\\UI-RadioButton")
				if on then row.check:SetTexCoord(0.25, 0.5, 0, 1) else row.check:SetTexCoord(0, 0.25, 0, 1) end
			end
			row.check:Show()
		end
	end
end

-- Opens a menu. anchor: a frame to drop down below, or nil for the cursor.
-- Returns the menu frame (has :IsShown(), :Close(), :HookScript()).
function M.ContextMenu(owner, generator, anchor)
	menu = menu or CreateMenuFrame()
	menu.Refresh = Refresh
	-- another menu replaces this one: not a close of the old owner's dropdown
	menu.__lfgbOwner = nil
	menu.root = nil
	if menu:IsShown() then menu:Hide() end
	local root = setmetatable({ items = {}, released = {} }, Root)
	generator(owner, root)
	menu.root = root
	M.lastMenuRoot = root
	M.menuOpens = (M.menuOpens or 0) + 1

	local w, h = Layout()
	local maxH = root.maxHeight or 600
	menu.content:SetWidth(w)
	menu:SetSize(w + 12, math.min(h, maxH) + 12)
	if menu.scroll.SetVerticalScroll then menu.scroll:SetVerticalScroll(0) end

	menu:ClearAllPoints()
	if anchor then
		menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, 2)
	else
		local x, y = 0, 0
		if GetCursorPosition then x, y = GetCursorPosition() end
		local s = UIParent:GetEffectiveScale() or 1
		menu:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
	end
	menu:Show()
	Refresh()
	return menu
end
