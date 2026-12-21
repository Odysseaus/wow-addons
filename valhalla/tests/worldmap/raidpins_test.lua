-- Box tests for 1.2.89: Forever raid pins (Data/Forever/Places.lua + Data/Forever/PlacesPatch.lua,
-- Map/Dungeons.lua's entrance pins). Lua 5.1. Run: lua valhalla/tests/worldmap/raidpins_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(rel)
	local f = assert(io.open(root .. rel, "r"))
	local s = f:read("*a")
	f:close()
	return s
end

local function Load(withPatch)
	local ns = {}
	assert(loadfile(root .. "Data/Forever/Places.lua"))("Valhalla", ns)
	if withPatch then assert(loadfile(root .. "Data/Forever/PlacesPatch.lua"))("Valhalla", ns) end
	return ns
end

-- every instance, with its pin group
local function Each(ns, fn)
	for _, g in ipairs(ns.MapPlaces.instances) do
		for _, inst in ipairs(g[4]) do fn(inst, g) end
	end
end
local function HasID(ns, id)
	local n = 0
	Each(ns, function(inst) if inst[1] == id then n = n + 1 end end)
	return n
end
local function GroupWith(ns, id)
	for _, g in ipairs(ns.MapPlaces.instances) do
		for _, inst in ipairs(g[4]) do if inst[1] == id then return g end end
	end
end
local function Names(g)
	local t = {}
	for _, inst in ipairs(g[4]) do t[#t + 1] = inst[2] end
	return table.concat(t, ", ")
end
-- Dungeons.lua's pin rule: a raid icon only if every instance at the entrance is a raid
local function PinIsRaid(g)
	local raid = true
	for _, inst in ipairs(g[4]) do raid = raid and inst[3] end
	return raid and true or false
end

local ns = Load(true)
ok(type(ns.ApplyPlacesPatch) == "function", "PlacesPatch.lua defines ns.ApplyPlacesPatch")

-- the raid set: pins whose icon is the raid icon, and every raid-flagged instance
local raidPins, raidInsts = {}, {}
for _, g in ipairs(ns.MapPlaces.instances) do
	if PinIsRaid(g) then raidPins[#raidPins + 1] = Names(g) end
end
Each(ns, function(inst) if inst[3] then raidInsts[#raidInsts + 1] = inst[2] end end)
table.sort(raidPins) table.sort(raidInsts)
ok(table.concat(raidPins, " | ") == "Hyjal Summit | Onyxia's Lair | The Barrow Deeps | The Barrow Deeps",
	"raid-icon pins are exactly Onyxia's Lair, Hyjal Summit and The Barrow Deeps (x2)", table.concat(raidPins, " | "))
ok(table.concat(raidInsts, " | ") == "Hyjal Summit | Onyxia's Lair | The Barrow Deeps | The Barrow Deeps | The Barrow Deeps",
	"raid-flagged entries are Onyxia's Lair, Hyjal Summit and The Barrow Deeps (x3: Hyjal, Winterspring, Blackmaw Hold)", table.concat(raidInsts, " | "))

-- the old 4 are gone
ok(HasID(ns, 309) == 0, "Zul'Gurub (309) is gone")
ok(HasID(ns, 509) == 0 and HasID(ns, 531) == 0, "the Ahn'Qiraj pin (509, 531) is gone")
ok(HasID(ns, 409) == 0 and HasID(ns, 469) == 0, "Molten Core (409) and Blackwing Lair (469) are gone")
ok(HasID(ns, 249) == 1, "Onyxia's Lair (249) stays")

-- Blackrock Mountain keeps LBRS and UBRS
local br = GroupWith(ns, 229)
ok(br and #br[4] == 2 and br[4][1][2] == "Lower Blackrock Spire" and br[4][2][2] == "Upper Blackrock Spire",
	"Blackrock Mountain still lists Lower and Upper Blackrock Spire, and nothing else", br and Names(br))
ok(br and not PinIsRaid(br), "Blackrock Mountain draws the dungeon icon")

-- Blackmaw Hold: both entries, dungeon icon
local bm = GroupWith(ns, 2974)
ok(bm and #bm[4] == 2 and bm[4][1][1] == 2974 and bm[4][2][1] == 3052 and bm[4][2][2] == "The Barrow Deeps" and bm[4][2][3] == true,
	"Blackmaw Hold lists Blackmaw Hold (2974) and then The Barrow Deeps (3052, raid)", bm and Names(bm))
ok(bm and not PinIsRaid(bm), "the mixed Blackmaw Hold pin still draws the dungeon icon")
ok(bm and bm.map == 1447 and bm[2] == 0.386 and bm[3] == 0.332, "Blackmaw Hold's pin stays where it was (map 1447, 0.386, 0.332)")

-- the new entrances: upstream's zone-fraction form, IDs kept, nil levels
local function Find(id, map, x, y)
	for _, g in ipairs(ns.MapPlaces.instances) do
		if g.map == map and math.abs(g[2] - x) < 1e-9 and math.abs(g[3] - y) < 1e-9 and #g[4] == 1 and g[4][1][1] == id then return g end
	end
end
local hs = Find(2981, 2482, 0.898, 0.327)
ok(hs and hs[1] == nil and hs[4][1][2] == "Hyjal Summit" and hs[4][1][3] == true, "Hyjal Summit (2981): zone-fraction pin, map 2482 at 0.898, 0.327")
local bd1 = Find(3052, 2482, 0.689, 0.625)
ok(bd1 and bd1[1] == nil and bd1[4][1][3] == true, "The Barrow Deeps (3052): zone-fraction pin, map 2482 (Mount Hyjal) at 0.689, 0.625")
local bd2 = Find(3052, 1452, 0.498, 0.472)
ok(bd2 and bd2[1] == nil and bd2[4][1][3] == true, "The Barrow Deeps (3052): zone-fraction pin, map 1452 (Winterspring) at 0.498, 0.472")
ok(HasID(ns, 3052) == 3, "The Barrow Deeps (3052) is listed three times (two entrances and Blackmaw Hold)", HasID(ns, 3052))
local nilOK = true
for _, g in ipairs({ hs, bd1, bd2 }) do if not g or g[4][1][4] ~= nil or g[4][1][5] ~= nil then nilOK = false end end
ok(nilOK, "the new raids have nil min/max levels, as upstream")

-- a future OpenMap sync that brings the old Places.lua back: the patch still fixes it
local old = Load(false)
-- rebuild the 1.2.88 data: put the removed pins back, take the new ones out, Blackmaw alone
do
	local list = old.MapPlaces.instances
	list[#list + 1] = { 0, -11916.1, -1224.6, { { 309, "Zul'Gurub", true, 60, 60 } } }
	list[#list + 1] = { 1, -8114.5, 1526.4, { { 509, "Ruins of Ahn'Qiraj", true, 60, 60 }, { 531, "Ahn'Qiraj Temple", true, 60, 60 } } }
	local b = GroupWith(old, 229)
	b[4][#b[4] + 1] = { 409, "Molten Core", true, 60, 60 }
	b[4][#b[4] + 1] = { 469, "Blackwing Lair", true, 60, 60 }
	local m = GroupWith(old, 2974)
	for i = #m[4], 1, -1 do if m[4][i][1] == 3052 then table.remove(m[4], i) end end
end
ok(HasID(old, 309) == 1 and HasID(old, 409) == 1 and #GroupWith(old, 2974)[4] == 1, "a simulated synced Places.lua that brings the old raids back and drops the Blackmaw addition")
ns.ApplyPlacesPatch(old.MapPlaces)
local same = #old.MapPlaces.instances == #ns.MapPlaces.instances
if same then
	for i, g in ipairs(ns.MapPlaces.instances) do
		local h = old.MapPlaces.instances[i]
		if Names(g) ~= Names(h) or g[2] ~= h[2] or g[3] ~= h[3] or g.map ~= h.map then same = false end
	end
end
ok(same, "the Valhalla-only patch turns that data into the same raid list", #old.MapPlaces.instances .. " vs " .. #ns.MapPlaces.instances)
local before = #ns.MapPlaces.instances
ns.ApplyPlacesPatch(ns.MapPlaces)
local bm2 = GroupWith(ns, 2974)
ok(#ns.MapPlaces.instances == before and #bm2[4] == 2, "running the patch again changes nothing (no second Barrow Deeps on Blackmaw Hold)")

-- TOC and changelog
local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.130", 1, true) ~= nil, "TOC: version 1.2.95")
local a = toc:find("Data\\Forever\\Places.lua\n", 1, true)
local b = toc:find("Data\\Forever\\PlacesPatch.lua\n", 1, true)
ok(a and b and b > a and not toc:sub(a + #"Data\\Forever\\Places.lua\n", b - 1):find("%S"), "TOC loads PlacesPatch.lua right after Places.lua")
local cl = read("Data/Forever/Changelog.lua")
ok(cl:find('version = "1.2.89"', 1, true) and cl:find("Forever raid pins", 1, true) and cl:find('version = "1.2.88"', 1, true), "changelog has 1.2.89 raid pins, 1.2.88 kept")
ok(read("Data/Forever/Places.lua"):find("PlacesPatch.lua", 1, true) ~= nil, "Places.lua points to the Valhalla-only patch")

print(("raidpins: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
