
-- GearScore: cross-checks against values produced by the original TacoTip 0.5.1 GearScore module.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

CreateFrame = function() return {} end
C_Timer = { After = function() end }
local mod = { db = {} }
local ns = { Safe = {} }
function ns.Safe.IsSecret(v) return getmetatable(v or false) == (ns.secret or false) end
ns.secret = {}
function ns.Safe.Value(v) if ns.Safe.IsSecret(v) then return nil end return v end
function ns:GetModule() return mod end
assert(loadfile(root .. "Objectives/CharItemLevel.lua"))("Valhalla", ns)
local C = mod.CharItemLevel
local fixture = assert(loadfile(here .. "gearscore_tacotip_fixture.lua"))()

local data, units, classes = {}, { player = {} }, { player = "WARRIOR" }
local n = 0
local function item(q, l, loc)
	n = n + 1
	local id = "item:" .. n
	data[id] = { q = q, l = l, loc = loc }
	return id
end
function GetInventoryItemLink(unit, slot) return units[unit] and units[unit][slot] or nil end
function UnitClass(unit) return classes[unit], classes[unit] end
C_Item = {
	GetItemInfo = function(id)
		local e = data[id]
		if e and not e.uncached then return "Item", id, e.q, e.l, 1, "", "", 1, e.loc end
	end,
	-- deliberately different: GearScore must use C_Item.GetItemInfo
	GetDetailedItemLevelInfo = function() return 5 end,
}

ok(C.ItemGearScore(item(2, 60, "INVTYPE_CHEST")) == 48, "item level 60 green chest = 48")
ok(C.ItemGearScore(item(3, 60, "INVTYPE_CHEST")) == 61, "item level 60 blue chest = 61")
ok(C.ItemGearScore(item(4, 60, "INVTYPE_CHEST")) == 68, "item level 60 epic chest = 68")

local groups, order = {}, {}
for _, e in ipairs(fixture.items) do
	local g = groups[e[3]]
	if not g then g = { count = 0, bad = 0 } groups[e[3]] = g order[#order + 1] = e[3] end
	local got = C.ItemGearScore(item(e[1], e[2], e[3]))
	g.count = g.count + 1
	if got ~= e[4] then
		g.bad = g.bad + 1
		g.detail = g.detail or ("quality " .. e[1] .. " level " .. e[2] .. ": got " .. tostring(got) .. ", TacoTip " .. e[4])
	end
end
for _, loc in ipairs(order) do
	local g = groups[loc]
	ok(g.bad == 0, loc .. ": " .. g.count .. " quality and item level combinations match TacoTip", g.detail)
end

for _, set in ipairs(fixture.sets) do
	units.player = {}
	classes.player = set.class
	for slot, e in pairs(set.slots) do units.player[slot] = item(e[1], e[2], e[3]) end
	local got = C.GearScore("player")
	ok(got == set.total, "total matches TacoTip: " .. set.name .. " = " .. set.total, got)
end

units.player = {}
classes.player = "WARRIOR"
ok(C.GearScore("player") == 0, "no equipped items = 0")
units.player[16] = item(4, 60, "INVTYPE_2HWEAPON")
ok(C.GearScore("player") == 136, "a lone epic 60 two-hander counts double (136)", C.GearScore("player"))
units.player[17] = item(4, 60, "INVTYPE_2HWEAPON")
ok(C.GearScore("player") == 136, "two two-handers are each halved", C.GearScore("player"))
units.player = { [5] = item(3, 60, "INVTYPE_CHEST"), [4] = item(4, 80, "INVTYPE_HEAD"), [19] = item(4, 80, "INVTYPE_HEAD") }
ok(C.GearScore("player") == 61, "shirt and tabard slots are ignored; other empty slots add nothing", C.GearScore("player"))
units.player = { [16] = item(4, 60, "INVTYPE_WEAPON"), [17] = item(4, 60, "INVTYPE_SHIELD"), [18] = item(4, 60, "INVTYPE_RANGED") }
classes.player = "HUNTER"
local ranged = C.ItemGearScore(units.player[18])
local expect = math.floor(68 * 0.3164 + 68 * 0.3164 + ranged * 5.3224)
ok(C.GearScore("player") == expect, "hunter weapon adjustments are rounded only in the final total", C.GearScore("player"))

data[units.player[16]].uncached = true
local v, pending = C.GearScore("player")
ok(v == nil and pending, "an uncached item gives no partial total")
data[units.player[16]].uncached = nil
units.player[1] = setmetatable({}, ns.secret)
v, pending = C.GearScore("player")
ok(v == nil and pending, "a secret item link gives no partial total")
units.player[1] = nil

for _, c in ipairs(fixture.colors) do
	local r, g, b = C.GearScoreColor(c[1])
	local same = math.abs(r - c[2]) < 1e-6 and math.abs(g - c[3]) < 1e-6 and math.abs(b - c[4]) < 1e-6
	ok(same, "colour of " .. c[1] .. " matches TacoTip Classic", r .. ", " .. g .. ", " .. b)
end
local r, g, b = C.GearScoreColor(0)
ok(r == 0.55 and g == 0.55 and b == 0.55, "zero is a lighter readable gray")

print(("gearscore_test: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
