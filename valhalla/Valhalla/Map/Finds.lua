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
d.finds = { books = true, rares = true, showCollected = false }   -- both on at first; each is the world map's and the minimap's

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
			out[#out + 1] = { layer = key, id = r.id, item = r.item, quest = r.quest, map = r.map, inst = r.inst, floor = r.floor, x = x, y = y,
				name = r.title or r.name, tip = Tip(key, r), look = BY_KEY[key].look }
		end
	end
	if not pending then cache[key] = out end
	return out
end
function mod.FindsReset() cache = {} end

--------------------------------------------------------------------------------
-- Collected books (1.2.78). A book is collected when this character has turned it in (its quest is flagged
-- done), or has it: in the bags, or in the bank (the game's count with the bank, or what Valhalla last saw in it).
-- Collected books are hidden; "Show collected books" shows them, looking like the others (1.2.79). One book is one id: all its spots
-- go together. Looked at again when the bags, a quest or the bank change: a book lost is back.
--------------------------------------------------------------------------------

local collected, stamp = nil, "|"       -- [book id] = "quest" / "bags" / "bank"; stamp: a string that changes when it does

local function QuestDone(quest)
	local fn = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or _G.IsQuestFlaggedCompleted
	if type(fn) ~= "function" or not quest then return false end
	local ok, v = pcall(fn, quest)
	return ok and v == true
end

local function ItemCount(item, bank)
	local fn = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
	if type(fn) ~= "function" or not item then return 0 end
	local ok, n = pcall(fn, item, bank and true or false)
	return (ok and type(n) == "number") and n or 0
end

-- (Investments': what was in the bags at the last bag change, and in the bank when you last had it open)
local function Seen(item, where)
	local I = ns.Invest
	local t = I and I.char and I.char[where]
	local n = type(t) == "table" and tonumber(t[item]) or 0
	return n or 0
end

function mod.BookHeld(r)
	if ItemCount(r.item, false) > 0 or Seen(r.item, "bags") > 0 then return "bags" end
	if ItemCount(r.item, true) > 0 or Seen(r.item, "bank") > 0 then return "bank" end
end

local function Compute()
	local out, ids = {}, {}
	local books = ns.FindsData and ns.FindsData.books
	for _, r in ipairs(type(books) == "table" and books or {}) do
		if r.id and not out[r.id] then
			local why = (r.quest and QuestDone(r.quest) and "quest") or mod.BookHeld(r)
			if why then out[r.id] = why ids[#ids + 1] = r.id end
		end
	end
	table.sort(ids)
	local show = mod.db and mod.db.finds and mod.db.finds.showCollected == true
	collected = out
	stamp = (show and "S" or "H") .. "|" .. table.concat(ids, ",")
	return out
end

-- the reason a book is collected (nil: not)
function mod.BookCollected(id)
	return (collected or Compute())[id]
end
-- the layer's pin is not drawn: collected, and "Show collected books" is off
function mod.BookHidden(id)
	if not id or not mod.BookCollected(id) then return false end
	return not (mod.db and mod.db.finds and mod.db.finds.showCollected == true)
end
-- changes when the collected books, or the checkbox, do (the minimap's rebuild key)
function mod.BookStamp()
	if not collected then Compute() end
	return stamp
end

-- the tooltip's lines for a spot: its own, and "Collected" on a collected book
local function TipFor(p)
	local tip = p.tip
	if tip and p.layer == "books" and mod.BookCollected(p.id) then
		tip = { unpack(tip) }
		tip[#tip + 1] = L["Collected"]
	end
	return tip
end
mod.FindsTipFor = TipFor

local function ShowTip(owner, tip)
	if InCombat() or not (GameTooltip and GameTooltip.SetOwner and tip) then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	for i, line in ipairs(tip) do
		if i == 1 then GameTooltip:AddLine(line, 1, 0.82, 0)
		elseif line == L["Collected"] then GameTooltip:AddLine(line, 0.5, 0.8, 0.5)
		else GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
	end
	GameTooltip:Show()
end
mod.ShowFindsTip = ShowTip

local function PinEnter(pin)
	local p = pin.data and pin.data.point
	ShowTip(pin, p and TipFor(p) or (pin.data and pin.data.tip))
end

-- every book pin on the world map: hidden, or shown as it was
local function ApplyBookPins()
	local set = S and S.GetPinSet and S.GetPinSet("fd_books")
	if not set then return end
	local show = mod.db and mod.db.finds and mod.db.finds.showCollected == true
	for _, pin in ipairs(set.pins) do
		local p = pin.data and pin.data.point
		local c = p and mod.BookCollected(p.id)
		if c and not show then
			pin:Hide()
		else
			-- (1.2.79) a collected book that is shown looks like every other book: no fade, no grey. Its tooltip says Collected.
			pin:Show()
			pin:SetAlpha(1)
			pin.Icon:SetDesaturated(false)
		end
	end
	-- (1.2.80) a collected book hidden or shown changes what the collision pass sees
	if mod.RegroupTownsfolk then mod.RegroupTownsfolk() end
end

-- looked at again: the world map, the minimap and the dungeon map follow when it changed
function mod.RefreshCollected(force)
	local before = stamp
	Compute()
	if force or stamp ~= before then mod:RefreshFinds() end
end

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
			if not p then building[layer.key] = nil if layer.key == "books" then ApplyBookPins() end return end
			if p.map then
				local l, r, t, b = S.Rect(p.map)
				if l then
					local pin = S.AddPin(set, l + p.x / 100 * (r - l), t + p.y / 100 * (b - t), layer.look, { tip = p.tip, point = p })
					pin:SetScript("OnEnter", PinEnter)
					pin:SetScript("OnLeave", GameTooltip_Hide)
				end
			end
		end
		if i < n then C_Timer.After(0, Step) else building[layer.key] = nil if layer.key == "books" then ApplyBookPins() end end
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
	ApplyBookPins()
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
					if p.inst == instID and p.floor == view.floor and not (p.layer == "books" and mod.BookHidden(p.id)) then
						n = n + 1
						local b = dused[n]
						if not b then b = DungeonButton(view) dused[n] = b end
						b:SetParent(view.page)
						b:SetFrameLevel(view.page:GetFrameLevel() + 6)
						b:SetSize(p.look.size or 18, p.look.size or 18)
						if S.Look then S.Look(b.icon, p.look) end
						b.tip = TipFor(p)
						-- (1.2.79: shown collected books look like the others)
						b:SetAlpha(1)
						b.icon:SetDesaturated(false)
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

--------------------------------------------------------------------------------
-- When it changes: the bags, a quest handed in, the quest log, the bank closing, the login
--------------------------------------------------------------------------------

local events = {}
local waiting = false           -- (QUEST_LOG_UPDATE comes in bursts: one look at the end of it)
local function Soon(delay)
	return function()
		if waiting then return end
		waiting = true
		C_Timer.After(delay, function() waiting = false mod.RefreshCollected() end)
	end
end
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "QUEST_TURNED_IN", "QUEST_LOG_UPDATE", "BANKFRAME_CLOSED" }) do
	ns.RegisterEvent(events, e, Soon(e == "BANKFRAME_CLOSED" and 0.5 or 0.1))
end
-- (the quest flags and the bags are not there yet at the login's first moment)
ns.RegisterEvent(events, "PLAYER_ENTERING_WORLD", Soon(3))
