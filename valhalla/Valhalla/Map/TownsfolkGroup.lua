--------------------------------------------------------------------------------
-- Townsfolk that crowd (1.2.78, 1.2.79). Icons that sit on top of each other (a town's inn, vendors, trainers, a
-- mailbox ...) are one: the member that matters most draws its own icon; hover lists every member (name and title).
-- Nothing happens on a click, and there is no number. (1.2.79: no stacked copies behind the icon any more.) Zoom in
-- and they come apart, until each is on its own spot (two at exactly the same spot stay one: the hover lists both).
-- (1.2.79) Icons that are close but not merged (Stormwind's Park and Mage Quarter class trainers) are nudged apart on
-- screen, to about 1.3 icon widths between centres, with the smallest move. Library books and rare mobs are never
-- grouped or moved.
--
-- The rule is one function (mod.GroupPoints), used by the world map's Townsfolk pins here, and by the
-- minimap's buttons (TownsfolkMinimap.lua, Valhalla's own only: the game's tracking icons are the
-- game's). It runs when the zoom has settled on a new size, or the pins change: never every frame.
--------------------------------------------------------------------------------

local _, ns = ...
local S = ns.MapStitch
local mod = ns:GetModule("worldmap")

-- which member's icon stands for a group, first to last. Inns first, then vendors; the services you
-- stop for; the trainers; the professions; then food, reagents and spirit healers last.
local ORDER = { "innkeeper", "vendor", "repair", "stable", "banker", "auctioneer", "mailbox", "classTrainer",
	"alchemy", "blacksmithing", "enchanting", "engineering", "herbalism", "leatherworking", "mining", "skinning",
	"tailoring", "cooking", "firstaid", "fishing", "food", "reagent", "spirit" }
mod.TOWNSFOLK_ORDER = ORDER
local RANK = {}
for i, key in ipairs(ORDER) do RANK[key] = i end
function mod.TownsfolkRank(key) return RANK[key] or (#ORDER + 1) end

-- icons closer than this times their size (centre to centre) are grouped
local OVERLAP = 0.8
mod.GROUP_OVERLAP = OVERLAP
local MAX_LINES = 40            -- the hover's members (more: "and N more")

-- items: { { x, y, rank, ref }, ... } in screen units; `dist`: how close is "on top of each other".
-- Each item is in one group, led by the best-ranked item not yet grouped (the first listed on a tie), which
-- takes every item within `dist` of it. Not a chain: a long street does not become one blob.
-- Returns { { leader = item, members = { item, ... } (the leader first) }, ... }
function mod.GroupPoints(items, dist)
	local order = {}
	for i, it in ipairs(items) do order[i] = { it, i } end
	table.sort(order, function(a, b)
		if a[1].rank ~= b[1].rank then return a[1].rank < b[1].rank end
		return a[2] < b[2]
	end)
	local cell = math.max(dist, 1e-6)
	local grid = {}
	for _, o in ipairs(order) do
		local it = o[1]
		local key = math.floor(it.x / cell) * 100003 + math.floor(it.y / cell)
		local list = grid[key]
		if not list then list = {} grid[key] = list end
		list[#list + 1] = it
	end
	local done, groups, d2 = {}, {}, dist * dist
	for _, o in ipairs(order) do
		local lead = o[1]
		if not done[lead] then
			done[lead] = true
			local g = { leader = lead, members = { lead } }
			local ci, cj = math.floor(lead.x / cell), math.floor(lead.y / cell)
			for i = ci - 1, ci + 1 do
				for j = cj - 1, cj + 1 do
					for _, it in ipairs(grid[i * 100003 + j] or {}) do
						if not done[it] and (it.x - lead.x) ^ 2 + (it.y - lead.y) ^ 2 < d2 then
							done[it] = true
							g.members[#g.members + 1] = it
						end
					end
				end
			end
			groups[#groups + 1] = g
		end
	end
	return groups
end

-- the hover's entries for a group: unique by name and title, best first: { name, sub }
function mod.GroupLines(members)
	local out, seen = {}, {}
	for _, m in ipairs(members) do
		local key = tostring(m.name) .. "\n" .. tostring(m.sub or "")
		if not seen[key] then
			seen[key] = true
			out[#out + 1] = { name = m.name, sub = m.sub, rank = m.rank }
		end
	end
	table.sort(out, function(a, b)
		if (a.rank or 0) ~= (b.rank or 0) then return (a.rank or 0) < (b.rank or 0) end
		return tostring(a.name) < tostring(b.name)
	end)
	return out
end

-- the lines on a tooltip for a group's entries
function mod.AddGroupLines(tip, lines)
	for i, e in ipairs(lines) do
		if i > MAX_LINES then
			tip:AddLine((ns.L["and %d more"]):format(#lines - MAX_LINES + 1), 0.6, 0.6, 0.6)
			break
		end
		if e.sub and e.sub ~= "" then tip:AddDoubleLine(e.name or "?", e.sub, 1, 0.82, 0, 0.8, 0.8, 0.8)
		else tip:AddLine(e.name or "?", 1, 0.82, 0) end
	end
end

--------------------------------------------------------------------------------
-- (1.2.79) Close but not merged: nudge apart on screen
--------------------------------------------------------------------------------

-- icons whose centres are closer than this many icon widths (and are not one group) are pushed apart until they are
-- this far apart. Only the smallest move: each of a pair takes half of what is missing.
local SPREAD = 1.3
mod.NUDGE_SPREAD = SPREAD
local ROUNDS = 12

-- items: { { x, y }, ... } the drawn townsfolk icons (a group's leader stands for its members), in screen units
-- (x to the right, y up). `target`: the distance wanted between centres. Returns { { dx, dy }, ... }, one offset per
-- item, in the same units: where to draw it instead of its own spot.
function mod.NudgeApart(items, target)
	local n = #items
	local off = {}
	for i = 1, n do off[i] = { 0, 0 } end
	if n < 2 or not (target and target > 0) then return off end
	local t2 = target * target
	-- neighbours: only items within reach of each other can push (a grid of cells of `target`)
	local grid = {}
	for i, it in ipairs(items) do
		local key = math.floor(it.x / target) * 100003 + math.floor(it.y / target)
		local list = grid[key]
		if not list then list = {} grid[key] = list end
		list[#list + 1] = i
	end
	local pairs_ = {}
	for i, a in ipairs(items) do
		local ci, cj = math.floor(a.x / target), math.floor(a.y / target)
		for gi = ci - 1, ci + 1 do
			for gj = cj - 1, cj + 1 do
				for _, j in ipairs(grid[gi * 100003 + gj] or {}) do
					if j > i then
						local b = items[j]
						if (a.x - b.x) ^ 2 + (a.y - b.y) ^ 2 < t2 then pairs_[#pairs_ + 1] = { i, j } end
					end
				end
			end
		end
	end
	for _ = 1, ROUNDS do
		local moved = false
		for _, pr in ipairs(pairs_) do
			local i, j = pr[1], pr[2]
			local dx = (items[j].x + off[j][1]) - (items[i].x + off[i][1])
			local dy = (items[j].y + off[j][2]) - (items[i].y + off[i][2])
			local d = math.sqrt(dx * dx + dy * dy)
			if d < target - 0.01 then
				local ux, uy
				if d < 1e-6 then
					-- (two drawn icons on one spot: a fixed direction, so it is the same every time)
					ux, uy = 1, 0
				else
					ux, uy = dx / d, dy / d
				end
				local push = (target - d) / 2
				off[i][1] = off[i][1] - ux * push
				off[i][2] = off[i][2] - uy * push
				off[j][1] = off[j][1] + ux * push
				off[j][2] = off[j][2] + uy * push
				moved = true
			end
		end
		if not moved then break end
	end
	return off
end

--------------------------------------------------------------------------------
-- The world map: the Townsfolk pin sets (tf_<kind>) that are showing now
--------------------------------------------------------------------------------

local function Release(pin)
	if pin.grouped then pin.grouped = nil pin:Show() end
	pin.group = nil
end

-- (1.2.79) a pin's nudge, in screen units (x right, y up). The pin is anchored to a point on the art; the offset is in the
-- pin's own units, and the pin is scaled by the icon sizes, so it is divided by that scale.
local function PlaceNudged(pin, dx, dy)
	if not pin.anchor then return end
	dx, dy = dx or 0, dy or 0
	if pin.nx == dx and pin.ny == dy then return end
	pin.nx, pin.ny = dx, dy
	local k = (pin.GetScale and pin:GetScale()) or 1
	if not (k and k > 0) then k = 1 end
	pin:ClearAllPoints()
	pin:SetPoint("CENTER", pin.anchor, "TOPLEFT", dx / k, dy / k)
end

-- every showing Townsfolk pin, grouped again and nudged apart, now
function mod.GroupTownsfolkNow()
	if not (S and S.PinUnits and S.GetPinSet) then return end
	local ux, vy = S.PinUnits()
	local items, size = {}, nil
	for _, k in ipairs(mod.TOWNSFOLK or {}) do
		local set = S.GetPinSet("tf_" .. k.key)
		if set then
			local showing = set.on and set.shownNow ~= false
			for _, pin in ipairs(set.pins) do
				Release(pin)
				if showing and pin.u and pin.look then
					size = size or ((pin.look.size or 22) * (S.iconScale or 1) * (set.iconScale or 1))
					items[#items + 1] = { x = pin.u * (ux or 1), y = pin.v * (vy or 1), rank = mod.TownsfolkRank(k.key), ref = pin }
				end
			end
		end
	end
	if not ux or not size then
		for _, it in ipairs(items) do PlaceNudged(it.ref, 0, 0) end
		return
	end
	local groups = {}
	if #items >= 2 then groups = mod.GroupPoints(items, size * OVERLAP)
	elseif #items == 1 then groups = { { leader = items[1], members = { items[1] } } } end
	local made, drawn = 0, {}
	for _, g in ipairs(groups) do
		local lead = g.leader.ref
		if #g.members > 1 then
			local entries = {}
			for _, m in ipairs(g.members) do
				local d = m.ref.data or {}
				entries[#entries + 1] = { name = d.name, sub = d.sub, rank = m.rank }
				-- (the leader's own copies, the same NPC in two kinds, just vanish into it)
				if m.ref ~= lead then m.ref.grouped = true m.ref:Hide() PlaceNudged(m.ref, 0, 0) end
			end
			local lines = mod.GroupLines(entries)
			if #lines > 1 then
				lead.group = lines
				made = made + 1
			end
		end
		-- (screen units: x to the right, y up; the map's v grows south)
		drawn[#drawn + 1] = { x = g.leader.x, y = -g.leader.y, ref = lead }
	end
	mod.townsfolkGroups = made
	local off = mod.NudgeApart(drawn, size * SPREAD)
	for i, it in ipairs(drawn) do PlaceNudged(it.ref, off[i][1], off[i][2]) end
end

-- when: the zoom settled at a new size or showed / hid a kind (S.zoomHooks), or the pins changed (RegroupTownsfolk)
local lastKey, dirty, pending = nil, true, false
local function ViewKey()
	local ux = S.PinUnits and S.PinUnits()
	if not ux then return nil end
	local bits = {}
	for _, k in ipairs(mod.TOWNSFOLK or {}) do
		local set = S.GetPinSet("tf_" .. k.key)
		bits[#bits + 1] = (set and set.on and set.shownNow ~= false) and "1" or "0"
	end
	return math.floor(math.log(ux) / math.log(1.1)) .. ":" .. table.concat(bits)
end
local function Settle()
	pending = false
	lastKey = ViewKey()
	dirty = false
	mod.GroupTownsfolkNow()
end
local function Schedule()
	if pending then return end
	pending = true
	C_Timer.After(0.15, Settle)
end
function mod.RegroupTownsfolk()
	dirty = true
	Schedule()
end
if S and S.zoomHooks then
	table.insert(S.zoomHooks, function()
		if dirty or ViewKey() ~= lastKey then Schedule() end
	end)
end
