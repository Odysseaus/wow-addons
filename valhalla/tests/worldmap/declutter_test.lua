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
local groupMod = mod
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
	local pin = { u = u, v = v, look = { size = size or 22 }, data = { name = name, sub = sub }, _shown = true, kids = {}, anchor = {} }
	function pin:ClearAllPoints() end
	function pin:SetPoint(_, anchor, _, x, y) self._ox, self._oy = x or 0, y or 0 end
	function pin:GetScale() return self._scale or 1 end
	function pin:Hide() self._shown = false end
	function pin:Show() self._shown = true end
	function pin:IsShown() return self._shown end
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
ok(inn._shown and inn.stack == nil and #inn.kids == 0, "1.2.79: the leader is just its own icon, no stacked copies behind it")
ok(mail._shown and mail.group == nil, "a lone icon is just itself")
ux, vy = 100000, 100000              -- zoomed in: 50 px apart
mod.GroupTownsfolkNow()
ok(ven._shown and inn.group == nil and ven2._shown == false,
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
ok(faded and not faded._hidden and faded._alpha == 1 and faded.Icon._desat == false, "1.2.79: Show collected books on: it shows at full look, like the other books", faded and (tostring(faded._hidden) .. " " .. tostring(faded._alpha) .. " " .. tostring(faded.Icon._desat)))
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
ok(Vis() == 1 and fb._alpha == 1 and not fb.icon._desat and fb.tip[#fb.tip] == "Collected", "1.2.79: with the checkbox: full look on the dungeon's map, tooltip says Collected")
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
ok(mb and mb._alpha == 1, "1.2.79: 'Show collected books' on: full look on the minimap")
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
ok(lead and #lead.kids == 1, "1.2.79: the group's button is just its leader icon, no stacked copies", lead and #lead.kids)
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


---------------------------------------------------------------------------
print("== 7. (1.2.79) close but not merged: nudged apart on screen")
local gmod = groupMod
local function Off(p) return math.sqrt((p._ox or 0) ^ 2 + (p._oy or 0) ^ 2) end
local function Dist(a, b)
	-- the drawn distance: own spot plus nudge (screen units)
	local ax, ay = a.u * ux, -a.v * vy
	local bx, by = b.u * ux, -b.v * vy
	return math.sqrt((ax + (a._ox or 0) - bx - (b._ox or 0)) ^ 2 + (ay + (a._oy or 0) - by - (b._oy or 0)) ^ 2)
end
-- two icons 1.0 icon widths apart (22 px): pushed to 1.3 widths (28.6 px), each moving half
local a1 = Pin(0.5, 0.5, "vendor", "A", nil)
local b1 = Pin(0.5 + 22 / 1000, 0.5, "vendor", "B", nil)
SetOf("tf_innkeeper", {}) SetOf("tf_vendor", { a1, b1 }) SetOf("tf_mailbox", {}) SetOf("tf_spirit", {})
ux, vy = 1000, 1000
gmod.GroupTownsfolkNow()
ok(a1.group == nil and b1.group == nil and a1._shown and b1._shown, "1.0 icon widths apart: not one group, both drawn")
ok(math.abs(Dist(a1, b1) - 22 * 1.3) < 0.2, "and nudged to 1.3 icon widths apart", Dist(a1, b1))
ok(math.abs(Off(a1) - Off(b1)) < 0.01 and Off(a1) > 3 and Off(a1) < 3.5, "each moves half of what was missing (3.3 px)", Off(a1))
-- farther than 1.3 widths: left alone
local a2 = Pin(0.5, 0.5, "vendor", "A", nil)
local b2 = Pin(0.5 + 30 / 1000, 0.5, "vendor", "B", nil)
SetOf("tf_vendor", { a2, b2 })
gmod.GroupTownsfolkNow()
ok(Off(a2) == 0 and Off(b2) == 0, "30 px apart (1.36 widths): not moved")
-- exact same spot: one group, no nudge
local a3 = Pin(0.5, 0.5, "innkeeper", "Inn", "Innkeeper")
local b3 = Pin(0.5, 0.5, "vendor", "Shop", "Goods")
SetOf("tf_innkeeper", { a3 }) SetOf("tf_vendor", { b3 })
gmod.GroupTownsfolkNow()
ok(a3.group and b3.grouped and Off(a3) == 0, "exactly the same spot: one group, and it is not nudged")
-- a pin's own scale: the offset is in the pin's units
local a4 = Pin(0.5, 0.5, "vendor", "A", nil) a4._scale = 2
local b4 = Pin(0.5 + 22 / 1000, 0.5, "vendor", "B", nil) b4._scale = 2
SetOf("tf_innkeeper", {}) SetOf("tf_vendor", { a4, b4 })
gmod.GroupTownsfolkNow()
ok(math.abs(Off(a4) - 3.3 / 2) < 0.1, "a pin at scale 2 gets half the offset in its own units", Off(a4))
-- real data: Stormwind's Park and Mage Quarter class trainers
local d = {}
assert(loadfile(root .. "Data/Forever/Townsfolk.lua"))("V", d)
local recs = d.TownsfolkData.records
local WYD, HYD = 1737.5, 1158.34      -- Stormwind City, yards
local want = { ["Maldryn"] = true, ["Nara Meideros"] = true, ["Sheldras Moontree"] = true, ["Theridran"] = true,
	["Elsharin"] = true, ["Jennea Cannon"] = true, ["Larimaine Purdue"] = true }
local pinsByName = {}
local ct = {}
for _, r in ipairs(recs) do
	if r.map == 1453 and r.type == "classTrainer" then
		local p = Pin(r.x / 100, r.y / 100, "classTrainer", r.name, r.title)
		ct[#ct + 1] = p
		pinsByName[r.name] = p
	end
end
gmod.TOWNSFOLK = { { key = "classTrainer" } }
SetOf("tf_classTrainer", ct)
local function PairGap(n1, n2)
	local a, b = pinsByName[n1], pinsByName[n2]
	local dx = (a.u - b.u) * WYD * kpp
	local dy = (a.v - b.v) * HYD * kpp
	return math.sqrt(dx * dx + dy * dy)
end
-- screen units = normalized * units; yards: x * WYD. Choose units so that px per yard = kpp: units = kpp * WYD (x), kpp * HYD (y)
local results = {}
for _, kpp in ipairs({ 0.6, 0.75 }) do
	ux, vy = kpp * WYD, kpp * HYD
	gmod.GroupTownsfolkNow()
	local shown = 0
	for _, p in ipairs(ct) do if p._shown and not p.grouped then shown = shown + 1 end end
	-- pair distances after nudging, in px
	local function After(n1, n2)
		local a, b = pinsByName[n1], pinsByName[n2]
		local ax, ay = a.u * ux + (a._ox or 0), -a.v * vy + (a._oy or 0)
		local bx, by = b.u * ux + (b._ox or 0), -b.v * vy + (b._oy or 0)
		return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
	end
	results[kpp] = { After("Larimaine Purdue", "Elsharin"), After("Maldryn", "Theridran"), shown }
end
for kpp, r in pairs(results) do
	ok(r[1] >= 22 * 1.25 and r[2] >= 22 * 1.25, ("Stormwind at %.2f px/yard: Mage Quarter and Park class trainers are ~1.3 icon widths apart after the nudge"):format(kpp),
		("%.1f px, %.1f px"):format(r[1], r[2]))
end
-- Goldshire exact-spot group stays one group
local gs = {}
for _, r in ipairs(recs) do
	if r.map == 1429 and math.abs(r.x - 43.8) < 0.01 and math.abs(r.y - 65.8) < 0.01 then gs[#gs + 1] = Pin(r.x / 100, r.y / 100, r.type, r.name, r.title) end
end
gmod.TOWNSFOLK = { { key = "innkeeper" }, { key = "food" }, { key = "classTrainer" } }
SetOf("tf_innkeeper", {}) SetOf("tf_food", {}) SetOf("tf_classTrainer", {})
for _, p in ipairs(gs) do end
-- put them in their kinds' sets
local byset = { tf_innkeeper = {}, tf_food = {}, tf_classTrainer = {} }
local idx = 1
for _, r in ipairs(recs) do
	if r.map == 1429 and math.abs(r.x - 43.8) < 0.01 and math.abs(r.y - 65.8) < 0.01 then
		local key = "tf_" .. r.type
		byset[key] = byset[key] or {}
		table.insert(byset[key], gs[idx]) idx = idx + 1
	end
end
for k, v in pairs(byset) do SetOf(k, v) end
ux, vy = 1000, 1000
gmod.GroupTownsfolkNow()
local leaders, drawnN = 0, 0
for _, p in ipairs(gs) do if p.group then leaders = leaders + 1 end if not p.grouped then drawnN = drawnN + 1 end end
ok(#gs == 3 and leaders == 1 and drawnN == 1, "Goldshire 43.8, 65.8: the three NPCs on one spot stay one group (one drawn icon)", #gs .. " " .. leaders .. " " .. drawnN)
-- (1.2.80) books and rares are movers in the collision pass now, but never grouped: grouping only reads tf_ sets
ok(read("Map/TownsfolkGroup.lua"):find('local MOVERS = { "fd_books", "fd_rares" }', 1, true) ~= nil
	and not read("Map/TownsfolkGroup.lua"):find("GroupPoints(drawn", 1, true), "1.2.80: books and rares are in the collision pass as movers, and are never grouped")

---------------------------------------------------------------------------
print("== 8. (1.2.79) the minimap: close townsfolk nudged apart")
-- 280 px minimap, 200 yard radius: 0.7 px a yard. Two vendors 18 yards apart = 12.6 px (1.05 of the 12 px button):
-- closer than 1.3 buttons (15.6 px) but farther than the grouping reach (9.6 px): nudged apart, not merged.
ns2.TownsfolkData = { records = {
	{ id = 11, name = "West", title = "Vendor", faction = "AH", type = "vendor", map = 1436, x = 49.0, y = 50 },
	{ id = 12, name = "East", title = "Vendor", faction = "AH", type = "vendor", map = 1436, x = 50.8, y = 50 },
} }
fmod.db.townsfolkMaster, fmod.db.townsfolkMinimap, fmod.db.townsfolk = true, true, { vendor = true }
fmod.db.finds = { books = false, rares = false }
fmod:UpdateTownsfolkMinimap()
local mn = MiniOn()
local gap
if #mn == 2 then gap = math.abs(mn[1]._x - mn[2]._x) end
ok(#mn == 2 and gap and math.abs(gap - 12 * 1.3) < 0.3, "two vendors 18 yards apart are drawn 1.3 buttons apart on the minimap", gap)
---------------------------------------------------------------------------
print("== 9. (1.2.80) one collision pass: books and rares move off fixed pins; books never grouped")
-- zone percent -> screen px: ux = zone width in yards x px per yard
local function ZP(key, pins) SetOf(key, pins) end
local function POff(p) return math.sqrt((p._ox or 0) ^ 2 + (p._oy or 0) ^ 2) end
local function PDist(a, b)
	local ax, ay = a.u * ux + (a._ox or 0), -(a.v * vy) + (a._oy or 0)
	local bx, by = b.u * ux + (b._ox or 0), -(b.v * vy) + (b._oy or 0)
	return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2)
end
for _, k in ipairs({ "tf_innkeeper", "tf_vendor", "tf_mailbox", "tf_spirit", "tf_classTrainer", "tf_food" }) do SetOf(k, {}) end
gmod.TOWNSFOLK = {}
-- Necromancy 101 (WPL 69.25, 72.4) on the Scholomance entrance (69.05, 72.97); WPL 4300 x 2866.67 yd; zone-fill 0.33 px/yd
local WPLW, WPLH = 4300, 2866.67
local book = Pin(0.6925, 0.724, "book", "Necromancy 101", nil, 18)
local scholo = Pin(0.6905, 0.7297, "dungeon", "Scholomance", nil, 26)
ZP("fd_books", { book }) ZP("fd_rares", {}) ZP("dungeons", { scholo })
for _, k in ipairs({ "flight", "boats", "zeppelins", "quests", "userpins", "notes", "waypoint", "ping" }) do SetOf(k, {}) end
ux, vy = 0.33 * WPLW, 0.33 * WPLH
local before = PDist(book, scholo)
gmod.GroupTownsfolkNow()
local want = 1.3 * (18 + 26) / 2
ok(before < want, "Necromancy 101 and the Scholomance entrance overlap before the pass", ("%.1f px, wanted %.1f"):format(before, want))
ok(PDist(book, scholo) >= want - 0.05, "1.2.80: Necromancy 101 is moved off the Scholomance entrance (1.3 x mean size apart)", ("%.1f px"):format(PDist(book, scholo)))
ok(POff(scholo) == 0, "and the Scholomance entrance stays put", POff(scholo))
ok(POff(book) > 0, "the book is the one that moved", POff(book))
-- the Wailing Caverns entrance pointer: a book pin exactly on the entrance (Barrens 47.69, 34.98)
local BARW, BARH = 10133.34, 6756.25
local ptr = Pin(0.47685, 0.34984, "book", "Secrets of the Dreamers", nil, 18)
ptr.data = { point = { entrance = 43, inside = "Wailing Caverns" } }
local wc = Pin(0.47685, 0.34984, "dungeon", "Wailing Caverns", nil, 26)
ZP("fd_books", { ptr }) ZP("dungeons", { wc })
ux, vy = 0.27 * BARW, 0.27 * BARH
gmod.GroupTownsfolkNow()
ok(POff(wc) == 0 and POff(ptr) > 0 and PDist(ptr, wc) >= want - 0.05, "1.2.80: the Wailing Caverns entrance pointer moves beside the entrance, which stays put",
	("%.1f px apart, pointer moved %.1f"):format(PDist(ptr, wc), POff(ptr)))
-- two books: The Lessons of Ta'zo, Orgrimmar 38.63, 77.33 and 38.3, 78.7 (1402.61 x 935.42 yd)
local ORGW, ORGH = 1402.61, 935.42
local t1 = Pin(0.3863, 0.7733, "book", "The Lessons of Ta'zo", nil, 18)
local t2 = Pin(0.3830, 0.7870, "book", "The Lessons of Ta'zo", nil, 18)
ZP("fd_books", { t1, t2 }) ZP("dungeons", {})
ux, vy = 1400 / ORGW, 1400 / ORGH
gmod.GroupTownsfolkNow()
ok(PDist(t1, t2) >= 18 * 1.3 - 0.05, "1.2.80: the two Lessons of Ta'zo books are separated to 1.3 book widths", ("%.1f px"):format(PDist(t1, t2)))
ok(math.abs(POff(t1) - POff(t2)) < 0.05, "two books split the push evenly", ("%.2f %.2f"):format(POff(t1), POff(t2)))
ok(t1.group == nil and t2.group == nil and t1._shown and t2._shown, "books never merge into a group: both are drawn")
-- a book exactly on another book: still two drawn books, pushed apart
local e1 = Pin(0.5, 0.5, "book", "A", nil, 18)
local e2 = Pin(0.5, 0.5, "book", "B", nil, 18)
ZP("fd_books", { e1, e2 })
ux, vy = 1000, 1000
gmod.GroupTownsfolkNow()
ok(e1._shown and e2._shown and not e1.grouped and not e2.grouped and math.abs(PDist(e1, e2) - 18 * 1.3) < 0.05,
	"two books on one spot stay two books, nudged apart", PDist(e1, e2))
-- books are pushed off other fixed layers too: a quest objective icon, one of your pins
local qb = Pin(0.5, 0.5, "book", "Book", nil, 18)
local qp = Pin(0.5 + 5 / 1000, 0.5, "quest", "Quest", nil, 20)
local up = Pin(0.2, 0.2, "userpin", "My pin", nil, 24)
ZP("fd_books", { qb }) ZP("quests", { qp }) ZP("userpins", { up })
gmod.GroupTownsfolkNow()
ok(POff(qp) == 0 and PDist(qb, qp) >= 1.3 * (18 + 20) / 2 - 0.05, "a book is pushed fully off a quest objective icon, which stays put", PDist(qb, qp))
-- a book near a townsfolk icon: both movers, split
local tb = Pin(0.5, 0.5, "book", "Book", nil, 18)
local tv = Pin(0.5 + 10 / 1000, 0.5, "vendor", "Vendor", nil, 22)
ZP("fd_books", { tb }) ZP("quests", {}) ZP("tf_vendor", { tv })
gmod.TOWNSFOLK = { { key = "vendor" } }
gmod.GroupTownsfolkNow()
ok(POff(tb) > 0 and POff(tv) > 0 and math.abs(POff(tb) - POff(tv)) < 0.05 and PDist(tb, tv) >= 1.3 * (18 + 22) / 2 - 0.05,
	"a book and a townsfolk icon are both movers: they split the push", ("%.2f %.2f %.1f"):format(POff(tb), POff(tv), PDist(tb, tv)))
-- a hidden (collected) book is not in the pass
local hb = Pin(0.5, 0.5, "book", "Collected", nil, 18) hb:Hide()
local hd = Pin(0.5, 0.5, "dungeon", "Entrance", nil, 26)
ZP("fd_books", { hb }) ZP("tf_vendor", {}) ZP("dungeons", { hd })
gmod.TOWNSFOLK = {}
gmod.GroupTownsfolkNow()
ok(POff(hb) == 0 and POff(hd) == 0, "a hidden book takes no part in the pass")
-- a layer switched off: its pins leave the pass, and a book it had pushed goes back
local sb = Pin(0.5, 0.5, "book", "Book", nil, 18)
local sd = Pin(0.5 + 2 / 1000, 0.5, "dungeon", "Entrance", nil, 26)
ZP("fd_books", { sb }) ZP("dungeons", { sd })
gmod.GroupTownsfolkNow()
ok(POff(sb) > 0, "book pushed off the entrance")
sets.dungeons.on = false
gmod.GroupTownsfolkNow()
ok(POff(sb) == 0, "dungeon layer switched off: the book goes back to its own spot", POff(sb))
sets.dungeons.on = true
-- no Townsfolk at all: the pass still runs for books
---------------------------------------------------------------------------
print("== 10. (1.2.80) the minimap: books and rares stay clear of townsfolk")
-- 280 px minimap, 200 yard radius: 0.7 px a yard. Map 1000 x 1000 yd. A book and a vendor 8 yards apart (5.6 px):
-- closer than 1.3 buttons (15.6 px): both move, half each.
ns2.TownsfolkData = { records = {
	{ id = 21, name = "Vendor", title = "Vendor", faction = "AH", type = "vendor", map = 1436, x = 50.8, y = 50 },
} }
fdata.FindsData.books = { { id = 7, item = 70, quest = 700, title = "Mini Book", zone = "Westfall", map = 1436, x = 50.0, y = 50 } }
fmod.FindsReset()
fmod.db.townsfolkMaster, fmod.db.townsfolkMinimap, fmod.db.townsfolk = true, true, { vendor = true }
fmod.db.finds = { books = true, rares = false, showCollected = false }
fmod:UpdateTownsfolkMinimap()
mn = MiniOn()
gap = nil
if #mn == 2 then gap = math.sqrt((mn[1]._x - mn[2]._x) ^ 2 + (mn[1]._y - mn[2]._y) ^ 2) end
ok(#mn == 2 and gap and math.abs(gap - 12 * 1.3) < 0.3, "1.2.80: a book 8 yards from a vendor is drawn 1.3 buttons away from it on the minimap", (#mn) .. " " .. tostring(gap))
local moved = 0
for _, b in ipairs(mn) do if math.abs(b._x - 0) > 0.5 or math.abs(b._y - 0) > 0.5 then moved = moved + 1 end end
-- two books close together separate too, and stay two
ns2.TownsfolkData = { records = {} }
fdata.FindsData.books = {
	{ id = 8, item = 80, quest = 800, title = "Book A", zone = "Westfall", map = 1436, x = 50.0, y = 50 },
	{ id = 9, item = 90, quest = 900, title = "Book B", zone = "Westfall", map = 1436, x = 50.6, y = 50 },
}
fmod.FindsReset()
fmod:UpdateTownsfolkMinimap()
mn = MiniOn()
gap = nil
if #mn == 2 then gap = math.sqrt((mn[1]._x - mn[2]._x) ^ 2 + (mn[1]._y - mn[2]._y) ^ 2) end
ok(#mn == 2 and gap and math.abs(gap - 12 * 1.3) < 0.3, "1.2.80: two books close together on the minimap are two buttons 1.3 apart", (#mn) .. " " .. tostring(gap))
print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
