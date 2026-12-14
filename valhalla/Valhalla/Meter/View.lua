-- Valhalla 1.2.88: the Threat & DPS Meter's frames and its three looks (Meter/). Art: the game's own textures
-- (UI-StatusBar, UI-Classes-Circles with CLASS_ICON_TCOORDS) plus Valhalla's own baked TGAs in Meter/Media
-- (tools/meter-art/bake_meter_art.py). Plain frames only; rows are pooled and refilled in place.
--   Dungeon Fire: carved stone, gold trim and corners, a parchment header, class-coloured bars on black with a spark
--     at each tip, a flame licking the top bar, the pull-aggro line (110% melee / 130% range).
--   Arcane Ring: a ring of 40 segments around your own threat % (DPS: your share, or your rank), a violet glow,
--     and a Top 3 panel beside it.
--   Ember Forge: dark iron with glowing ember seams, a fight-time header, thin bars and a group total footer.
local _, ns = ...
local L = ns.L
local D = ns.MeterData

local V = {}
ns.MeterView = V

local MEDIA = "Interface\\AddOns\\Valhalla\\Meter\\Media\\"
local BAR = "Interface\\TargetingFrame\\UI-StatusBar"
local CLASS_TEX = "Interface\\TargetingFrame\\UI-Classes-Circles"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local MAX_ROWS = 8
local NSEG = 40
V.MAX_ROWS, V.NSEG = MAX_ROWS, NSEG

-- the game's CLASS_ICON_TCOORDS (SharedConstants.lua); a copy for a client without it
local COORDS = {
	WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 },
	DRUID = { 0.7421875, 0.98828125, 0, 0.25 }, HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.49609375, 0.25, 0.5 },
	PRIEST = { 0.49609375, 0.7421875, 0.25, 0.5 }, WARLOCK = { 0.7421875, 0.98828125, 0.25, 0.5 }, PALADIN = { 0, 0.25, 0.5, 0.75 },
}
local FALLBACK_COLORS = {
	WARRIOR = { 0.78, 0.61, 0.43 }, MAGE = { 0.41, 0.8, 0.94 }, ROGUE = { 1, 0.96, 0.41 }, DRUID = { 1, 0.49, 0.04 },
	HUNTER = { 0.67, 0.83, 0.45 }, SHAMAN = { 0, 0.44, 0.87 }, PRIEST = { 1, 1, 1 }, WARLOCK = { 0.58, 0.51, 0.79 },
	PALADIN = { 0.96, 0.55, 0.73 }, PET = { 0.55, 0.75, 0.35 },
}
function V.ClassColor(class)
	local c = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if c and c.r then return c.r, c.g, c.b end
	c = FALLBACK_COLORS[class] or FALLBACK_COLORS.WARRIOR
	return c[1], c[2], c[3]
end
function V.ClassCoords(class)
	local t = (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]) or COORDS[class]
	return t
end

V.THEMES = {
	dungeonfire = {
		title = "Threat Meter", dpsTitle = "DPS Meter", style = "thick", width = 400, rowH = 34, gap = 6, pad = 16,
		headerH = 44, tabsH = 30, valueW = 66, bg = "Stone", bgTint = { 0.85, 0.82, 0.78 }, well = { 0, 0, 0, 0.55 },
		edge = { 0.78, 0.6, 0.28 }, edgeW = 3, corners = true, emblem = true, header = "Parchment", headerTint = { 1, 1, 1 },
		titleColor = { 0.16, 0.09, 0.03 }, titleSize = 20, flame = true, spark = true, embers = false, footer = "dps",
		tabOn = { 0.84, 0.72, 0.48 }, tabOnText = { 0.15, 0.08, 0.02 }, tabOff = { 0.12, 0.11, 0.1 }, tabOffText = { 0.85, 0.82, 0.75 },
	},
	emberforge = {
		title = "Threat Meter", dpsTitle = "DPS Meter", style = "thin", width = 420, rowH = 42, gap = 5, pad = 16,
		headerH = 46, tabsH = 30, valueW = 92, bg = "Iron", bgTint = { 0.8, 0.8, 0.82 }, well = { 0.02, 0.02, 0.02, 0.7 },
		edge = { 0.3, 0.28, 0.27 }, edgeW = 4, edgeGlow = { 1, 0.42, 0.08 }, corners = false, emblem = false, header = "Iron",
		headerTint = { 0.6, 0.6, 0.62 }, titleColor = { 0.92, 0.9, 0.86 }, titleSize = 20, flame = false, spark = false, embers = true,
		footer = "always", clock = true,
		tabOn = { 0.35, 0.16, 0.04 }, tabOnText = { 1, 0.72, 0.25 }, tabOff = { 0.1, 0.1, 0.1 }, tabOffText = { 0.75, 0.73, 0.7 },
	},
	arcanering = {
		title = "Threat", dpsTitle = "DPS", style = "compact", ring = true, width = 520, height = 300, rowH = 48, gap = 8, pad = 14,
		headerH = 0, tabsH = 28, ringSize = 250, listW = 230, bg = nil, well = { 0.02, 0.01, 0.05, 0.82 },
		edge = { 0.55, 0.42, 0.22 }, edgeW = 2, corners = false, emblem = false, titleColor = { 0.85, 0.72, 0.45 }, titleSize = 13,
		flame = false, spark = false, embers = false, footer = "none", accent = { 0.66, 0.4, 1 },
		tabOn = { 0.24, 0.12, 0.4 }, tabOnText = { 1, 1, 1 }, tabOff = { 0.07, 0.05, 0.1 }, tabOffText = { 0.7, 0.65, 0.8 },
	},
}

local f                         -- the meter
local rows = {}                 -- pooled rows (built once, up to MAX_ROWS)
local shownRows = 0
local anim = 0                  -- animation clock
V.rows = rows

local function DB()
	local mod = ns:GetModule("meter")
	return (mod and mod.db) or {}
end
local function M() local mod = ns:GetModule("meter") return mod and mod.M end
local function Theme() return V.THEMES[DB().theme] or V.THEMES.dungeonfire end
V.Theme = Theme

local function FS(parent, size, layer)
	local s = parent:CreateFontString(nil, layer or "OVERLAY")
	s:SetFont(FONT, size or 12, "OUTLINE")
	s:SetShadowColor(0, 0, 0, 1)
	s:SetShadowOffset(1, -1)
	return s
end

local function Tex(parent, layer, file, sub)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
	if file then t:SetTexture(MEDIA .. file) end
	return t
end

--------------------------------------------------------------------------------
-- a header button (Threat / DPS, Current / Overall)
--------------------------------------------------------------------------------
local function Button(parent, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.edge = b:CreateTexture(nil, "BORDER")
	b.edge:SetPoint("TOPLEFT", -1, 1)
	b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
	b.text = FS(b, 13)
	b.text:SetPoint("CENTER")
	b.text:SetText(label)
	b:SetScript("OnClick", onClick)
	b:EnableMouse(true)
	return b
end

local function PaintButton(b, on, th)
	local c = on and th.tabOn or th.tabOff
	b.bg:SetColorTexture(c[1], c[2], c[3], 0.95)
	local e = th.edge
	b.edge:SetColorTexture(e[1], e[2], e[3], on and 1 or 0.6)
	local t = on and th.tabOnText or th.tabOffText
	b.text:SetTextColor(t[1], t[2], t[3])
end

--------------------------------------------------------------------------------
-- rows
--------------------------------------------------------------------------------
local function BuildRow(i)
	local r = CreateFrame("Frame", nil, f.list)
	r.index = i
	r.panel = r:CreateTexture(nil, "BACKGROUND")
	r.panel:SetAllPoints()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetTexture(CLASS_TEX)
	r.bar = CreateFrame("StatusBar", nil, r)
	r.bar:SetStatusBarTexture(BAR)
	r.bar:SetMinMaxValues(0, 1)
	r.bar:SetValue(0)
	r.fill = r.bar:GetStatusBarTexture()
	r.barBg = r.bar:CreateTexture(nil, "BACKGROUND")
	r.barBg:SetAllPoints()
	r.barBg:SetColorTexture(0, 0, 0, 0.92)                 -- every bar sits on black
	r.spark = r.bar:CreateTexture(nil, "OVERLAY")
	r.spark:SetTexture(MEDIA .. "Spark")
	r.spark:SetBlendMode("ADD")
	r.spark:SetPoint("CENTER", r.fill, "RIGHT", 0, 0)      -- follows the fill (a secret value needs no maths)
	r.flame = r.bar:CreateTexture(nil, "OVERLAY", nil, 2)
	r.flame:SetTexture(MEDIA .. "Flame")
	r.flame:SetPoint("BOTTOM", r.fill, "BOTTOMRIGHT", -4, 0)
	r.flame:Hide()
	r.text = CreateFrame("Frame", nil, r)
	r.text:SetAllPoints()
	r.text:SetFrameLevel(r.bar:GetFrameLevel() + 3)
	r.name = FS(r.text, 15)
	r.name:SetJustifyH("LEFT")
	r.v1 = FS(r.text, 13)
	r.v1:SetJustifyH("RIGHT")
	r.v2 = FS(r.text, 13)
	r.v2:SetJustifyH("RIGHT")
	-- your own row: a gold wash and edge
	r.hl = r:CreateTexture(nil, "BORDER")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 0.75, 0.2, 0.14)
	r.hlEdge = {}
	for k = 1, 4 do r.hlEdge[k] = r:CreateTexture(nil, "OVERLAY") r.hlEdge[k]:SetColorTexture(1, 0.72, 0.18, 0.95) end
	r.hlEdge[1]:SetPoint("TOPLEFT") r.hlEdge[1]:SetPoint("TOPRIGHT") r.hlEdge[1]:SetHeight(1.5)
	r.hlEdge[2]:SetPoint("BOTTOMLEFT") r.hlEdge[2]:SetPoint("BOTTOMRIGHT") r.hlEdge[2]:SetHeight(1.5)
	r.hlEdge[3]:SetPoint("TOPLEFT") r.hlEdge[3]:SetPoint("BOTTOMLEFT") r.hlEdge[3]:SetWidth(1.5)
	r.hlEdge[4]:SetPoint("TOPRIGHT") r.hlEdge[4]:SetPoint("BOTTOMRIGHT") r.hlEdge[4]:SetWidth(1.5)
	r:Hide()
	rows[i] = r
	return r
end

local function SetSelf(r, on)
	r.hl:SetShown(on)
	for k = 1, 4 do r.hlEdge[k]:SetShown(on) end
end

-- lay a row out for the theme (once per theme change, not per refresh)
local function LayoutRow(r, th, width)
	local h = th.rowH
	r:SetSize(width, h)
	r.icon:ClearAllPoints()
	r.bar:ClearAllPoints()
	r.name:ClearAllPoints()
	r.v1:ClearAllPoints()
	r.v2:ClearAllPoints()
	if th.style == "thick" then
		r.panel:SetColorTexture(0, 0, 0, 0)
		r.icon:SetSize(h, h)
		r.icon:SetPoint("LEFT", 0, 0)
		r.bar:SetPoint("TOPLEFT", h + 4, -2)
		r.bar:SetPoint("BOTTOMRIGHT", -th.valueW, 2)
		r.name:SetPoint("LEFT", r.bar, "LEFT", 8, 0)
		r.name:SetPoint("RIGHT", r.bar, "RIGHT", -6, 0)
		r.v1:SetPoint("TOPRIGHT", 0, -2)
		r.v2:SetPoint("BOTTOMRIGHT", 0, 2)
		r.spark:SetSize(h * 1.3, h * 1.3)
		r.flame:SetSize(h * 1.9, h * 1.9)
	elseif th.style == "thin" then
		r.panel:SetColorTexture(0.06, 0.055, 0.05, 0.92)
		r.icon:SetSize(h - 8, h - 8)
		r.icon:SetPoint("LEFT", 5, 0)
		r.name:SetPoint("TOPLEFT", h + 2, -5)
		r.name:SetPoint("RIGHT", -th.valueW, 0)
		r.bar:SetPoint("BOTTOMLEFT", h + 2, 7)
		r.bar:SetPoint("RIGHT", -th.valueW, 0)
		r.bar:SetHeight(8)
		r.v1:SetPoint("TOPRIGHT", -8, -5)
		r.v2:SetPoint("BOTTOMRIGHT", -8, 5)
		r.spark:SetSize(18, 18)
	else -- compact (the ring's Top 3 panel)
		r.panel:SetColorTexture(0.08, 0.05, 0.12, 0.9)
		r.icon:SetSize(h - 10, h - 10)
		r.icon:SetPoint("LEFT", 5, 0)
		r.name:SetPoint("TOPLEFT", h, -6)
		r.name:SetPoint("RIGHT", -70, 0)
		r.v1:SetPoint("TOPRIGHT", -8, -6)
		r.bar:SetPoint("BOTTOMLEFT", h, 8)
		r.bar:SetPoint("RIGHT", -10, 0)
		r.bar:SetHeight(8)
		r.spark:SetSize(16, 16)
	end
	r.v2:SetShown(th.style ~= "compact")
	r.flame:Hide()
end

--------------------------------------------------------------------------------
-- build (once, when the meter is first turned on)
--------------------------------------------------------------------------------
function V.Build()
	if f then return f end
	f = CreateFrame("Frame", "ValhallaMeterFrame", UIParent)
	V.frame = f
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetSize(400, 260)
	f:Hide()
	f.bg = f:CreateTexture(nil, "BACKGROUND", nil, -2)
	f.bg:SetAllPoints()
	f.well = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	f.embers = Tex(f, "BORDER", "Embers")
	f.embers:SetBlendMode("ADD")
	f.embers:SetAllPoints()
	f.edges, f.glow = {}, {}
	for k = 1, 4 do
		f.edges[k] = f:CreateTexture(nil, "ARTWORK")
		f.glow[k] = f:CreateTexture(nil, "ARTWORK", nil, -1)
	end
	f.corners = {}
	local flips = { { 0, 1, 0, 1 }, { 1, 0, 0, 1 }, { 0, 1, 1, 0 }, { 1, 0, 1, 0 } }
	local pts = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" }
	for k = 1, 4 do
		local c = Tex(f, "OVERLAY", "Corner")
		c:SetTexCoord(unpack(flips[k]))
		c:SetSize(34, 34)
		c:SetPoint(pts[k], k % 2 == 1 and -6 or 6, k <= 2 and 6 or -6)
		f.corners[k] = c
	end
	f.emblemTop = Tex(f, "OVERLAY", "Emblem")
	f.emblemTop:SetSize(42, 42)
	f.emblemTop:SetPoint("CENTER", f, "TOP", 0, 4)
	f.emblemBottom = Tex(f, "OVERLAY", "Emblem")
	f.emblemBottom:SetSize(34, 34)
	f.emblemBottom:SetPoint("CENTER", f, "BOTTOM", 0, -2)
	f.header = f:CreateTexture(nil, "ARTWORK", nil, 1)
	f.title = FS(f, 20)
	f.title:SetShadowOffset(0, 0)
	f.clock = FS(f, 13)
	local Mx = M
	f.tabThreat = Button(f, L["Threat"], function() Mx().SetTab("threat") end)
	f.tabDps = Button(f, L["DPS"], function() Mx().SetTab("dps") end)
	f.sesCur = Button(f, L["Current"], function() Mx().SetSession("current") end)
	f.sesAll = Button(f, L["Overall"], function() Mx().SetSession("overall") end)
	f.list = CreateFrame("Frame", nil, f)
	f.pull = f:CreateTexture(nil, "OVERLAY", nil, 5)
	f.pull:SetColorTexture(0.9, 0.12, 0.1, 0.9)
	f.pull:SetWidth(2)
	f.pullGem = Tex(f, "OVERLAY", "Spark")
	f.pullGem:SetBlendMode("ADD")
	f.pullGem:SetVertexColor(1, 0.15, 0.1)
	f.pullGem:SetSize(22, 22)
	f.pullLabel = FS(f, 12)
	f.pullLabel:SetTextColor(0.95, 0.2, 0.15)
	f.footer = FS(f, 13)
	f.footer:SetTextColor(0.8, 0.78, 0.72)
	f.footerVal = FS(f, 16)
	f.footerVal:SetTextColor(1, 0.66, 0.2)
	f.empty = FS(f, 13)
	f.empty:SetTextColor(0.8, 0.78, 0.72)
	f.hint = FS(f, 11)
	f.hint:SetTextColor(0.4, 1, 0.4)
	f.hint:SetPoint("BOTTOM", f, "TOP", 0, 26)
	-- the Arcane Ring
	f.ring = CreateFrame("Frame", nil, f)
	f.ringGlow = Tex(f.ring, "BACKGROUND", "Glow")
	f.ringGlow:SetBlendMode("ADD")
	f.ringGlow:SetPoint("CENTER")
	f.ringTrack = Tex(f.ring, "BORDER", "RingTrack")
	f.ringTrack:SetPoint("CENTER")
	f.segs = {}
	for k = 1, NSEG do
		local s = Tex(f.ring, "ARTWORK", "RingSeg")
		s:SetPoint("CENTER")
		s:SetBlendMode("ADD")
		if s.SetRotation then s:SetRotation(-(k - 0.5) / NSEG * 2 * math.pi) end   -- clockwise from the top
		f.segs[k] = s
	end
	f.ringValue = FS(f.ring, 40)
	f.ringValue:SetPoint("CENTER", 0, 10)
	f.ringLabel = FS(f.ring, 15)
	f.ringLabel:SetPoint("TOP", f.ringValue, "BOTTOM", 0, -6)
	f.listPanel = f:CreateTexture(nil, "BACKGROUND", nil, 2)
	f.listTitle = FS(f, 13)
	for i = 1, MAX_ROWS do BuildRow(i) end
	-- moving (only while unlocked)
	f:SetMovable(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) if DB().locked == false then self:StartMoving() end end)
	f:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local point, _, relPoint, x, y = self:GetPoint(1)
		M().SavePos(point, relPoint, x, y)
	end)
	f:SetScript("OnUpdate", V.OnUpdate)
	return f
end

function V.Frame() return f end

--------------------------------------------------------------------------------
-- the theme, scale, place and lock (on any settings change)
--------------------------------------------------------------------------------
function V.ApplyAll()
	if not f then return end
	local db, th = DB(), Theme()
	V.applied = db.theme
	f:SetScale(db.scale or 1)
	local p = db.pos or {}
	f:ClearAllPoints()
	f:SetPoint(p.point or "CENTER", UIParent, p.relPoint or p.point or "CENTER", p.x or 360, p.y or 0)
	local unlocked = db.locked == false
	f:EnableMouse(unlocked)
	f.hint:SetText(unlocked and L["Unlocked: drag the meter to move it. Lock it on the Settings tab or with /vmeter lock."] or "")
	-- chrome
	if th.bg then
		f.bg:SetTexture(MEDIA .. th.bg)
		f.bg:SetVertexColor(th.bgTint[1], th.bgTint[2], th.bgTint[3])
	else
		f.bg:SetColorTexture(0, 0, 0, 0)
	end
	local w = th.well
	f.well:ClearAllPoints()
	f.well:SetPoint("TOPLEFT", 8, -(th.headerH + 6))
	f.well:SetPoint("BOTTOMRIGHT", -8, 8)
	f.well:SetColorTexture(w[1], w[2], w[3], w[4])
	f.embers:SetShown(th.embers and true or false)
	local e, ew = th.edge, th.edgeW
	local E = f.edges
	for k = 1, 4 do E[k]:ClearAllPoints() E[k]:SetColorTexture(e[1], e[2], e[3], 1) end
	E[1]:SetPoint("TOPLEFT") E[1]:SetPoint("TOPRIGHT") E[1]:SetHeight(ew)
	E[2]:SetPoint("BOTTOMLEFT") E[2]:SetPoint("BOTTOMRIGHT") E[2]:SetHeight(ew)
	E[3]:SetPoint("TOPLEFT") E[3]:SetPoint("BOTTOMLEFT") E[3]:SetWidth(ew)
	E[4]:SetPoint("TOPRIGHT") E[4]:SetPoint("BOTTOMRIGHT") E[4]:SetWidth(ew)
	local G = f.glow
	for k = 1, 4 do
		G[k]:ClearAllPoints()
		if th.edgeGlow then
			G[k]:SetColorTexture(th.edgeGlow[1], th.edgeGlow[2], th.edgeGlow[3], 0.35)
			G[k]:Show()
		else
			G[k]:Hide()
		end
	end
	G[1]:SetPoint("TOPLEFT", 0, -ew) G[1]:SetPoint("TOPRIGHT", 0, -ew) G[1]:SetHeight(2)
	G[2]:SetPoint("BOTTOMLEFT", 0, ew) G[2]:SetPoint("BOTTOMRIGHT", 0, ew) G[2]:SetHeight(2)
	G[3]:SetPoint("TOPLEFT", ew, 0) G[3]:SetPoint("BOTTOMLEFT", ew, 0) G[3]:SetWidth(2)
	G[4]:SetPoint("TOPRIGHT", -ew, 0) G[4]:SetPoint("BOTTOMRIGHT", -ew, 0) G[4]:SetWidth(2)
	for k = 1, 4 do f.corners[k]:SetShown(th.corners and true or false) end
	f.emblemTop:SetShown(th.emblem and true or false)
	f.emblemBottom:SetShown(th.emblem and true or false)
	-- header
	f.header:ClearAllPoints()
	if th.header then
		f.header:SetTexture(MEDIA .. th.header)
		f.header:SetVertexColor(th.headerTint[1], th.headerTint[2], th.headerTint[3])
		f.header:SetPoint("TOPLEFT", 14, -8)
		f.header:SetPoint("TOPRIGHT", -14, -8)
		f.header:SetHeight(th.headerH - 6)
		f.header:Show()
	else
		f.header:Hide()
	end
	f.title:SetFont(FONT, th.titleSize, th.style == "thick" and "" or "OUTLINE")
	f.title:SetTextColor(th.titleColor[1], th.titleColor[2], th.titleColor[3])
	f.title:ClearAllPoints()
	f.clock:ClearAllPoints()
	if th.ring then
		f.title:SetPoint("TOP", 0, -10)
	else
		f.title:SetPoint("TOP", f, "TOP", th.clock and -60 or 0, -8 - (th.headerH - 6) / 2 + 10)
		f.clock:SetPoint("RIGHT", f, "TOPRIGHT", -24, -8 - (th.headerH - 6) / 2 + 2)
	end
	f.clock:SetShown(th.clock and true or false)
	-- the header buttons
	local tabsY = -(th.headerH + 8)
	for _, b in ipairs({ f.tabThreat, f.tabDps, f.sesCur, f.sesAll }) do b:ClearAllPoints() b:SetSize(86, th.tabsH - 6) end
	if th.ring then
		f.tabThreat:SetPoint("TOPRIGHT", f, "TOP", -1, -30)
		f.tabDps:SetPoint("TOPLEFT", f, "TOP", 1, -30)
		f.sesCur:SetSize(64, th.tabsH - 8) f.sesAll:SetSize(64, th.tabsH - 8)
		f.sesAll:SetPoint("TOPRIGHT", -th.pad, -30)
		f.sesCur:SetPoint("RIGHT", f.sesAll, "LEFT", -2, 0)
	else
		f.tabThreat:SetPoint("TOPLEFT", th.pad, tabsY)
		f.tabDps:SetPoint("LEFT", f.tabThreat, "RIGHT", 4, 0)
		f.sesCur:SetSize(72, th.tabsH - 6) f.sesAll:SetSize(72, th.tabsH - 6)
		f.sesAll:SetPoint("TOPRIGHT", -th.pad, tabsY)
		f.sesCur:SetPoint("RIGHT", f.sesAll, "LEFT", -2, 0)
	end
	-- the list
	f.list:ClearAllPoints()
	local listW
	if th.ring then
		listW = th.listW
		f.list:SetPoint("TOPRIGHT", -th.pad, -96)
		f.list:SetSize(listW, 3 * (th.rowH + th.gap))
		f.listPanel:ClearAllPoints()
		f.listPanel:SetPoint("TOPLEFT", f.list, "TOPLEFT", -8, 34)
		f.listPanel:SetPoint("BOTTOMRIGHT", f.list, "BOTTOMRIGHT", 8, -8)
		f.listPanel:SetColorTexture(0.05, 0.03, 0.08, 0.9)
		f.listPanel:Show()
		f.listTitle:ClearAllPoints()
		f.listTitle:SetPoint("BOTTOM", f.list, "TOP", 0, 10)
		f.listTitle:SetTextColor(th.titleColor[1], th.titleColor[2], th.titleColor[3])
		f.listTitle:Show()
		f.ring:ClearAllPoints()
		f.ring:SetSize(th.ringSize, th.ringSize)
		f.ring:SetPoint("LEFT", th.pad, -14)
		f.ringTrack:SetSize(th.ringSize, th.ringSize)
		f.ringGlow:SetSize(th.ringSize * 1.25, th.ringSize * 1.25)
		local a = th.accent
		f.ringGlow:SetVertexColor(a[1], a[2], a[3])
		for k = 1, NSEG do f.segs[k]:SetSize(th.ringSize, th.ringSize) end
		f.ringLabel:SetTextColor(a[1], a[2], a[3])
		f.ring:Show()
		f:SetSize(th.width, th.height)
	else
		listW = th.width - 2 * th.pad
		f.list:SetPoint("TOPLEFT", th.pad, -(th.headerH + th.tabsH + 16))
		f.list:SetSize(listW, 10)
		f.listPanel:Hide()
		f.listTitle:Hide()
		f.ring:Hide()
	end
	for i = 1, MAX_ROWS do
		local r = rows[i]
		LayoutRow(r, th, listW)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", f.list, "TOPLEFT", 0, -(i - 1) * (th.rowH + th.gap))
	end
	f.footer:ClearAllPoints()
	f.footerVal:ClearAllPoints()
	f.footer:SetPoint("BOTTOMLEFT", th.pad + 4, 16)
	f.footerVal:SetPoint("BOTTOMRIGHT", -th.pad - 4, 14)
	f.empty:ClearAllPoints()
	f.empty:SetPoint("TOP", f.list, "TOP", 0, -10)
	shownRows = -1
end

function V.Show(alpha)
	if not f then return end
	f:SetAlpha(alpha or 1)
	if not f:IsShown() then f:Show() end
end

function V.Hide()
	if f and f:IsShown() then f:Hide() end
end

--------------------------------------------------------------------------------
-- drawing one refresh
--------------------------------------------------------------------------------
local function FindPlayer(p)
	for i = 1, p.n do if p.list[i].isPlayer then return p.list[i], i end end
end
V.FindPlayer = FindPlayer

-- which entries get a row: the top ones, and your own row pinned to the last slot when you are further down
local slots = {}
function V.Slots(p, max)
	local n = math.min(p.n, max)
	for i = 1, n do slots[i] = p.list[i] end
	if p.n > max then
		local me, at = FindPlayer(p)
		if me and at > max then slots[max] = me end
	end
	for i = n + 1, #slots do slots[i] = nil end
	return slots, n
end

-- the threat bar's full width: the pull line (110 / 130) or the top value, whichever is higher, plus a little room
function V.ThreatScale(p)
	local top = 100
	local first = p.list[1]
	if first and not first.secret and first.pct > top then top = first.pct end
	return math.max(top, p.pull or 110) * 1.04
end

local function FillRow(r, e, mode, p, th, maxV, rank)
	r.name:SetText(e.name or "")
	local cr, cg, cb = V.ClassColor(e.class)
	r.fill:SetVertexColor(cr, cg, cb)
	r.spark:SetVertexColor(cr, cg, cb)
	if th.style == "thick" then r.name:SetTextColor(1, 1, 1) else r.name:SetTextColor(cr, cg, cb) end
	local tc = V.ClassCoords(e.class)
	if tc then
		r.icon:SetTexture(CLASS_TEX)
		r.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
	else
		r.icon:SetTexture("Interface\\Icons\\Ability_Hunter_Pet_Assist")
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	if mode == "threat" then
		r.bar:SetMinMaxValues(0, maxV)
		if e.secret then
			r.bar:SetValue(e.pctSecret)
			r.v1:SetText(e.pctSecret)
			r.v2:SetText(D.Short(e.rawSecret))
			r.spark:Show()
		else
			r.bar:SetValue(e.pct)
			r.v1:SetText(string.format("%d%%", math.floor(e.pct + 0.5)))
			r.v2:SetText(D.Short(e.value))
			r.spark:SetShown(e.pct > 0)
		end
	else
		local mx = p.max
		if not D.IsSecret(mx) and (type(mx) ~= "number" or mx <= 0) then mx = 1 end
		r.bar:SetMinMaxValues(0, mx)
		r.bar:SetValue(e.amount or 0)
		r.v1:SetText(D.Short(e.amount))
		if th.style == "compact" then
			r.v1:SetText(D.Short(e.perSec))
		elseif D.IsSecret(e.perSec) then
			r.v2:SetText(D.Short(e.perSec))
		else
			r.v2:SetText(L["%s DPS"]:format(D.Commas(e.perSec)))
		end
		r.spark:SetShown(e.secret or (e.value or 0) > 0)
	end
	if not th.spark then r.spark:Hide() end
	if th.style == "thick" then
		r.v1:SetTextColor(cr, cg, cb)
		r.v2:SetTextColor(1, 0.95, 0.85)
	else
		r.v1:SetTextColor(0.95, 0.93, 0.88)
		r.v2:SetTextColor(0.8, 0.78, 0.72)
	end
	SetSelf(r, e.isPlayer)
	r.flame:SetShown(th.flame and rank == 1 and not e.secret and (e.value or 0) > 0)
end

function V.Render(p, mode)
	if not f then return end
	local th = Theme()
	if V.applied ~= DB().theme then V.ApplyAll() end
	local db = DB()
	PaintButton(f.tabThreat, mode == "threat", th)
	PaintButton(f.tabDps, mode == "dps", th)
	PaintButton(f.sesCur, db.session ~= "overall", th)
	PaintButton(f.sesAll, db.session == "overall", th)
	f.sesCur:SetShown(mode == "dps")
	f.sesAll:SetShown(mode == "dps")
	f.title:SetText(L[mode == "dps" and th.dpsTitle or th.title])
	local max = th.ring and 3 or MAX_ROWS
	local list, n = V.Slots(p, max)
	local maxV = (mode == "threat") and V.ThreatScale(p) or 1
	for i = 1, MAX_ROWS do
		local r = rows[i]
		if i <= n then
			FillRow(r, list[i], mode, p, th, maxV, i)
			r:Show()
		else
			r:Hide()
		end
	end
	-- empty states
	local empty = ""
	if n == 0 then
		if mode == "threat" then empty = L["No hostile target"]
		elseif p.unavailable then empty = L["The game's Damage Meter is not available"]
		else empty = L["No damage yet"] end
	end
	f.empty:SetText(empty)
	-- size to the rows (list looks)
	if not th.ring and shownRows ~= n then
		shownRows = n
		local rowsH = math.max(1, n) * (th.rowH + th.gap)
		local footerH = (th.footer == "always" or th.footer == "dps") and 34 or 12
		local pullH = (mode == "threat") and 22 or 0
		f:SetHeight(th.headerH + th.tabsH + 16 + rowsH + footerH + pullH + 8)
		f:SetWidth(th.width)
	end
	-- the pull-aggro line (threat, list looks)
	local showPull = mode == "threat" and not th.ring and n > 0
	f.pull:SetShown(showPull)
	f.pullGem:SetShown(showPull)
	f.pullLabel:SetShown(showPull)
	if showPull then
		local r1 = rows[1]
		local barLeft = (th.style == "thick") and (th.rowH + 4) or (th.rowH + 2)
		local barW = (th.width - 2 * th.pad) - barLeft - th.valueW
		local x = th.pad + barLeft + barW * (p.pull or 110) / maxV
		f.pull:ClearAllPoints()
		f.pull:SetPoint("TOP", f.list, "TOPLEFT", x - th.pad, 4)
		f.pull:SetHeight(n * (th.rowH + th.gap) + 8)
		f.pullGem:ClearAllPoints()
		f.pullGem:SetPoint("CENTER", f.pull, "BOTTOM", 0, 0)
		f.pullLabel:ClearAllPoints()
		f.pullLabel:SetPoint("TOP", f.pullGem, "BOTTOM", 0, 0)
		f.pullLabel:SetText(L["PULL AGGRO (%d%%)"]:format(p.pull or 110))
		V.pullX = x
		if r1 then V.pullFrac = (p.pull or 110) / maxV end
	end
	-- footer: group total (DPS), or Ember Forge's total in both tabs
	local showFooter = (th.footer == "always") or (th.footer == "dps" and mode == "dps")
	f.footer:SetShown(showFooter)
	f.footerVal:SetShown(showFooter)
	if showFooter then
		if mode == "dps" then
			local dps = p.groupDps
			f.footer:SetText(L["Group Total"])
			if D.IsSecret(p.total) or D.IsSecret(dps) then
				f.footerVal:SetText(D.Short(p.total))
			else
				f.footerVal:SetText(L["%s   %s DPS"]:format(D.Short(p.total or 0), D.Commas(dps or 0)))
			end
		else
			f.footer:SetText(L["Target"])
			f.footerVal:SetText(p.mob and (UnitName(p.mob) or "") or "")
		end
	end
	-- fight time (Ember Forge's header; DPS tab)
	if th.clock then
		local secs = p.duration
		if mode ~= "dps" then
			local d = D.dps
			secs = d and d.duration
		end
		f.clock:SetText(L["Fight Time: %s"]:format(D.Clock(secs)))
	end
	-- the ring
	if th.ring then V.RenderRing(p, mode, th) end
end

-- lit segments for a 0-100 share (over 100: all of them, turned red by the caller)
function V.SegmentsFor(pct)
	if type(pct) ~= "number" or D.IsSecret(pct) then return 0 end
	return math.max(0, math.min(NSEG, math.floor(pct / 100 * NSEG + 0.5)))
end

function V.RenderRing(p, mode, th)
	local me, at = FindPlayer(p)
	local share, label
	if mode == "threat" then
		f.listTitle:SetText(L["TOP THREAT"])
		label = L["Threat"]
		if me and me.secret then
			f.ringValue:SetText(me.pctSecret)
		elseif me then
			share = me.pct
			f.ringValue:SetText(string.format("%d%%", math.floor(share + 0.5)))
		else
			f.ringValue:SetText("--")
		end
	else
		f.listTitle:SetText(L["TOP DPS"])
		if me and p.plain and type(p.total) == "number" and p.total > 0 then
			share = me.value / p.total * 100
			label = L["DPS share"]
			f.ringValue:SetText(string.format("%d%%", math.floor(share + 0.5)))
		elseif at then
			-- secret amounts: your rank (never secret) fills the ring instead
			share = (p.n - at + 1) / p.n * 100
			label = L["DPS rank"]
			f.ringValue:SetText("#" .. at)
		else
			label = L["DPS"]
			f.ringValue:SetText("--")
		end
	end
	f.ringLabel:SetText(label)
	local lit = V.SegmentsFor(share)
	local a = th.accent
	local over = type(share) == "number" and share >= 100 and mode == "threat"
	for k = 1, NSEG do
		local s = f.segs[k]
		if k <= lit then
			if over then s:SetVertexColor(1, 0.25, 0.2, 1) else s:SetVertexColor(a[1], a[2], a[3], 1) end
		else
			s:SetVertexColor(0.22, 0.12, 0.34, 0.55)
		end
	end
	V.lit = lit
end

--------------------------------------------------------------------------------
-- the clock: visibility, throttled refresh, the flame and the glow (only while shown)
--------------------------------------------------------------------------------
local FLAME_FPS, FLAME_FRAMES = 8, 16
function V.OnUpdate(_, elapsed)
	local m = M()
	if not m then return end
	if m.Tick(elapsed) and f:IsShown() then
		local p, mode = m.Collect()
		V.Render(p, mode)
	end
	anim = anim + (elapsed or 0)
	local th = Theme()
	if th.flame then
		local r = rows[1]
		if r and r.flame:IsShown() then
			local fr = math.floor(anim * FLAME_FPS) % FLAME_FRAMES
			local c, rw = fr % 4, math.floor(fr / 4)
			r.flame:SetTexCoord(c * 0.25, c * 0.25 + 0.25, rw * 0.25, rw * 0.25 + 0.25)
		end
	end
	if th.ring then f.ringGlow:SetAlpha(0.55 + 0.25 * math.sin(anim * 2)) end
end
