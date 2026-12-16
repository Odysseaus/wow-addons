-- Valhalla 1.2.88: the Threat & DPS Meter's layout numbers (Meter/). One table for the game and for the box's
-- preview renderer (tools/meter-art/preview.py reads it through tools/meter-art/layout_json.lua), so the previews
-- show the real layout. Units: UI pixels at scale 1. y grows downward from the meter's top-left.
-- Frames are 9-slices: corners corner x corner, edges corner thick, the centre inside them.
local _, ns = ...
ns = ns or {}

ns.MeterLayout = {
	dungeonfire = {
		width = 440, frame = "DF", corner = 64,
		emblemTop = { w = 218, h = 71, y = -35 }, emblemBottom = { w = 218, h = 70, y = 33 },
		banner = { x = 34, y = 24, h = 48, title = 24 },
		tabs = { x = 26, y = 80, w = 100, h = 28, gap = 4, cap = 0.085, text = 14 },
		session = { w = 98, h = 24, text = 12, right = 104 },   -- 1.2.106: 106 -> 98, left edge kept (238): 8 px gaps between pets, reset and padlock
		lock = { size = 20, point = "TOPRIGHT", x = -34, y = -94 },
		-- 1.2.106: order pets, reset, padlock (left to right), 8 px gaps
		pets = { size = 20, gap = 8, point = "TOPRIGHT", x = -90 },
		reset = { size = 20, point = "TOPRIGHT", x = -62, y = -94 },
		rows = { y = 114, h = 46, gap = 4, x = 18, right = 20, icon = 46, ring = 46, barH = 42, valueW = 60,
			name = 17, pct = 18, raw = 14, spark = 66 },
		pull = { label = 13, below = 26 }, footer = { h = 44, text = 13, value = 17 },
		bottom = 12, empty = 14,
	},
	emberforge = {
		width = 450, frame = "EF", corner = 60,
		header = { emblem = 46, emblemX = 20, emblemY = 7, titleX = 70, titleY = 30, title = 22,
			clockW = 164, clockH = 26, clockX = -30, clockY = 17, clock = 13 },
		tabs = { x = 40, y = 64, w = 100, h = 30, gap = 4, cap = 0.085, text = 14 },   -- 1.2.98: 10 right, room for the reset button
		session = { w = 88, h = 26, text = 12, right = 114 },   -- 1.2.106: 106 -> 88, left edge kept (248): pets, reset, padlock with 8 px gaps, group 10 px left
		-- 1.2.106: order pets, reset, padlock (left to right), 8 px gaps, the whole group 10 px left of 1.2.105
		lock = { size = 20, point = "TOPRIGHT", x = -44, y = -79 },
		pets = { size = 20, gap = 8, point = "TOPRIGHT", x = -100 },
		reset = { size = 20, point = "TOPRIGHT", x = -72, y = -79 },
		rows = { y = 102, h = 42, gap = 3, x = 24, right = 24, icon = 34, ring = 34, barH = 8, valueW = 96,
			name = 15, pct = 15, raw = 12, spark = 24, panelCorner = 12 },
		pull = { label = 12, below = 24 }, footer = { h = 46, text = 13, value = 20 },
		bottom = 24, empty = 14, glow = 0.85,
	},
	-- Valhalla (alias Norse): Valhalla's own Norse look (UI/Style.lua): heavy bronze over its dark background,
	-- corner brackets, dark iron tabs with a bronze edge (gold and glowing when chosen), Morpheus title in gold
	valhalla = {
		width = 430, frame = "VH", cornerPx = 22, bracketPx = 30, inset = 4,
		header = { titleY = 22, title = 20, rule = 40 },
		tabs = { x = 22, y = 52, w = 96, h = 26, gap = 6, text = 13 },
		session = { w = 140, h = 24, text = 12, right = 22 },
		lock = { size = 18, point = "TOPRIGHT", x = -22, y = -22 },
		-- 1.2.107: order pets, reset, padlock on the right, 8 px gaps, as in Dungeon Fire and Ember Forge (reset was top left)
		pets = { size = 18, gap = 8, point = "TOPRIGHT", x = -74 },
		reset = { size = 18, point = "TOPRIGHT", x = -48, y = -22 },
		rows = { y = 92, h = 40, gap = 4, x = 18, right = 18, icon = 34, ring = 34, barH = 26, valueW = 64,
			name = 14, pct = 15, raw = 12, spark = 40 },
		pull = { label = 12, below = 32 }, footer = { h = 32, text = 13, value = 16 },
		bottom = 14, empty = 14,
	},
}
ns.MeterLayout.norse = ns.MeterLayout.valhalla

return ns.MeterLayout
