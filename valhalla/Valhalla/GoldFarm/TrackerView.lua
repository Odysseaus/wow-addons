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
-- Popup
--------------------------------------------------------------------------------

local function SavePos(f)
	local t = K.DB()
	local point, _, rel, x, y = f:GetPoint(1)
	if point then t.pos = { point, rel, x, y } end
end

function TV.Build()
	if TV.popup then return TV.popup end
	local f = CreateFrame("Frame", "ValhallaGoldTracker", UIParent, "BackdropTemplate")
	f:SetSize(W, H)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SavePos(self) end)
	Skin(f, 0.97, { 0.54, 0.40, 0.19 })
	f:Hide()
	TV.popup = f

	-- title bar
	local head = CreateFrame("Frame", nil, f, "BackdropTemplate")
	head:SetPoint("TOPLEFT", 2, -2)
	head:SetPoint("TOPRIGHT", -2, -2)
	head:SetHeight(34)
	Skin(head, 1, { 0.35, 0.25, 0.13 })
	head:EnableMouse(true)
	head:RegisterForDrag("LeftButton")
	head:SetScript("OnDragStart", function() f:StartMoving() end)
	head:SetScript("OnDragStop", function() f:StopMovingOrSizing() SavePos(f) end)
	local title = Label(head, 14, TITLE, true)
	title:SetPoint("CENTER")
	title:SetText(L["GOLD TRACKER"])
	local close = CreateFrame("Button", nil, head, "UIPanelCloseButton")
	close:SetSize(22, 22)
	close:SetPoint("RIGHT", -6, 0)
	close:SetScript("OnClick", function() TV.Hide() end)
	local cx = Label(close, 14, { 0.85, 0.69, 0.42 })
	cx:SetPoint("CENTER", 0, 0)
	cx:SetText("×")
	close.x = cx
	f.close = close

	-- status + timer
	local dot = f:CreateTexture(nil, "ARTWORK")
	dot:SetSize(8, 8)
	dot:SetPoint("TOPLEFT", 16, -50)
	dot:SetTexture("Interface\\Buttons\\WHITE8X8")
	f.dot = dot
	local status = Label(f, 12, LIGHT)
	status:SetPoint("LEFT", dot, "RIGHT", 6, 0)
	f.status = status
	local timerCap = Label(f, 9, DIM)
	timerCap:SetPoint("TOPRIGHT", -16, -44)
	timerCap:SetWidth(120)
	timerCap:SetJustifyH("RIGHT")
	timerCap:SetText(L["ELAPSED TIME"])
	local timer = Label(f, 24, LIGHT, true)
	timer:SetPoint("TOPRIGHT", -16, -56)
	timer:SetWidth(150)
	timer:SetJustifyH("RIGHT")
	f.timer = timer

	-- total
	local total = CreateFrame("Frame", nil, f, "BackdropTemplate")
	total:SetPoint("TOPLEFT", 14, -92)
	total:SetPoint("TOPRIGHT", -14, -92)
	total:SetHeight(84)
	Skin(total, 1, { 0.60, 0.45, 0.25 })
	if total.SetBackdropColor then total:SetBackdropColor(0.16, 0.12, 0.07, 1) end
	local cap = Label(total, 10, { 0.85, 0.69, 0.42 }, true)
	cap:SetPoint("TOP", 0, -12)
	cap:SetText(L["TOTAL COLLECTED SINCE START"])
	local big = Label(total, 26, LIGHT)
	big:SetPoint("TOPLEFT", 8, -30)
	big:SetPoint("TOPRIGHT", -8, -30)
	big:SetJustifyH("CENTER")
	f.big = big
	local sub = Label(total, 9, DIM)
	sub:SetPoint("TOP", 0, -64)
	sub:SetText(L["Includes item values"])
	f.sub = sub

	-- breakdown
	local br = CreateFrame("Frame", nil, f, "BackdropTemplate")
	br:SetPoint("TOPLEFT", 14, -184)
	br:SetPoint("TOPRIGHT", -14, -184)
	br:SetHeight(76)
	Skin(br, 1, { 0.35, 0.25, 0.13 })
	f.br = br
	f.brLines = {}
	local function BrLine(i)
		local row = {}
		row.k = Label(br, 12, { 0.80, 0.73, 0.57 })
		row.v = Label(br, 12, LIGHT)
		row.v:SetWidth(150)
		row.v:SetJustifyH("RIGHT")
		f.brLines[i] = row
		return row
	end
	for i = 1, 7 do BrLine(i) end
	local bd = Button(br, L["Breakdown"], 78, 18, function()
		local t = K.DB()
		t.breakdown = not t.breakdown
		TV.Refresh()
	end)
	bd:SetScript("OnEnter", function(self) Tip(self, L["Breakdown"], L["Show item value split into Herbs, Ore, Skinning and Other."]) end)
	bd:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f.breakdownBtn = bd

	-- controls
	local start = Button(f, L["Start"], 96, 28, function() K.Start() end)
	local stop = Button(f, L["Stop"], 96, 28, function() K.Stop() end)
	local reset = Button(f, L["Reset"], 96, 28, function() K.Reset() end)
	f.start, f.stop, f.reset = start, stop, reset

	-- recent loot
	local rh = Label(f, 11, TITLE, true)
	rh:SetText(L["RECENT LOOT"])
	f.rh = rh
	local rn = Label(f, 9, { 0.62, 0.54, 0.37 })
	rn:SetText(L["newest first"])
	f.rn = rn
	f.rows = {}
	for i = 1, ROWS do
		local row = CreateFrame("Frame", nil, f)
		row:SetHeight(36)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(28, 28)
		row.icon:SetPoint("LEFT", 2, 0)
		row.name = Label(row, 12, LIGHT)
		row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, -1)
		row.tag = Label(row, 9, { 0.66, 0.58, 0.42 })
		row.tag:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, 1)
		row.value = Label(row, 12, LIGHT)
		row.value:SetPoint("RIGHT", -2, 0)
		row.value:SetWidth(130)
		row.value:SetJustifyH("RIGHT")
		row.line = f:CreateTexture(nil, "ARTWORK")
		row.line:SetHeight(1)
		row.line:SetColorTexture(0.17, 0.14, 0.09, 1)
		f.rows[i] = row
	end
	local empty = Label(f, 11, DIM)
	empty:SetText(L["Nothing collected yet. Press Start, then loot."])
	f.empty = empty

	local foot = Label(f, 9, DIM)
	foot:SetPoint("BOTTOMLEFT", 14, 10)
	foot:SetPoint("BOTTOMRIGHT", -14, 10)
	foot:SetJustifyH("CENTER")
	foot:SetText(L["Items use the full saved Auction House price, or the vendor price. Selling an item does not count it again."])
	f.foot = foot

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
	if f then f.timer:SetText(Clock(K.Elapsed())) end
end

local GROUP_LABEL = { herbs = "Herbs", ore = "Ore", skinning = "Skinning", other = "Other" }

function TV.Refresh()
	local f = TV.popup
	if not f then return end
	local t = K.DB()
	local running = t.state == "running"
	f.status:SetText(running and L["Tracking"] or (t.state == "stopped" and L["Stopped"] or L["Not tracking"]))
	if running then f.dot:SetColorTexture(0.35, 0.90, 0.35, 1) else f.dot:SetColorTexture(0.55, 0.48, 0.35, 1) end
	TV.RefreshTimer()
	f.big:SetText(Coins(K.Total(), 24))
	if (t.unpriced or 0) > 0 then
		f.sub:SetText(L["Includes item values"] .. "  ·  " .. L["%d with no known price, not added"]:format(t.unpriced))
	else
		f.sub:SetText(L["Includes item values"])
	end

	-- breakdown lines
	local lines = { { L["Looted coin"], t.coin }, { L["Item value"], t.items } }
	if t.breakdown then
		for _, g in ipairs({ "herbs", "ore", "skinning", "other" }) do
			lines[#lines + 1] = { "    " .. L[GROUP_LABEL[g]], t.groups[g] or 0, true }
		end
	end
	local perHour = K.PerHour()
	if perHour then lines[#lines + 1] = { L["Gold per hour"], perHour } end
	local rowH = 22
	f.br:SetHeight(#lines * rowH + 8)
	for i, row in ipairs(f.brLines) do
		local ln = lines[i]
		if ln then
			row.k:ClearAllPoints()
			row.k:SetPoint("LEFT", 12, (f.br:GetHeight() / 2) - 4 - (i - 1) * rowH - rowH / 2 + 4)
			row.v:ClearAllPoints()
			row.v:SetPoint("RIGHT", -12, (f.br:GetHeight() / 2) - 4 - (i - 1) * rowH - rowH / 2 + 4)
			row.k:SetText(ln[1])
			row.v:SetText(Coins(ln[2], 12))
			if ln[3] then row.k:SetTextColor(0.70, 0.62, 0.45) else row.k:SetTextColor(0.80, 0.73, 0.57) end
			row.k:Show() row.v:Show()
		else
			row.k:Hide() row.v:Hide()
		end
	end
	f.breakdownBtn:ClearAllPoints()
	-- just right of the "Item value" label, on the same line, clear of its amount on the right
	-- on the "Looted coin" line, right side is free only left of the amount: put it at the right of the box
	-- under the breakdown instead, so it never covers an amount
	f.breakdownBtn:SetPoint("TOPLEFT", f.br, "BOTTOMLEFT", 0, -6)
	if ns.Style and ns.Style.Select and f.breakdownBtn.vh then ns.Style.Select(f.breakdownBtn, t.breakdown and true or false) end

	-- controls under the breakdown
	local y = -184 - f.br:GetHeight() - 36
	f.start:ClearAllPoints()
	f.start:SetPoint("TOPLEFT", 14, y)
	f.stop:ClearAllPoints()
	f.stop:SetPoint("TOP", 0, y)
	f.reset:ClearAllPoints()
	f.reset:SetPoint("TOPRIGHT", -14, y)
	Enable(f.start, not running)
	Enable(f.stop, running)
	Enable(f.reset, t.state ~= "idle")

	y = y - 28 - 14
	f.rh:ClearAllPoints()
	f.rh:SetPoint("TOPLEFT", 16, y)
	f.rn:ClearAllPoints()
	f.rn:SetPoint("TOPRIGHT", -16, y)
	y = y - 18
	local n = 0
	for i = 1, ROWS do
		local row = f.rows[i]
		local e = t.recent[i]
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 14, y - (i - 1) * 36)
		row:SetPoint("RIGHT", f, "RIGHT", -14, 0)
		row.line:ClearAllPoints()
		row.line:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
		row.line:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 0)
		if e then
			n = n + 1
			if e.kind == "coin" then
				row.icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
				row.name:SetText(L["Looted coin"])
				row.tag:SetText(L["Mob"])
				row.value:SetText(Coins(e.value, 12))
			else
				row.icon:SetTexture(e.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				row.name:SetText((e.name or ("#" .. tostring(e.id))) .. ((e.count or 1) > 1 and (" × " .. e.count) or ""))
				local tag
				if e.pending then tag = L["price loading"]
				elseif e.unpriced then tag = L["no known price"]
				elseif e.from == "ah" then tag = L["AH"]
				else tag = L["Vendor"] end
				if e.group and e.group ~= "other" then tag = tag .. " · " .. L[GROUP_LABEL[e.group]] end
				row.tag:SetText(tag)
				row.value:SetText(e.pending and "…" or Coins(e.value or 0, 12))
			end
			row:Show()
		else
			row:Hide()
		end
	end
	f.empty:ClearAllPoints()
	f.empty:SetPoint("TOP", 0, y - 14)
	f.empty:SetShown(n == 0)

	-- fit the height to the content
	local bottom = y - ROWS * 36 - 58
	f:SetHeight(-bottom)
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
