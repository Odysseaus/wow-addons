-- Valhalla 1.2.88: the Threat & DPS Meter's frames and its looks (Meter/).
-- Art: Valhalla's own TGAs in Meter/Media, sliced from the HD concept art by tools/meter-art/bake_meter_art.py
-- (9-slice frames, separate skull emblems, parchment banner, tab plates, a textured bar strip tinted per class, a spark,
-- the red pull-line gem, painted class emblems; the game's round class icons only for a class without an emblem).
-- The spark draws additive (SetBlendMode "ADD"). The layout numbers live in Meter/Layout.lua, which the
-- box's preview renderer (tools/meter-art/preview.py) reads too. Plain frames only; rows are pooled and refilled.
--   Dungeon Fire: stone and gold frame, skull emblems, parchment header, thick class bars, the pull-aggro line
--     ending in a red gem.
--   Ember Forge: the iron frame, a fight-time plate, dark row panels with thin bars, your row lit in ember orange,
--     a group total footer.
--   Valhalla (alias Norse): Valhalla's own Norse window look (UI/Style.lua): the game's heavy bronze frame and
--     background atlases, corner brackets, dark iron tabs with a bronze edge (gold and glowing when chosen), a gold
--     Morpheus title over a dark band and a bronze rule.
-- Locked: the meter lets clicks through, except its tabs and the lock button. Unlocked: drag it by its header.
local _, ns = ...
local L = ns.L
local D = ns.MeterData
local LY = ns.MeterLayout

local V = {}
ns.MeterView = V

local MEDIA = "Interface\\AddOns\\Valhalla\\Meter\\Media\\"
local WHITE = "Interface\\Buttons\\WHITE8x8"
local CLASS_TEX = "Interface\\TargetingFrame\\UI-Classes-Circles"
local RESET_GLYPH = 0.78
local PETS_GLYPH = 1.0     -- 1.2.103: the pet icon fills its button
local PETS_INSET = 0.14    -- 1.2.104: the icon sits inside the edge
local PETS_GLOW = "Interface\\Buttons\\CheckButtonHilight"   -- 1.2.105: glow around the pets button when on
local PETS_GLOW_SCALE = 1.7
-- 1.2.104: the pets button's edge and backdrop per look: off = the look's normal button edge, on = its accent
V.PETS_EDGE = {
	VH = { off = { 0.69, 0.5, 0.25 }, on = { 1, 0.8, 0.35 }, bg = { 0.08, 0.07, 0.06, 0.92 } },      -- Norse iron: bronze edge, gold when chosen
	DF = { off = { 0.72, 0.56, 0.32 }, on = { 1, 0.86, 0.5 }, bg = { 0.07, 0.05, 0.03, 0.92 } },      -- Dungeon Fire: the tab plates' gold edge
	EF = { off = { 0.78, 0.72, 0.64 }, on = { 1, 0.55, 0.12 }, bg = { 0.05, 0.04, 0.035, 0.92 } },     -- Ember Forge: light iron edge, ember orange when on
}
local PETS_EDGE = V.PETS_EDGE
local PET_ICON = "Interface\\Icons\\Ability_Hunter_Pet_Assist"
local TITLE_FONT = "Fonts\\MORPHEUS.TTF"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local MAX_ROWS = 8
local TAB_ASPECT = 256 / 64                -- TabOn / TabOff texture width / height
local DPS_ROOM = 1.08                      -- DPS bars: the top one fills 1 / 1.08 of the track
local PULL_AT = 100                        -- scaled threat %: whoever reaches it takes aggro (the tank sits at 100)
V.MAX_ROWS, V.PULL_AT = MAX_ROWS, PULL_AT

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
-- the painted class emblems (Meter/Media/Class_<CLASS>.tga, gold-ringed); other classes: the game's class circles
V.EMBLEMS = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true, SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true }
function V.ClassEmblem(class)
	if class and V.EMBLEMS[class] then return MEDIA .. "Class_" .. class end
end
function V.ClassCoords(class)
	return (CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]) or COORDS[class]
end

-- each look: its layout (Meter/Layout.lua) plus colours
V.THEMES = {
	dungeonfire = {
		key = "dungeonfire", layout = LY.dungeonfire, style = "thick", frame = "DF", emblems = true, banner = true,
		title = "Threat Meter", dpsTitle = "DPS Meter", titleColor = { 0.17, 0.10, 0.04 }, titleShadow = { 1, 0.94, 0.78, 0.45 },
		litTex = "TabOn", litTint = { 1, 1, 1 }, offTint = { 1, 1, 1 }, emptyColor = { 0.93, 0.8, 0.55 },
		trackAlpha = 0.4, trackEdge = { 0.32, 0.25, 0.16, 0.45 }, selfColor = { 1, 0.78, 0.35 }, selfW = 1,
	},
	emberforge = {
		key = "emberforge", layout = LY.emberforge, style = "panel", frame = "EF", clock = true,
		title = "Threat Meter", dpsTitle = "DPS Meter", titleColor = { 0.93, 0.9, 0.85 }, titleShadow = { 0, 0, 0, 0.9 },
		litTex = "TabOn", litTint = { 1, 0.62, 0.36 }, offTint = { 0.8, 0.8, 0.8 }, emptyColor = { 1, 0.7, 0.35 },
		selfColor = { 1, 0.55, 0.12 }, selfW = 2,
	},
	valhalla = {
		key = "valhalla", layout = LY.valhalla, style = "thick", frame = "VH", tiles = true,
		title = "Threat Meter", dpsTitle = "DPS Meter", titleColor = { 1, 0.82, 0 }, titleShadow = { 0, 0, 0, 0.9 },
		emptyColor = { 1, 0.82, 0 }, trackEdge = { 0.5, 0.36, 0.18, 1 }, selfColor = { 1, 0.8, 0.35 }, selfW = 1,
	},
}

local f                         -- the meter
local rows = {}                 -- pooled rows
V.rows = rows

local function DB()
	local mod = ns:GetModule("meter")
	return (mod and mod.db) or {}
end
local function M() local mod = ns:GetModule("meter") return mod and mod.M end
-- 1.2.120: the pets button setting, per character
local function PetRowsOn() local m = M() if m and m.PetRowsOn then return m.PetRowsOn() end return DB().petRows == true end
local function Theme()
	local k = DB().theme
	if k == "norse" then k = "valhalla" end
	return V.THEMES[k] or V.THEMES.valhalla
end
V.Theme = Theme

--------------------------------------------------------------------------------
-- building blocks
--------------------------------------------------------------------------------
local function Tex(parent, layer, file, sub)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub)
	if file then t:SetTexture(MEDIA .. file) end
	return t
end

-- fonts: Morpheus for titles, Friz (bigger) for names and numbers; no heavy shadows
local function FS(parent, font, size, outline, layer)
	local s = parent:CreateFontString(nil, layer or "OVERLAY")
	s:SetFont(font or FONT, size or 12, outline and "OUTLINE" or "")
	s:SetShadowColor(0, 0, 0, 0)
	s:SetShadowOffset(0, 0)
	return s
end
local function SoftShadow(s, r, g, b, a)
	s:SetShadowColor(r or 0, g or 0, b or 0, a or 0.55)
	s:SetShadowOffset(1, -1)
end

-- a 9-slice: corners at full size, edges stretched between them, the centre filling the inside
local NINE = { "TL", "TR", "BL", "BR", "T", "B", "L", "R", "C" }
local function Nine(parent, layer, sub)
	local n = { parent = parent }
	for _, k in ipairs(NINE) do n[k] = parent:CreateTexture(nil, layer or "BORDER", nil, sub) end
	function n.Set(prefix, c, tint, alpha, center)
		for _, k in ipairs(NINE) do
			local t = n[k]
			t:SetTexture(MEDIA .. prefix .. "_" .. k)
			t:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, alpha or 1)
			t:ClearAllPoints()
		end
		n.TL:SetPoint("TOPLEFT") n.TL:SetSize(c, c)
		n.TR:SetPoint("TOPRIGHT") n.TR:SetSize(c, c)
		n.BL:SetPoint("BOTTOMLEFT") n.BL:SetSize(c, c)
		n.BR:SetPoint("BOTTOMRIGHT") n.BR:SetSize(c, c)
		n.T:SetPoint("TOPLEFT", c, 0) n.T:SetPoint("TOPRIGHT", -c, 0) n.T:SetHeight(c)
		n.B:SetPoint("BOTTOMLEFT", c, 0) n.B:SetPoint("BOTTOMRIGHT", -c, 0) n.B:SetHeight(c)
		n.L:SetPoint("TOPLEFT", 0, -c) n.L:SetPoint("BOTTOMLEFT", 0, c) n.L:SetWidth(c)
		n.R:SetPoint("TOPRIGHT", 0, -c) n.R:SetPoint("BOTTOMRIGHT", 0, c) n.R:SetWidth(c)
		n.C:SetPoint("TOPLEFT", c, -c) n.C:SetPoint("BOTTOMRIGHT", -c, c)
		n.C:SetShown(center ~= false)
		n.hasCenter = center ~= false
	end
	function n.Blend(mode) for _, k in ipairs(NINE) do n[k]:SetBlendMode(mode) end end
	function n.SetShown(on) for _, k in ipairs(NINE) do n[k]:SetShown(on and (k ~= "C" or n.hasCenter ~= false)) end end
	return n
end

-- a 3-slice (tab plates, the session plate): caps keep their shape, the middle stretches
local function Three(parent, layer, sub)
	local t = { l = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub), m = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub),
		r = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub) }
	function t.Set(file, cap, h, tint)
		local capw = h * TAB_ASPECT * cap
		for _, k in ipairs({ "l", "m", "r" }) do
			t[k]:SetTexture(MEDIA .. file)
			t[k]:SetVertexColor(tint and tint[1] or 1, tint and tint[2] or 1, tint and tint[3] or 1, 1)
			t[k]:ClearAllPoints()
		end
		t.l:SetTexCoord(0, cap, 0, 1) t.m:SetTexCoord(cap, 1 - cap, 0, 1) t.r:SetTexCoord(1 - cap, 1, 0, 1)
		t.l:SetPoint("TOPLEFT") t.l:SetPoint("BOTTOMLEFT") t.l:SetWidth(capw)
		t.r:SetPoint("TOPRIGHT") t.r:SetPoint("BOTTOMRIGHT") t.r:SetWidth(capw)
		t.m:SetPoint("TOPLEFT", t.l, "TOPRIGHT") t.m:SetPoint("BOTTOMRIGHT", t.r, "BOTTOMLEFT")
	end
	return t
end

-- Valhalla's look (UI/Style.lua, its Norse theme): colours and art names straight from ns.Style.THEMES.norse
local function NorseTheme()
	local S = ns.Style
	return S and S.THEMES and S.THEMES.norse or {
		iron = { top = { 0.25, 0.22, 0.19 }, bottom = { 0.10, 0.09, 0.08 } }, edge = { 0.69, 0.5, 0.25 }, edgeOn = { 1, 0.8, 0.35 },
		glow = { 1, 0.72, 0.25, 0.22 }, text = { 1, 0.82, 0 }, selected = { 1, 0.95, 0.72 }, dim = { 0.7, 0.62, 0.45 },
		frame = { border = "heavybronze-frame-basic-c60", corner = 0.3, cornerPx = 22, bg = "heavybronze-frame-background-c60",
			bracket = "heavybronze-horz-cornerbracket-%s-c60", bracketPx = 30, shade = 0.12 },
		tile = { 0.11, 0.1, 0.09, 0.95 }, panel = { edge = { 0.5, 0.36, 0.18 } }, titleFont = TITLE_FONT,
	}
end
V.NorseTheme = NorseTheme

local function Gradient(tex, top, bottom)
	tex:SetTexture(WHITE)
	local ok = false
	if tex.SetGradient and CreateColor then
		ok = pcall(tex.SetGradient, tex, "VERTICAL", CreateColor(bottom[1], bottom[2], bottom[3], 1), CreateColor(top[1], top[2], top[3], 1))
	end
	if not ok then tex:SetVertexColor((top[1] + bottom[1]) / 2, (top[2] + bottom[2]) / 2, (top[3] + bottom[3]) / 2, 1) end
end

local function IronParts(w)
	local p = { bg = w:CreateTexture(nil, "BACKGROUND", nil, -7), bevel = w:CreateTexture(nil, "BORDER", nil, 2),
		glow = w:CreateTexture(nil, "BORDER", nil, 3), e = {} }
	p.bg:SetAllPoints()
	p.bevel:SetTexture(WHITE)
	p.bevel:SetPoint("TOPLEFT", 2, -2) p.bevel:SetPoint("TOPRIGHT", -2, -2) p.bevel:SetHeight(1)
	p.bevel:SetVertexColor(1, 0.9, 0.7, 0.12)
	p.glow:SetTexture(WHITE)
	p.glow:SetPoint("TOPLEFT", 1, -1) p.glow:SetPoint("BOTTOMRIGHT", -1, 1)
	p.glow:SetBlendMode("ADD")
	for k = 1, 4 do p.e[k] = w:CreateTexture(nil, "BORDER", nil, 1) p.e[k]:SetTexture(WHITE) end
	p.e[1]:SetPoint("TOPLEFT") p.e[1]:SetPoint("TOPRIGHT") p.e[1]:SetHeight(1)
	p.e[2]:SetPoint("BOTTOMLEFT") p.e[2]:SetPoint("BOTTOMRIGHT") p.e[2]:SetHeight(1)
	p.e[3]:SetPoint("TOPLEFT") p.e[3]:SetPoint("BOTTOMLEFT") p.e[3]:SetWidth(1)
	p.e[4]:SetPoint("TOPRIGHT") p.e[4]:SetPoint("BOTTOMRIGHT") p.e[4]:SetWidth(1)
	function p.SetShown(on) p.bg:SetShown(on) p.bevel:SetShown(on) p.glow:SetShown(on and p.lit or false) for k = 1, 4 do p.e[k]:SetShown(on) end end
	p.SetShown(false)
	return p
end

-- Style.lua's Iron(): the chosen one a gold edge and a glow, the others dimmer
local function PaintIron(p, lit, dim)
	local th = NorseTheme()
	local top, bottom = th.iron.top, th.iron.bottom
	if dim then top, bottom = { top[1] * 0.7, top[2] * 0.7, top[3] * 0.7 }, { bottom[1] * 0.7, bottom[2] * 0.7, bottom[3] * 0.7 } end
	Gradient(p.bg, top, bottom)
	local e = lit and th.edgeOn or th.edge
	local k = dim and 0.6 or 1
	for i = 1, 4 do p.e[i]:SetVertexColor(e[1] * k, e[2] * k, e[3] * k, 1) end
	p.lit = lit and true or false
	p.glow:SetVertexColor(th.glow[1], th.glow[2], th.glow[3], th.glow[4] or 0.22)
	p.SetShown(true)
end

-- a tab on its plate (Threat / DPS)
local function Tab(parent, label, onClick)
	local b = CreateFrame("Button", nil, parent)
	b.plate = Three(b, "BACKGROUND")
	b.iron = IronParts(b)
	b.text = FS(b, FONT, 14, false)
	b.text:SetPoint("CENTER", 0, 1)
	b.text:SetText(label)
	b:SetScript("OnClick", onClick)
	b:EnableMouse(true)
	return b
end

-- lit tab: white with a thin outline (legible on gold); unlit: gold with a light shadow
local function ShowPlate(t, on) for _, k in ipairs({ "l", "m", "r" }) do t[k]:SetShown(on) end end
local function PaintTab(b, on, th, size)
	local T = th.layout.tabs
	if th.frame == "VH" then
		-- Valhalla: its iron tab; the chosen one a gold edge and glow; labels in its gold / selected colours
		ShowPlate(b.plate, false)
		PaintIron(b.iron, on, not on)
		local nt = NorseTheme()
		local c = on and nt.selected or nt.dim
		b.text:SetFont(nt.titleFont or TITLE_FONT, size or T.text, "")
		b.text:SetTextColor(c[1], c[2], c[3])
		SoftShadow(b.text, 0, 0, 0, 0.8)
		return
	end
	b.iron.SetShown(false)
	ShowPlate(b.plate, true)
	b.plate.Set(on and th.litTex or "TabOff", T.cap, T.h, on and th.litTint or th.offTint)
	b.text:SetFont(FONT, size or T.text, on and "OUTLINE" or "")
	if on then
		b.text:SetTextColor(1, 1, 1)
		b.text:SetShadowColor(0, 0, 0, 0)
	else
		b.text:SetTextColor(1, 0.82, 0.45)
		SoftShadow(b.text)
	end
end

--------------------------------------------------------------------------------
-- rows
--------------------------------------------------------------------------------
local function Line(parent, layer)
	local t = parent:CreateTexture(nil, layer or "OVERLAY")
	t:SetTexture(WHITE)
	return t
end

local function BuildRow(i)
	local r = CreateFrame("Frame", nil, f.list)
	r:EnableMouse(false)
	r.panel = Nine(r, "BACKGROUND", 0)          -- Ember Forge's row panel
	r.panelInk = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	r.panelInk:SetTexture(WHITE)
	r.self = {}                                 -- your row's outline, in the look's colour (every look)
	for k = 1, 8 do r.self[k] = Line(r, "BORDER") end
	r.selfGlow = r:CreateTexture(nil, "BACKGROUND", nil, 3)   -- and a soft additive glow over it
	r.selfGlow:SetTexture(WHITE)
	r.selfGlow:SetBlendMode("ADD")
	r.selfGlow:SetPoint("TOPLEFT", 2, -2) r.selfGlow:SetPoint("BOTTOMRIGHT", -2, 2)
	r.selfGlow:Hide()
	r.tile = r:CreateTexture(nil, "BACKGROUND", nil, -1)  -- Valhalla's row tile
	r.tile:SetTexture(WHITE)
	r.tile:SetAllPoints()
	r.icon = r:CreateTexture(nil, "ARTWORK", nil, 1)
	r.trackEdge = r:CreateTexture(nil, "ARTWORK", nil, -2)
	r.trackEdge:SetTexture(WHITE)
	r.trackEdge:SetVertexColor(0.32, 0.25, 0.16, 0.9)
	r.track = r:CreateTexture(nil, "ARTWORK", nil, -1)
	r.track:SetTexture(WHITE)
	r.track:SetVertexColor(0, 0, 0, 0.92)
	r.bar = CreateFrame("StatusBar", nil, r)
	r.bar:SetStatusBarTexture(MEDIA .. "BarFill")
	r.bar:SetMinMaxValues(0, 1)
	r.bar:SetValue(0)
	r.fx = CreateFrame("Frame", nil, r)          -- the spark above the bar
	r.fx:SetAllPoints(r)
	r.fx:SetFrameLevel(r.bar:GetFrameLevel() + 2)
	local tip = r.bar:GetStatusBarTexture()
	r.spark = Tex(r.fx, "OVERLAY", "Spark")
	r.spark:SetBlendMode("ADD")
	r.spark:SetPoint("CENTER", tip, "RIGHT", 0, 0)
	r.name = FS(r.fx, FONT, 15, true)
	r.name:SetJustifyH("LEFT")
	r.v1 = FS(r.fx, FONT, 17, true)
	r.v1:SetJustifyH("RIGHT")
	r.v2 = FS(r.fx, FONT, 13, true)
	r.v2:SetJustifyH("RIGHT")
	r.index = i
	r:Hide()
	return r
end

local function SetSelf(r, on)
	for k = 1, 8 do r.self[k]:SetShown(on) end
	r.selfGlow:SetShown(on)
end
V.SELF_GLOW = 0.1

-- your row's outline in the look's colour (Ember Forge: ember orange, 2 px; the others 1 px) with a softer 4 px
-- one outside it, and a faint glow over the row
local function LayoutSelf(r, th)
	local s = r.self
	local c = th.selfColor or { 1, 0.8, 0.35 }
	local lw = th.selfW or 1
	for k = 1, 8 do s[k]:ClearAllPoints() end
	r.selfGlow:SetVertexColor(c[1], c[2], c[3], V.SELF_GLOW)
	local function Edge(a, b, inset, w, alpha)
		a:SetVertexColor(c[1], c[2], c[3], alpha) b:SetVertexColor(c[1], c[2], c[3], alpha)
		return a, b, inset, w
	end
	for pass = 0, 1 do
		local o = (pass == 0) and 2 or 0
		local w = (pass == 0) and lw or 4
		local alpha = (pass == 0) and 1 or 0.3
		local t, b, l, rt = s[1 + pass * 4], s[2 + pass * 4], s[3 + pass * 4], s[4 + pass * 4]
		Edge(t, b, o, w, alpha) Edge(l, rt, o, w, alpha)
		t:SetPoint("TOPLEFT", o, -o) t:SetPoint("TOPRIGHT", -o, -o) t:SetHeight(w)
		b:SetPoint("BOTTOMLEFT", o, o) b:SetPoint("BOTTOMRIGHT", -o, o) b:SetHeight(w)
		l:SetPoint("TOPLEFT", o, -o) l:SetPoint("BOTTOMLEFT", o, o) l:SetWidth(w)
		rt:SetPoint("TOPRIGHT", -o, -o) rt:SetPoint("BOTTOMRIGHT", -o, o) rt:SetWidth(w)
	end
end

local function Font(s, font, size, outline)
	s:SetFont(font, size, outline and "OUTLINE" or "")
end

-- a row's pieces for the current look; width: the meter's width
local function LayoutRow(r, th, W)
	local R = th.layout.rows
	local style = th.style
	for _, k in ipairs({ "icon", "track", "trackEdge", "bar", "name", "v1", "v2", "panelInk" }) do r[k]:ClearAllPoints() end
	r.tile:SetShown(th.tiles == true)
	r:SetHeight(R.h)
	r.panel.SetShown(style == "panel")
	r.panelInk:SetShown(style == "panel")
	r.trackEdge:SetShown(style == "thick")
	r.icon:SetSize(R.icon, R.icon)
	r.spark:SetSize(R.spark or 24, R.spark or 24)
	if style == "thick" then
		-- Dungeon Fire: icon, a thick bar with the name inside, % and raw threat to the right
		local barX = R.ring + 8
		local barW = W - R.x - R.right - R.valueW - barX
		r:SetWidth(W - R.x - R.right)
		r.icon:SetPoint("CENTER", r, "LEFT", R.ring / 2, 0)
		r.track:SetPoint("LEFT", barX, 0) r.track:SetSize(barW, R.barH)
		r.trackEdge:SetPoint("TOPLEFT", r.track, -1, 1) r.trackEdge:SetPoint("BOTTOMRIGHT", r.track, 1, -1)
		local te = th.trackEdge or { 0.32, 0.25, 0.16, 0.9 }
		r.trackEdge:SetVertexColor(te[1], te[2], te[3], te[4] or 1)
		r.track:SetVertexColor(0, 0, 0, th.trackAlpha or 0.92)   -- (Dungeon Fire: a light track, the bar carries the row)
		r.bar:SetPoint("TOPLEFT", r.track, 1, -1) r.bar:SetPoint("BOTTOMRIGHT", r.track, -1, 1)
		r.name:SetPoint("LEFT", r.track, "LEFT", 10, 0)
		r.name:SetPoint("RIGHT", r.track, "RIGHT", -6, 0)
		Font(r.name, FONT, R.name, true)
		Font(r.v1, FONT, R.pct, true) Font(r.v2, FONT, R.raw, true)
		r.v1:SetPoint("BOTTOMRIGHT", r, "RIGHT", -6, 1)   -- (inside your row's outline)
		r.v2:SetPoint("TOPRIGHT", r, "RIGHT", -6, -2)
		r.barX, r.barW = barX, barW
	elseif style == "panel" then
		-- Ember Forge: a dark panel; name over a thin bar; total and per-second to the right
		local w = W - 2 * R.x
		r:SetWidth(w)
		r.panel.Set("EF", R.panelCorner, { 0.75, 0.75, 0.75 }, 1)
		r.panelInk:SetPoint("TOPLEFT", 4, -4) r.panelInk:SetPoint("BOTTOMRIGHT", -4, 4)
		r.panelInk:SetVertexColor(0.03, 0.025, 0.02, 0.85)
		r.track:SetVertexColor(0, 0, 0, 0.92)
		r.icon:SetPoint("CENTER", r, "LEFT", 10 + R.ring / 2, 0)
		local nx = 18 + R.ring
		local bw = w - 12 - R.valueW - nx
		r.track:SetPoint("TOPLEFT", r, "LEFT", nx, -6) r.track:SetSize(bw, R.barH)
		r.bar:SetAllPoints(r.track)
		r.name:SetPoint("BOTTOMLEFT", r, "LEFT", nx, 0)
		r.name:SetWidth(bw)
		Font(r.name, FONT, R.name, true)
		Font(r.v1, FONT, R.pct, true) Font(r.v2, FONT, R.raw, true)
		r.v1:SetPoint("BOTTOMRIGHT", r, "RIGHT", -14, 1)
		r.v2:SetPoint("TOPRIGHT", r, "RIGHT", -14, -2)
		r.barX, r.barW = nx, bw
	end
	LayoutSelf(r, th)
end

--------------------------------------------------------------------------------
-- the meter
--------------------------------------------------------------------------------
local function Pos()
	local p = DB().pos or {}
	f:ClearAllPoints()
	f:SetPoint(p.point or "CENTER", UIParent, p.relPoint or p.point or "CENTER", p.x or 360, p.y or 0)
end

-- 1.2.106: tooltips on the meter header buttons (pets, reset, padlock) wait 2 seconds, in every look.
-- Each hover gets a new token; the timer shows the tooltip only if that hover is still the current one and the
-- mouse is still over the same button. Leaving the button cancels it, so an old timer never shows a stale tooltip.
V.TIP_DELAY = 2.0
local tipToken = 0
function V.HeaderTipEnter(btn, show)
	tipToken = tipToken + 1
	local token = tipToken
	btn.tipToken = token
	local function fire()
		if btn.tipToken ~= token then return end
		if btn.IsMouseOver and not btn:IsMouseOver() then btn.tipToken = nil return end
		if not GameTooltip then return end
		show()
	end
	if C_Timer and C_Timer.After then C_Timer.After(V.TIP_DELAY, fire) else fire() end
end
function V.HeaderTipLeave(btn)
	btn.tipToken = nil
	if GameTooltip then GameTooltip:Hide() end
end

function V.Build()
	if f then return f end
	f = CreateFrame("Frame", "ValhallaMeter", UIParent)
	f:SetFrameStrata("MEDIUM")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(false)                       -- clicks pass through; only the header (unlocked), tabs and lock take them
	f:SetSize(430, 300)
	f:Hide()

	f.df = Nine(f, "BORDER", 0)
	f.ef = Nine(f, "BORDER", 0)
	f.efg = Nine(f, "BORDER", 1)                -- Ember Forge's cracks again, additive: they glow
	f.efEmblem = Tex(f, "ARTWORK", "Class_WARRIOR", 3)   -- the lion, Ember Forge's header emblem
	-- Valhalla: its heavy bronze 9-slice, background, brackets, title band and rule (built once, art set in ApplyAll)
	f.vh = { bg = f:CreateTexture(nil, "BACKGROUND", nil, -8), shade = f:CreateTexture(nil, "BACKGROUND", nil, -7),
		band = f:CreateTexture(nil, "BACKGROUND", nil, -6), rule = f:CreateTexture(nil, "BORDER", nil, 0), n = {}, k = {} }
	for i = 1, 8 do f.vh.n[i] = f:CreateTexture(nil, "BORDER", nil, -2) end
	for _, k in ipairs({ "tl", "tr", "bl", "br" }) do f.vh.k[k] = f:CreateTexture(nil, "OVERLAY", nil, 6) end
	f.embTop = Tex(f, "ARTWORK", "DF_EmblemTop", 3)
	f.embBot = Tex(f, "ARTWORK", "DF_EmblemBottom", 3)
	f.banner = Tex(f, "ARTWORK", "Banner", 0)
	f.title = FS(f, TITLE_FONT, 22, false)

	-- the header: drag here while unlocked
	f.header = CreateFrame("Frame", nil, f)
	f.header:SetPoint("TOPLEFT") f.header:SetPoint("TOPRIGHT")
	f.header:SetHeight(64)
	f.header:RegisterForDrag("LeftButton")
	f.header:SetScript("OnDragStart", function() if DB().locked == false then f:StartMoving() end end)
	f.header:SetScript("OnDragStop", function()
		f:StopMovingOrSizing()
		local point, _, relPoint, x, y = f:GetPoint()
		local m = M()
		if m then m.SavePos(point, relPoint, x, y) end
	end)

	-- the lock button
	f.lock = CreateFrame("Button", nil, f)
	f.lock:SetFrameLevel(f.header:GetFrameLevel() + 3)
	f.lock.icon = Tex(f.lock, "ARTWORK", "Locked")
	f.lock.icon:SetAllPoints()
	f.lock:EnableMouse(true)
	f.lock:SetScript("OnClick", function() local m = M() if m then m.SetLocked(DB().locked == false) end end)
	f.lock:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 0.8)
		V.HeaderTipEnter(self, function()
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if DB().locked == false then
			GameTooltip:AddLine(L["Unlocked"], 1, 0.82, 0)
			GameTooltip:AddLine(L["Drag the meter by its header. Click to lock it in place."], 1, 1, 1, true)
		else
			GameTooltip:AddLine(L["Locked"], 1, 0.82, 0)
			GameTooltip:AddLine(L["Clicks pass through the meter (except its tabs). Click to unlock and move it."], 1, 1, 1, true)
		end
		GameTooltip:Show()
		end)
	end)
	f.lock:SetScript("OnLeave", function(self) self.icon:SetVertexColor(1, 1, 1) V.HeaderTipLeave(self) end)

	-- 1.2.98: the reset button, top left of the header: clears the game's Damage Meter data (Current and Overall)
	f.reset = CreateFrame("Button", nil, f)
	f.reset:SetFrameLevel(f.header:GetFrameLevel() + 3)
	f.reset.icon = f.reset:CreateTexture(nil, "ARTWORK")
	-- 1.2.101: Blizzard's refresh arrow, which fills its texture. The old rotation button was a small arrow inside a
	-- dark square, so its visible arrow was only about a fifth of the button's height (the padlock's glyph is ~72%).
	-- The arrow is drawn at 78% of the button, centred: its visible height then matches the padlock's.
	f.reset.icon:SetPoint("CENTER", f.reset, "CENTER", 0, 0)
	f.reset.icon:SetTexture("Interface\\Buttons\\UI-RefreshButton")
	f.reset:EnableMouse(true)
	f.reset:SetScript("OnClick", function() local m = M() if m then m.ResetData() end end)
	f.reset:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 0.8)
		V.HeaderTipEnter(self, function()
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Reset Overall meter data"], 1, 0.82, 0)
		local m = M()
		if InCombatLockdown and InCombatLockdown() then
			GameTooltip:AddLine(L["Not in combat. The Overall meter data is cleared when combat ends."], 1, 1, 1, true)
		else
			GameTooltip:AddLine(L["Clears the Overall meter data (and the Current fight view with it)."], 1, 1, 1, true)
		end
		if m and not m.CanReset() then GameTooltip:AddLine(L["The game's Damage Meter can't be reset here."], 1, 0.3, 0.3, true) end
		GameTooltip:Show()
		end)
	end)
	f.reset:SetScript("OnLeave", function(self) self.icon:SetVertexColor(1, 1, 1) V.HeaderTipLeave(self) end)

	-- pets button (1.2.103): left of the padlock, same size; toggles pets/minions as their own rows
	f.pets = CreateFrame("Button", nil, f)
	f.pets:SetFrameLevel(f.header:GetFrameLevel() + 3)
	f.pets.icon = f.pets:CreateTexture(nil, "ARTWORK")
	f.pets.icon:SetPoint("CENTER", f.pets, "CENTER", 0, 0)
	f.pets.icon:SetTexture(PET_ICON)
	f.pets.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- 1.2.104: a visible edge in each look's button style, with a dark backdrop, so the button shows when off
	-- 1.2.105: glow when on (Blizzard's square checkbox highlight, additive), in the look's accent colour
	f.pets.glow = f.pets:CreateTexture(nil, "OVERLAY")
	f.pets.glow:SetTexture(PETS_GLOW)
	f.pets.glow:SetBlendMode("ADD")
	f.pets.glow:SetPoint("CENTER", f.pets, "CENTER", 0, 0)
	f.pets.bg = f.pets:CreateTexture(nil, "BACKGROUND")
	f.pets.bg:SetTexture(WHITE)
	f.pets.bg:SetPoint("TOPLEFT", 1, -1) f.pets.bg:SetPoint("BOTTOMRIGHT", -1, 1)
	f.pets.edge = {}
	for k = 1, 4 do f.pets.edge[k] = f.pets:CreateTexture(nil, "BORDER") f.pets.edge[k]:SetTexture(WHITE) end
	f.pets.edge[1]:SetPoint("TOPLEFT") f.pets.edge[1]:SetPoint("TOPRIGHT") f.pets.edge[1]:SetHeight(1)
	f.pets.edge[2]:SetPoint("BOTTOMLEFT") f.pets.edge[2]:SetPoint("BOTTOMRIGHT") f.pets.edge[2]:SetHeight(1)
	f.pets.edge[3]:SetPoint("TOPLEFT") f.pets.edge[3]:SetPoint("BOTTOMLEFT") f.pets.edge[3]:SetWidth(1)
	f.pets.edge[4]:SetPoint("TOPRIGHT") f.pets.edge[4]:SetPoint("BOTTOMRIGHT") f.pets.edge[4]:SetWidth(1)
	f.pets:EnableMouse(true)
	f.pets:SetScript("OnClick", function() local m = M() if m and m.SetPetRows then m.SetPetRows(PetRowsOn() ~= true) end end)
	f.pets:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 0.8)
		V.HeaderTipEnter(self, function()
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Pets and minions"], 1, 0.82, 0)
		if PetRowsOn() == true then
			GameTooltip:AddLine(L["On: pets and minions get their own row on the Threat tab."], 1, 1, 1, true)
		else
			GameTooltip:AddLine(L["Off: pets count in their owner's row on the Threat tab."], 1, 1, 1, true)
		end
		GameTooltip:AddLine(L["The DPS tab always shows pets in their owner's row."], 1, 1, 1, true)
		GameTooltip:AddLine(L["Click to switch."], 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
		end)
	end)
	f.pets:SetScript("OnLeave", function(self) V.ApplyPets() V.HeaderTipLeave(self) end)

	-- tabs and the Current / Overall plate
	local function Click(fn) return function() local m = M() if m then fn(m) end end end
	f.tabThreat = Tab(f, L["Threat"], Click(function(m) m.SetTab("threat") end))
	f.tabDps = Tab(f, L["DPS"], Click(function(m) m.SetTab("dps") end))
	f.ses = CreateFrame("Frame", nil, f)
	f.ses.plate = Three(f.ses, "BACKGROUND")
	f.ses.iron = IronParts(f.ses)
	f.ses.div = Line(f.ses, "ARTWORK")
	f.ses.div:SetVertexColor(0.55, 0.45, 0.3, 0.8)
	f.sesCur = CreateFrame("Button", nil, f.ses)
	f.sesAll = CreateFrame("Button", nil, f.ses)
	for _, b in ipairs({ f.sesCur, f.sesAll }) do
		b.text = FS(b, FONT, 12, false)
		b.text:SetPoint("CENTER")
		b:EnableMouse(true)
	end
	f.sesCur.text:SetText(L["Current"])
	f.sesAll.text:SetText(L["Overall"])
	for _, w in ipairs({ f.tabThreat, f.tabDps, f.ses }) do w:SetFrameLevel(f.header:GetFrameLevel() + 2) end
	f.sesCur:SetScript("OnClick", Click(function(m) m.SetSession("current") end))
	f.sesAll:SetScript("OnClick", Click(function(m) m.SetSession("overall") end))

	-- Ember Forge's fight-time plate
	f.clockPlate = CreateFrame("Frame", nil, f)
	f.clockPlate.plate = Three(f.clockPlate, "BACKGROUND")
	f.clockLabel = FS(f.clockPlate, FONT, 13, false)
	f.clock = FS(f.clockPlate, FONT, 14, false)
	f.clockLabel:SetTextColor(0.8, 0.78, 0.72)
	f.clock:SetTextColor(1, 0.72, 0.25)
	f.clockLabel:SetPoint("RIGHT", f.clockPlate, "CENTER", 16, 0)
	f.clock:SetPoint("LEFT", f.clockPlate, "CENTER", 20, 0)

	-- the list
	f.list = CreateFrame("Frame", nil, f)
	f.list:SetPoint("TOPLEFT") f.list:SetPoint("BOTTOMRIGHT")
	for i = 1, MAX_ROWS do rows[i] = BuildRow(i) end

	-- the pull-aggro line
	f.over = CreateFrame("Frame", nil, f)
	f.over:SetAllPoints()
	f.over:SetFrameLevel(f.list:GetFrameLevel() + 6)
	f.pull = Line(f.over, "ARTWORK")
	f.pull:SetVertexColor(0.85, 0.08, 0.05, 0.9)
	f.pull:SetWidth(2)
	f.pullGlow = Tex(f.over, "OVERLAY", "Spark", 1)   -- the gem's red glow
	f.pullGlow:SetBlendMode("ADD")
	f.pullGlow:SetVertexColor(1, 0.15, 0.1)
	f.pullGlow:SetSize(40, 40)
	f.pullGem = Tex(f.over, "OVERLAY", "Gem", 2)       -- the red gem at the foot of the line
	f.pullGem:SetSize(22, 22)
	f.pullLabel = FS(f.over, FONT, 12, false)
	f.pullLabel:SetTextColor(1, 0.22, 0.16)
	SoftShadow(f.pullLabel, 0, 0, 0, 0.8)

	-- footer (group total) and the empty state
	f.footer = FS(f.over, FONT, 13, false)
	f.footerVal = FS(f.over, FONT, 17, true)
	f.empty = FS(f.over, TITLE_FONT, 16, false)
	SoftShadow(f.empty, 0, 0, 0, 0.8)
	f.hint = FS(f.over, FONT, 12, false)
	f.hint:SetTextColor(0.66, 0.62, 0.56)

	f:SetScript("OnUpdate", V.OnUpdate)
	Pos()
	return f
end

function V.Frame() return f end

-- the lock button's look, and which parts take the mouse: locked = click-through except tabs and the lock
-- the reset button: greyed while it can't be used (in combat, or no reset call in this client)
function V.ApplyReset()
	if not f or not f.reset then return end
	local m = M()
	local ok = m and m.ResetAllowed and m.ResetAllowed()
	if ok then f.reset.icon:SetDesaturated(false) f.reset:SetAlpha(1)
	else f.reset.icon:SetDesaturated(true) f.reset:SetAlpha(0.5) end
end

function V.ApplyPets()
	if not f or not f.pets then return end
	local on = PetRowsOn() == true
	if f.pets.icon.SetDesaturated then f.pets.icon:SetDesaturated(not on) end
	-- 1.2.104: off: the button stays fully visible (edge + backdrop); only the icon is desaturated and a little dimmer
	f.pets:SetAlpha(1)
	if on then f.pets.icon:SetVertexColor(1, 1, 1) else f.pets.icon:SetVertexColor(0.85, 0.85, 0.85) end
	local E = PETS_EDGE[Theme().frame] or PETS_EDGE.VH
	local c = on and E.on or E.off
	if f.pets.edge then for k = 1, 4 do f.pets.edge[k]:SetVertexColor(c[1], c[2], c[3], 1) end end
	if f.pets.bg then f.pets.bg:SetVertexColor(E.bg[1], E.bg[2], E.bg[3], E.bg[4] or 0.9) end
	if f.pets.glow then
		f.pets.glow:SetVertexColor(E.on[1], E.on[2], E.on[3], 1)
		f.pets.glow:SetShown(on)
	end
end

function V.ApplyLock()
	if not f then return end
	local locked = DB().locked ~= false
	f.lock.icon:SetTexture(MEDIA .. (locked and "Locked" or "Unlocked"))
	f.header:EnableMouse(not locked)
	f:EnableMouse(false)
end

local function Corner(point, anchor, lk)
	f.lock:ClearAllPoints()
	f.lock:SetSize(lk.size, lk.size)
	f.lock:SetPoint("CENTER", f, point, lk.x, lk.y)
end

-- Valhalla's frame, as UI/Style.lua paints its Norse windows: the heavy bronze background (a light shade over it),
-- the heavy bronze border cut in a 9-slice, corner brackets, a dark title band and a bronze rule under the title
local VH_SPOTS = { { 1, 1 }, { 2, 1 }, { 3, 1 }, { 1, 2 }, { 3, 2 }, { 1, 3 }, { 2, 3 }, { 3, 3 } }
local function Art(tex, name, fallback)
	local S = ns.Style
	if S and S.Art then return S.Art(tex, name, fallback) end
	tex:SetTexture(WHITE)
	local c = fallback or { 0.1, 0.08, 0.06, 1 }
	tex:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
	return false
end
local function Sub(tex, name, x0, x1, y0, y1)
	local S = ns.Style
	return S and S.Sub and S.Sub(tex, name, x0, x1, y0, y1) or false
end
function V.ApplyValhallaFrame(th)
	local on = th.frame == "VH"
	local v = f.vh
	for _, t in ipairs({ v.bg, v.shade, v.band, v.rule }) do t:SetShown(on) end
	for i = 1, 8 do v.n[i]:SetShown(on) end
	for _, t in pairs(v.k) do t:SetShown(on) end
	if not on then return end
	local T = th.layout
	local nt = NorseTheme()
	local fr = nt.frame
	local i0 = T.inset or 4
	v.bg:ClearAllPoints() v.bg:SetPoint("TOPLEFT", i0, -i0) v.bg:SetPoint("BOTTOMRIGHT", -i0, i0)
	Art(v.bg, fr.bg, { 0.1, 0.09, 0.08, 1 })
	v.shade:ClearAllPoints() v.shade:SetAllPoints(v.bg)
	v.shade:SetTexture(WHITE) v.shade:SetVertexColor(0, 0, 0, fr.shade or 0.12)
	v.band:ClearAllPoints() v.band:SetPoint("TOPLEFT", i0, -i0) v.band:SetPoint("TOPRIGHT", -i0, -i0) v.band:SetHeight(T.header.rule - i0 - 2)
	v.band:SetTexture(WHITE) v.band:SetVertexColor(0, 0, 0, 0.35)
	v.rule:ClearAllPoints() v.rule:SetPoint("TOPLEFT", 14, -T.header.rule) v.rule:SetPoint("TOPRIGHT", -14, -T.header.rule) v.rule:SetHeight(1)
	v.rule:SetTexture(WHITE) v.rule:SetVertexColor(nt.edge[1], nt.edge[2], nt.edge[3], 0.8)
	local c, s = fr.corner or 0.3, T.cornerPx or fr.cornerPx or 22
	local cut = { 0, c, 1 - c, 1 }
	for i, sp in ipairs(VH_SPOTS) do
		local t, x, y = v.n[i], sp[1], sp[2]
		t:ClearAllPoints()
		if x == 1 then t:SetPoint("LEFT", f, "LEFT", -4, 0) end
		if x == 3 then t:SetPoint("RIGHT", f, "RIGHT", 4, 0) end
		if y == 1 then t:SetPoint("TOP", f, "TOP", 0, 4) end
		if y == 3 then t:SetPoint("BOTTOM", f, "BOTTOM", 0, -4) end
		if x == 2 then t:SetPoint("LEFT", f, "LEFT", s - 4, 0) t:SetPoint("RIGHT", f, "RIGHT", -s + 4, 0) else t:SetWidth(s) end
		if y == 2 then t:SetPoint("TOP", f, "TOP", 0, -s + 4) t:SetPoint("BOTTOM", f, "BOTTOM", 0, s - 4) else t:SetHeight(s) end
		if not Sub(t, fr.border, cut[x], cut[x + 1], cut[y], cut[y + 1]) then
			t:SetTexture(WHITE)
			t:SetVertexColor(nt.edge[1], nt.edge[2], nt.edge[3], 1)
			if x == 2 then t:SetHeight(3) elseif y == 2 then t:SetWidth(3) else t:SetSize(3, 3) end
		end
	end
	local bp = T.bracketPx or fr.bracketPx or 30
	for k, t in pairs(v.k) do
		t:ClearAllPoints()
		t:SetSize(bp, bp)
		local vv = k:sub(1, 1) == "t" and "TOP" or "BOTTOM"
		local hh = k:sub(2, 2) == "l" and "LEFT" or "RIGHT"
		t:SetPoint(vv .. hh, f, vv .. hh, hh == "LEFT" and -8 or 8, vv == "TOP" and 8 or -8)
		if not Art(t, fr.bracket:format(k), { 0, 0, 0, 0 }) then t:Hide() end
	end
end

-- (re)lay the meter for the current look
function V.ApplyAll()
	if not f then return end
	local th = Theme()
	local T = th.layout
	local db = DB()
	f:SetScale(db.scale or 1)
	PaintTab(f.tabThreat, db.tab ~= "dps", th)   -- the tabs take the new look at once
	PaintTab(f.tabDps, db.tab == "dps", th)
	Pos()
	local W = T.width
	f:SetWidth(W)
	-- frame chrome
	if th.frame == "DF" then f.df.Set("DF", T.corner) end
	if th.frame == "EF" then
		f.ef.Set("EF", T.corner)
		f.efg.Set("EFG", T.corner, nil, T.glow or 0.85, false)
		f.efg.Blend("ADD")
	end
	f.df.SetShown(th.frame == "DF")
	f.ef.SetShown(th.frame == "EF")
	f.efg.SetShown(th.frame == "EF")
	f.efEmblem:SetShown(th.frame == "EF")
	if th.frame == "EF" then
		local H = T.header
		f.efEmblem:ClearAllPoints()
		f.efEmblem:SetSize(H.emblem, H.emblem)
		f.efEmblem:SetPoint("TOPLEFT", f, "TOPLEFT", H.emblemX, -H.emblemY)
	end
	V.ApplyValhallaFrame(th)
	f.embTop:SetShown(th.emblems == true)
	f.embBot:SetShown(th.emblems == true)
	if th.emblems then
		f.embTop:ClearAllPoints() f.embTop:SetSize(T.emblemTop.w, T.emblemTop.h)
		f.embTop:SetPoint("TOP", f, "TOP", 0, -T.emblemTop.y)
		f.embBot:ClearAllPoints() f.embBot:SetSize(T.emblemBottom.w, T.emblemBottom.h)
		f.embBot:SetPoint("BOTTOM", f, "BOTTOM", 0, -T.emblemBottom.y)
	end
	-- header
	f.banner:SetShown(th.banner == true)
	f.title:ClearAllPoints()
	f.title:Show()
	if th.banner then
		local B = T.banner
		f.banner:ClearAllPoints()
		f.banner:SetPoint("TOPLEFT", B.x, -B.y) f.banner:SetPoint("TOPRIGHT", -B.x, -B.y) f.banner:SetHeight(B.h)
		f.title:SetFont(TITLE_FONT, B.title, "")
		f.title:SetPoint("CENTER", f.banner, "CENTER", 0, 1)
		f.header:SetHeight(B.y + B.h)
	elseif th.frame == "EF" then
		local H = T.header
		f.title:SetFont(TITLE_FONT, H.title, "")
		f.title:SetPoint("LEFT", f, "TOPLEFT", H.titleX + 6, -H.titleY)
		f.header:SetHeight(T.tabs.y)
	elseif th.frame == "VH" then
		local H = T.header
		f.title:SetFont(NorseTheme().titleFont or TITLE_FONT, H.title, "")
		f.title:SetPoint("CENTER", f, "TOP", 0, -H.titleY)
		f.header:SetHeight(H.rule)
	end
	local tc, ts = th.titleColor, th.titleShadow
	f.title:SetTextColor(tc[1], tc[2], tc[3])
	if ts then f.title:SetShadowColor(ts[1], ts[2], ts[3], ts[4]) f.title:SetShadowOffset(1, -1) end
	-- clock plate (Ember Forge)
	f.clockPlate:SetShown(th.clock == true)
	if th.clock then
		local H = T.header
		f.clockPlate:ClearAllPoints()
		f.clockPlate:SetSize(H.clockW, H.clockH)
		f.clockPlate:SetPoint("TOPRIGHT", f, "TOPRIGHT", H.clockX, -H.clockY)
		f.clockPlate.plate.Set("TabOff", 0.085, H.clockH, { 0.6, 0.6, 0.6 })
		f.clockLabel:SetText(L["Fight Time:"])
	end
	-- tabs
	local TB = T.tabs
	for _, b in ipairs({ f.tabThreat, f.tabDps }) do b:SetSize(TB.w, TB.h) b:ClearAllPoints() end
	local tx = TB.x or (W - (2 * TB.w + TB.gap)) / 2
	f.tabThreat:SetPoint("TOPLEFT", f, "TOPLEFT", tx, -TB.y)
	f.tabDps:SetPoint("LEFT", f.tabThreat, "RIGHT", TB.gap, 0)
	local S = T.session
	f.ses:ClearAllPoints()
	f.ses:SetSize(S.w, S.h)
	f.ses:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(S.right or TB.x or 30), -(TB.y + (TB.h - S.h) / 2))
	if th.frame == "VH" then
		ShowPlate(f.ses.plate, false)
		PaintIron(f.ses.iron, false, false)
	else
		f.ses.iron.SetShown(false)
		ShowPlate(f.ses.plate, true)
		f.ses.plate.Set("TabOff", TB.cap or 0.085, S.h, th.offTint)
	end
	f.ses.div:ClearAllPoints() f.ses.div:SetPoint("TOP", 0, -6) f.ses.div:SetPoint("BOTTOM", 0, 6) f.ses.div:SetWidth(1)
	f.sesCur:ClearAllPoints() f.sesCur:SetPoint("TOPLEFT") f.sesCur:SetPoint("BOTTOMRIGHT", f.ses, "BOTTOM")
	f.sesAll:ClearAllPoints() f.sesAll:SetPoint("TOPRIGHT") f.sesAll:SetPoint("BOTTOMLEFT", f.ses, "BOTTOM")
	for _, b in ipairs({ f.sesCur, f.sesAll }) do b.text:SetFont(FONT, S.text, "") end
	-- lock button
	Corner(T.lock.point, nil, T.lock)
	V.ApplyLock()
	-- reset button (1.2.98): top left of the header, clear of each theme's art
	do
		local R = T.reset or { size = 18, x = 20, y = -20 }
		f.reset:ClearAllPoints()
		f.reset:SetSize(R.size, R.size)
		f.reset.icon:SetSize(R.size * RESET_GLYPH, R.size * RESET_GLYPH)
		f.reset:SetPoint("CENTER", f, R.point or "TOPLEFT", R.x, R.y)   -- 1.2.105: Dungeon Fire / Ember Forge anchor it from the top right
		V.ApplyReset()
	end
	-- pets button (1.2.103): left of the padlock, same size, about 4 px gap
	do
		local LK = T.lock
		local PB = T.pets or { size = LK.size, gap = 4 }
		f.pets:ClearAllPoints()
		f.pets:SetSize(PB.size, PB.size)
		local g = PB.size * PETS_GLYPH
		local inset = PB.size * PETS_INSET
		f.pets.icon:SetSize(g - 2 * inset, g - 2 * inset)
		f.pets.glow:SetSize(PB.size * PETS_GLOW_SCALE, PB.size * PETS_GLOW_SCALE)
		if PB.point then   -- 1.2.106: Dungeon Fire / Ember Forge place the pets button explicitly (left of the reset button)
			f.pets:SetPoint("CENTER", f, PB.point, PB.x, LK.y)
		else
			f.pets:SetPoint("CENTER", f, LK.point, LK.x - (LK.size + PB.size) / 2 - PB.gap, LK.y)
		end
		V.ApplyPets()
	end
	-- rows
	local R = T.rows
	for i = 1, MAX_ROWS do
		local r = rows[i]
		LayoutRow(r, th, W)
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", f, "TOPLEFT", R.x, -(R.y + (i - 1) * (R.h + R.gap)))
	end
	-- texts
	f.footer:SetTextColor(0.75, 0.72, 0.66)
	f.footerVal:SetTextColor(1, th.frame == "EF" and 0.6 or 0.72, th.frame == "EF" and 0.2 or 0.3)
	local ec = th.emptyColor
	f.empty:SetFont(TITLE_FONT, T.empty and (T.empty + 2) or 16, "")
	f.empty:SetTextColor(ec[1], ec[2], ec[3])
	V.applied = db.theme
	V.shownN = nil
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
-- filling it in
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

-- the threat bars' full width (scaled %): room past the pull point (100%), or the top value plus a little
function V.ThreatScale(p)
	local top = PULL_AT
	local first = p.list[1]
	if first and not first.secret and type(first.pct) == "number" and first.pct > top then top = first.pct end
	return math.max(PULL_AT * 1.15, top + 5)
end

local function Lighter(c, k) return k + (1 - k) * c end

local function FillRow(r, e, mode, p, th, maxV, rank)
	r.name:SetText(e.name or "")
	local cr, cg, cb = V.ClassColor(e.class)
	if e.isPet then cr, cg, cb = cr * 0.75, cg * 0.75, cb * 0.75 end   -- 1.2.103: a pet row in its owner's class color, about 75%
	r.bar:SetStatusBarColor(cr, cg, cb)
	r.spark:SetVertexColor(Lighter(cr, 0.55), Lighter(cg, 0.55), Lighter(cb, 0.55))
	if th.style == "thick" then r.name:SetTextColor(1, 1, 1)
	else r.name:SetTextColor(Lighter(cr, 0.35), Lighter(cg, 0.35), Lighter(cb, 0.35)) end
	local tc = V.ClassCoords(e.class)
	local emblem = V.ClassEmblem(e.class)
	if e.isPet then
		r.icon:SetTexture(PET_ICON)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	elseif emblem then
		r.icon:SetTexture(emblem)
		r.icon:SetTexCoord(0, 1, 0, 1)
	elseif tc then
		r.icon:SetTexture(CLASS_TEX)
		r.icon:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
	else
		r.icon:SetTexture(PET_ICON)
		r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
	local live
	if mode == "threat" then
		r.bar:SetMinMaxValues(0, maxV)
		if e.secret then
			r.bar:SetValue(e.pctSecret)
			r.v1:SetText(e.pctSecret)
			r.v2:SetText(D.Short(e.rawSecret))
			live = true
		else
			r.bar:SetValue(math.min(e.pct, maxV))
			r.v1:SetText(string.format("%d%%", math.floor(e.pct + 0.5)))
			r.v2:SetText(th.style == "panel" and L["%s threat"]:format(D.Commas(e.value)) or D.Commas(e.value))
			live = e.pct > 0
		end
	else
		local mx = p.max
		if not D.IsSecret(mx) then
			-- the top bar stops short of the numbers
			mx = (type(mx) == "number" and mx > 0) and mx * DPS_ROOM or 1
		end
		r.bar:SetMinMaxValues(0, mx)
		r.bar:SetValue(e.amount or 0)
		if th.style == "thick" then
			r.v1:SetText(D.IsSecret(e.perSec) and D.Short(e.perSec) or D.Commas(e.perSec))
			r.v2:SetText(D.Short(e.amount))
		elseif th.style == "panel" then
			r.v1:SetText(D.Short(e.amount))
			r.v2:SetText(D.IsSecret(e.perSec) and D.Short(e.perSec) or L["%s DPS"]:format(D.Commas(e.perSec)))
		else
			r.v1:SetText(D.IsSecret(e.perSec) and D.Short(e.perSec) or D.Commas(e.perSec))
		end
		live = e.secret or (e.value or 0) > 0
	end
	r.spark:SetShown(live and true or false)
	if th.style == "thick" then
		r.v1:SetTextColor(Lighter(cr, 0.4), Lighter(cg, 0.4), Lighter(cb, 0.4))
		r.v2:SetTextColor(0.86, 0.84, 0.8)
	else
		r.v1:SetTextColor(1, 1, 1)
		r.v2:SetTextColor(0.78, 0.76, 0.72)
	end
	SetSelf(r, e.isPlayer and true or false)
	if th.tiles then
		local t = NorseTheme().tile
		local k = (rank % 2 == 0) and 0.8 or 1
		r.tile:SetVertexColor(t[1] * k, t[2] * k, t[3] * k, t[4] or 0.95)
	end
end

-- body height of the list looks for n rows (an empty meter keeps two rows' room for its message)
local function BodyH(R, n)
	if n <= 0 then return 2 * R.h end
	return n * (R.h + R.gap) - R.gap
end
V.BodyH = BodyH

function V.Render(p, mode)
	if not f then return end
	local db = DB()
	if V.applied ~= db.theme then V.ApplyAll() end
	local th = Theme()
	local T = th.layout
	local R = T.rows
	local W = T.width
	PaintTab(f.tabThreat, mode == "threat", th)
	PaintTab(f.tabDps, mode == "dps", th)
	f.ses:SetShown(mode == "dps")
	for _, x in ipairs({ { f.sesCur, db.session ~= "overall" }, { f.sesAll, db.session == "overall" } }) do
		local b, on = x[1], x[2]
		if th.frame == "VH" then
			local nt = NorseTheme()
			local c = on and nt.selected or nt.dim
			b.text:SetTextColor(c[1], c[2], c[3])
		elseif on then b.text:SetTextColor(1, 0.86, 0.5) else b.text:SetTextColor(0.62, 0.6, 0.56) end
		SoftShadow(b.text, 0, 0, 0, 0.5)
	end
	f.title:SetText(L[mode == "dps" and th.dpsTitle or th.title])
	local list, n = V.Slots(p, MAX_ROWS)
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
	local empty, hint = "", ""
	if n == 0 then
		if mode == "threat" then
			empty, hint = L["No hostile target"], L["Target an enemy to see the threat on it"]
		elseif p.unavailable then
			empty, hint = L["Damage Meter not available"], L["The game's Damage Meter is off or missing"]
		else
			empty, hint = L["No damage yet"], L["Damage shows here once the fight starts"]
		end
	end
	f.empty:SetText(empty)
	f.hint:SetText(hint)
	local body = BodyH(R, n)
	f.empty:ClearAllPoints() f.hint:ClearAllPoints()
	f.empty:SetPoint("CENTER", f, "TOP", 0, -(R.y + body / 2 - 8))
	f.hint:SetPoint("CENTER", f, "TOP", 0, -(R.y + body / 2 + 14))
	-- size to the rows
	do
		local below = (mode == "threat" and (th.frame == "DF" or th.frame == "VH")) and T.pull.below or T.footer.h
		if th.frame == "EF" then below = 8 + T.footer.h end
		local H = R.y + body + below + T.bottom
		if V.shownN ~= H then V.shownN = H f:SetHeight(H) end
	end
	-- the pull-aggro line (Dungeon Fire, threat): scaled 100% is where anyone takes aggro
	local showPull = mode == "threat" and (th.frame == "DF" or th.frame == "VH") and n > 0
	f.pull:SetShown(showPull)
	f.pullGem:SetShown(showPull)
	f.pullGlow:SetShown(showPull)
	f.pullLabel:SetShown(showPull)
	if showPull then
		local r1 = rows[1]
		local x = R.x + r1.barX + 1 + (r1.barW - 2) * PULL_AT / maxV
		local y1, y2 = R.y - 6, R.y + body + 6
		f.pull:ClearAllPoints()
		f.pull:SetPoint("TOPLEFT", f, "TOPLEFT", x - 1, -y1)
		f.pull:SetHeight(y2 - y1)
		f.pullGem:ClearAllPoints()
		f.pullGem:SetPoint("CENTER", f, "TOPLEFT", x, -y2)
		f.pullGlow:ClearAllPoints()
		f.pullGlow:SetPoint("CENTER", f.pullGem)
		f.pullLabel:ClearAllPoints()
		f.pullLabel:SetPoint("RIGHT", f, "TOPLEFT", x - 14, -y2)
		f.pullLabel:SetText(L["PULL AGGRO"])
		V.pullX = x
		V.pullFrac = PULL_AT / maxV
	end
	-- footer: group total (DPS); Ember Forge's target name on the Threat tab
	local showFooter = (th.frame == "EF" and (mode == "dps" or p.mob ~= nil)) or ((th.frame == "DF" or th.frame == "VH") and mode == "dps")
	f.footer:SetShown(showFooter)
	f.footerVal:SetShown(showFooter)
	if showFooter then
		local fy = R.y + body + (th.frame == "EF" and (8 + T.footer.h / 2 - 4) or T.footer.h / 2)
		f.footer:ClearAllPoints() f.footerVal:ClearAllPoints()
		f.footer:SetFont(FONT, T.footer.text, "")
		f.footerVal:SetFont(FONT, T.footer.value, "OUTLINE")
		f.footer:SetPoint("LEFT", f, "TOPLEFT", R.x + 6, -fy)
		if th.frame == "EF" then f.footerVal:SetPoint("LEFT", f, "TOPLEFT", R.x + 120, -fy)
		else f.footerVal:SetPoint("RIGHT", f, "TOPRIGHT", -R.right, -fy) end
		if mode == "dps" then
			local dps = p.groupDps
			f.footer:SetText(L["Group Total"])
			if dps == nil and not D.IsSecret(p.total) then
				f.footerVal:SetText(D.Short(p.total))   -- (1.2.98: hidden numbers with players left out: the total only)
			elseif D.IsSecret(p.total) or D.IsSecret(dps) then
				f.footerVal:SetText(D.Short(p.total))
			else
				f.footerVal:SetText(L["%s   %s DPS"]:format(D.Short(p.total or 0), D.Commas(dps or 0)))
			end
		else
			f.footer:SetText(L["Target"])
			f.footerVal:SetText(p.mob and (UnitName(p.mob) or "") or "")
		end
	end
	-- fight time (Ember Forge's header)
	if th.clock then
		local secs = p.duration
		if mode ~= "dps" then
			local d = D.dps
			secs = d and d.duration
		end
		f.clock:SetText(D.Clock(secs))
	end
end

--------------------------------------------------------------------------------
-- the clock: visibility and throttled refresh (only while shown)
--------------------------------------------------------------------------------
function V.OnUpdate(_, elapsed)
	local m = M()
	if not m then return end
	if m.Tick(elapsed) and f:IsShown() then
		local p, mode = m.Collect()
		V.Render(p, mode)
	end
end
