-- Valhalla 1.2.88: the Threat & DPS Meter's layout numbers (Meter/). One table for the game and for the box's
-- preview renderer (tools/meter-art/preview.py reads it through tools/meter-art/layout_json.lua), so the previews
-- show the real layout. Units: UI pixels at scale 1. y grows downward from the meter's top-left.
local _, ns = ...
ns = ns or {}

ns.MeterLayout = {
	dungeonfire = {
		width = 430, frame = "DF", corner = 52, frameScale = 52 / 112,
		emblemTop = { w = 177, h = 57, y = -29 }, emblemBottom = { w = 177, h = 56, y = 27 },
		banner = { x = 46, y = 18, h = 48, title = 23 },
		tabs = { x = 30, y = 74, w = 100, h = 30, gap = 4, cap = 0.085, text = 14 },
		session = { w = 150, h = 26, text = 12 },
		lock = { size = 18, point = "TOPRIGHT", x = -30, y = -30 },
		rows = { y = 116, h = 40, gap = 8, x = 30, right = 30, icon = 36, ring = 46, barH = 30, valueW = 64,
			name = 15, pct = 17, raw = 13, spark = 54, flame = 80 },
		pull = { label = 12, below = 36 }, footer = { h = 34, text = 13, value = 17 },
		bottom = 22, empty = 14,
	},
	emberforge = {
		width = 450, frame = "EF", corner = 60, frameScale = 0.4,
		header = { titleX = 30, titleY = 25, title = 22, clockW = 150, clockH = 26, clockX = -30, clockY = 13, clock = 13 },
		tabs = { x = 30, y = 62, w = 100, h = 30, gap = 4, cap = 0.085, text = 14 },
		session = { w = 150, h = 26, text = 12 },
		lock = { size = 20, point = "BOTTOMRIGHT", x = -40, y = 33 },
		rows = { y = 102, h = 50, gap = 6, x = 26, right = 26, icon = 34, ring = 44, barH = 9, valueW = 100,
			name = 15, pct = 15, raw = 13, spark = 26, panelCorner = 14 },
		pull = { label = 12, below = 24 }, footer = { h = 46, text = 13, value = 18 },
		bottom = 10, empty = 14,
	},
	arcanering = {
		width = 580, height = 340,
		tabs = { y = 8, w = 104, h = 30, gap = 4, cap = 0.085, text = 14 },
		session = { w = 150, h = 26, text = 12 },
		lock = { size = 18, point = "TOPRIGHT", x = -18, y = -24 },
		ring = { x = 12, y = 58, size = 270, energy = 0.78, value = 54, label = 17 },
		panel = { x = 304, y = 52, w = 262, h = 274, corner = 26, title = 15 },
		rows = { y = 96, h = 62, gap = 10, x = 316, w = 238, icon = 40, ring = 50, barH = 8, name = 16, pct = 17 },
		empty = 14,
	},
}

return ns.MeterLayout
