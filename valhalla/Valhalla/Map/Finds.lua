--------------------------------------------------------------------------------
-- Library books and rare mobs (1.2.77), on the world map, the minimap and a dungeon's map.
-- Valhalla's own Forever file (Data/Forever/Finds.lua, from Wowhead's WoW Forever tooltips), so no
-- Questie is needed, and Questie's rares are not drawn a second time. Two checkboxes, "Library books"
-- and "Rare mobs": each one is both the world map's pins and the minimap's, and neither depends on
-- the Townsfolk switch. The minimap's pins are Map/TownsfolkMinimap.lua's buttons (same radius, same
-- hiding in combat); a book inside a dungeon is a pin on that dungeon's map (Map/Dungeons.lua).
--------------------------------------------------------------------------------

local _, ns = ...
local S = ns.MapStitch
local mod = ns:GetModule("worldmap")
local L = ns.L

local LAYERS = {
	{ key = "books", name = L["Library books"], zoom = 3,
		look = { texture = "Interface\\Icons\\INV_Misc_Book_09", coords = { 0.08, 0.92, 0.08, 0.92 }, size = 18 } },
	{ key = "rares", name = L["Rare mobs"], zoom = 3,
		look = { atlas = "VignetteKillElite", texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8", size = 18 } },
}
mod.FINDS = LAYERS
local BY_KEY = {}
for _, l in ipairs(LAYERS) do BY_KEY[l.key] = l end

local d = mod.defaults
d.finds = { books = true, rares = true }     -- both on at first; each is the world map's and the minimap's

-- a layer's checkbox. Not the Townsfolk switch's: a missing key is on.
function mod.FindsWanted(key)
	local f = mod.db and mod.db.finds
	return not (type(f) == "table" and f[key] == false)
end

local function InCombat()
	if InCombatLockdown and InCombatLockdown() then return true end
	if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
	local C = ns.Combat
	return C and C.Blocked and C.Blocked() or false
end

local function Faction()
	return (UnitFactionGroup and UnitFactionGroup("player") == "Horde") and "H" or "A"
end

local function MapName(mapID, fallback)
	local info = mapID and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(mapID)
	return info and info.name or fallback
end

-- the lines of a pin's tooltip: the first is its name. A book: its zone, and who takes it in. A rare: its
-- level and Rare / Rare Elite.
local function Tip(layer, r)
	if layer == "books" then
		local tip = { r.title }
		if r.inside then
			tip[#tip + 1] = L["Inside %s"]:format(r.inside)
		elseif r.inst then
			tip[#tip + 1] = L["Inside %s"]:format(r.zone) .. ("  (%.1f, %.1f)"):format(r.x, r.y)
		else
			tip[#tip + 1] = MapName(r.map, r.zone) or r.zone
		end
		local lib = ns.FindsData and ns.FindsData.librarians and ns.FindsData.librarians[Faction()]
		if lib then
			tip[#tip + 1] = L["Turn in to %s: %s (%.1f, %.1f)"]:format(lib.name, lib.where, lib.x, lib.y)
		end
		return tip
	end
	local lv = r.level and r.level ~= "" and ((LEVEL or "Level") .. " " .. r.level) or ""
	return { r.name, lv .. "  " .. (r.elite and L["Rare Elite"] or L["Rare"]) }
end

-- every spot of a layer, as the map, the minimap and the dungeon map read it: { map, x, y } (percent) on a
-- zone's map, or { inst, floor, x, y } on a dungeon's floor; `tip` its tooltip's lines. A dungeon's entrance
-- pointer is placed from the game's own table of entrances (Places.lua), so it is where the portal is.
local cache = {}
local function Entrance(instID, mapID)
	local places = ns.MapPlaces and ns.MapPlaces.instances
	if not (places and S and S.EntranceAt and S.Rect) then return end
	local l, r, t, b = S.Rect(mapID)
	if not l then return end
	for _, g in ipairs(places) do
		for _, inst in ipairs(g[4] or {}) do
			if inst[1] == instID then
				local u, v = S.EntranceAt(g)
				if u then
					local x, y = (u - l) / (r - l) * 100, (v - t) / (b - t) * 100
					if x > 0 and x < 100 and y > 0 and y < 100 then return x, y end
				end
				return
			end
		end
	end
end

function mod.FindsPoints(key)
	if cache[key] then return cache[key] end
	local data = ns.FindsData
	local src = data and data[key]
	local out, pending = {}, false
	for _, r in ipairs(type(src) == "table" and src or {}) do
		local x, y = r.x, r.y
		if r.entrance then
			x, y = Entrance(r.entrance, r.map)
			if not x then pending = true end
		end
		if type(x) == "number" and type(y) == "number" and (r.map or r.inst) then
			out[#out + 1] = { layer = key, id = r.id, map = r.map, inst = r.inst, floor = r.floor, x = x, y = y,
				name = r.title or r.name, tip = Tip(key, r), look = BY_KEY[key].look }
		end
	end
	if not pending then cache[key] = out end
	return out
end
function mod.FindsReset() cache = {} end

local function ShowTip(owner, tip)
	if InCombat() or not (GameTooltip and GameTooltip.SetOwner and tip) then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	for i, line in ipairs(tip) do
		if i == 1 then GameTooltip:AddLine(line, 1, 0.82, 0) else GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
	end
	GameTooltip:Show()
end
mod.ShowFindsTip = ShowTip

local function PinEnter(pin) ShowTip(pin, pin.data and pin.data.tip) end

--------------------------------------------------------------------------------
-- The world map: a pin set per layer, built the first time it's on (a few spots a frame)
--------------------------------------------------------------------------------

local built, building = {}, {}

local function Build(layer)
	local pts = mod.FindsPoints(layer.key)
	local set = S.PinSet("fd_" .. layer.key, layer.zoom, 3)
	local i, n = 0, #pts
	local function Step()
		for _ = 1, 150 do
			i = i + 1
			local p = pts[i]
			if not p then building[layer.key] = nil return end
			if p.map then
				local l, r, t, b = S.Rect(p.map)
				if l then
					local pin = S.AddPin(set, l + p.x / 100 * (r - l), t + p.y / 100 * (b - t), layer.look, { tip = p.tip })
					pin:SetScript("OnEnter", PinEnter)
					pin:SetScript("OnLeave", GameTooltip_Hide)
				end
			end
		end
		if i < n then C_Timer.After(0, Step) else building[layer.key] = nil end
	end
	building[layer.key] = true
	Step()
end

function mod:RefreshFinds()
	if mod.UpdateTownsfolkMinimap then mod:UpdateTownsfolkMinimap() end
	if mod.RefreshDungeonFinds then mod.RefreshDungeonFinds() end
	if not (S and S.IsBuilt and S.IsBuilt()) then return end
	for _, layer in ipairs(LAYERS) do
		local on = mod.FindsWanted(layer.key)
		if on and not built[layer.key] then
			built[layer.key] = true
			Build(layer)
		end
		local set = S.GetPinSet("fd_" .. layer.key)
		if set then S.SetPinSetOn(set, on) end
	end
end

--------------------------------------------------------------------------------
-- A dungeon's map (Dungeons.lua's view, its floor's picture): the spots inside it, on its floor
--------------------------------------------------------------------------------

local dpool, dused = {}, {}
local function DungeonButton(view)
	local b = table.remove(dpool)
	if b then return b end
	b = CreateFrame("Button", nil, view.page)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetAllPoints()
	b:SetScript("OnEnter", function(self) ShowTip(self, self.tip) end)
	b:SetScript("OnLeave", function() if GameTooltip_Hide then GameTooltip_Hide() end end)
	return b
end

function mod.PlaceDungeonFinds(view, pw, ph)
	local n = 0
	local instID = view and view.inst and view.inst[1]
	if instID and instID > 0 then
		for _, layer in ipairs(LAYERS) do
			if mod.FindsWanted(layer.key) then
				for _, p in ipairs(mod.FindsPoints(layer.key)) do
					if p.inst == instID and p.floor == view.floor then
						n = n + 1
						local b = dused[n]
						if not b then b = DungeonButton(view) dused[n] = b end
						b:SetParent(view.page)
						b:SetFrameLevel(view.page:GetFrameLevel() + 6)
						b:SetSize(p.look.size or 18, p.look.size or 18)
						if S.Look then S.Look(b.icon, p.look) end
						b.tip = p.tip
						b:ClearAllPoints()
						b:SetPoint("CENTER", view.page, "TOPLEFT", p.x / 100 * pw, -p.y / 100 * ph)
						b:Show()
					end
				end
			end
		end
	end
	for i = #dused, n + 1, -1 do
		dused[i]:Hide()
		dpool[#dpool + 1] = dused[i]
		dused[i] = nil
	end
end
