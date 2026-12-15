local _, ns = ...

-- Our own popup menu. Blizzard's menu frames are shared by the whole UI and
-- become tainted once an addon opens them, so every menu here is built on
-- this one frame of ours.
--
--   ns.Menu.Open(owner, function(m)
--       m:Title("text")
--       m:Item("text", onClick)
--       m:Check("text", isOn, onToggle)   -- stays open, ticks refresh
--       m:Radio("text", isOn, onPick)     -- closes
--       m:Line()
--       m:MaxHeight(400)                  -- scrolls past this
--       m:OnClose(fn)
--   end, { below = frame, align = "LEFT" | "RIGHT" })
--
-- Without `below` it opens at the cursor. Clicking the owner again closes it.

local Menu = {}
ns.Menu = Menu

local ROW_H, PAD, MIN_W = 16, 10, 120
local frame          -- the menu frame
local spec           -- what is shown: { items, closers, maxH, build, opts }

local Builder = {}
Builder.__index = Builder
local function Push(kind)
	return function(self, text, a, b)
		self.items[#self.items + 1] = { kind = kind, text = text, a = a, b = b }
	end
end
Builder.Title = Push("title")
Builder.Item = Push("item")
Builder.Check = Push("check")
Builder.Radio = Push("radio")
Builder.Line = Push("line")
function Builder:MaxHeight(h) self.maxH = h end
function Builder:OnClose(fn) self.closers[#self.closers + 1] = fn end

local function IsOn(it)
	if type(it.a) ~= "function" then return false end
	local ok, v = pcall(it.a)
	return ok and v and true or false
end

local function MouseOver(f)
	if not (f and f.IsShown and f:IsShown()) then return false end
	local ok, over = pcall(f.IsMouseOver, f)
	if not ok or ns.IsSecret(over) then return false end
	return over and true or false
end

local function Ticks()
	for _, row in ipairs(frame.rows) do
		local it = row.item
		if row:IsShown() and it and (it.kind == "check" or it.kind == "radio") then
			local on = IsOn(it)
			if it.kind == "check" then
				row.mark:SetTexture(on and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
				row.mark:SetTexCoord(0, 1, 0, 1)
			else
				row.mark:SetTexture("Interface\\Buttons\\UI-RadioButton")
				row.mark:SetTexCoord(on and 0.25 or 0, on and 0.5 or 0.25, 0, 1)
			end
			row.mark:Show()
		end
	end
end

local function Row(i)
	local row = frame.rows[i]
	if row then return row end
	row = CreateFrame("Button", nil, frame.body)
	row:RegisterForClicks("LeftButtonUp")
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
	hl:SetBlendMode("ADD")
	hl:SetAllPoints()
	row.hl = hl
	row.mark = row:CreateTexture(nil, "ARTWORK")
	row.mark:SetSize(14, 14)
	row.mark:SetPoint("LEFT", 2, 0)
	row.label = row:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)
	row.rule = row:CreateTexture(nil, "ARTWORK")
	row.rule:SetHeight(1)
	row.rule:SetPoint("LEFT", 4, 0)
	row.rule:SetPoint("RIGHT", -4, 0)
	row.rule:SetColorTexture(0.6, 0.5, 0.3, 0.6)
	row:SetScript("OnClick", function(self)
		local it = self.item
		if not it then return end
		ns.Sound("U_CHAT_SCROLL_BUTTON", 1115)
		if it.kind == "item" then
			Menu.Close()
			if it.a then it.a() end
		elseif it.kind == "radio" then
			Menu.Close()
			if it.b then it.b() end
		elseif it.kind == "check" then
			if it.b then it.b() end
			if frame:IsShown() then Ticks() end
		end
	end)
	frame.rows[i] = row
	return row
end

local function Build()
	frame = CreateFrame("Frame", "LFGogoMenu", UIParent, "BackdropTemplate")
	frame:SetFrameStrata("FULLSCREEN_DIALOG")
	frame:SetClampedToScreen(true)
	frame:EnableMouse(true)
	frame:Hide()
	ns.Skin(frame, "panel")

	frame.scroll = CreateFrame("ScrollFrame", nil, frame)
	frame.scroll:SetPoint("TOPLEFT", 6, -6)
	frame.scroll:SetPoint("BOTTOMRIGHT", -6, 6)
	frame.body = CreateFrame("Frame", nil, frame.scroll)
	frame.body:SetSize(1, 1)
	frame.scroll:SetScrollChild(frame.body)
	frame.scroll:EnableMouseWheel(true)
	frame.scroll:SetScript("OnMouseWheel", function(self, delta)
		local room = math.max(0, (frame.bodyH or 0) - (self:GetHeight() or 0))
		local v = (self:GetVerticalScroll() or 0) - delta * ROW_H * 3
		self:SetVerticalScroll(math.max(0, math.min(room, v)))
	end)
	frame.rows = {}

	frame:SetScript("OnHide", function()
		local s = spec
		spec = nil
		if s then for _, fn in ipairs(s.closers) do pcall(fn) end end
	end)
	-- a click anywhere else closes it; a click on the owner is left to the
	-- owner, which closes it itself (so the same click doesn't reopen it)
	frame:SetScript("OnShow", function(self) pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end)
	frame:SetScript("OnEvent", function(self)
		if MouseOver(self) or (spec and MouseOver(spec.owner)) then return end
		self:Hide()
	end)
	if UISpecialFrames then tinsert(UISpecialFrames, "LFGogoMenu") end
end

local function Layout(items)
	local width, y = MIN_W, 0
	for i, it in ipairs(items) do
		local row = Row(i)
		row.item = it
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", frame.body, "RIGHT")
		row.mark:Hide()
		local h = ROW_H
		if it.kind == "line" then
			h = 9
			row.label:Hide(); row.rule:Show(); row.hl:Hide()
			row:EnableMouse(false)
		else
			row.rule:Hide(); row.label:Show()
			local indent = (it.kind == "check" or it.kind == "radio") and 20 or 6
			row.label:ClearAllPoints()
			row.label:SetPoint("LEFT", indent, 0)
			row.label:SetPoint("RIGHT", -4, 0)
			row.label:SetFontObject(it.kind == "title" and "GameFontNormalSmall" or "GameFontHighlightSmall")
			row.label:SetText(it.text or "")
			local title = it.kind == "title"
			row:EnableMouse(not title)
			row.hl:SetShown(not title)
			width = math.max(width, (row.label:GetStringWidth() or 0) + indent + PAD)
		end
		row:SetHeight(h)
		row:Show()
		y = y + h
	end
	for i = #items + 1, #frame.rows do
		frame.rows[i].item = nil
		frame.rows[i]:Hide()
	end
	frame.bodyH = y
	return width, y
end

function Menu.Open(owner, build, opts)
	if not frame then Build() end
	opts = opts or {}
	if frame:IsShown() then frame:Hide() end
	local b = setmetatable({ items = {}, closers = {} }, Builder)
	build(b)
	spec = { owner = owner, closers = b.closers }

	local w, h = Layout(b.items)
	frame.body:SetWidth(w)
	frame:SetSize(w + 12, math.min(h, b.maxH or 600) + 12)
	frame.scroll:SetVerticalScroll(0)
	frame:ClearAllPoints()
	if opts.below then
		if opts.align == "RIGHT" then
			frame:SetPoint("TOPRIGHT", opts.below, "BOTTOMRIGHT", 0, 2)
		else
			frame:SetPoint("TOPLEFT", opts.below, "BOTTOMLEFT", 0, 2)
		end
	else
		local x, y = GetCursorPosition()
		local s = UIParent:GetEffectiveScale() or 1
		frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, y / s)
	end
	frame:Show()
	frame:Raise()
	Ticks()
	return frame
end

function Menu.Close()
	if frame and frame:IsShown() then frame:Hide() end
end

function Menu.IsOpenFor(owner)
	return frame ~= nil and frame:IsShown() and spec ~= nil and spec.owner == owner
end

-- the open menu, if any: for the preview tool and the tour
function Menu.Frame() return frame end
