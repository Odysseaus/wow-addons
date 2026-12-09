-- Box tests for 1.2.78: Townsfolk icons that crowd are one (Map/TownsfolkGroup.lua, the minimap's buttons), and
-- collected library books (Map/Finds.lua). Lua 5.1.
-- Run: lua5.1 valhalla/tests/worldmap/declutter_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(file) return assert(io.open(root .. file)):read("*a") end

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
ns.RegisterEvent = function(owner, e, fn) ns.events = ns.events or {} ns.events[e] = fn return true end
local timers = {}
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local function RunTimers() local t = timers timers = {} for _, fn in ipairs(t) do fn() end end

---------------------------------------------------------------------------
print("== 1. the grouping rule: who leads, who joins")
local S = { zoomHooks = {} }
local ux, vy = 1000, 1000
local sets = {}
S.PinUnits = function() return ux, vy end
S.GetPinSet = function(key) return sets[key] end
S.iconScale = 1
S.Look = function() end
local mod = { TOWNSFOLK = {} }
function ns:GetModule() return mod end
ns.MapStitch = S
assert(loadfile(root .. "Map/TownsfolkGroup.lua"))("Valhalla", ns)

local function It(x, y, rank, name) return { x = x, y = y, rank = rank, ref = name } end
local g = mod.GroupPoints({ It(0, 0, 5, "vendor"), It(5, 0, 1, "inn"), It(100, 0, 3, "far") }, 10)
ok(#g == 2 and g[1].leader.ref == "inn" and #g[1].members == 2 and g[1].members[1].ref == "inn" and g[2].leader.ref == "far",
	"two icons 5 apart (10 is overlapping) are one group led by the better-ranked; the far one is alone")
g = mod.GroupPoints({ It(0, 0, 2, "a"), It(0, 0, 2, "b"), It(0, 0, 2, "c") }, 10)
ok(#g == 1 and g[1].leader.ref == "a" and #g[1].members == 3, "exactly the same spot: one group, the first listed leads a tie")
local line = {}
for i = 0, 5 do line[#line + 1] = It(i * 7, 0, 5, "p" .. i) end
g = mod.GroupPoints(line, 10)
ok(#g >= 2 and #g[1].members <= 2, "a chain of icons 7 apart is not one blob: a leader takes only those within reach of itself", #g)
g = mod.GroupPoints({ It(0, 0, 1, "x"), It(9.99, 0, 5, "y"), It(10, 0, 5, "z") }, 10)
ok(#g == 2 and #g[1].members == 2 and g[1].members[2].ref == "y" and g[2].leader.ref == "z", "just inside the reach joins; exactly on it does not")
-- the order
local order = mod.TOWNSFOLK_ORDER
local function Rank(k) return mod.TownsfolkRank(k) end
ok(Rank("innkeeper") < Rank("vendor") and Rank("vendor") < Rank("mailbox") and Rank("mailbox") < Rank("classTrainer")
	and Rank("classTrainer") < Rank("alchemy") and Rank("alchemy") < Rank("food") and Rank("food") < Rank("spirit"),
	"order: inns, then vendors, then services, trainers, professions, food, spirit healers last")
local seen, count = {}, 0
for _, k in ipairs(order) do seen[k] = true count = count + 1 end
local kinds = {}
for key in read("Map/Townsfolk.lua"):gmatch('{ key = "([%a]+)", name = ns.L%[') do kinds[#kinds + 1] = key end
for key in read("Map/Townsfolk.lua"):gmatch('Prof%("(%a+)"') do kinds[#kinds + 1] = key end
local missing = {}
for _, k in ipairs(kinds) do if not seen[k] then missing[#missing + 1] = k end end
ok(#kinds >= 23 and #missing == 0, "every Townsfolk kind has a place in the order", table.concat(missing, ","))

---------------------------------------------------------------------------
print("== 2. real data: crowded towns group, zooming in comes apart, exact stacks stay one")
local data = {}
assert(loadfile(root .. "Data/Forever/Townsfolk.lua"))("Valhalla", data)
local recs = data.TownsfolkData.records
local function Items(map, scale)
	local items = {}
	for _, r in ipairs(recs) do
		if r.map == map then items[#items + 1] = It(r.x / 100 * scale, r.y / 100 * scale, mod.TownsfolkRank(r.type), r) end
	end
	return items
end
local function Multi(groups) local n = 0 for _, gr in ipairs(groups) do if #gr.members > 1 then n = n + 1 end end return n end
local stv = Items(1453, 1000)
local far, mid, near = mod.GroupPoints(Items(1453, 3000), 17.6), mod.GroupPoints(Items(1453, 30000), 17.6), mod.GroupPoints(Items(1453, 3000000), 17.6)
ok(#stv > 100 and #far < #mid and #mid <= #near and #near < #stv, "Stormwind: fewer icons zoomed out, more as you zoom in, and still fewer than records at the end (exact stacks)", #far .. " / " .. #mid .. " / " .. #near .. " of " .. #stv)
local stacks = {}
for _, r in ipairs(recs) do local k = r.map .. ":" .. r.x .. ":" .. r.y stacks[k] = (stacks[k] or 0) + 1 end
local nStack = 0
for _, c in pairs(stacks) do if c > 1 then nStack = nStack + 1 end end
local allItems = {}
for _, r in ipairs(recs) do allItems[#allItems + 1] = It(r.x * 1e6 + r.map * 1e9, r.y * 1e6, mod.TownsfolkRank(r.type), r) end
local deep = mod.GroupPoints(allItems, 17.6)
ok(Multi(deep) >= nStack * 0.9 and Multi(deep) <= nStack * 1.5, "zoomed all the way in, only the spots that are exactly shared stay a group", Multi(deep) .. " groups, " .. nStack .. " shared spots")
local bb = {}
for _, r in ipairs(recs) do if r.map == 1434 and math.abs(r.x - 28) < 2 and math.abs(r.y - 78) < 2 then bb[#bb + 1] = r end end
local bbg = mod.GroupPoints((function() local t = {} for _, r in ipairs(bb) do t[#t + 1] = It(r.x * 30, r.y * 30, mod.TownsfolkRank(r.type), r) end return t end)(), 17.6)
ok(#bb >= 10 and #bbg < #bb, "Booty Bay: a dozen icons become fewer", #bb .. " -> " .. #bbg)

---------------------------------------------------------------------------
print("== 3. the world map: leader, badge, hover, zoom, hide")
local function Pin(u, v, kindKey, name, sub, size)
	local pin = { u = u, v = v, look = { size = size or 22 }, data = { name = name, sub = sub }, _shown = true, kids = {} }
	function pin:Hide() self._shown = false end
	function pin:Show() self._shown = true end
	function pin:CreateTexture() local t = { _shown = false } function t:Hide() self._shown = false end function t:Show() self._shown = true end
		function t:ClearAllPoints() end function t:SetSize() end function t:SetPoint() end function t:SetVertexColor() end self.kids[#self.kids + 1] = t return t end
	return pin
end
local function SetOf(key, pins) sets[key] = { on = true, pins = pins, iconScale = 1 } end
mod.TOWNSFOLK = { { key = "innkeeper" }, { key = "vendor" }, { key = "mailbox" }, { key = "spirit" } }
local inn = Pin(0.5, 0.5, "innkeeper", "Innkeeper Bob", "Innkeeper")
local ven = Pin(0.5005, 0.5, "vendor", "Vendor Vi", "General Goods")
local mail = Pin(0.9, 0.9, "mailbox", "Mailbox", nil)
local ven2 = Pin(0.5001, 0.5, "vendor", "Innkeeper Bob", "Innkeeper")      -- (the same NPC in two kinds)
ven2.data = inn.data
SetOf("tf_innkeeper", { inn }) SetOf("tf_vendor", { ven, ven2 }) SetOf("tf_mailbox", { mail }) SetOf("tf_spirit", {})
ux, vy = 1000, 1000                  -- 0.0005 of the map is 0.5 px: on top of each other
mod.GroupTownsfolkNow()
ok(inn.group and #inn.group == 2 and inn.group[1].name == "Innkeeper Bob" and inn.group[2].name == "Vendor Vi", "the innkeeper leads the group; its hover lists both (the same NPC once)")
ok(ven._shown == false and ven.grouped and ven2._shown == false, "the other members are not drawn")
ok(inn._shown and inn.stack and inn.stack[1]._shown and inn.stack[2]._shown, "the leader shows the stacked outline")
ok(mail._shown and mail.group == nil and not (mail.stack and mail.stack[1]._shown), "a lone icon is just itself")
ux, vy = 100000, 100000              -- zoomed in: 50 px apart
mod.GroupTownsfolkNow()
ok(ven._shown and inn.group == nil and inn.stack[1]._shown == false and ven2._shown == false,
	"zoomed in they come apart, each at its own spot (and the badge goes)")
ven2.u = 0.5
mod.GroupTownsfolkNow()
ok(inn.group == nil and ven2._shown == false and ven2.grouped, "the same NPC twice at one spot is one icon with no badge")
ven2.u = 0.5001
-- same spot, two different NPCs: stays a group at any zoom
ven.u = 0.5
ux, vy = 1e7, 1e7
mod.GroupTownsfolkNow()
ok(inn.group and #inn.group == 2 and ven._shown == false, "two different NPCs at exactly the same spot stay one group however far you zoom")
ven.u = 0.5005
-- a kind that is not showing is not in a group
ux, vy = 1000, 1000
sets.tf_vendor.shownNow = false
mod.GroupTownsfolkNow()
ok(inn.group == nil and ven._shown, "a kind that is off (or not zoomed in enough yet) does not join a group")
sets.tf_vendor.shownNow = nil
-- the tooltip code: the group's lines
local tipLines = {}
local tip = { AddLine = function(_, t) tipLines[#tipLines + 1] = t end, AddDoubleLine = function(_, a, b) tipLines[#tipLines + 1] = a .. " | " .. b end }
mod.GroupTownsfolkNow()
mod.AddGroupLines(tip, inn.group)
ok(tipLines[1] == "Innkeeper Bob | Innkeeper" and tipLines[2] == "Vendor Vi | General Goods", "each line is a name and a title", tipLines[1])
local many = {}
for i = 1, 45 do many[i] = { name = "N" .. i } end
tipLines = {}
mod.AddGroupLines(tip, many)
ok(#tipLines == 41 and tipLines[41]:find("more", 1, true), "a long list stops at 40 with 'and N more'", #tipLines)
ok(read("Map/Townsfolk.lua"):find("if pin.group and mod.AddGroupLines", 1, true), "the pin's hover shows the group's lines; no click handler added")
ok(not read("Map/TownsfolkGroup.lua"):find("OnClick", 1, true) and not read("Map/TownsfolkGroup.lua"):find("OnMouseUp", 1, true), "clicking a group does nothing")

print("== 4. regrouping happens on a zoom change or a pin change, never every frame")
-- (counted by the pins' state: a marker on a pin survives until the next regroup)
local hook = S.zoomHooks[1]
ux, vy = 1000, 1000
mod.RegroupTownsfolk() RunTimers()
inn.group = "marker"
for _ = 1, 30 do hook() RunTimers() end
ok(inn.group == "marker", "30 frames at the same zoom: not regrouped")
ux, vy = 1005, 1005
hook() RunTimers()
ok(inn.group == "marker", "a zoom change of 0.5% does not either")
ux, vy = 3000, 3000
hook() ok(#timers == 1, "a real zoom change is scheduled once (a pending run, not one per frame)", #timers)
hook() hook() ok(#timers == 1, "and further frames of the same zoom add nothing", #timers)
RunTimers()
ok(inn.group ~= "marker", "then regrouped once it settles")
inn.group = "marker"
mod.RegroupTownsfolk() ok(#timers == 1, "a pin change (RegroupTownsfolk) schedules a run")
RunTimers()
ok(inn.group ~= "marker", "and regroups")
local st = read("Map/Stitch.lua")
ok(st:find("for _, fn in ipairs(S.zoomHooks) do pcall(fn, zoom, scale) end", 1, true) and st:find("pin.group, pin.grouped = nil, nil", 1, true),
	"S.SetZoom calls the zoom hooks; a pin made again starts ungrouped")
ok(read("Map/Townsfolk.lua"):find("mod.RegroupTownsfolk()", 1, true), "refreshing the Townsfolk pins regroups")

---------------------------------------------------------------------------
print("== 5. collected books")
local fdata = {}
assert(loadfile(root .. "Data/Forever/Finds.lua"))("Valhalla", fdata)
local books = fdata.FindsData.books
local nItem, nQuest = 0, 0
for _, b in ipairs(books) do if b.item then nItem = nItem + 1 end if b.quest then nQuest = nQuest + 1 end end
ok(nItem == #books and nQuest == #books, "every book spot carries its item and its turn-in quest", nItem .. " / " .. nQuest .. " of " .. #books)
local luddite, liminal
for _, b in ipairs(books) do
	if b.id == 423901 then luddite = b end
	if b.id == 441249 then liminal = b end
end
ok(luddite and luddite.item == 215824 and luddite.quest == 79953 and liminal and liminal.item == 220347 and liminal.quest == 81951,
	"the two reported books: quest 79953 / item 215824 and quest 81951 / item 220347")

local ns2 = { FindsData = fdata.FindsData, L = ns.L }
local fsets = {}
local known = { [1436] = true, [1432] = true, [1413] = true }
for _, b in ipairs(books) do if b.map then known[b.map] = true end end
local fS = {
	IsBuilt = function() return true end,
	PinSet = function(key) local s = fsets[key] or { key = key, on = true, pins = {} } fsets[key] = s return s end,
	GetPinSet = function(key) return fsets[key] end,
	SetPinSetOn = function(set, on) set.on = on and true or false end,
	Rect = function(id) if known[id] then return 0, 1, 0, 1 end end,
	EntranceAt = function() return 0.46, 0.365 end,
	Look = function() end,
	AddPin = function(set, u, v, look, d)
		local pin = { u = u, v = v, look = look, data = d, SetScript = function(self, n, fn) self[n] = fn end,
			Show = function(self) self._hidden = false end, Hide = function(self) self._hidden = true end,
			SetAlpha = function(self, a) self._alpha = a end, Icon = { SetDesaturated = function(self, v) self._desat = v end } }
		set.pins[#set.pins + 1] = pin
		return pin
	end,
}
local fmod = { defaults = {}, db = { finds = { books = true, rares = true, showCollected = false } } }
function ns2:GetModule() return fmod end
ns2.MapStitch = fS
ns2.RegisterEvent = function(owner, e, fn) ns2.events = ns2.events or {} ns2.events[e] = fn return true end
ns2.MapPlaces = { instances = { { 1, -751.1, -2209.2, { { 43, "Wailing Caverns", false, 15, 24 } } } } }
ns2.MapDungeonMaps = {}
C_Map = { GetMapInfo = function() return nil end }
LEVEL = "Level"
function UnitFactionGroup() return "Alliance" end
local ttip = {}
GameTooltip = { SetOwner = function(self) ttip = {} end, AddLine = function(_, t) ttip[#ttip + 1] = t end, Show = function() end }
function GameTooltip_Hide() end
InCombatLockdown = function() return false end
-- the game's APIs
local done, held = {}, {}
C_QuestLog = { IsQuestFlaggedCompleted = function(q) return done[q] == true end }
C_Item = { GetItemCount = function(item, bank) local h = held[item] if not h then return 0 end return (bank and (h.bags or 0) + (h.bank or 0)) or (h.bags or 0) end }
ns2.Invest = { char = { bags = {}, bank = {} } }
assert(loadfile(root .. "Map/Finds.lua"))("Valhalla", ns2)
ok(fmod.defaults.finds.showCollected == false, "Show collected books is off by default")
fmod.db.townsfolkMaster = false
fmod:RefreshFinds()
local pins = fsets.fd_books.pins
local outdoor = 0
for _, b in ipairs(books) do if b.map then outdoor = outdoor + 1 end end
local function Hidden() local n = 0 for _, p in ipairs(pins) do if p._hidden then n = n + 1 end end return n end
ok(#pins == outdoor and Hidden() == 0, "nothing collected: every book pin shows", #pins .. " vs " .. outdoor .. ", hidden " .. Hidden())
local function Spots(id) local n = 0 for _, b in ipairs(books) do if b.id == id and b.map then n = n + 1 end end return n end
-- Rumi: two spots
local rumi
for _, b in ipairs(books) do if b.title:find("Rumi of Gnomeregan", 1, true) then rumi = b end end
ok(Spots(rumi.id) == 2, "(Rumi has two spots)")
done[rumi.quest] = true
ns2.events.QUEST_TURNED_IN() RunTimers()
ok(Hidden() == 2, "turned in (the quest is flagged done): both of Rumi's spots are hidden, one book id", Hidden())
ok(fmod.BookCollected(rumi.id) == "quest", "the reason is the quest")
done[rumi.quest] = nil
ns2.events.QUEST_LOG_UPDATE() RunTimers()
ok(Hidden() == 0, "the quest not done any more: the book is back")
held[luddite.item] = { bags = 1 }
ns2.events.BAG_UPDATE_DELAYED() RunTimers()
ok(Hidden() == Spots(luddite.id) and fmod.BookCollected(luddite.id) == "bags", "in the bags: hidden", Hidden())
held[luddite.item] = nil
ns2.events.BAG_UPDATE_DELAYED() RunTimers()
ok(Hidden() == 0, "lost from the bags: back")
ns2.Invest.char.bank[liminal.item] = 1
ns2.events.BANKFRAME_CLOSED() RunTimers()
ok(Hidden() == Spots(liminal.id) and fmod.BookCollected(liminal.id) == "bank", "in the bank (Valhalla's last look at it): hidden", Hidden())
ns2.Invest.char.bank[liminal.item] = nil
ns2.events.BANKFRAME_CLOSED() RunTimers()
ok(Hidden() == 0, "not in the bank on the next look: back")
held[liminal.item] = { bank = 1 }
ns2.events.BAG_UPDATE_DELAYED() RunTimers()
ok(Hidden() == Spots(liminal.id), "the game's own count with the bank also counts", Hidden())
held[liminal.item] = nil
ns2.events.BAG_UPDATE_DELAYED() RunTimers()
-- the checkbox
done[luddite.quest] = true
ns2.events.QUEST_TURNED_IN() RunTimers()
local s1 = fmod.BookStamp()
fmod.db.finds.showCollected = true
fmod.RefreshCollected(true)
ok(fmod.BookStamp() ~= s1, "the stamp (the minimap's rebuild key) changes with the checkbox")
local faded
for _, p in ipairs(pins) do if p.data.point.id == luddite.id then faded = p end end
ok(faded and not faded._hidden and faded._alpha < 1 and faded.Icon._desat == true, "Show collected books on: it shows faded and grey", faded and (tostring(faded._hidden) .. " " .. tostring(faded._alpha) .. " " .. tostring(faded.Icon._desat)))
local other
for _, p in ipairs(pins) do if p.data.point.id ~= luddite.id then other = p end end
ok(other and other._alpha == 1 and other.Icon._desat == false and not other._hidden, "the others are as they were")
faded.OnEnter(faded)
ok(ttip[#ttip] == "Collected", "its tooltip ends with Collected", ttip[#ttip])
other.OnEnter(other)
ok(ttip[#ttip] ~= "Collected", "an uncollected book's tooltip does not")
fmod.db.finds.showCollected = false
fmod.RefreshCollected(true)
ok(faded._hidden == true, "checkbox off: hidden again")
-- the dungeon's map
local fmade = {}
CreateFrame = function()
	local b = { _shown = false }
	function b:SetParent() end function b:SetFrameLevel() end function b:SetSize() end function b:ClearAllPoints() end
	function b:SetPoint(_, rel, _, x, y) self._x, self._y = x, y end
	function b:Show() self._shown = true end function b:Hide() self._shown = false end
	function b:SetAlpha(a) self._alpha = a end
	function b:CreateTexture() return { SetAllPoints = function() end, SetDesaturated = function(t, v) t._desat = v end } end
	function b:SetScript() end
	fmade[#fmade + 1] = b
	return b
end
local sec
for _, b in ipairs(books) do if b.title == "Secrets of the Dreamers" and b.inst then sec = b end end
local view = { inst = { sec.inst, "Wailing Caverns" }, floor = sec.floor, page = { GetFrameLevel = function() return 3 end } }
local function Vis() local n = 0 for _, b in ipairs(fmade) do if b._shown then n = n + 1 end end return n end
fmod.PlaceDungeonFinds(view, 1000, 500)
ok(Vis() == 1, "the dungeon's book shows on its floor")
done[sec.quest] = true
fmod.RefreshCollected(true)
fmod.PlaceDungeonFinds(view, 1000, 500)
ok(Vis() == 0, "turned in: gone from the dungeon's map too", Vis())
fmod.db.finds.showCollected = true
fmod.RefreshCollected(true)
fmod.PlaceDungeonFinds(view, 1000, 500)
local fb
for _, b in ipairs(fmade) do if b._shown then fb = b end end
ok(Vis() == 1 and fb._alpha < 1 and fb.icon._desat == true and fb.tip[#fb.tip] == "Collected", "with the checkbox: faded, with Collected")
fmod.db.finds.showCollected = false
done = {}
fmod.RefreshCollected(true)

---------------------------------------------------------------------------
print("== 6. the minimap: collected books hidden or faded; grouped townsfolk")
mod = fmod
local ms = { frames = {} }
local MiniOn = function() local l = {} for _, f in ipairs(ms.frames) do if f._shown and f._x then l[#l + 1] = f end end return l end
CreateFrame = function()
	local f = { _scripts = {}, kids = {} }
	function f:SetScript(n, fn) self._scripts[n] = fn if n == "OnUpdate" then ms.onUpdate = fn end end
	function f:RegisterEvent() end
	function f:CreateTexture() local t = { SetAllPoints = function() end, SetTexture = function() return true end, SetDesaturated = function(t, v) t._desat = v end,
		ClearAllPoints = function() end, SetSize = function() end, SetPoint = function() end, SetVertexColor = function() end }
		function t:Show() self._shown = true end function t:Hide() self._shown = false end self.kids[#self.kids + 1] = t return t end
	function f:SetAlpha(a) self._alpha = a end
	function f:SetParent() end function f:SetFrameLevel() end function f:SetSize() end function f:ClearAllPoints() end
	function f:SetPoint(_, rel, _, x, y) self._x, self._y = x, y end
	function f:Show() self._shown = true end function f:Hide() self._shown = false end
	ms.frames[#ms.frames + 1] = f
	return f
end
Minimap = { GetWidth = function() return 140 end, GetZoom = function() return 0 end }
function GetCVar() return "0" end
function GetTime() return 100 end
C_Minimap = { GetUiMapID = function() return 1436 end, GetViewRadius = function() return 200 end }
function C_Map.GetBestMapForUnit() return 1436 end
function C_Map.GetMapWorldSize() return 1000, 1000 end
function C_Map.GetPlayerMapPosition() return { x = 0.5, y = 0.5, GetXY = function() return 0.5, 0.5 end } end
function GetInstanceInfo() return "", "none", 1, "", 5, 0, false, 0 end
ns2.Safe = { Call = function(fn, ...) return fn(...) end, IsSecret = function() return false end }
ns2.MapStitch = { Look = function() end, zoomHooks = {} }
ns2.TownsfolkData = { records = {} }
fmod.TOWNSFOLK = { { key = "innkeeper", look = {} }, { key = "vendor", look = {} } }
fmod.TownsfolkGameKey = function() return nil end
fmod.GameTracked = function() return false end
-- (the grouping code on the same module)
local gS = { zoomHooks = {}, PinUnits = function() return 1, 1 end, GetPinSet = function() return nil end }
ns2.MapStitch = gS
assert(loadfile(root .. "Map/TownsfolkGroup.lua"))("Valhalla", ns2)
assert(loadfile(root .. "Map/TownsfolkMinimap.lua"))("Valhalla", ns2)
local savedBooks = fdata.FindsData.books
fdata.FindsData.books = { { id = 7, item = 70, quest = 700, title = "Mini Book", zone = "Westfall", map = 1436, x = 50.5, y = 50 } }
fmod.FindsReset()
fmod.db.townsfolkMaster, fmod.db.townsfolkMinimap, fmod.db.townsfolk = false, false, {}
fmod.db.finds = { books = true, rares = false, showCollected = false }
fmod.RefreshCollected(true)
fmod:UpdateTownsfolkMinimap()
ok(#MiniOn() == 1, "an uncollected book is on the minimap", #MiniOn())
done[700] = true
fmod.RefreshCollected(true)
ok(#MiniOn() == 0, "turned in: gone from the minimap at once (the key changed)", #MiniOn())
fmod.db.finds.showCollected = true
fmod.RefreshCollected(true)
local mb = MiniOn()[1]
ok(mb and mb._alpha < 1, "'Show collected books' on: faded on the minimap")
done[700] = nil
fmod.RefreshCollected(true)
ok(#MiniOn() == 1 and MiniOn()[1]._alpha == 1, "and not faded again once it is back")
fmod.db.finds = { books = false, rares = false, showCollected = false }
fdata.FindsData.books = savedBooks
fmod.FindsReset()
-- townsfolk on the minimap: two on top of each other (3 yards apart is 1 px), a third 100 yards away
ns2.TownsfolkData = { records = {
	{ id = 1, name = "Inn", title = "Innkeeper", faction = "AH", type = "innkeeper", map = 1436, x = 50, y = 50 },
	{ id = 2, name = "Shop", title = "General Goods", faction = "AH", type = "vendor", map = 1436, x = 50.3, y = 50 },
	{ id = 3, name = "Far", title = "Vendor", faction = "AH", type = "vendor", map = 1436, x = 60, y = 50 },
} }
fmod.db.townsfolkMaster, fmod.db.townsfolkMinimap, fmod.db.townsfolk = true, true, { innkeeper = true, vendor = true }
fmod.db.finds = { books = false, rares = false }
fmod:UpdateTownsfolkMinimap()
local on = MiniOn()
local lead
for _, f in ipairs(on) do if f.members then lead = f end end
ok(#on == 2 and lead and #lead.members == 2 and lead.members[1].name == "Inn" and lead.members[2].name == "Shop", "two crowding townsfolk are one button that lists both; the far one is its own", #on)
ok(lead and lead.kids[2] and lead.kids[2]._shown, "the group's button shows the stacked outline")
local lines2 = {}
GameTooltip = { SetOwner = function() end, AddLine = function(_, t) lines2[#lines2 + 1] = t end, AddDoubleLine = function(_, a, b) lines2[#lines2 + 1] = a .. "|" .. b end, Show = function() end }
lead._scripts.OnEnter(lead)
ok(lines2[1] == "Inn|Innkeeper" and lines2[2] == "Shop|General Goods", "hovering it lists every member with its title", lines2[1])
-- (a rerun without a change must not redo it: swap the group function and watch)
local calls2 = 0
local realGroup = fmod.GroupPoints
fmod.GroupPoints = function(...) calls2 = calls2 + 1 return realGroup(...) end
for _ = 1, 20 do ms.onUpdate(nil, 0.6) end
ok(calls2 == 0, "20 refreshes with nothing changed do not group again", calls2)
Minimap.GetWidth = function() return 280 end   -- (a bigger minimap: 3 yards is 2 px, still crowded; the far one stays)
ms.onUpdate(nil, 0.6)
ok(calls2 == 1, "a minimap size change groups again, once", calls2)
fmod.GroupPoints = realGroup

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
