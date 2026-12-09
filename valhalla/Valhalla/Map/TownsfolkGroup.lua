--------------------------------------------------------------------------------
-- Townsfolk that crowd (1.2.78). Icons that sit on top of each other (a town's inn, vendors, trainers, a
-- mailbox ...) are one: the member that matters most draws its own icon, with two copies stacked
-- behind it to show it is several; hover lists every member (name and title). Nothing happens on a
-- click. Zoom in and they come apart, until each is on its own spot (two at exactly the same spot stay one:
-- the hover lists both). Library books and rare mobs are never grouped.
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
-- The world map: the Townsfolk pin sets (tf_<kind>) that are showing now
--------------------------------------------------------------------------------

-- two copies of the icon behind a group's, down and to the right, darkened: "this is several"
local function StackShown(pin, on, size, step)
	if not on then
		if pin.stack then pin.stack[1]:Hide() pin.stack[2]:Hide() end
		return
	end
	if not pin.stack then
		pin.stack = {}
		for i = 1, 2 do pin.stack[i] = pin:CreateTexture(nil, "BACKGROUND") end
	end
	size, step = size or (pin.look and pin.look.size) or 22, step or 2.5
	for i, t in ipairs(pin.stack) do
		t:ClearAllPoints()
		t:SetSize(size, size)
		t:SetPoint("CENTER", pin, "CENTER", i * step, -i * step)
		if S.Look and pin.look then S.Look(t, pin.look) end
		t:SetVertexColor(0.45, 0.45, 0.45, 0.9)
		t:Show()
	end
end
mod.StackShown = StackShown

local function Release(pin)
	if pin.grouped then pin.grouped = nil pin:Show() end
	pin.group = nil
	StackShown(pin, false)
end

-- every showing Townsfolk pin, grouped again now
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
	if not ux or #items < 2 or not size then return end
	local groups = mod.GroupPoints(items, size * OVERLAP)
	local made = 0
	for _, g in ipairs(groups) do
		if #g.members > 1 then
			local lead = g.leader.ref
			local entries = {}
			for _, m in ipairs(g.members) do
				local d = m.ref.data or {}
				entries[#entries + 1] = { name = d.name, sub = d.sub, rank = m.rank }
				-- (the leader's own copies, the same NPC in two kinds, just vanish into it)
				if m.ref ~= lead then m.ref.grouped = true m.ref:Hide() end
			end
			local lines = mod.GroupLines(entries)
			if #lines > 1 then
				lead.group = lines
				StackShown(lead, true)
				made = made + 1
			end
		end
	end
	mod.townsfolkGroups = made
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
