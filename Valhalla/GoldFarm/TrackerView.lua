-- Gold Tracker view (1.2.139): the launcher button on the Gold Farm tab (left of the close button, only on that
-- tab) and the Gold Tracker popup (Start, Stop, Reset, elapsed timer, total collected with coin icons, breakdown,
-- recent loot). The popup is its own window on UIParent, so it stays open when Valhalla closes.

local _, ns = ...
local L = ns.L
local K = ns.GoldTracker

local TV = {}
ns.GoldTrackerView = TV

local GOLD   = { 1.00, 0.82, 0.00 }
local BRONZE = { 0.66, 0.49, 0.28 }
local DIM    = { 0.70, 0.62, 0.45 }
local LIGHT  = { 0.95, 0.90, 0.78 }
local TITLE  = { 0.90, 0.72, 0.36 }

local W, H = 330, 600
local ROWS = 6

local function Skin(f, alpha, edge)
	if f.SetBackdrop then
		f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
			insets = { left = 1, right = 1, top = 1, bottom = 1 } })
		f:SetBackdropColor(0.07, 0.06, 0.05, alpha or 0.95)
		local e = edge or BRONZE
		f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
	end
	return f
end

local function Label(parent, size, color, title)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	if ns.Look and ns.Look.Font then ns.Look:Font(fs, size) end
	if title and ns.Style and ns.Style.Title then ns.Style.Title(fs, size) end
	if color then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

local function Button(parent, text, w, h, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, h)
	b.text = Label(b, 12, GOLD)
	b.text:SetPoint("LEFT", 4, 0)
	b.text:SetPoint("RIGHT", -4, 0)
	b.text:SetJustifyH("CENTER")
	b.text:SetText(text)
	b:SetScript("OnClick", onClick)
	if ns.Style and ns.Style.Button then ns.Style.Button(b, "button", w, h) else Skin(b, 0.9, BRONZE) end
	return b
end

local function Enable(b, on)
	if on then b:Enable() else b:Disable() end
	if b.text then
		local c = on and LIGHT or { 0.45, 0.40, 0.30 }
		b.text:SetTextColor(c[1], c[2], c[3])
	end
	b:SetAlpha(on and 1 or 0.45)
end

-- coin icons, the 1.2.138 helper (C.MoneyCoins) with a chosen icon size
local function Coins(c, size)
	local C = ns.GoldFarm
	local s = C and C.MoneyCoins and C.MoneyCoins(c or 0) or tostring(c or 0)
	if size and size ~= 11 then s = s:gsub("(UI%-%a+Icon:)11:11", "%1" .. size .. ":" .. size) end
	return s
end
TV.Coins = Coins

local function Clock(sec)
	sec = math.max(0, math.floor(sec or 0))
	return ("%02d:%02d:%02d"):format(math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60)
end
TV.Clock = Clock

local function Tip(self, title, text)
	if not GameTooltip then return end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText(title, 1, 0.82, 0)
	if text then GameTooltip:AddLine(text, 0.95, 0.90, 0.78, true) end
	GameTooltip:Show()
end

--------------------------------------------------------------------------------
-- Launcher
--------------------------------------------------------------------------------

local function Tabs()
	local inv = ns:GetModule("invest")
	return inv and inv.I and inv.I.Tabs
end

local function IsFrame(f)
	return type(f) == "table"
end

local function Field(f, key)
	if not IsFrame(f) then return nil end
	local v = f[key]
	if type(v) == "table" then return v end
	return nil
end

local function Level(f)
	if not f or not f.GetFrameLevel then return 0 end
	local v = f:GetFrameLevel()
	return type(v) == "number" and v or 0
end

local function LauncherHost()
	local T = Tabs()
	local host = T and T.Host and T.Host()
	if not IsFrame(host) then host = _G.ValhallaViews end
	return IsFrame(host) and host or nil
end

local launcherLog = {}
local function LogLauncher(mode, detail)
	if TV.launcherMode == mode and TV.launcherDetail == detail then return end
	TV.launcherMode, TV.launcherDetail = mode, detail
	local c = ns.GoldFarm and ns.GoldFarm.DB and ns.GoldFarm.DB()
	local log = launcherLog
	if type(c) == "table" then
		if type(c.trackerLauncher) ~= "table" then c.trackerLauncher = {} end
		log = c.trackerLauncher
	end
	log[#log + 1] = { at = K.Now and K.Now() or nil, mode = mode, detail = detail }
	while #log > 10 do table.remove(log, 1) end
end

function TV.LauncherShouldShow()
	local T = Tabs()
	if not T or not T.Current then return false end
	local map = _G.WorldMapFrame
	if not (map and map:IsShown()) then return false end
	if T.Current() ~= "goldfarm" then return false end
	local host = LauncherHost()
	if host and not host:IsShown() then return false end
	return true
end

-- 1.2.140: Blizzard draws the map's border (BorderFrame.NineSlice) at frame level 500 and its close and
-- minimize buttons at 510. ValhallaViews starts at 9920. 1.2.139 put the launcher at BorderFrame + 10,
-- underneath the border, so it was never seen.
local function PlaceLauncher(b)
	local map = _G.WorldMapFrame
	local T = Tabs()
	local host = LauncherHost()
	local parent = host or map
	if not parent then return end
	if b.GetParent and b.SetParent and b:GetParent() ~= parent then b:SetParent(parent) end

	local border = Field(map, "BorderFrame")
	local close = Field(border, "CloseButton")
	local closeName = "WorldMapFrame.BorderFrame.CloseButton"
	if not close then
		close = Field(map, "CloseButton")
		closeName = "WorldMapFrame.CloseButton"
	end

	local target, mode, detail, point, relPoint, x, y
	if close and (not close.IsShown or close:IsShown() ~= false) then
		target = close
		mode = "close"
		detail = closeName
		local mm = Field(border, "MaximizeMinimizeFrame")
		if mm and mm.IsShown and mm:IsShown() == true then
			target = mm
			detail = detail .. "; left of WorldMapFrame.BorderFrame.MaximizeMinimizeFrame"
		end
		point, relPoint, x, y = "RIGHT", "LEFT", -3, 0
	else
		local V = ns.GoldFarmView
		local content = IsFrame(V and V.root) and V.root or nil
		mode = "fallback"
		detail = "Valhalla's close button (WorldMapFrame.BorderFrame.CloseButton) is missing or hidden; launcher placed at the top right of the Gold Farm content"
		point, relPoint, x, y = "TOPRIGHT", "TOPRIGHT", -4, -4
		if content then
			target = content
			detail = detail .. " (GoldFarmView.root)"
		elseif host then
			target = host
			detail = detail .. " (ValhallaViews)"
		else
			target = map
			detail = detail .. " (WorldMapFrame)"
		end
	end

	if b.anchorTarget ~= target or b.anchorMode ~= mode or (b.GetNumPoints and b:GetNumPoints() == 0) then
		b:ClearAllPoints()
		b:SetPoint(point, target, relPoint, x, y)
		b.anchorTarget, b.anchorMode = target, mode
	end
	LogLauncher(mode, detail)

	local strata = "HIGH"
	if host and host.GetFrameStrata and host:GetFrameStrata() then strata = host:GetFrameStrata() end
	if not b.GetFrameStrata or b:GetFrameStrata() ~= strata then
		if b.SetFrameStrata then b:SetFrameStrata(strata) end
	end
	local want = ((T and tonumber(T.LEVEL)) or 9920) + 60
	for _, f in ipairs({ host or false, close or false, parent or false, Field(border, "NineSlice") or false,
		Field(border, "TitleContainer") or false, Field(border, "MaximizeMinimizeFrame") or false }) do
		if f and Level(f) + 1 > want then want = Level(f) + 1 end
	end
	if want > 9999 then want = 9999 end
	if Level(b) ~= want then b:SetFrameLevel(want) end
end

function TV.UpdateLauncher()
	if not TV.launcher then
		if not TV.initialized then return end
		TV.BuildLauncher()
	end
	local b = TV.launcher
	if not b then return end
	local show = TV.LauncherShouldShow()
	if show or not b.anchorTarget then PlaceLauncher(b) end
	if b:IsShown() ~= show then b:SetShown(show) end
end

function TV.LauncherDiag()
	if TV.initialized then TV.UpdateLauncher() end
	local b = TV.launcher
	local c = ns.GoldFarm and ns.GoldFarm.DB and ns.GoldFarm.DB()
	local d = {
		exists = b ~= nil,
		mode = TV.launcherMode or "not created",
		detail = TV.launcherDetail,
		log = (type(c) == "table" and c.trackerLauncher) or launcherLog,
		shouldShow = TV.LauncherShouldShow() and true or false,
	}
	local T = Tabs()
	d.tab = T and T.Current and T.Current() or nil
	if b then
		d.shown = b:IsShown() and true or false
		d.visible = b.IsVisible and b:IsVisible() and true or false
		d.strata = b.GetFrameStrata and b:GetFrameStrata() or nil
		d.level = Level(b)
		local p = b.GetParent and b:GetParent()
		d.parent = p and p.GetName and p:GetName() or (p and "unnamed frame") or nil
	end
	return d
end

function TV.BuildLauncher()
	if TV.launcher then return TV.launcher end
	local map = _G.WorldMapFrame
	local parent = LauncherHost() or map
	if not parent then
		LogLauncher("waiting", "WorldMapFrame and ValhallaViews are not available yet; will retry")
		return nil
	end
	local b = CreateFrame("Button", "ValhallaGoldTrackerButton", parent)
	b:SetSize(22, 22)
	if b.EnableMouse then b:EnableMouse(true) end
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetPoint("CENTER")
	icon:SetSize(18, 18)
	icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
	if icon.SetTexCoord then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
	b.icon = icon
	-- the same ring and alignment as Valhalla's minimap button (Map/Launcher.lua): its 53 px border
	-- surrounds a 17 px icon whose centre is 15.5 px right and 14.5 px below the border's top left
	local ring = b:CreateTexture(nil, "OVERLAY")
	local scale = 18 / 17
	ring:SetSize(53 * scale, 53 * scale)
	ring:SetPoint("TOPLEFT", icon, "CENTER", -15.5 * scale, 14.5 * scale)
	ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b.ring = ring
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(icon)
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")
	b:SetScript("OnClick", function() TV.Toggle() end)
	b:SetScript("OnEnter", function(self) Tip(self, L["Gold Tracker"], L["Click to open or hide the gold tracker. Shown only on the Gold Farm tab."]) end)
	b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	b:Hide()
	TV.launcher = b
	PlaceLauncher(b)
	return b
end

local function StartWatch()
	if TV.watch then return end
	local watch = CreateFrame("Frame")
	watch:SetScript("OnUpdate", function(self, elapsed)
		self.t = (self.t or 0) + (elapsed or 0)
		if self.t < 0.2 then return end
		self.t = 0
		TV.UpdateLauncher()
	end)
	TV.watch = watch
end

--------------------------------------------------------------------------------
-- Popup (1.2.141: restyled to the approved mockup, plus the mini view)
--------------------------------------------------------------------------------

-- 1.2.142: the whole popup is anchored by its top-left corner, so resizing or switching views keeps that corner.
-- Only this outer frame is placed on the screen; everything inside it is anchored within it.
local function SavePos(f)
	local t = K.DB()
	local left, top = f:GetLeft(), f:GetTop()
	if type(left) == "number" and type(top) == "number" then
		local point, _, rel, x, y = f:GetPoint(1)
		if point ~= "TOPLEFT" or rel ~= "BOTTOMLEFT" or x ~= left or y ~= top then
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
		end
		t.pos = { "TOPLEFT", "BOTTOMLEFT", left, top }
		return
	end
	local point, _, rel, x, y = f:GetPoint(1)
	if point then t.pos = { point, rel, x, y } end
end

local FULL_W, MINI_W = 340, 470
local ROWS = 6
local ROW_H = 36
local PAD = 14

local COIN_TEX = {
	gold = "Interface\\MoneyFrame\\UI-GoldIcon",
	silver = "Interface\\MoneyFrame\\UI-SilverIcon",
	copper = "Interface\\MoneyFrame\\UI-CopperIcon",
}
local NUM_COLOR = {
	gold = { 1.00, 0.82, 0.00 },
	silver = { 0.86, 0.86, 0.90 },
	copper = { 0.93, 0.65, 0.37 },
}

-- A money amount drawn with real coin textures, not inline texture markup (which the game drew as
-- one huge blurry coin in the big total of 1.2.140). Right-aligned.
local function MoneyWidget(parent, fontSize, coinSize, title)
	local m = CreateFrame("Frame", nil, parent)
	m:SetSize(10, math.max(fontSize, coinSize) + 4)
	m.fontSize, m.coinSize = fontSize, coinSize
	m.parts = {}
	for _, k in ipairs({ "gold", "silver", "copper" }) do
		local fs = Label(m, fontSize, NUM_COLOR[k], title)
		fs:SetJustifyH("RIGHT")
		local tx = m:CreateTexture(nil, "ARTWORK")
		tx:SetSize(coinSize, coinSize)
		tx:SetTexture(COIN_TEX[k])
		m.parts[k] = { fs = fs, tx = tx }
	end
	m.value = 0
	return m
end

local function TextW(fs, fallback)
	if fs.GetStringWidth then
		local ok, w = pcall(fs.GetStringWidth, fs)
		if ok and type(w) == "number" and w > 0 then return w end
	end
	return fallback
end

local function SetMoney(m, copper, always)
	copper = math.max(0, math.floor((tonumber(copper) or 0) + 0.5))
	m.value = copper
	local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
	local show = {
		gold = g > 0 or always,
		silver = s > 0 or g > 0 or always,
		copper = true,
	}
	local vals = { gold = g, silver = s, copper = c }
	local x = 0
	for _, k in ipairs({ "copper", "silver", "gold" }) do
		local p = m.parts[k]
		if show[k] then
			p.tx:ClearAllPoints()
			p.tx:SetPoint("RIGHT", m, "RIGHT", -x, 0)
			p.tx:Show()
			x = x + m.coinSize + 3
			p.fs:SetText(tostring(vals[k]))
			p.fs:ClearAllPoints()
			p.fs:SetPoint("RIGHT", m, "RIGHT", -x, 0)
			p.fs:Show()
			x = x + TextW(p.fs, #tostring(vals[k]) * m.fontSize * 0.55) + 7
		else
			p.tx:Hide()
			p.fs:Hide()
		end
	end
	m:SetWidth(math.max(10, x))
end

-- Small icons drawn with textures: the game's fonts do not have every symbol.
local function IconPart(parent, parts, w, h, x, y, rotation)
	local t = parent:CreateTexture(nil, "OVERLAY")
	t:SetSize(w, h)
	t:SetPoint("CENTER", parent, "CENTER", x or 0, y or 0)
	t:SetColorTexture(1, 1, 1, 1)
	t:SetColorTexture(0.92, 0.76, 0.42, 1)
	if rotation then t:SetRotation(rotation) end
	parts[#parts + 1] = t
	return t
end

local function SquareButton(parent, kind, size, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(size, size)
	Skin(b, 1, { 0.72, 0.55, 0.28 })
	if b.SetBackdropColor then b:SetBackdropColor(0.08, 0.06, 0.04, 1) end
	b.text = Label(b, size - 8, { 0.92, 0.76, 0.42 })
	b.text:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.text:SetText("")
	b.iconParts = {}
	if kind == "close" then
		IconPart(b, b.iconParts, 10, 1.5, 0, 0, math.pi / 4)
		IconPart(b, b.iconParts, 10, 1.5, 0, 0, -math.pi / 4)
	else
		IconPart(b, b.iconParts, 9, 1.5)
		b.vertical = IconPart(b, b.iconParts, 1.5, 9)
	end
	local function Colors(c)
		for _, t in ipairs(b.iconParts) do t:SetColorTexture(c[1], c[2], c[3], 1) end
	end
	b:SetScript("OnEnter", function()
		Colors({ 1, 0.90, 0.60 })
		if b.SetBackdropBorderColor then b:SetBackdropBorderColor(1, 0.82, 0.42, 1) end
	end)
	b:SetScript("OnLeave", function()
		Colors({ 0.92, 0.76, 0.42 })
		if b.SetBackdropBorderColor then b:SetBackdropBorderColor(0.72, 0.55, 0.28, 1) end
		if GameTooltip then GameTooltip:Hide() end
	end)
	b:SetScript("OnClick", onClick)
	return b
end

local function PaintControl(b, kind, enabled)
	local edge, fill, text
	if kind == "stop" and enabled then
		edge, fill, text = { 0.78, 0.30, 0.22 }, { 0.36, 0.10, 0.08 }, { 1.00, 0.86, 0.78 }
	elseif kind == "start" and enabled then
		edge, fill, text = { 0.78, 0.58, 0.26 }, { 0.24, 0.16, 0.07 }, { 1.00, 0.84, 0.36 }
	elseif enabled then
		edge, fill, text = { 0.55, 0.42, 0.22 }, { 0.12, 0.10, 0.07 }, { 0.92, 0.84, 0.66 }
	else
		edge, fill, text = { 0.30, 0.25, 0.17 }, { 0.08, 0.07, 0.06 }, { 0.42, 0.38, 0.30 }
	end
	if b.SetBackdropBorderColor then b:SetBackdropBorderColor(edge[1], edge[2], edge[3], 1) end
	if b.SetBackdropColor then b:SetBackdropColor(fill[1], fill[2], fill[3], 1) end
	b.text:SetTextColor(text[1], text[2], text[3])
	for _, t in ipairs(b.iconParts or {}) do t:SetColorTexture(text[1], text[2], text[3], 1) end
	if enabled then b:Enable() else b:Disable() end
	b:SetAlpha(1)
end

local function Control(parent, text, onClick, icon)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(96, 28)
	Skin(b, 1, BRONZE)
	b.text = Label(b, 13, GOLD)
	b.text:SetJustifyH("CENTER")
	b.text:SetText(text)
	if icon then
		b.text:SetPoint("CENTER", b, "CENTER", 7, 0)
		local ic = CreateFrame("Frame", nil, b)
		ic:SetSize(icon == "start" and 7 or 8, 9)
		ic:SetPoint("RIGHT", b.text, "LEFT", -5, 0)
		ic:EnableMouse(false)
		b.icon = ic
		b.iconParts = {}
		if icon == "start" then
			for i = 0, 6 do
				local t = IconPart(ic, b.iconParts, 1, 9 - i * 9 / 7)
				t:ClearAllPoints()
				t:SetPoint("LEFT", ic, "LEFT", i, 0)
			end
		else
			IconPart(ic, b.iconParts, 8, 8)
		end
	else
		b.text:SetPoint("LEFT", b, "LEFT", 4, 0)
		b.text:SetPoint("RIGHT", b, "RIGHT", -4, 0)
	end
	b:SetScript("OnClick", onClick)
	return b
end

-- The popup is the only movable frame. Its title bar and grip forward their drags to it.
local function Drag(f)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function()
		if f.dragging then return end
		f.dragging = true
		f:StartMoving()
	end)
	f:SetScript("OnDragStop", function()
		if not f.dragging then return end
		f.dragging = false
		f:StopMovingOrSizing()
		f:SetUserPlaced(false)
		SavePos(f)
	end)
	f:SetScript("OnHide", function()
		if f.dragging then f:GetScript("OnDragStop")(f) end
	end)
end

local function DragHandle(handle, f)
	handle:SetMovable(false)
	handle:EnableMouse(true)
	handle:RegisterForDrag("LeftButton")
	handle:SetScript("OnDragStart", function() f:GetScript("OnDragStart")(f) end)
	handle:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
end


function TV.Build()
	if TV.popup then return TV.popup end
	local f = CreateFrame("Frame", "ValhallaGoldTracker", UIParent, "BackdropTemplate")
	f:SetSize(FULL_W, 600)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	Drag(f)
	Skin(f, 0.97, { 0.54, 0.40, 0.19 })
	if ns.Style and ns.Style.Popup then pcall(ns.Style.Popup, f) end
	f:Hide()
	TV.popup = f

	-- The title bar sits inside the bordered frame, above the content, in both views.
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)
	head:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -6)
	head:SetHeight(32)
	head:SetFrameLevel(f:GetFrameLevel() + 10)
	DragHandle(head, f)
	f.head = head
	local band = head:CreateTexture(nil, "BACKGROUND")
	band:SetAllPoints(head)
	band:SetColorTexture(0.16, 0.11, 0.05, 0.55)
	-- drag grip: six small squares (a font glyph may be missing from the game font)
	local grip = CreateFrame("Frame", nil, head)
	grip:SetSize(10, 16)
	grip:SetPoint("LEFT", grip:GetParent(), "LEFT", 10, 0)
	for row = 0, 2 do
		for col = 0, 1 do
			local d = grip:CreateTexture(nil, "OVERLAY")
			d:SetSize(3, 3)
			d:SetPoint("TOPLEFT", d:GetParent(), "TOPLEFT", col * 6, -row * 6)
			d:SetColorTexture(0.62, 0.48, 0.26, 1)
		end
	end
	DragHandle(grip, f)
	f.grip = grip
	local title = Label(head, 15, TITLE, true)
	title:SetPoint("CENTER", title:GetParent(), "CENTER", 0, 0)
	title:SetText(L["GOLD TRACKER"])
	f.title = title
	local close = SquareButton(head, "close", 20, function() TV.Hide() end)
	close:SetPoint("RIGHT", head, "RIGHT", -8, 0)
	f.close = close
	local fold = SquareButton(head, "fold", 20, function() TV.SetMini(not K.DB().mini) end)
	fold:SetPoint("RIGHT", close, "LEFT", -4, 0)
	local foldEnter = fold:GetScript("OnEnter")
	fold:SetScript("OnEnter", function(self)
		foldEnter(self)
		Tip(self, L["Mini view"], K.DB().mini and L["Show the full Gold Tracker."] or L["Show the mini Gold Tracker."])
	end)
	f.fold = fold
	local rule = f:CreateTexture(nil, "ARTWORK")
	rule:SetHeight(1)
	rule:SetPoint("TOPLEFT", rule:GetParent(), "TOPLEFT", 10, -38)
	rule:SetPoint("TOPRIGHT", rule:GetParent(), "TOPRIGHT", -10, -38)
	rule:SetColorTexture(0.55, 0.40, 0.20, 0.9)
	f.rule = rule

	local full = CreateFrame("Frame", nil, f)
	full:SetAllPoints(f)
	f.full = full
	local mini = CreateFrame("Frame", nil, f)
	mini:SetAllPoints(f)
	f.mini = mini

	local dot = full:CreateTexture(nil, "OVERLAY")
	dot:SetSize(10, 10)
	dot:SetPoint("TOPLEFT", dot:GetParent(), "TOPLEFT", 18, -52)
	dot:SetColorTexture(0.3, 0.85, 0.3, 1)
	dot:SetVertexColor(0.3, 0.85, 0.3, 1)
	f.dot = dot
	local status = Label(full, 12, LIGHT)
	status:SetPoint("LEFT", dot, "RIGHT", 5, 0)
	f.status = status
	local timerCap = Label(full, 9, DIM)
	timerCap:SetPoint("TOPRIGHT", timerCap:GetParent(), "TOPRIGHT", -18, -46)
	timerCap:SetWidth(120)
	timerCap:SetJustifyH("RIGHT")
	timerCap:SetText(L["ELAPSED TIME"])
	local timer = Label(full, 24, LIGHT, true)
	timer:SetPoint("TOPRIGHT", timer:GetParent(), "TOPRIGHT", -18, -58)
	timer:SetWidth(160)
	timer:SetJustifyH("RIGHT")
	f.timer = timer

	local total = CreateFrame("Frame", nil, full, "BackdropTemplate")
	total:SetPoint("TOPLEFT", total:GetParent(), "TOPLEFT", PAD, -94)
	total:SetPoint("TOPRIGHT", total:GetParent(), "TOPRIGHT", -PAD, -94)
	total:SetHeight(86)
	Skin(total, 1, { 0.60, 0.45, 0.25 })
	if total.SetBackdropColor then total:SetBackdropColor(0.15, 0.11, 0.06, 1) end
	local cap = Label(total, 10, { 0.85, 0.69, 0.42 }, true)
	cap:SetPoint("TOP", cap:GetParent(), "TOP", 0, -12)
	cap:SetText(L["TOTAL COLLECTED SINCE START"])
	local big = MoneyWidget(total, 28, 24, true)
	big:SetPoint("CENTER", big:GetParent(), "CENTER", 0, -4)
	f.big = big
	local sub = Label(total, 9, DIM)
	sub:SetPoint("BOTTOM", sub:GetParent(), "BOTTOM", 0, 9)
	sub:SetText(L["Includes item values"])
	f.sub = sub

	local br = CreateFrame("Frame", nil, full, "BackdropTemplate")
	br:SetPoint("TOPLEFT", br:GetParent(), "TOPLEFT", PAD, -188)
	br:SetPoint("TOPRIGHT", br:GetParent(), "TOPRIGHT", -PAD, -188)
	br:SetHeight(76)
	Skin(br, 1, { 0.35, 0.25, 0.13 })
	f.br = br
	f.brLines = {}
	for i = 1, 7 do
		local row = {}
		row.k = Label(br, 12, { 0.80, 0.73, 0.57 })
		row.v = MoneyWidget(br, 12, 12)
		f.brLines[i] = row
	end

	local start = Control(f, L["Start"], function() K.Start() end, "start")
	local stop = Control(f, L["Stop"], function() K.Stop() end, "stop")
	local reset = Control(f, L["Reset"], function() K.Reset() end)
	f.start, f.stop, f.reset = start, stop, reset

	local bd = CreateFrame("Button", nil, full, "BackdropTemplate")
	bd:SetSize(104, 18)
	Skin(bd, 1, { 0.40, 0.30, 0.16 })
	bd.box = CreateFrame("Frame", nil, bd, "BackdropTemplate")
	bd.box:SetSize(11, 11)
	bd.box:SetPoint("LEFT", bd.box:GetParent(), "LEFT", 5, 0)
	Skin(bd.box, 1, { 0.62, 0.48, 0.26 })
	bd.mark = bd.box:CreateTexture(nil, "OVERLAY")
	bd.mark:SetPoint("TOPLEFT", bd.mark:GetParent(), "TOPLEFT", 2, -2)
	bd.mark:SetPoint("BOTTOMRIGHT", bd.mark:GetParent(), "BOTTOMRIGHT", -2, 2)
	bd.mark:SetColorTexture(0.95, 0.76, 0.32, 1)
	bd.text = Label(bd, 11, { 0.85, 0.72, 0.46 })
	bd.text:SetPoint("LEFT", bd.box, "RIGHT", 5, 0)
	bd.text:SetText(L["Breakdown"])
	bd:SetScript("OnClick", function()
		local t = K.DB()
		t.breakdown = not t.breakdown
		TV.Refresh()
	end)
	bd:SetScript("OnEnter", function(self) Tip(self, L["Breakdown"], L["Show item value split into Herbs, Ore, Skinning and Other."]) end)
	bd:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f.breakdownBtn = bd

	local rh = Label(full, 12, TITLE, true)
	rh:SetText(L["RECENT LOOT"])
	f.rh = rh
	local rn = Label(full, 9, { 0.62, 0.54, 0.37 })
	rn:SetText(L["newest first"])
	f.rn = rn
	local rline = full:CreateTexture(nil, "ARTWORK")
	rline:SetHeight(1)
	rline:SetColorTexture(0.40, 0.30, 0.16, 0.9)
	f.rline = rline
	f.rows = {}
	for i = 1, ROWS do
		local row = CreateFrame("Frame", nil, full)
		row:SetHeight(ROW_H)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(28, 28)
		row.icon:SetPoint("LEFT", row.icon:GetParent(), "LEFT", 2, 0)
		row.iconEdge = row:CreateTexture(nil, "BACKGROUND")
		row.iconEdge:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -1, 1)
		row.iconEdge:SetPoint("BOTTOMRIGHT", row.icon, "BOTTOMRIGHT", 1, -1)
		row.iconEdge:SetColorTexture(0.45, 0.34, 0.18, 1)
		row.name = Label(row, 12, LIGHT)
		row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
		row.tag = Label(row, 9, { 0.66, 0.58, 0.42 })
		row.tag:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 2)
		row.value = MoneyWidget(row, 12, 12)
		row.value:SetPoint("RIGHT", row.value:GetParent(), "RIGHT", -2, 0)
		row.line = row:CreateTexture(nil, "ARTWORK")
		row.line:SetHeight(1)
		row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
		row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
		row.line:SetColorTexture(0.20, 0.16, 0.10, 1)
		f.rows[i] = row
	end
	local empty = Label(full, 11, DIM)
	empty:SetText(L["Nothing collected yet. Press Start, then loot."])
	f.empty = empty

	local foot = Label(full, 9, DIM)
	foot:SetJustifyH("CENTER")
	foot:SetText(L["Items use the full saved Auction House price, or the vendor price. Selling an item does not count it again."])
	f.foot = foot

	local cols = {}
	local function MiniCol(i, caption)
		local c = {}
		c.cap = Label(mini, 10, DIM)
		c.cap:SetText(caption)
		cols[i] = c
		return c
	end
	local c1 = MiniCol(1, L["Status"])
	c1.dot = mini:CreateTexture(nil, "OVERLAY")
	c1.dot:SetSize(9, 9)
	c1.dot:SetColorTexture(0.3, 0.85, 0.3, 1)
	c1.val = Label(mini, 15, LIGHT, true)
	local c2 = MiniCol(2, L["Elapsed time"])
	c2.val = Label(mini, 17, LIGHT, true)
	f.miniTimer = c2.val
	local c3 = MiniCol(3, L["Total collected"])
	c3.val = MoneyWidget(mini, 17, 16, true)
	f.miniTotal = c3.val
	f.miniCols = cols
	local mnote = Label(mini, 9, DIM)
	mnote:SetText(L["Start begins a new count and timer. Stop keeps the results. Reset clears both."])
	f.miniNote = mnote

	f:SetScript("OnUpdate", function(self, elapsed)
		self.t = (self.t or 0) + (elapsed or 0)
		if self.t < 0.5 then return end
		self.t = 0
		if K.DB().state == "running" then TV.RefreshTimer() end
	end)
	f:SetScript("OnShow", function() TV.Refresh() end)

	local t = K.DB()
	if type(t.pos) == "table" and t.pos[1] then
		f:SetPoint(t.pos[1], UIParent, t.pos[2] or t.pos[1], t.pos[3] or 0, t.pos[4] or 0)
	else
		f:SetPoint("CENTER", UIParent, "CENTER", 260, 20)
	end
	K.OnChanged(function() if f:IsShown() then TV.Refresh() end end)
	return f
end


function TV.RefreshTimer()
	local f = TV.popup
	if not f then return end
	local s = Clock(K.Elapsed())
	f.timer:SetText(s)
	f.miniTimer:SetText(s)
end

function TV.SetMini(on)
	if TV.popup and TV.popup:IsShown() and not TV.popup.dragging then SavePos(TV.popup) end
	K.DB().mini = on and true or false
	if TV.popup then TV.Refresh() end
end

local GROUP_LABEL = { herbs = "herbalism", ore = "mining", skinning = "skinning", other = "Other" }
local GROUP_ROW = { herbs = "Herbs", ore = "Ore", skinning = "Skinning", other = "Other" }

local function StatusLook(running, state)
	if running then return L["Tracking"], { 0.35, 0.90, 0.35 }, LIGHT end
	if state == "stopped" then return L["Stopped"], { 0.85, 0.65, 0.30 }, { 0.80, 0.72, 0.55 } end
	return L["Not tracking"], { 0.50, 0.47, 0.42 }, { 0.62, 0.58, 0.50 }
end

function TV.Refresh()
	local f = TV.popup
	if not f then return end
	local t = K.DB()
	local running = t.state == "running"
	local mini = t.mini and true or false
	f.full:SetShown(not mini)
	f.mini:SetShown(mini)
	f.fold.vertical:SetShown(mini)
	-- Also covers positions saved by earlier versions, which used the centre or another anchor.
	if f:IsShown() and not f.dragging and f.layoutMini ~= mini then
		SavePos(f)
		f.layoutMini = mini
	end

	local label, dotc, textc = StatusLook(running, t.state)
	f.status:SetText(label)
	f.status:SetTextColor(textc[1], textc[2], textc[3])
	f.dot:SetColorTexture(dotc[1], dotc[2], dotc[3], 1)
	local mc = f.miniCols[1]
	mc.val:SetText(label)
	mc.val:SetTextColor(textc[1], textc[2], textc[3])
	mc.dot:SetColorTexture(dotc[1], dotc[2], dotc[3], 1)
	TV.RefreshTimer()

	SetMoney(f.big, K.Total())
	SetMoney(f.miniTotal, K.Total())
	if (t.unpriced or 0) > 0 then
		f.sub:SetText(L["Includes item values"] .. "  -  " .. L["%d with no known price, not added"]:format(t.unpriced))
	else
		f.sub:SetText(L["Includes item values"])
	end

	f:SetWidth(mini and MINI_W or FULL_W)

	if mini then
		local top = -50
		local cw = (MINI_W - 2 * PAD) / 3
		for i, c in ipairs(f.miniCols) do
			c.cap:ClearAllPoints()
			c.cap:SetPoint("TOPLEFT", c.cap:GetParent(), "TOPLEFT", PAD + 6 + (i - 1) * cw, top)
			if i == 1 then
				c.dot:ClearAllPoints()
				c.dot:SetPoint("TOPLEFT", c.dot:GetParent(), "TOPLEFT", PAD + 6, top - 18)
				c.val:ClearAllPoints()
				c.val:SetPoint("LEFT", c.dot, "RIGHT", 5, 0)
			elseif i == 2 then
				c.val:ClearAllPoints()
				c.val:SetPoint("TOPLEFT", c.val:GetParent(), "TOPLEFT", PAD + 6 + cw, top - 16)
			else
				c.val:ClearAllPoints()
				c.val:SetPoint("TOPLEFT", c.val:GetParent(), "TOPLEFT", PAD + 6 + 2 * cw, top - 18)
			end
		end
		local y = top - 46
		local bw = (MINI_W - 2 * PAD - 16) / 3
		for i, b in ipairs({ f.start, f.stop, f.reset }) do
			b:ClearAllPoints()
			b:SetSize(bw, 28)
			b:SetPoint("TOPLEFT", b:GetParent(), "TOPLEFT", PAD + (i - 1) * (bw + 8), y)
		end
		f.miniNote:ClearAllPoints()
		f.miniNote:SetPoint("TOPLEFT", f.miniNote:GetParent(), "TOPLEFT", PAD + 4, y - 36)
		f:SetHeight(-(y - 36) + 22)
	else
		local lines = { { L["Looted coin"], t.coin }, { L["Item value"], t.items } }
		if t.breakdown then
			for _, g in ipairs({ "herbs", "ore", "skinning", "other" }) do
				lines[#lines + 1] = { "    " .. L[GROUP_ROW[g]], t.groups[g] or 0, true }
			end
		end
		lines[#lines + 1] = { L["Gold per hour (est.)"], K.PerHour() or 0 }
		local rowH = 22
		f.br:SetHeight(#lines * rowH + 8)
		for i, row in ipairs(f.brLines) do
			local ln = lines[i]
			if ln then
				local oy = (f.br:GetHeight() / 2) - 4 - (i - 1) * rowH - rowH / 2 + 4
				row.k:ClearAllPoints()
				row.k:SetPoint("LEFT", row.k:GetParent(), "LEFT", 12, oy)
				row.v:ClearAllPoints()
				row.v:SetPoint("RIGHT", f.br, "RIGHT", -12, oy)
				row.k:SetText(ln[1])
				SetMoney(row.v, ln[2], true)
				if ln[3] then row.k:SetTextColor(0.70, 0.62, 0.45) else row.k:SetTextColor(0.80, 0.73, 0.57) end
				row.k:Show() row.v:Show()
			else
				row.k:Hide() row.v:Hide()
			end
		end

		local y = -188 - f.br:GetHeight() - 6
		f.breakdownBtn:ClearAllPoints()
		f.breakdownBtn:SetPoint("TOPRIGHT", f.breakdownBtn:GetParent(), "TOPRIGHT", -PAD, y)
		f.breakdownBtn.mark:SetShown(t.breakdown and true or false)
		y = y - 18 - 8

		local bw = (FULL_W - 2 * PAD - 16) / 3
		for i, b in ipairs({ f.start, f.stop, f.reset }) do
			b:ClearAllPoints()
			b:SetSize(bw, 28)
			b:SetPoint("TOPLEFT", b:GetParent(), "TOPLEFT", PAD + (i - 1) * (bw + 8), y)
		end

		y = y - 28 - 16
		f.rh:ClearAllPoints()
		f.rh:SetPoint("TOPLEFT", f.rh:GetParent(), "TOPLEFT", 16, y)
		f.rn:ClearAllPoints()
		f.rn:SetPoint("TOPRIGHT", f.rn:GetParent(), "TOPRIGHT", -16, y)
		y = y - 16
		f.rline:ClearAllPoints()
		f.rline:SetPoint("TOPLEFT", f.rline:GetParent(), "TOPLEFT", PAD, y)
		f.rline:SetPoint("TOPRIGHT", f.rline:GetParent(), "TOPRIGHT", -PAD, y)
		y = y - 4
		local n = 0
		for i = 1, ROWS do
			local row = f.rows[i]
			local e = t.recent[i]
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", row:GetParent(), "TOPLEFT", PAD, y - (i - 1) * ROW_H)
			row:SetPoint("RIGHT", f, "RIGHT", -PAD, 0)
			if e then
				n = n + 1
				if e.kind == "coin" then
					row.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
					row.name:SetText(L["Looted coin"])
					row.tag:SetText(L["Mob"])
					SetMoney(row.value, e.value)
				else
					row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
					row.name:SetText((e.name or ("#" .. tostring(e.id))) .. " x" .. (e.count or 1))
					local tag
					if e.pending then tag = L["price loading"]
					elseif e.unpriced then tag = L["no known price"]
					elseif e.from == "ah" then tag = L["AH"]
					else tag = L["Vendor"] end
					if e.group and e.group ~= "other" and not e.pending and not e.unpriced then
						tag = tag .. " / " .. L[GROUP_LABEL[e.group]]
					end
					row.tag:SetText(tag)
					SetMoney(row.value, e.pending and 0 or (e.value or 0))
				end
				row:Show()
			else
				row:Hide()
			end
		end
		f.empty:ClearAllPoints()
		f.empty:SetPoint("TOP", f.empty:GetParent(), "TOP", 0, y - 16)
		f.empty:SetShown(n == 0)

		local shownRows = math.max(n, 2)
		local bottom = y - shownRows * ROW_H - 12
		f.foot:ClearAllPoints()
		f.foot:SetPoint("TOPLEFT", f.foot:GetParent(), "TOPLEFT", PAD, bottom)
		f.foot:SetPoint("TOPRIGHT", f.foot:GetParent(), "TOPRIGHT", -PAD, bottom)
		f:SetHeight(-bottom + 34)
	end

	PaintControl(f.start, "start", not running)
	PaintControl(f.stop, "stop", running)
	PaintControl(f.reset, "reset", t.state ~= "idle")
end

function TV.Show()
	local f = TV.Build()
	f:Show()
	K.DB().shown = true
	TV.Refresh()
end

function TV.Hide()
	if TV.popup then TV.popup:Hide() end
	K.DB().shown = false
end

function TV.Toggle()
	if TV.popup and TV.popup:IsShown() then TV.Hide() else TV.Show() end
end

function TV.Init()
	K.Enable()
	TV.initialized = true
	StartWatch()
	TV.BuildLauncher()
	TV.UpdateLauncher()
	if K.DB().shown then TV.Show() end
end

