-- Gear Tracker UI view (1.2.124)
-- Matches mockup-1-gear-tracker.png in Valhalla's Norse and Profession looks.
-- Sub-tabs: Character Gear (Phase 1 active), Mockup Builder (Phase 2), Where to Farm (Phase 2).

local _, ns = ...
local L = ns.L
local D = ns.GearData
-- (1.2.125) ns.Gear is read when it is used, never cached at load, so a missing core can't leave a nil upvalue

local V = {}
ns.GearView = V
V.UI = {}

local GOLD   = { 1.00, 0.82, 0.00 }
local BRONZE = { 0.66, 0.49, 0.28 }
local DIM    = { 0.68, 0.60, 0.44 }
local GREEN  = { 0.35, 0.90, 0.35 }
local AMBER  = { 1.00, 0.82, 0.38 }
local RED    = { 1.00, 0.42, 0.32 }
local WHITE  = { 1.00, 1.00, 1.00 }

local function Skin(f, alpha, edge, frame)
	local inv = ns:GetModule("invest")
	local T = inv and inv.I and inv.I.Tabs
	if T and T.Skin then return T.Skin(f, alpha, edge, frame) end
	if f.SetBackdrop then
		f:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Buttons\\WHITE8X8",
			edgeSize = 1,
		})
		f:SetBackdropColor(0.07, 0.06, 0.05, alpha or 0.92)
		local e = edge or BRONZE
		f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
	end
	return f
end

local function Font(fs, size, color, title)
	local inv = ns:GetModule("invest")
	local T = inv and inv.I and inv.I.Tabs
	if T and T.Font then T.Font(fs, size or 12, color) end
	if title and ns.Style and ns.Style.Title then ns.Style.Title(fs, size or 14) end
	if color and fs.SetTextColor then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

local function Label(parent, size, color, title)
	return Font(parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), size or 12, color, title)
end

local function Elevate(f, parent, delta)
	if f and f.SetFrameLevel and parent and parent.GetFrameLevel then
		f:SetFrameLevel((parent:GetFrameLevel() or 0) + (delta or 5))
	end
	return f
end

local function MakeButton(parent, text, w, h, onClick, as)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, h)
	Elevate(b, parent, 5)
	b.text = Label(b, 11, GOLD)
	b.text:SetPoint("LEFT", 4, 0)
	b.text:SetPoint("RIGHT", -4, 0)
	b.text:SetJustifyH("CENTER")
	if b.text.SetWordWrap then b.text:SetWordWrap(false) end
	b.text:SetText(text)
	b:SetScript("OnClick", onClick)
	if ns.Style then ns.Style.Button(b, as or "button", w, h) else Skin(b, 0.9, BRONZE) end
	return b
end

-- Simple single-line text input dialog (for Save / Rename loadout)
local nameDialog
local function ShowNameDialog(titleText, initialText, onConfirm)
	if not nameDialog then
		local f = CreateFrame("Frame", "ValhallaGearNameDialog", UIParent, "BackdropTemplate")
		f:SetSize(360, 116)
		f:SetPoint("CENTER")
		f:SetFrameStrata("DIALOG")
		f:EnableMouse(true)
		Skin(f, 0.97, GOLD, true)
		f.title = Label(f, 13, GOLD, true)
		f.title:SetPoint("TOPLEFT", 14, -12)
		local eb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
		eb:SetSize(332, 26)
		eb:SetPoint("TOPLEFT", 14, -40)
		eb:SetAutoFocus(true)
		eb:SetFontObject("GameFontHighlight")
		if ns.Style and ns.Style.Input then ns.Style.Input(eb, 332, 26) else Skin(eb, 0.95, BRONZE) end
		if eb.SetTextInsets then eb:SetTextInsets(6, 6, 0, 0) end
		f.edit = eb
		f.okBtn = MakeButton(f, L["Save"], 80, 24, function()
			local cb = f._onConfirm
			local val = eb:GetText()
			f:Hide()
			if cb then cb(val) end
		end)
		f.okBtn:SetPoint("BOTTOMRIGHT", -96, 12)
		f.cancelBtn = MakeButton(f, L["Cancel"], 76, 24, function() f:Hide() end)
		f.cancelBtn:SetPoint("BOTTOMRIGHT", -14, 12)
		eb:SetScript("OnEscapePressed", function() f:Hide() end)
		eb:SetScript("OnEnterPressed", function()
			local cb = f._onConfirm
			local val = eb:GetText()
			f:Hide()
			if cb then cb(val) end
		end)
		nameDialog = f
	end
	nameDialog.title:SetText(titleText or L["Loadout Name"])
	nameDialog.edit:SetText(initialText or "")
	nameDialog._onConfirm = onConfirm
	nameDialog:Show()
	if nameDialog.edit.HighlightText then nameDialog.edit:HighlightText() end
	if nameDialog.edit.SetFocus then nameDialog.edit:SetFocus() end
end

-- Simple copyable Wowhead Forever link popup
local linkDialog
local function ShowCopyLink(itemID, itemName)
	local url = "https://www.wowhead.com/forever/item=" .. tostring(itemID)
	if not linkDialog then
		local f = CreateFrame("Frame", "ValhallaGearLinkDialog", UIParent, "BackdropTemplate")
		f:SetSize(420, 108)
		f:SetPoint("CENTER")
		f:SetFrameStrata("DIALOG")
		f:EnableMouse(true)
		Skin(f, 0.97, GOLD, true)
		f.title = Label(f, 13, GOLD, true)
		f.title:SetPoint("TOPLEFT", 12, -10)
		f.hint = Label(f, 11, DIM)
		f.hint:SetPoint("TOPLEFT", 12, -28)
		f.hint:SetText(L["Press Ctrl+C to copy the Wowhead Forever link:"])
		local eb = CreateFrame("EditBox", nil, f, "BackdropTemplate")
		eb:SetSize(396, 24)
		eb:SetPoint("TOPLEFT", 12, -48)
		eb:SetAutoFocus(true)
		eb:SetFontObject("GameFontHighlight")
		Skin(eb, 0.95, BRONZE)
		eb:SetTextInsets(6, 6, 0, 0)
		eb:SetScript("OnEscapePressed", function() f:Hide() end)
		eb:SetScript("OnEnterPressed", function() f:Hide() end)
		f.edit = eb
		local close = MakeButton(f, L["Close"], 74, 22, function() f:Hide() end)
		close:SetPoint("BOTTOMRIGHT", -12, 8)
		linkDialog = f
	end
	linkDialog.title:SetText(itemName or ("Item #" .. tostring(itemID)))
	linkDialog.edit:SetText(url)
	linkDialog:Show()
	if linkDialog.edit.HighlightText then linkDialog.edit:HighlightText() end
	if linkDialog.edit.SetFocus then linkDialog.edit:SetFocus() end
end

-- Reusable dropdown button + popup menu
local function MakeDropdown(parent, width, height, getOptions, onSelect)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(width, height)
	b.text = Label(b, 11, GOLD)
	b.text:SetPoint("LEFT", 8, 0)
	b.text:SetPoint("RIGHT", -20, 0)
	b.text:SetJustifyH("LEFT")

	local menu = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	menu:SetFrameStrata("TOOLTIP")
	menu:SetFrameLevel(200)
	menu:Hide()
	menu.rows = {}

	if ns.Style and ns.Style.Dropdown then
		ns.Style.Dropdown(b, menu, width, height)
	else
		Skin(b, 0.92, BRONZE)
		Skin(menu, 0.97, GOLD)
	end

	local function Open()
		if menu:IsShown() then menu:Hide() return end
		local opts = getOptions() or {}
		local rowH = 22
		menu:SetSize(math.max(width, 160), math.max(rowH + 8, #opts * rowH + 8))
		menu:ClearAllPoints()
		menu:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, -2)
		for i, opt in ipairs(opts) do
			local row = menu.rows[i]
			if not row then
				row = CreateFrame("Button", nil, menu)
				row:SetHeight(rowH)
				row.text = Label(row, 11, WHITE)
				row.text:SetPoint("LEFT", 8, 0)
				row.text:SetPoint("RIGHT", -8, 0)
				row.text:SetJustifyH("LEFT")
				local hl = row:CreateTexture(nil, "HIGHLIGHT")
				hl:SetAllPoints()
				hl:SetColorTexture(1, 0.82, 0.3, 0.16)
				menu.rows[i] = row
			end
			row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * rowH)
			row:SetPoint("RIGHT", -4, 0)
			row.text:SetText(opt.label)
			if opt.selected then row.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
			else row.text:SetTextColor(0.92, 0.88, 0.80) end
			row:SetScript("OnClick", function()
				menu:Hide()
				onSelect(opt.key, opt)
			end)
			row:Show()
		end
		for i = #opts + 1, #menu.rows do menu.rows[i]:Hide() end
		menu:Show()
	end

	b:SetScript("OnClick", Open)
	b.menu = menu
	return b
end

-- Create 3D character preview model: DressUpModel with safe fallback to PlayerModel
local function CreateCharacterModel(parent)
	local ok, model = pcall(CreateFrame, "DressUpModel", nil, parent)
	if ok and model then
		ns.Gear.modelFrameType = "DressUpModel"
	else
		ok, model = pcall(CreateFrame, "PlayerModel", nil, parent)
		if ok and model then
			ns.Gear.modelFrameType = "PlayerModel"
		else
			ns.Gear.modelFrameType = "none"
			return nil
		end
	end
	model:EnableMouse(true)
	model.facing = 0
	model.zoom = 1.0
	model:SetScript("OnMouseDown", function(self, btn)
		if btn == "LeftButton" and rawget(_G, "GetCursorPosition") then
			self.dragging = true
			self.dragX = GetCursorPosition()
		end
	end)
	model:SetScript("OnMouseUp", function(self) self.dragging = false end)
	model:SetScript("OnUpdate", function(self)
		if not self.dragging or not rawget(_G, "GetCursorPosition") then return end
		local x = GetCursorPosition()
		local dx = (x - (self.dragX or x)) * 0.015
		self.dragX = x
		self.facing = (self.facing or 0) + dx
		if self.SetFacing then pcall(self.SetFacing, self, self.facing) end
	end)
	model:EnableMouseWheel(true)
	model:SetScript("OnMouseWheel", function(self, delta)
		self.zoom = math.max(0.5, math.min(2.0, (self.zoom or 1.0) - delta * 0.1))
		if self.SetCamDistanceScale then pcall(self.SetCamDistanceScale, self, self.zoom) end
	end)
	return model
end

local function MakePhase2Card(parent, titleText, descText)
	local f = CreateFrame("Frame", nil, parent)
	f:SetAllPoints()
	local card = CreateFrame("Frame", nil, f, "BackdropTemplate")
	card:SetSize(440, 170)
	card:SetPoint("CENTER")
	Skin(card, 0.94, GOLD, true)
	local t = Label(card, 16, GOLD, true)
	t:SetPoint("TOP", 0, -24)
	t:SetText(titleText)
	local badge = Label(card, 11, AMBER)
	badge:SetPoint("TOP", t, "BOTTOM", 0, -8)
	badge:SetText(L["Coming in Phase 2"])
	local d = Label(card, 12, DIM)
	d:SetPoint("TOPLEFT", 22, -78)
	d:SetPoint("RIGHT", card, "RIGHT", -22, 0)
	d:SetJustifyH("CENTER")
	d:SetText(descText)
	f:Hide()
	return f
end

V.UI.GOLD = GOLD
V.UI.BRONZE = BRONZE
V.UI.DIM = DIM
V.UI.GREEN = GREEN
V.UI.AMBER = AMBER
V.UI.RED = RED
V.UI.WHITE = WHITE
V.UI.BLUE = { 0.32, 0.72, 1.00 }
V.UI.Skin = Skin
V.UI.Font = Font
V.UI.Label = Label
V.UI.Elevate = Elevate
V.UI.MakeButton = MakeButton
V.UI.MakeDropdown = MakeDropdown
V.UI.CreateCharacterModel = CreateCharacterModel
V.UI.ShowCopyLink = ShowCopyLink
V.UI.ShowNameDialog = ShowNameDialog


-- (1.2.144) item level badges, shared with the Character window (Objectives/CharItemLevel.lua)
function V.IL()
	local o = ns:GetModule("objectives")
	return o and o.CharItemLevel or nil
end

-- a list or card: badge just right of the icon; the texts after it move right by the room it takes.
-- baseGap is the original distance from the icon's right edge to the text.
local shifted = setmetatable({}, { __mode = "k" })
function V.ListBadge(owner, icon, text, size, id, ilvl, quality, baseGap, text2)
	local IL = V.IL()
	if not IL or not text then return end
	local lvl, q
	if id then lvl, q = IL.GearItemLevel(id, nil, ilvl, quality) end
	local room = IL.GearList(owner, icon, lvl, q, size)
	for _, fs in ipairs({ text, text2 }) do
		if fs then
			local st = shifted[fs]
			if not st then
				st = { pts = {} }
				local n = fs.GetNumPoints and fs:GetNumPoints() or nil
				if type(n) ~= "number" then n = 4 end
				for i = 1, n do
					if fs.GetPoint and fs:GetPoint(i) then st.pts[#st.pts + 1] = { fs:GetPoint(i) } end
				end
				shifted[fs] = st
			end
			fs:ClearAllPoints()
			for _, pt in ipairs(st.pts) do
				local p, rel, rp, x, y = pt[1], pt[2], pt[3], pt[4], pt[5]
				local shift = 0
				if room > 0 then shift = math.max(0, room - (baseGap or 0) + 2) end
				if type(rel) == "number" or rel == nil then
					-- SetPoint(point, x, y): relative to the parent
					x, y = rel, rp
					if p == "LEFT" or p == "TOPLEFT" or p == "BOTTOMLEFT" then x = (x or 0) + shift end
					fs:SetPoint(p, x or 0, y or 0)
				else
					if p == "LEFT" or p == "TOPLEFT" or p == "BOTTOMLEFT" then x = (x or 0) + shift end
					fs:SetPoint(p, rel, rp, x or 0, y or 0)
				end
			end
		end
	end
end

function V.Build(parent)
	local root = CreateFrame("Frame", nil, parent)
	root:SetAllPoints()

	root.activeSub = "gear"
	root.selectedSlot = "head"
	root.selectedItemID = nil

	-- Top sub-tab strip: Character Gear | Mockup Builder | Where to Farm
	-- Elevated frame level and generous 12px gap above content so heavy bronze borders never overlap sub-tab buttons.
	local subBar = CreateFrame("Frame", nil, root)
	subBar:SetPoint("TOPLEFT", 14, -10)
	subBar:SetPoint("TOPRIGHT", -14, -10)
	subBar:SetHeight(28)
	Elevate(subBar, root, 12)
	root.subBar = subBar

	local subDefs = {
		{ key = "gear",   label = L["Character Gear"] },
		{ key = "mockup", label = L["Mockup Builder"] },
		{ key = "farm",   label = L["Where to Farm"] },
	}
	root.subButtons = {}
	local subViews = {}
	root.subViews = subViews

	local content = CreateFrame("Frame", nil, root)
	content:SetPoint("TOPLEFT", 14, -50)
	content:SetPoint("BOTTOMRIGHT", -14, 14)
	root.content = content

	local gearPane = CreateFrame("Frame", nil, content)
	gearPane:SetAllPoints()
	subViews.gear = gearPane

	local function SelectSub(key)
		root.activeSub = key
		-- Lazy-build Phase 2 sub-views on first switch (or immediately if already built)
		if key == "mockup" and not subViews.mockup then
			subViews.mockup = V.BuildMockup and V.BuildMockup(content, root) or MakePhase2Card(content, L["Mockup Builder"], "")
		elseif key == "farm" and not subViews.farm then
			subViews.farm = V.BuildFarm and V.BuildFarm(content, root) or MakePhase2Card(content, L["Where to Farm"], "")
		end
		for k, f in pairs(subViews) do
			if k == key then f:Show() else f:Hide() end
		end
		for _, b in ipairs(root.subButtons) do
			local on = b.key == key
			if ns.Style and ns.Style.Select and b.vh then
				ns.Style.Select(b, on)
			else
				Skin(b, on and 0.98 or 0.85, on and GOLD or BRONZE)
			end
			b.text:SetTextColor(on and GOLD[1] or DIM[1], on and GOLD[2] or DIM[2], on and GOLD[3] or DIM[3])
		end
		if key == "gear" and root.Refresh then
			root:Refresh()
		elseif key == "mockup" and subViews.mockup and subViews.mockup.Refresh then
			subViews.mockup:Refresh()
		elseif key == "farm" and subViews.farm and subViews.farm.Refresh then
			subViews.farm:Refresh()
		end
	end
	root.SelectSub = SelectSub

	for i, sd in ipairs(subDefs) do
		local b = MakeButton(subBar, sd.label, 128, 26, function() SelectSub(sd.key) end, "button")
		b.key = sd.key
		b:SetPoint("LEFT", (i - 1) * 140, 0)
		root.subButtons[i] = b
	end

	-- (1.2.128) Tooltip Settings: jumps to Settings > Item Tooltips - BiS & Tier Sets. Right of Where to Farm.
	local tipBtn = MakeButton(subBar, L["Tooltip Settings"], 124, 26, function()
		if ns.GearTooltip and ns.GearTooltip.OpenSettings then ns.GearTooltip.OpenSettings() end
	end, "button")
	tipBtn:SetPoint("LEFT", 3 * 140 + 12, 0)
	root.tooltipSettingsBtn = tipBtn

	----------------------------------------------------------------------------
	-- Left column: Character Gear panel (3D preview + 19 gear slots + missing list)
	----------------------------------------------------------------------------
	local left = CreateFrame("Frame", nil, gearPane, "BackdropTemplate")
	left:SetPoint("TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", 0, 0)
	left:SetWidth(332)
	Skin(left, 0.92, BRONZE, true)
	root.leftPanel = left

	local charHeader = Label(left, 13, GOLD, true)
	charHeader:SetPoint("TOP", 0, -8)
	root.charHeader = charHeader

	-- 3D model backdrop + model frame
	local modelBox = CreateFrame("Frame", nil, left, "BackdropTemplate")
	modelBox:SetPoint("TOP", 0, -30)
	-- (1.2.144) narrower and shorter, so the item level numbers fit beside the slots and above the weapons
	modelBox:SetSize(166, 284)
	Skin(modelBox, 0.96, { 0.30, 0.22, 0.12 })
	local model = CreateCharacterModel(modelBox)
	if model then
		model:SetAllPoints()
	else
		local fallbackTxt = Label(modelBox, 11, DIM)
		fallbackTxt:SetPoint("CENTER")
		fallbackTxt:SetText(L["3D preview unavailable"])
	end
	root.model = model

	-- 19 gear slot buttons around the 3D model
	root.slotButtons = {}
	local SLOT_SZ = 36
	local SLOT_STEP = 39
	for _, s in ipairs(D.SLOTS) do
		local sb = CreateFrame("Button", nil, left, "BackdropTemplate")
		sb:SetSize(SLOT_SZ, SLOT_SZ)
		sb.slotKey = s.key
		sb.slotInfo = s
		Skin(sb, 0.95, BRONZE)

		if s.col == "L" then
			sb:SetPoint("TOPLEFT", left, "TOPLEFT", 10, -30 - (s.idx - 1) * SLOT_STEP)
		elseif s.col == "R" then
			sb:SetPoint("TOPRIGHT", left, "TOPRIGHT", -10, -30 - (s.idx - 1) * SLOT_STEP)
		else
			-- Bottom 3 slots centered under modelBox
			local bx = (s.idx - 2) * (SLOT_SZ + 10)
			sb:SetPoint("TOP", modelBox, "BOTTOM", bx, -24)
		end

		sb.icon = sb:CreateTexture(nil, "ARTWORK")
		sb.icon:SetPoint("TOPLEFT", 2, -2)
		sb.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		if sb.icon.SetTexCoord then sb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end

		sb.selGlow = sb:CreateTexture(nil, "OVERLAY")
		sb.selGlow:SetAllPoints()
		sb.selGlow:SetColorTexture(1, 0.84, 0.25, 0.24)
		sb.selGlow:Hide()

		sb.badge = Label(sb, 10, WHITE)
		sb.badge:SetPoint("TOPRIGHT", sb, "TOPRIGHT", 2, 2)

		sb.star = Label(sb, 11, GOLD)
		sb.star:SetPoint("TOPLEFT", sb, "TOPLEFT", -2, 3)
		sb.star:SetText("*")
		sb.star:Hide()

		-- (1.2.144) the in-slot item level is replaced by a badge beside the slot

		sb:SetScript("OnClick", function(self)
			-- (1.2.129) Shift-click links the equipped item in chat and leaves the selection alone
			local eqNow = D.GetEquipped(self.slotKey)
			if eqNow and eqNow.id and D.HandleItemModifiedClick(eqNow.id, eqNow.link) then return end
			root.selectedSlot = self.slotKey
			root.selectedItemID = nil
			root:Refresh()
		end)
		sb:SetScript("OnEnter", function(self)
			if not GameTooltip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local slotId = D.SlotInfo(self.slotKey)
			if slotId and GameTooltip.SetInventoryItem then
				local has = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", slotId)
				if not has then GameTooltip:AddLine(s.label, 1, 0.82, 0) end
			else
				GameTooltip:AddLine(s.label, 1, 0.82, 0)
			end
			GameTooltip:Show()
		end)
		sb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

		root.slotButtons[s.key] = sb
	end

	-- Missing-items list at bottom of left column (1.2.127: scrollable, shows every missing item).
	-- Heading: "BiS Items Still Missing" on BiS brackets, "Set Items Still Missing" on Tier 0 / Tier 0.5.
	local missTitle = Label(left, 11, GOLD, true)
	missTitle:SetPoint("TOPLEFT", left, "TOPLEFT", 10, -384)
	missTitle:SetText(L["BiS Items Still Missing"])
	root.missTitle = missTitle

	local missScroll = CreateFrame("ScrollFrame", nil, left)
	missScroll:SetPoint("TOPLEFT", left, "TOPLEFT", 10, -402)
	missScroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -10, 10)
	missScroll:EnableMouseWheel(true)
	local missChild = CreateFrame("Frame", nil, missScroll)
	missChild:SetSize(300, 20)
	missScroll:SetScrollChild(missChild)
	missScroll:SetScript("OnMouseWheel", function(self, delta)
		local cur = self:GetVerticalScroll() or 0
		local maxS = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.max(0, math.min(maxS, cur - delta * 21)))
		if root.UpdateMissBar then root.UpdateMissBar() end
	end)
	missScroll:SetScript("OnSizeChanged", function(self, w)
		if w and w > 0 then missChild:SetWidth(w) end
	end)
	root.missScroll = missScroll
	root.missChild = missChild

	-- Thin scroll position bar on the right edge (shown only when the list overflows)
	local missBar = CreateFrame("Frame", nil, left)
	missBar:SetPoint("TOPRIGHT", missScroll, "TOPRIGHT", 4, 0)
	missBar:SetPoint("BOTTOMRIGHT", missScroll, "BOTTOMRIGHT", 4, 0)
	missBar:SetWidth(3)
	local missBarBg = missBar:CreateTexture(nil, "BACKGROUND")
	missBarBg:SetAllPoints()
	missBarBg:SetColorTexture(1, 0.82, 0.3, 0.10)
	missBar.thumb = missBar:CreateTexture(nil, "ARTWORK")
	missBar.thumb:SetColorTexture(1, 0.82, 0.3, 0.55)
	missBar.thumb:SetPoint("TOPLEFT", 0, 0)
	missBar.thumb:SetPoint("TOPRIGHT", 0, 0)
	missBar.thumb:SetHeight(20)
	missBar:Hide()
	root.missBar = missBar

	root.missRows = {}
	local MISS_ROW_H, MISS_ROW_STEP = 20, 21
	local function GetMissRow(i)
		local row = root.missRows[i]
		if row then return row end
		row = CreateFrame("Button", nil, missChild)
		row:SetHeight(MISS_ROW_H)
		row:SetPoint("TOPLEFT", missChild, "TOPLEFT", 0, -(i - 1) * MISS_ROW_STEP)
		row:SetPoint("RIGHT", missChild, "RIGHT", -6, 0)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(16, 16)
		row.icon:SetPoint("LEFT", 0, 0)
		row.name = Label(row, 11, WHITE)
		row.name:SetPoint("LEFT", row.icon, "RIGHT", 5, 0)
		row.name:SetWidth(156)
		row.name:SetJustifyH("LEFT")
		if row.name.SetWordWrap then row.name:SetWordWrap(false) end
		row.zone = Label(row, 10, DIM)
		row.zone:SetPoint("LEFT", row.name, "RIGHT", 4, 0)
		row.zone:SetPoint("RIGHT", row, "RIGHT", 0, 0)
		row.zone:SetJustifyH("RIGHT")
		if row.zone.SetWordWrap then row.zone:SetWordWrap(false) end
		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.82, 0.3, 0.12)
		row:Hide()
		root.missRows[i] = row
		return row
	end
	root.GetMissRow = GetMissRow

	----------------------------------------------------------------------------
	-- Right column: Selectors, Progress Strip, Slot BiS Table & Where to Find/Farm
	----------------------------------------------------------------------------
	local right = CreateFrame("Frame", nil, gearPane)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0)
	right:SetPoint("BOTTOMRIGHT", 0, 0)
	root.rightPanel = right

	-- Selector row
	local selRow = CreateFrame("Frame", nil, right)
	selRow:SetPoint("TOPLEFT", 0, 0)
	selRow:SetPoint("TOPRIGHT", 0, 0)
	selRow:SetHeight(44)

	local clsLbl = Label(selRow, 10, DIM)
	clsLbl:SetPoint("TOPLEFT", 0, 0)
	clsLbl:SetText(L["CLASS"])
	root.classDD = MakeDropdown(selRow, 116, 24, function()
		local curCls = ns.Gear.GetSelection()
		local out = {}
		for _, c in ipairs(D.GetClasses()) do
			out[#out + 1] = { key = c.key, label = c.label, selected = c.key == curCls }
		end
		return out
	end, function(clsKey)
		ns.Gear.SetSelection(clsKey, nil, nil)
		root.selectedItemID = nil
		root:Refresh()
	end)
	root.classDD:SetPoint("TOPLEFT", 0, -15)

	local specLbl = Label(selRow, 10, DIM)
	specLbl:SetPoint("TOPLEFT", 126, 0)
	specLbl:SetText(L["SPEC"])
	root.specDD = MakeDropdown(selRow, 146, 24, function()
		local curCls, curSpec = ns.Gear.GetSelection()
		local out = {}
		for _, s in ipairs(D.GetSpecsForClass(curCls)) do
			out[#out + 1] = { key = s.key, label = s.label, selected = s.key == curSpec }
		end
		return out
	end, function(specKey)
		local curCls, _, curBr = ns.Gear.GetSelection()
		ns.Gear.SetSelection(curCls, specKey, curBr)
		root.selectedItemID = nil
		root:Refresh()
	end)
	root.specDD:SetPoint("TOPLEFT", 126, -15)

	local brLbl = Label(selRow, 10, DIM)
	brLbl:SetPoint("TOPLEFT", 282, 0)
	brLbl:SetText(L["BIS LIST"])
	root.bracketDD = MakeDropdown(selRow, 184, 24, function()
		local curCls, curSpec, curBr = ns.Gear.GetSelection()
		local out = {}
		for _, b in ipairs(D.GetBracketsForSpec(curCls, curSpec)) do
			out[#out + 1] = { key = b.key, label = b.label, selected = b.key == curBr }
		end
		return out
	end, function(brKey)
		local curCls, curSpec = ns.Gear.GetSelection()
		ns.Gear.SetSelection(curCls, curSpec, brKey)
		root.selectedItemID = nil
		root:Refresh()
	end)
	root.bracketDD:SetPoint("TOPLEFT", 282, -15)

	-- Progress strip
	local prog = CreateFrame("Frame", nil, right, "BackdropTemplate")
	prog:SetPoint("TOPLEFT", 0, -50)
	prog:SetPoint("TOPRIGHT", 0, -50)
	prog:SetHeight(44)
	Skin(prog, 0.90, BRONZE)

	root.progText = Label(prog, 12, GOLD)
	root.progText:SetPoint("LEFT", 10, 6)
	root.progBarBg = CreateFrame("Frame", nil, prog, "BackdropTemplate")
	root.progBarBg:SetPoint("LEFT", 10, -10)
	root.progBarBg:SetPoint("RIGHT", -190, -10)
	root.progBarBg:SetHeight(8)
	Skin(root.progBarBg, 0.98, BRONZE)
	root.progFill = root.progBarBg:CreateTexture(nil, "ARTWORK")
	root.progFill:SetPoint("TOPLEFT", 1, -1)
	root.progFill:SetPoint("BOTTOMLEFT", 1, 1)
	root.progFill:SetWidth(1)
	root.progFill:SetColorTexture(0.92, 0.72, 0.24, 0.95)

	root.favCountText = Label(prog, 11, GOLD)
	root.favCountText:SetPoint("RIGHT", -96, 0)
	root.missCountText = Label(prog, 11, RED)
	root.missCountText:SetPoint("RIGHT", -10, 0)

	-- Lower split container: Left = Selected Slot BiS Table, Right = Where to Find / Farm + Equipped card
	local lower = CreateFrame("Frame", nil, right)
	lower:SetPoint("TOPLEFT", 0, -102)
	lower:SetPoint("BOTTOMRIGHT", 0, 0)

	local slotCard = CreateFrame("Frame", nil, lower, "BackdropTemplate")
	slotCard:SetPoint("TOPLEFT", 0, 0)
	slotCard:SetPoint("BOTTOMLEFT", 0, 0)
	Skin(slotCard, 0.90, BRONZE, true)
	root.slotCard = slotCard

	root.slotTitle = Label(slotCard, 14, GOLD, true)
	root.slotTitle:SetPoint("TOPLEFT", 12, -10)
	root.slotSub = Label(slotCard, 10, DIM)
	root.slotSub:SetPoint("TOPLEFT", 12, -28)

	local hdr = CreateFrame("Frame", nil, slotCard)
	hdr:SetPoint("TOPLEFT", 10, -44)
	hdr:SetPoint("TOPRIGHT", -10, -44)
	hdr:SetHeight(18)
	local hRank = Label(hdr, 10, GOLD) hRank:SetPoint("LEFT", 2, 0) hRank:SetText(L["RANK"])
	local hItem = Label(hdr, 10, GOLD) hItem:SetPoint("LEFT", 58, 0) hItem:SetText(L["ITEM"])
	local hSrc  = Label(hdr, 10, GOLD) hSrc:SetPoint("LEFT", 206, 0) hSrc:SetText(L["SOURCE"])
	local hFav  = Label(hdr, 10, GOLD) hFav:SetPoint("RIGHT", -4, 0) hFav:SetText(L["FAV"])

	root.bisRows = {}
	for i = 1, 10 do
		local row = CreateFrame("Button", nil, slotCard)
		row:SetHeight(28)
		row:SetPoint("TOPLEFT", 10, -64 - (i - 1) * 30)
		row:SetPoint("TOPRIGHT", -10, -64 - (i - 1) * 30)
		row.bg = row:CreateTexture(nil, "BACKGROUND")
		row.bg:SetAllPoints()
		row.bg:SetColorTexture(1, 0.85, 0.4, 0.04)
		row.sel = row:CreateTexture(nil, "BORDER")
		row.sel:SetAllPoints()
		row.sel:SetColorTexture(0.95, 0.72, 0.25, 0.16)
		row.sel:Hide()
		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.85, 0.45, 0.10)

		row.rank = Label(row, 10, AMBER)
		row.rank:SetPoint("LEFT", 2, 0)
		row.rank:SetWidth(52)
		row.rank:SetJustifyH("LEFT")

		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(22, 22)
		row.icon:SetPoint("LEFT", 56, 0)

		row.name = Label(row, 11, WHITE)
		row.name:SetPoint("LEFT", 82, 0)
		row.name:SetWidth(120)
		row.name:SetJustifyH("LEFT")
		if row.name.SetWordWrap then row.name:SetWordWrap(false) end

		row.src = Label(row, 10, DIM)
		row.src:SetPoint("LEFT", 206, 0)
		row.src:SetPoint("RIGHT", -28, 0)
		row.src:SetJustifyH("LEFT")
		if row.src.SetWordWrap then row.src:SetWordWrap(false) end

		row.favBtn = CreateFrame("Button", nil, row)
		row.favBtn:SetSize(22, 22)
		row.favBtn:SetPoint("RIGHT", -2, 0)
		row.favTxt = Label(row.favBtn, 14, GOLD)
		row.favTxt:SetPoint("CENTER")

		row:Hide()
		root.bisRows[i] = row
	end

	root.emptySlotNote = Label(slotCard, 11, DIM)
	root.emptySlotNote:SetPoint("CENTER", 0, 0)
	root.emptySlotNote:SetText(L["No Wowhead Forever BiS entries for this slot in this bracket."])
	root.emptySlotNote:Hide()

	-- Right side of lower split: Where to Find / Farm card + Equipped card
	local detailCol = CreateFrame("Frame", nil, lower)
	detailCol:SetPoint("TOPRIGHT", 0, 0)
	detailCol:SetPoint("BOTTOMRIGHT", 0, 0)
	root.detailCol = detailCol

	local farmCard = CreateFrame("Frame", nil, detailCol, "BackdropTemplate")
	farmCard:SetPoint("TOPLEFT", 0, 0)
	farmCard:SetPoint("TOPRIGHT", 0, 0)
	farmCard:SetPoint("BOTTOM", detailCol, "BOTTOM", 0, 136)
	Skin(farmCard, 0.90, BRONZE, true)
	root.farmCard = farmCard

	local farmHdr = Label(farmCard, 13, GOLD, true)
	farmHdr:SetPoint("TOPLEFT", 14, -12)
	farmHdr:SetText(L["Where to Find / Farm"])

	root.detIcon = farmCard:CreateTexture(nil, "ARTWORK")
	root.detIcon:SetSize(36, 36)
	root.detIcon:SetPoint("TOPLEFT", 14, -34)
	root.detName = Label(farmCard, 12, WHITE)
	root.detName:SetPoint("TOPLEFT", 58, -34)
	root.detName:SetPoint("RIGHT", -14, 0)
	root.detName:SetJustifyH("LEFT")
	if root.detName.SetWordWrap then root.detName:SetWordWrap(true) end
	if root.detName.SetMaxLines then root.detName:SetMaxLines(2) end
	root.detMeta = Label(farmCard, 10, DIM)
	root.detMeta:SetPoint("TOPLEFT", 58, -56)
	root.detMeta:SetPoint("RIGHT", -14, 0)
	root.detMeta:SetJustifyH("LEFT")

	root.detLines = {}
	local fieldKeys = { L["Category"], L["Boss / NPC"], L["Zone"], L["Drop Chance"], L["Source"] }
	for i, fk in ipairs(fieldKeys) do
		local kfs = Label(farmCard, 10, GOLD)
		kfs:SetPoint("TOPLEFT", 14, -78 - (i - 1) * 19)
		kfs:SetWidth(74)
		kfs:SetJustifyH("LEFT")
		kfs:SetText(fk)
		local vfs = Label(farmCard, 10, WHITE)
		vfs:SetPoint("TOPLEFT", 90, -78 - (i - 1) * 19)
		vfs:SetPoint("RIGHT", -14, 0)
		vfs:SetJustifyH("LEFT")
		if vfs.SetWordWrap then vfs:SetWordWrap(i == 5) end
		if vfs.SetMaxLines then vfs:SetMaxLines(i == 5 and 2 or 1) end
		root.detLines[i] = vfs
	end

	-- Two clean rows of action buttons with 14px inset so bronze frame borders never overlap them
	root.detTryBtn = MakeButton(farmCard, L["Try on in Mockup"], 136, 24, function()
		if not root.selectedItemID then return end
		ns.Gear.SetMockupSlot(root.selectedSlot, root.selectedItemID)
		if root.SelectSub then root.SelectSub("mockup") end
	end)
	root.detTryBtn:SetPoint("BOTTOMLEFT", 14, 42)

	root.detFavBtn = MakeButton(farmCard, L["Favorite"], 98, 24, function()
		if not root.selectedItemID then return end
		ns.Gear.ToggleFavorite(root.selectedItemID, root.selectedSlot, root.selectedEntry)
		root:Refresh()
	end)
	root.detFavBtn:SetPoint("BOTTOMLEFT", 14, 14)

	root.detLinkBtn = MakeButton(farmCard, L["Wowhead Link"], 108, 24, function()
		if not root.selectedItemID then return end
		local m = D.GetItemMeta(root.selectedItemID)
		ShowCopyLink(root.selectedItemID, m.name)
	end)
	root.detLinkBtn:SetPoint("LEFT", root.detFavBtn, "RIGHT", 8, 0)

	-- Equipped in <Slot> mini-card (1.2.126: taller with generous padding & non-overlapping legend)
	local eqCard = CreateFrame("Frame", nil, detailCol, "BackdropTemplate")
	eqCard:SetPoint("BOTTOMLEFT", 0, 0)
	eqCard:SetPoint("BOTTOMRIGHT", 0, 0)
	eqCard:SetHeight(124)
	Skin(eqCard, 0.90, BRONZE, true)
	root.eqCard = eqCard

	root.eqHdr = Label(eqCard, 12, GOLD, true)
	root.eqHdr:SetPoint("TOPLEFT", 14, -12)
	root.eqHdr:SetPoint("RIGHT", -14, 0)
	root.eqHdr:SetJustifyH("LEFT")

	root.eqIcon = eqCard:CreateTexture(nil, "ARTWORK")
	root.eqIcon:SetSize(30, 30)
	root.eqIcon:SetPoint("TOPLEFT", 14, -34)

	root.eqName = Label(eqCard, 11, WHITE)
	root.eqName:SetPoint("TOPLEFT", 52, -34)
	root.eqName:SetPoint("RIGHT", -14, 0)
	root.eqName:SetJustifyH("LEFT")
	if root.eqName.SetWordWrap then root.eqName:SetWordWrap(true) end
	if root.eqName.SetMaxLines then root.eqName:SetMaxLines(2) end

	root.eqStatus = Label(eqCard, 10, DIM)
	root.eqStatus:SetPoint("TOPLEFT", 52, -62)
	root.eqStatus:SetPoint("RIGHT", -14, 0)
	root.eqStatus:SetJustifyH("LEFT")

	local legend = Label(eqCard, 9, DIM)
	legend:SetPoint("BOTTOMLEFT", 14, 12)
	legend:SetPoint("BOTTOMRIGHT", -14, 12)
	legend:SetJustifyH("LEFT")
	if legend.SetWordWrap then legend:SetWordWrap(true) end
	if legend.SetMaxLines then legend:SetMaxLines(2) end
	legend:SetText(L["|cff55e655[OK]|r BiS   |cffffd166[^]|r Upgrade   |cffff6b52[X]|r Missing   |cffffd24a[*]|r Favorite"])
	root.eqLegend = legend

	-- Responsive split layout when window resizes
	local function LayoutSplit()
		local w = lower.GetWidth and lower:GetWidth() or 600
		if w <= 0 then w = 600 end
		local detW = math.max(248, math.min(300, math.floor(w * 0.43)))
		local slotW = math.max(200, w - detW - 10)
		slotCard:SetWidth(slotW)
		detailCol:SetWidth(detW)
	end
	lower:SetScript("OnSizeChanged", LayoutSplit)
	LayoutSplit()

	----------------------------------------------------------------------------
	-- Refresh logic
	----------------------------------------------------------------------------
	function root:Refresh()
		local cls, spec, bracket = ns.Gear.GetSelection()
		local favs = ns.Gear.GetFavorites()
		local eqMap = D.GetAllEquipped()

		-- Header
		local pname = rawget(_G, "UnitName") and UnitName("player") or L["Character"]
		local plvl = rawget(_G, "UnitLevel") and UnitLevel("player") or 60
		local pcls = rawget(_G, "UnitClass") and UnitClass("player") or (ns.GearBiS and ns.GearBiS.CLASS_LABELS[cls]) or cls
		charHeader:SetText(string.format("%s · %s %d %s", tostring(pname), L["Level"], tonumber(plvl) or 60, tostring(pcls)))

		if model and model.SetUnit then pcall(model.SetUnit, model, "player") end

		-- Dropdown labels
		local clsLabel = (ns.GearBiS and ns.GearBiS.CLASS_LABELS and ns.GearBiS.CLASS_LABELS[cls]) or cls
		local specLabel = (ns.GearBiS and ns.GearBiS.SPECS and ns.GearBiS.SPECS[cls] and ns.GearBiS.SPECS[cls][spec] and ns.GearBiS.SPECS[cls][spec].label) or tostring(spec)
		local brLabel = (ns.GearBiS and ns.GearBiS.BRACKET_LABELS and ns.GearBiS.BRACKET_LABELS[bracket]) or tostring(bracket)
		root.classDD.text:SetText(clsLabel)
		root.specDD.text:SetText(specLabel)
		root.bracketDD.text:SetText(brLabel)

		-- Update 19 gear slots
		for _, s in ipairs(D.SLOTS) do
			local sb = root.slotButtons[s.key]
			local st = D.ComputeSlotStatus(cls, spec, bracket, s.key, favs, eqMap)
			local eq = st.equipped
			if eq and eq.id then
				sb.icon:SetTexture(eq.icon or eq.emptyTex or "Interface\\Icons\\INV_Misc_QuestionMark")
				local qc = D.QualityColor(eq.quality)
				if sb.SetBackdropBorderColor then sb:SetBackdropBorderColor(qc[1], qc[2], qc[3], 1) end
			else
				sb.icon:SetTexture((eq and eq.emptyTex) or "Interface\\Buttons\\UI-Quickslot2")
				if sb.SetBackdropBorderColor then sb:SetBackdropBorderColor(0.35, 0.28, 0.18, 0.9) end
			end
			if st.status == "bis_equipped" then
				sb.badge:SetText("OK")
				sb.badge:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
			elseif st.status == "upgrade_available" then
				sb.badge:SetText("^")
				sb.badge:SetTextColor(AMBER[1], AMBER[2], AMBER[3])
			elseif st.status == "missing" then
				sb.badge:SetText("X")
				sb.badge:SetTextColor(RED[1], RED[2], RED[3])
			else
				sb.badge:SetText("")
			end
			if st.hasFavorite then sb.star:Show() else sb.star:Hide() end
			if root.selectedSlot == s.key then sb.selGlow:Show() else sb.selGlow:Hide() end
		end

		-- (1.2.144) item level badges beside the slots, and the average under the model
		do
			local IL = V.IL()
			if IL then
				for _, s in ipairs(D.SLOTS) do
					local sb = root.slotButtons[s.key]
					local eq = eqMap[s.key]
					local side = s.col == "L" and "left" or (s.col == "R" and "right" or "bottom")
					local skip = s.key == "shirt" or s.key == "tabard"
					local lvl, q
					if eq and eq.id then lvl, q = IL.GearItemLevel(eq.id, eq.link, eq.ilvl, eq.quality) end
					IL.GearSlot(sb, side, lvl, q, SLOT_SZ, skip)
				end
				IL.GearAverage(modelBox, "BOTTOM", modelBox, "BOTTOM", 0, 4)
			end
		end

		-- Progress strip + Missing list
		local progData = D.ComputeProgress(cls, spec, bracket, favs, eqMap)
		local isSet = D.IsSetBracket and D.IsSetBracket(bracket)
		if isSet then
			root.progText:SetText(string.format(L["%d / %d set pieces equipped"], progData.equippedBiS, progData.totalSlots))
			root.missTitle:SetText(L["Set Items Still Missing"])
		else
			root.progText:SetText(string.format(L["%d / %d BiS items equipped"], progData.equippedBiS, progData.totalSlots))
			root.missTitle:SetText(L["BiS Items Still Missing"])
		end
		local barW = (root.progBarBg.GetWidth and root.progBarBg:GetWidth()) or 180
		local pct = progData.totalSlots > 0 and (progData.equippedBiS / progData.totalSlots) or 0
		root.progFill:SetWidth(math.max(1, math.floor((barW - 2) * pct)))
		root.favCountText:SetText(string.format(L["Favorites: %d"], progData.favoriteCount))
		root.missCountText:SetText(string.format(L["Missing: %d"], progData.missingCount))

		local missN = #progData.missingList
		-- (rows past the end are hidden below)
		for i = 1, math.max(missN, #root.missRows) do
			local m = progData.missingList[i]
			local row = m and root.GetMissRow(i) or root.missRows[i]
			if row and m then
				local qc = D.QualityColor(m.meta.quality)
				row.icon:SetTexture(m.meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				row.name:SetText(m.meta.name .. (m.isFavorite and " *" or ""))
				V.ListBadge(row, row.icon, row.name, 16, m.entry.id, m.meta.ilvl, m.meta.quality, 5)
				row.name:SetTextColor(qc[1], qc[2], qc[3])
				row.zone:SetText(m.entry.z or m.entry.s or m.slotLabel)
				row:SetScript("OnClick", function()
					-- (1.2.129) Shift-click links the item in chat instead of jumping to its slot
					if D.HandleItemModifiedClick(m.entry.id) then return end
					if m.slotKey then root.selectedSlot = m.slotKey end
					root.selectedItemID = m.entry.id
					root:Refresh()
				end)
				row:SetScript("OnEnter", function(self)
					if not GameTooltip then return end
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					if GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(m.entry.id)) end
					GameTooltip:Show()
				end)
				row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
				row:Show()
			elseif row then
				row:Hide()
			end
		end
		root.missShown = missN
		local childH = math.max(MISS_ROW_H, missN * MISS_ROW_STEP - (MISS_ROW_STEP - MISS_ROW_H))
		root.missChild:SetHeight(childH)
		root.UpdateMissBar = function()
			local vh = (root.missScroll.GetHeight and root.missScroll:GetHeight()) or 0
			local ch = root.missChild:GetHeight() or 0
			if vh > 0 and ch > vh + 1 then
				local thumbH = math.max(14, math.floor(vh * vh / ch))
				root.missBar.thumb:SetHeight(thumbH)
				local range = ch - vh
				local cur = root.missScroll:GetVerticalScroll() or 0
				local off = -math.floor((vh - thumbH) * math.min(1, math.max(0, cur) / range))
				root.missBar.thumb:ClearAllPoints()
				root.missBar.thumb:SetPoint("TOPLEFT", 0, off)
				root.missBar.thumb:SetPoint("TOPRIGHT", 0, off)
				root.missBar:Show()
			else
				root.missBar:Hide()
			end
		end
		if root.missBracket ~= bracket or root.missPrevN ~= missN then
			root.missScroll:SetVerticalScroll(0)
			root.missBracket, root.missPrevN = bracket, missN
		end
		root.UpdateMissBar()

		-- Selected slot BiS table
		local sinfo = D.SLOT_BY_KEY[root.selectedSlot] or D.SLOTS[1]
		root.slotTitle:SetText(sinfo.label .. " " .. L["slot"])
		root.slotSub:SetText(string.format("%s %s · %s", clsLabel, specLabel, brLabel))
		local entries = D.GetSlotEntries(cls, spec, bracket, sinfo.key)

		if #entries == 0 then
			root.emptySlotNote:SetText(isSet and L["Not part of this set (sets cover Head, Shoulders, Chest, Wrist, Hands, Waist, Legs and Feet)."]
				or L["No Wowhead Forever BiS entries for this slot in this bracket."])
			root.emptySlotNote:Show()
		else
			root.emptySlotNote:Hide()
		end

		-- Default selected item to first entry in slot if not in current list
		local selEntry
		for _, e in ipairs(entries) do
			if e.id == root.selectedItemID then selEntry = e break end
		end
		if not selEntry and entries[1] then
			selEntry = entries[1]
			root.selectedItemID = selEntry.id
		end
		root.selectedEntry = selEntry

		for i = 1, #root.bisRows do
			local row = root.bisRows[i]
			local e = entries[i]
			if e then
				D.RequestItem(e.id)
				local meta = D.GetItemMeta(e.id)
				local qc = D.QualityColor(meta.quality)
				row.rank:SetText(e.r or "Option")
				row.icon:SetTexture(meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				row.name:SetText(meta.name)
				row.name:SetTextColor(qc[1], qc[2], qc[3])
				V.ListBadge(row, row.icon, row.name, 22, e.id, meta.ilvl, meta.quality, 82 - 56 - 22)
				row.src:SetText(e.s or e.z or "")
				local isFav = ns.Gear.IsFavorite(e.id)
				row.favTxt:SetText(isFav and "*" or "o")
				row.favTxt:SetTextColor(isFav and GOLD[1] or DIM[1], isFav and GOLD[2] or DIM[2], isFav and GOLD[3] or DIM[3])
				if selEntry and selEntry.id == e.id then row.sel:Show() else row.sel:Hide() end

				row:SetScript("OnClick", function()
					-- (1.2.129) Shift-click links the item in chat instead of selecting it
					if D.HandleItemModifiedClick(e.id) then return end
					root.selectedItemID = e.id
					root:Refresh()
				end)
				row.favBtn:SetScript("OnClick", function()
					ns.Gear.ToggleFavorite(e.id, sinfo.key, e)
					root:Refresh()
				end)
				row:SetScript("OnEnter", function(self)
					if not GameTooltip then return end
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					if GameTooltip.SetHyperlink then
						pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(e.id))
					else
						GameTooltip:AddLine(meta.name, qc[1], qc[2], qc[3])
					end
					GameTooltip:Show()
				end)
				row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
				row:Show()
			else
				row:Hide()
			end
		end

		-- Where to Find / Farm detail card
		if selEntry then
			local meta = D.GetItemMeta(selEntry.id)
			local qc = D.QualityColor(meta.quality)
			root.detIcon:SetTexture(meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			root.detName:SetText(meta.name)
			root.detName:SetTextColor(qc[1], qc[2], qc[3])
			local ilTxt = meta.ilvl and meta.ilvl > 0 and (L["Item Level"] .. " " .. tostring(meta.ilvl)) or ""
			local own = D.GetOwnership(selEntry.id, eqMap)
			local ownTxt = own == "equipped" and L["Equipped"] or (own == "owned" and L["In bags / bank"] or L["Not owned"])
			root.detMeta:SetText(ilTxt ~= "" and (ilTxt .. " · " .. ownTxt) or ownTxt)
			V.ListBadge(farmCard, root.detIcon, root.detName, 36, selEntry.id, meta.ilvl, meta.quality, 58 - 14 - 36, root.detMeta)
			root.detLines[1]:SetText(D.CAT_LABELS[selEntry.c] or selEntry.c or L["Unknown"])
			root.detLines[2]:SetText((selEntry.npc and selEntry.npc ~= "" and selEntry.npc) or meta.boss or "-")
			root.detLines[3]:SetText((selEntry.z and selEntry.z ~= "" and selEntry.z) or "-")
			root.detLines[4]:SetText((selEntry.d and selEntry.d ~= "" and selEntry.d) or meta.drop or "-")
			root.detLines[5]:SetText((selEntry.s and selEntry.s ~= "" and selEntry.s) or "-")
			root.detFavBtn.text:SetText(ns.Gear.IsFavorite(selEntry.id) and L["Favorited *"] or L["+ Favorite"])
		else
			root.detIcon:SetTexture(nil)
			V.ListBadge(farmCard, root.detIcon, root.detName, 36, nil, nil, nil, 8, root.detMeta)
			root.detName:SetText(L["Select an item"])
			root.detName:SetTextColor(DIM[1], DIM[2], DIM[3])
			root.detMeta:SetText("")
			for i = 1, 5 do root.detLines[i]:SetText("-") end
		end

		-- Equipped in <Slot> mini-card
		local eq = eqMap[sinfo.key]
		local st = D.ComputeSlotStatus(cls, spec, bracket, sinfo.key, favs, eqMap)
		root.eqHdr:SetText(L["Equipped in"] .. " " .. sinfo.label)
		if eq and eq.id then
			local qc = D.QualityColor(eq.quality)
			root.eqIcon:SetTexture(eq.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
			root.eqName:SetText(eq.name)
			V.ListBadge(eqCard, root.eqIcon, root.eqName, 30, eq.id, eq.ilvl, eq.quality, 52 - 14 - 30, root.eqStatus)
			root.eqName:SetTextColor(qc[1], qc[2], qc[3])
		else
			root.eqIcon:SetTexture((eq and eq.emptyTex) or "Interface\\Buttons\\UI-Quickslot2")
			root.eqName:SetText(L["Empty slot"])
			V.ListBadge(eqCard, root.eqIcon, root.eqName, 30, nil, nil, nil, 8, root.eqStatus)
			root.eqName:SetTextColor(DIM[1], DIM[2], DIM[3])
		end
		local stText = st.status == "bis_equipped" and (isSet and L["Status: Set piece equipped"] or L["Status: BiS equipped"])
			or st.status == "upgrade_available" and L["Status: Upgrade available"]
			or st.status == "missing" and (isSet and L["Status: Set piece not owned"] or L["Status: BiS not owned"])
			or (isSet and L["Status: Not part of this set"] or L["Status: Not tracked in this bracket"])
		root.eqStatus:SetText(stText)
	end

	-- Live updates on equipment / bag / item-cache changes while visible
	local ev = CreateFrame("Frame", nil, root)
	pcall(ev.RegisterEvent, ev, "PLAYER_EQUIPMENT_CHANGED")
	pcall(ev.RegisterEvent, ev, "BAG_UPDATE_DELAYED")
	local function RefreshActive()
		if not (root:IsShown() and root:IsVisible()) then return end
		if root.activeSub == "gear" then
			root:Refresh()
		elseif root.activeSub == "mockup" and subViews.mockup and subViews.mockup.Refresh then
			subViews.mockup:Refresh()
		elseif root.activeSub == "farm" and subViews.farm and subViews.farm.Refresh then
			subViews.farm:Refresh()
		end
	end
	ev:SetScript("OnEvent", RefreshActive)
	D.OnItemLoaded(RefreshActive)
	ns.Gear.OnChanged(RefreshActive)

	do
		local IL = V.IL()
		if IL then IL.OnGearRefresh(function()
			if root.Refresh then root:Refresh() end
			for _, v in pairs(root.subViews or {}) do if v.Refresh then v:Refresh() end end
		end) end
	end
	SelectSub("gear")
	return root
end
