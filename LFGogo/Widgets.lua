local _, ns = ...

-- Small building blocks for the windows: text, buttons, checkboxes,
-- dropdowns, edit boxes, column headers, scroll bars, tabs and icons.

local UI = {}
ns.UI = UI

function UI.Text(parent, text, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormalSmall")
	fs:SetText(text or "")
	return fs
end

-- a tooltip on hover: title, then an optional wrapped white body
function UI.Tip(frame, title, body, anchor)
	frame:SetScript("OnEnter", function(self)
		local t = type(title) == "function" and title(self) or title
		if not t then return end
		GameTooltip:SetOwner(self, anchor or "ANCHOR_TOP")
		GameTooltip:SetText(t)
		local b = type(body) == "function" and body(self) or body
		if b then GameTooltip:AddLine(b, 1, 1, 1, true) end
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- the red panel button; it widens to fit its text
function UI.Button(parent, text, minW, h)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b.lfgoMinW = minW or 100
	b:SetSize(b.lfgoMinW, h or 22)
	local setText = b.SetText
	function b:SetText(s)
		setText(self, s)
		local fs = self:GetFontString()
		local w = fs and fs:GetStringWidth()
		if w and w > 0 then self:SetWidth(math.max(self.lfgoMinW, math.ceil(w) + 24)) end
	end
	b:SetText(text)
	return b
end

function UI.Check(parent, text, onToggle, font)
	local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	c:SetSize(24, 24)
	c.label = UI.Text(c, text, font or "GameFontHighlightSmall")
	c.label:SetPoint("LEFT", c, "RIGHT", 0, 1)
	c:SetHitRectInsets(0, -(c.label:GetStringWidth() or 0) - 4, 0, 0)
	c:SetScript("OnClick", function(self)
		ns.Sound("IG_MAINMENU_OPTION_CHECKBOX_ON", 856)
		if onToggle then onToggle(self:GetChecked() and true or false) end
	end)
	return c
end

-- an edit box with grey placeholder text while empty and not focused
function UI.Input(parent, w, h, placeholder)
	local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	eb:SetAutoFocus(false)
	eb:SetSize(w or 100, h or 20)
	if placeholder then
		local ph = UI.Text(eb, placeholder, "GameFontDisableSmall")
		ph:SetPoint("LEFT", 2, 0)
		eb.placeholder = ph
		local function update(self)
			ph:SetShown((self:GetText() or "") == "" and not self:HasFocus())
		end
		eb:HookScript("OnTextChanged", update)
		eb:HookScript("OnEditFocusGained", update)
		eb:HookScript("OnEditFocusLost", update)
	end
	eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	return eb
end

-- The old vanilla dropdown look (three-piece frame, arrow), opening our menu.
function UI.Dropdown(parent, width, build)
	local dd = CreateFrame("Button", nil, parent)
	dd:SetSize(width, 26)
	local art = "Interface\\Glues\\CharacterCreate\\CharacterCreate-LabelFrame"
	local left = dd:CreateTexture(nil, "BACKGROUND")
	left:SetTexture(art); left:SetTexCoord(0, 0.1953125, 0, 1)
	left:SetSize(25, 64); left:SetPoint("LEFT", -16, 1)
	local right = dd:CreateTexture(nil, "BACKGROUND")
	right:SetTexture(art); right:SetTexCoord(0.8046875, 1, 0, 1)
	right:SetSize(25, 64); right:SetPoint("RIGHT", 16, 1)
	local mid = dd:CreateTexture(nil, "BACKGROUND")
	mid:SetTexture(art); mid:SetTexCoord(0.1953125, 0.8046875, 0, 1)
	mid:SetPoint("TOPLEFT", left, "TOPRIGHT"); mid:SetPoint("BOTTOMRIGHT", right, "BOTTOMLEFT")

	local arrow = dd:CreateTexture(nil, "ARTWORK")
	arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
	arrow:SetSize(22, 22); arrow:SetPoint("RIGHT", -2, 3)
	dd.arrow = arrow

	dd.text = dd:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	dd.text:SetPoint("LEFT", 6, 3)
	dd.text:SetPoint("RIGHT", arrow, "LEFT", -2, 0)
	dd.text:SetJustifyH("CENTER")
	dd.text:SetWordWrap(false)

	function dd:SetValue(s) self.text:SetText(s or "") end
	function dd:Open() return ns.Menu.Open(self, build, { below = self }) end
	-- build the open menu again (its items depend on a changed option)
	function dd:Reopen()
		if ns.Menu.IsOpenFor(self) then self:Open() end
	end

	dd:SetScript("OnMouseDown", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down") end)
	dd:SetScript("OnMouseUp", function() arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up") end)
	dd:SetScript("OnClick", function(self)
		ns.Sound("U_CHAT_SCROLL_BUTTON", 1115)
		if ns.Menu.IsOpenFor(self) then ns.Menu.Close() else self:Open() end
	end)
	return dd
end

-- A sortable column header in the old Who list style.
function UI.Header(parent, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b:SetHeight(22)
	local art = "Interface\\FriendsFrame\\WhoFrame-ColumnTabs"
	local l = b:CreateTexture(nil, "BACKGROUND")
	l:SetTexture(art); l:SetTexCoord(0, 0.078125, 0, 0.75)
	l:SetSize(5, 24); l:SetPoint("TOPLEFT")
	local r = b:CreateTexture(nil, "BACKGROUND")
	r:SetTexture(art); r:SetTexCoord(0.90625, 0.96875, 0, 0.75)
	r:SetSize(4, 24); r:SetPoint("TOPRIGHT")
	local m = b:CreateTexture(nil, "BACKGROUND")
	m:SetTexture(art); m:SetTexCoord(0.078125, 0.90625, 0, 0.75)
	m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
	b.text = UI.Text(b, label, "GameFontHighlightSmall")
	b.text:SetPoint("LEFT", 8, 0)
	b.arrow = b:CreateTexture(nil, "OVERLAY")
	b.arrow:SetTexture("Interface\\Buttons\\UI-SortArrow")
	b.arrow:SetSize(9, 8)
	b.arrow:SetPoint("LEFT", b.text, "RIGHT", 3, -1)
	-- without onClick it is just a label (a column you can't sort on)
	if onClick then
		b:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
		b:SetScript("OnClick", function()
			ns.Sound("U_CHAT_SCROLL_BUTTON", 1115)
			onClick()
		end)
	end
	-- nil: not sorted on; true / false: ascending / descending
	function b:ShowSort(asc)
		if asc == nil then
			self.arrow:Hide()
			self.text:SetTextColor(1, 0.82, 0)
		else
			self.arrow:Show()
			self.arrow:SetTexCoord(0, 0.5625, asc and 1 or 0, asc and 0 or 1)
			self.text:SetTextColor(1, 1, 1)
		end
	end
	b:ShowSort(nil)
	return b
end

-- a slim vertical scroll bar inside a list's right edge
function UI.ScrollBar(list, onValue)
	local sb = CreateFrame("Slider", nil, list, "BackdropTemplate")
	sb:SetOrientation("VERTICAL")
	sb:SetWidth(16)
	sb:SetPoint("TOPRIGHT", -4, -6)
	sb:SetPoint("BOTTOMRIGHT", -4, 6)
	if not sb.SetBackdrop and BackdropTemplateMixin then Mixin(sb, BackdropTemplateMixin) end
	sb:SetBackdrop({ bgFile = "Interface\\Buttons\\UI-SliderBar-Background", edgeFile = "Interface\\Buttons\\UI-SliderBar-Border",
		tile = true, tileSize = 8, edgeSize = 8, insets = { left = 3, right = 3, top = 6, bottom = 6 } })
	sb:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
	local thumb = sb:GetThumbTexture()
	if thumb then thumb:SetSize(18, 24) end
	sb:SetValueStep(1)
	sb:SetObeyStepOnDrag(true)
	sb:SetMinMaxValues(0, 0)
	sb:SetScript("OnValueChanged", function(_, v) onValue(math.floor(v + 0.5)) end)
	sb:Hide()
	return sb
end

-- a tab hanging under the window, old character panel style
function UI.Tab(parent, text, onClick)
	local t = CreateFrame("Button", nil, parent)
	t:SetHeight(32)
	local art = "Interface\\PaperDollInfoFrame\\UI-Character-InActiveTab"
	local l = t:CreateTexture(nil, "BACKGROUND"); l:SetSize(20, 32); l:SetPoint("TOPLEFT")
	local r = t:CreateTexture(nil, "BACKGROUND"); r:SetSize(20, 32); r:SetPoint("TOPRIGHT")
	local m = t:CreateTexture(nil, "BACKGROUND")
	m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
	l:SetTexture(art); l:SetTexCoord(0, 0.15625, 0, 1)
	m:SetTexture(art); m:SetTexCoord(0.15625, 0.84375, 0, 1)
	r:SetTexture(art); r:SetTexCoord(0.84375, 1, 0, 1)
	t.pieces = { l, m, r }
	t.text = UI.Text(t, text, "GameFontNormalSmall")
	t:SetWidth(math.max(90, (t.text:GetStringWidth() or 60) + 40))
	t:SetHighlightTexture("Interface\\PaperDollInfoFrame\\UI-Character-Tab-Highlight", "ADD")
	-- the client has no active-tab art here: the active tab is bright and
	-- sits a little higher, the other one is dimmed
	function t:SetActive(on)
		local c = on and 1 or 0.55
		for _, p in ipairs(self.pieces) do p:SetVertexColor(c, c, c) end
		self.text:SetFontObject(on and "GameFontHighlightSmall" or "GameFontNormalSmall")
		self.text:ClearAllPoints()
		self.text:SetPoint("CENTER", 0, on and 4 or 2)
		self:SetFrameLevel(parent:GetFrameLevel() + (on and 3 or 1))
		self.active = on
	end
	t:SetScript("OnClick", function()
		ns.Sound("IG_CHARACTER_INFO_TAB", 841)
		onClick()
	end)
	return t
end

-------------------------------------------------------------------------------
-- Icons
-------------------------------------------------------------------------------
local function HasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

local ROLE_ATLAS = {
	TANK = "groupfinder-icon-role-large-tank",
	HEALER = "groupfinder-icon-role-large-heal",
	DAMAGER = "groupfinder-icon-role-large-dps",
}
local ROLE_COORDS = {
	TANK = { 0, 19 / 64, 22 / 64, 41 / 64 },
	HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
	DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 },
}

function UI.RoleIcon(tex, role)
	if not ROLE_COORDS[role] then tex:Hide(); return end
	if HasAtlas(ROLE_ATLAS[role]) then
		tex:SetAtlas(ROLE_ATLAS[role])
	else
		tex:SetTexture("Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES")
		tex:SetTexCoord(unpack(ROLE_COORDS[role]))
	end
	tex:Show()
end

function UI.ClassIcon(tex, class)
	if not class then tex:Hide(); return end
	local atlas = "groupfinder-icon-class-" .. class:lower()
	if HasAtlas(atlas) then
		tex:SetAtlas(atlas)
	elseif CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class] then
		tex:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
		tex:SetTexCoord(unpack(CLASS_ICON_TCOORDS[class]))
	else
		tex:Hide()
		return
	end
	tex:Show()
end

function UI.EmptySlot(tex)
	if HasAtlas("groupfinder-icon-emptyslot") then
		tex:SetAtlas("groupfinder-icon-emptyslot")
	else
		tex:SetColorTexture(0.2, 0.2, 0.2, 0.6)
	end
	tex:Show()
end

-- a framed panel that paints itself with the theme
function UI.Panel(parent, part, name)
	local f = CreateFrame("Frame", name, parent, "BackdropTemplate")
	if not f.SetBackdrop and BackdropTemplateMixin then Mixin(f, BackdropTemplateMixin) end
	ns.Skin(f, part or "inset")
	return f
end
