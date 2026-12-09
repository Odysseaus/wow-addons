-- Box tests for Data/Forever/Finds.lua and Map/Finds.lua (1.2.77): library books and rare mobs on the world
-- map, the minimap and a dungeon's map. Lua 5.1.
-- Run: lua5.1 valhalla/tests/worldmap/finds_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(file) return assert(io.open(root .. file)):read("*a") end

local known = {}
for _, file in ipairs({ "Data/Forever/Levels.lua", "Data/Forever/Fishing.lua", "Data/Forever/Banners.lua" }) do
	for id in read(file):gmatch("%[(%d+)%]") do known[tonumber(id)] = true end
end

---------------------------------------------------------------------------
print("== 1. the data: real spots on maps Valhalla draws")
local ns = {}
assert(loadfile(root .. "Data/Forever/Finds.lua"))("Valhalla", ns)
local data = ns.FindsData
ok(type(data) == "table" and #data.books > 0 and #data.rares > 0, "Finds.lua loads books and rares", data and (#data.books .. " / " .. #data.rares))
local ids, badBook, zero = {}, 0, 0
local byTitle = {}
for _, b in ipairs(data.books) do
	ids[b.id] = true
	byTitle[b.title] = byTitle[b.title] or {}
	table.insert(byTitle[b.title], b)
	if type(b.title) ~= "string" or b.title == "" then badBook = badBook + 1 end
	if b.entrance then
		if not (known[b.map] and type(b.entrance) == "number" and b.x == nil) then badBook = badBook + 1 end
	elseif b.inst then
		if not (type(b.floor) == "number" and b.x > 0 and b.x < 100 and b.y > 0 and b.y < 100) then badBook = badBook + 1 end
	elseif not (known[b.map] and b.x > 0 and b.x <= 100 and b.y > 0 and b.y <= 100) then badBook = badBook + 1 end
end
local n = 0 for _ in pairs(ids) do n = n + 1 end
ok(n == 40, "the 40 library books are all here, one object id each", n)
ok(badBook == 0, "every book spot has a title and a place (an outdoor map, a dungeon floor or an entrance pointer)", badBook)
local function Spots(title) return byTitle[title] or {} end
local bew = Spots("Bewitchments and Glamours")
ok(#bew == 1 and bew[1].map == 1436 and bew[1].x == 45.4 and bew[1].y == 70.5, "Bewitchments and Glamours: Westfall 45.4, 70.5 (the guide; not Zephras Isle)")
local rumi = Spots("Rumi of Gnomeregan: The Collected Works")
local rl, rw
for _, s in ipairs(rumi) do
	if s.map == 1432 then rl = s end
	if s.map == 1436 then rw = s end
end
ok(#rumi == 2 and rl and rl.x == 35.5 and rl.y == 48.3 and rw and rw.x == 52.7 and rw.y == 53.8, "Rumi of Gnomeregan: both Loch Modan 35.5, 48.3 and Westfall 52.7, 53.8")
local sec = Spots("Secrets of the Dreamers")
local secIn, secOut
for _, s in ipairs(sec) do if s.inst then secIn = s elseif s.entrance then secOut = s end end
ok(#sec == 2 and secIn and secIn.inst == 43 and secIn.floor == 1 and secIn.x == 52.8 and secIn.y == 54.7,
	"Secrets of the Dreamers: Wailing Caverns' own map, 52.8, 54.7 (floor 1)")
ok(secOut and secOut.map == 1413 and secOut.entrance == 43 and secOut.inside == "Wailing Caverns",
	"and a pointer on The Barrens at Wailing Caverns' entrance (placed from the game's entrance table)")
ok(#data.librarians.A.name > 0 and data.librarians.H.name == "Owen Thadd" and data.librarians.A.name == "Garion Wendell", "both librarians")
local rareIds, badRare, dup = {}, 0, {}
for _, r in ipairs(data.rares) do
	rareIds[r.id] = true
	if not (known[r.map] and type(r.name) == "string" and r.name ~= "" and type(r.level) == "string" and type(r.elite) == "boolean"
		and r.x > 0 and r.x <= 100 and r.y > 0 and r.y <= 100) then badRare = badRare + 1 end
	if r.name:find("UNUSED", 1, true) then badRare = badRare + 1 end
	local key = r.id .. ":" .. r.map .. ":" .. r.x .. ":" .. r.y
	if dup[key] then badRare = badRare + 1 end
	dup[key] = true
end
local rn = 0 for _ in pairs(rareIds) do rn = rn + 1 end
ok(badRare == 0, "every rare spot has a name, a level, Rare / Rare Elite, a real spot (never 0,0) on a map Valhalla draws, no unused NPC", badRare)
ok(rn >= 300 and #data.rares >= rn, "hundreds of rares are placed", rn .. " rares, " .. #data.rares .. " spots")
local sawBjarn, sawElite, sawPlain = false, false, false
for _, r in ipairs(data.rares) do
	if r.id == 1130 and r.map == 1426 then sawBjarn = true end
	if r.elite then sawElite = true else sawPlain = true end
end
ok(sawBjarn and sawElite and sawPlain, "Bjarn (Dun Morogh), a Rare Elite and a plain Rare are in")

---------------------------------------------------------------------------
print("== 2. the world map: a pin set per layer, its own checkbox, no Townsfolk switch")
local sets, added = {}, {}
local entranceCalls = 0
local S = {
	IsBuilt = function() return true end,
	PinSet = function(key) local s = sets[key] or { key = key, on = true, pins = {} } sets[key] = s return s end,
	GetPinSet = function(key) return sets[key] end,
	SetPinSetOn = function(set, on) set.on = on and true or false end,
	Rect = function(id) if known[id] then return 0, 1, 0, 1 end end,
	EntranceAt = function(g) entranceCalls = entranceCalls + 1 return 0.46, 0.365 end,   -- (uiMap 1413: Rect 0..1)
	AddPin = function(set, u, v, look, d)
		local pin = { u = u, v = v, look = look, data = d, SetScript = function(self, n, fn) self[n] = fn end,
			Show = function(self) self._hidden = false end, Hide = function(self) self._hidden = true end, SetAlpha = function(self, a) self._alpha = a end,
			Icon = { SetDesaturated = function(self, v) self._desat = v end } }
		set.pins[#set.pins + 1] = pin
		return pin
	end,
	Look = function() end,
}
local mod = { defaults = {}, db = { finds = { books = true, rares = true } } }
function ns:GetModule() return mod end
ns.MapStitch = S
ns.RegisterEvent = function(owner, e, fn) ns.events = ns.events or {} ns.events[e] = fn return true end
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.MapPlaces = { instances = { { 1, -751.1, -2209.2, { { 43, "Wailing Caverns", false, 15, 24 } } } } }
ns.MapDungeonMaps = { [43] = { { tiles = {} } }, [33] = { { tiles = {} }, { tiles = {} } } }
C_Timer = { After = function(_, fn) fn() end }
C_Map = { GetMapInfo = function(id) local names = { [1436] = "Westfall", [1413] = "The Barrens", [1432] = "Loch Modan" } return names[id] and { name = names[id] } end }
LEVEL = "Level"
local faction = "Alliance"
function UnitFactionGroup() return faction end
local fakeTip
local tip = { lines = {} }
GameTooltip = {
	SetOwner = function(self) self.lines = {} end,
	AddLine = function(self, t) self.lines[#self.lines + 1] = t end,
	Show = function() end,
}
function GameTooltip_Hide() end
assert(loadfile(root .. "Map/Finds.lua"))("Valhalla", ns)
ok(mod.defaults.finds.books == true and mod.defaults.finds.rares == true, "both boxes are on by default")
ok(mod.FindsWanted("books") and mod.FindsWanted("rares"), "both are wanted")
mod.db.townsfolkMaster = false
mod.db.townsfolk = {}
mod:RefreshFinds()
local nb, nr = #sets.fd_books.pins, #sets.fd_rares.pins
local outdoorBooks = 0
for _, b in ipairs(data.books) do if b.map then outdoorBooks = outdoorBooks + 1 end end
ok(nb == outdoorBooks, "every outdoor book spot (and the entrance pointer) is a pin; the one inside Wailing Caverns is not", nb .. " vs " .. outdoorBooks)
ok(nr == #data.rares, "every rare spot is a pin, with the Townsfolk switch off", nr .. " vs " .. #data.rares)
ok(sets.fd_books.on and sets.fd_rares.on, "both sets are on")
local pointer
for _, p in ipairs(sets.fd_books.pins) do if p.data.tip[2] == "Inside Wailing Caverns" then pointer = p end end
ok(pointer and math.abs(pointer.u - 0.46) < 1e-9 and math.abs(pointer.v - 0.365) < 1e-9, "the pointer is at the entrance the game's table gives (0.46, 0.365 here), not made up", pointer and pointer.u)
mod:RefreshFinds()
ok(#sets.fd_books.pins == nb and #sets.fd_rares.pins == nr, "a set already built is not built again")
mod.db.finds.rares = false
mod:RefreshFinds()
ok(sets.fd_rares.on == false and sets.fd_books.on == true, "Rare mobs off hides only the rares")
mod.db.finds.rares = true
mod:RefreshFinds()
ok(sets.fd_rares.on == true, "and on again shows them")
mod.db.finds = nil
ok(mod.FindsWanted("books") and mod.FindsWanted("rares"), "a missing key is on (old saves)")
mod.db.finds = { books = true, rares = true }

print("== 3. the tooltips")
local function TipOf(pin) mod.ShowFindsTip(pin, pin.data.tip) return GameTooltip.lines end
local bookPin
for _, p in ipairs(sets.fd_books.pins) do if p.data.tip[1] == "Nar'thalas Almanac, Vol. 74" then bookPin = p end end
local l = TipOf({ data = bookPin.data })
ok(l[1] == "Nar'thalas Almanac, Vol. 74" and l[2] == "Darkshore", "a book: its title first, then its zone", l[2])
ok(l[3] and l[3]:find("Garion Wendell", 1, true) and l[3]:find("49.0, 86.4", 1, true), "an Alliance player is told Garion Wendell, with the coordinates", l[3])
faction = "Horde"
mod.FindsReset()
local hp = mod.FindsPoints("books")
local ht
for _, p in ipairs(hp) do if p.name == "Goaz Scrolls" then ht = p.tip end end
ok(ht and ht[3]:find("Owen Thadd", 1, true) and ht[3]:find("74.0, 32.4", 1, true), "a Horde player is told Owen Thadd, Undercity", ht and ht[3])
faction = "Alliance"
mod.FindsReset()
local rp
for _, p in ipairs(mod.FindsPoints("rares")) do if p.id == 1130 then rp = p end end
ok(rp and rp.tip[1] == "Bjarn" and rp.tip[2]:find("Level 12", 1, true) and rp.tip[2]:find("Rare", 1, true), "a rare: its name, then Level N and Rare", rp and table.concat(rp.tip, " | "))
local eliteTip
for _, p in ipairs(mod.FindsPoints("rares")) do if p.id == 601 or p.tip[2]:find("Rare Elite", 1, true) then eliteTip = p.tip[2] break end end
ok(eliteTip and eliteTip:find("Rare Elite", 1, true), "a Rare Elite says Rare Elite", eliteTip)

---------------------------------------------------------------------------
print("== 4. the minimap: the same pool, the boxes' own switches, combat hides")
local clock = 100
function GetTime() return clock end
Minimap = { GetWidth = function() return 140 end, GetZoom = function() return 0 end }
function GetCVar() return "0" end
local miniMapID, viewR, instID = 1436, 200, 0
C_Minimap = { GetUiMapID = function() return miniMapID end, GetViewRadius = function() return viewR end }
function C_Map.GetBestMapForUnit() return miniMapID end
function C_Map.GetMapWorldSize(id) if id == 1436 or id == 1413 then return 1000, 800 end return 0, 0 end
local playerMX, playerMY = 0.5, 0.5
function C_Map.GetPlayerMapPosition()
	return { x = playerMX, y = playerMY, GetXY = function() return playerMX, playerMY end }
end
function GetInstanceInfo() return "Wailing Caverns", "party", 1, "", 5, 0, false, instID end
ns.Safe = { Call = function(fn, ...) return fn(...) end, IsSecret = function() return false end }
local mm = { frames = {}, events = {} }
local function Shown()
	local list = {}
	for _, f in ipairs(mm.frames) do if f._shown and f._x then list[#list + 1] = f end end
	return list
end
CreateFrame = function()
	local f = { _scripts = {} }
	function f:SetScript(n, fn) self._scripts[n] = fn if n == "OnUpdate" then mm.onUpdate = fn elseif n == "OnEvent" then mm.onEvent = fn end end
	function f:RegisterEvent(e) mm.events[e] = true end
	function f:CreateTexture() return { SetAllPoints = function() end, SetTexture = function() return true end, SetDesaturated = function(t, v) t._desat = v end } end
	function f:SetAlpha(a) self._alpha = a end
	function f:SetParent() end
	function f:SetFrameLevel() end
	function f:SetSize() end
	function f:ClearAllPoints() end
	function f:SetPoint(_, rel, _, x, y) self._rel, self._x, self._y = rel, x, y end
	function f:Show() self._shown = true end
	function f:Hide() self._shown = false end
	mm.frames[#mm.frames + 1] = f
	return f
end
InCombatLockdown = function() return false end
assert(loadfile(root .. "Map/TownsfolkMinimap.lua"))("Valhalla", ns)
ns.TownsfolkData = { records = {} }
mod.TOWNSFOLK = { { key = "innkeeper", look = {} } }
local function Frame(dt) mm.onUpdate(nil, dt or 0.016) end
-- real spots in the data around Westfall's Bewitchments book (45.4, 70.5): put the player 10 yards east of it
local saveBooks, saveRares = data.books, data.rares
data.books = { { id = 1, title = "Test Book", zone = "Westfall", map = 1436, x = 45.4, y = 70.5 } }
data.rares = { { id = 2, name = "Test Rare", level = "12", elite = true, map = 1436, x = 45.4, y = 70.5 } }
mod.FindsReset()
playerMX, playerMY = 0.454 - 0.01, 0.705
mod.db.townsfolkMaster, mod.db.townsfolkMinimap = false, false
mod.db.finds = { books = true, rares = true }
mod:UpdateTownsfolkMinimap()
local on = Shown()
ok(#on == 2, "with the Townsfolk switch and its Minimap tick both off, the book and the rare are on the minimap", #on)
local function near(a, b) return type(a) == "number" and math.abs(a - b) < 1e-6 end
ok(on[1] and near(on[1]._x, 3.5) and near(on[1]._y, 0), "10 yards east of you at a 200-yard radius on a 140 px minimap is 3.5 px right (the townsfolk placement)", on[1] and on[1]._x)
ok(on[1] and on[1].tip and on[1].name, "each has its tooltip lines")
mod.db.finds.rares = false
Frame(0.5)
ok(#Shown() == 1, "Rare mobs off removes the rare from the minimap at the next rebuild", #Shown())
mod.db.finds.books = false
mod.db.finds.rares = true
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 1, "and Library books off removes the book", #Shown())
mod.db.finds.books = true
mod:UpdateTownsfolkMinimap()
-- far away: outside the radius
playerMX = 0.9
Frame(0.016)
ok(#Shown() == 0, "a spot outside the minimap's radius is not shown", #Shown())
playerMX = 0.444
Frame(0.016)
ok(#Shown() == 2, "and shown again when you are near", #Shown())
InCombatLockdown = function() return true end
Frame(0.5)
ok(#Shown() == 0, "in combat every pin is hidden", #Shown())
InCombatLockdown = function() return false end
Frame(0.5)
ok(#Shown() == 2, "and back after it", #Shown())
mod.db.finds.books, mod.db.finds.rares = false, false
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 0, "both boxes off: nothing from this layer", #Shown())
-- townsfolk still work next to them, on their own switches
ns.TownsfolkData = { records = { { id = 9, name = "Inn", title = "Innkeeper", faction = "AH", type = "innkeeper", map = 1436, x = 45.4, y = 70.5 } } }
mod.db.townsfolkMaster, mod.db.townsfolkMinimap = true, true
mod.db.townsfolk = { innkeeper = true }
mod.db.finds = { books = true, rares = false }
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 2, "townsfolk and books together on the same minimap", #Shown())
mod.db.townsfolkMinimap = false
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 1, "the Townsfolk Minimap tick off drops only the townsfolk, not the book", #Shown())
-- a spot inside a dungeon: on the minimap when you're in that instance and it has one floor
data.books = { { id = 3, title = "Cave Book", zone = "Wailing Caverns", inst = 43, floor = 1, x = 52.8, y = 54.7 } }
data.rares = {}
mod.FindsReset()
mod.db.townsfolkMaster, mod.db.finds = false, { books = true, rares = true }
miniMapID = 1413
playerMX, playerMY = 0.528, 0.547
instID = 0
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 0, "a dungeon spot is not drawn outdoors", #Shown())
instID = 43
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 1, "and is drawn inside that dungeon", #Shown())
instID = 33
mod:UpdateTownsfolkMinimap()
ok(#Shown() == 0, "not in another instance", #Shown())
data.books, data.rares = saveBooks, saveRares
mod.FindsReset()

---------------------------------------------------------------------------
print("== 5. a dungeon's map: the spot on its floor")
local made = {}
local function Btn()
	local b = { _shown = false }
	function b:SetParent() end
	function b:SetFrameLevel() end
	function b:SetSize() end
	function b:ClearAllPoints() end
	function b:SetPoint(_, rel, _, x, y) self._x, self._y = x, y end
	function b:Show() self._shown = true end
	function b:Hide() self._shown = false end
	function b:CreateTexture() return { SetAllPoints = function() end, SetDesaturated = function() end } end
	function b:SetAlpha() end
	function b:SetScript(n, fn) self[n] = fn end
	made[#made + 1] = b
	return b
end
CreateFrame = Btn
local view = { inst = { 43, "Wailing Caverns" }, floor = 1, page = { GetFrameLevel = function() return 3 end } }
mod.db.finds = { books = true, rares = true }
mod.PlaceDungeonFinds(view, 1000, 500)
local vis = {}
for _, b in ipairs(made) do if b._shown then vis[#vis + 1] = b end end
ok(#vis == 1 and near(vis[1]._x, 528) and near(vis[1]._y, -273.5), "on floor 1 of Wailing Caverns the book is at 52.8%, 54.7% of the picture", #vis)
view.floor = 2
mod.PlaceDungeonFinds(view, 1000, 500)
vis = {} for _, b in ipairs(made) do if b._shown then vis[#vis + 1] = b end end
ok(#vis == 0, "not on another floor", #vis)
view.floor = 1
view.inst = { 33, "Shadowfang Keep" }
mod.PlaceDungeonFinds(view, 1000, 500)
vis = {} for _, b in ipairs(made) do if b._shown then vis[#vis + 1] = b end end
ok(#vis == 0, "not in another dungeon", #vis)
view.inst = { 43, "Wailing Caverns" }
mod.db.finds.books = false
mod.PlaceDungeonFinds(view, 1000, 500)
vis = {} for _, b in ipairs(made) do if b._shown then vis[#vis + 1] = b end end
ok(#vis == 0, "Library books off: no pin on the dungeon's map", #vis)

---------------------------------------------------------------------------
print("== 6. Questie: no second set of rares; the panel and the files")
local town = read("Map/Townsfolk.lua")
ok(not town:find('key = "rare"', 1, true) and not town:find("k.rare", 1, true), "Townsfolk.lua has no rare kind any more (so Questie's rares are never drawn beside ours)")
local panel = read("Map/Panel.lua")
ok(not panel:find('folk(L["Rare mobs"]', 1, true), "the Questie-only Rare mobs checkbox is gone")
ok(panel:find("mod.FINDS", 1, true) and panel:find('"finds." .. layer.key', 1, true), "the panel has Library books and Rare mobs from Finds.lua")
local toc = read("Valhalla.toc")
ok(toc:find("Data\\Forever\\Finds.lua", 1, true) and toc:find("Map\\Finds.lua", 1, true), "TOC loads both new files")
ok(toc:find("Data\\Forever\\Finds.lua", 1, true) < toc:find("Map\\Finds.lua", 1, true), "data before code")
ok(read("Core.lua"):find("finds = true", 1, true), "the boxes follow the character like the Townsfolk boxes")
ok(read("Map/Dungeons.lua"):find("mod.PlaceDungeonFinds(view, pw, ph)", 1, true), "the dungeon view draws its spots on every layout")
ok(read("Map/WorldMap.lua"):find("RefreshFinds", 1, true), "the map's refresh builds the pins")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
