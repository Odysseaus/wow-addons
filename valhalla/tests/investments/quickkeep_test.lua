-- Box tests for 1.2.84: a quick scan that misses an item of the last full scan keeps its price (Investments/Scan.lua Quick), and
-- (Investments/Scan.lua: S.ParseCur, S.QuickCurLine, S.MigrateQuickCur), and the name fallbacks (Market.lua
-- M.RowName). Lua 5.1. Run: lua valhalla/tests/investments/quickcur_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "stubs.lua")

local ns = { modules = {}, version = "v1.2.84", Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Safe = { Value = function(v) return v end }
ns.Look = { Font = function(_, fs, size) fs._size = size return fs end }
ns.printed = {}
function ns:Print(fmt, ...) ns.printed[#ns.printed + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} if m.defaults.enabled == nil then m.defaults.enabled = true end self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end
ns.modules.worldmap = { key = "worldmap", enabled = true }
function ns.modules.worldmap.TabAway() end
assert(loadfile(root .. "Util.lua"))("Valhalla", ns)
assert(loadfile(root .. "UI/Style.lua"))("Valhalla", ns)
assert(loadfile(root .. "Links.lua"))("Valhalla", ns)
for _, f in ipairs({ "Invest", "Scan", "Tabs", "Views", "Market", "Watch", "Tooltip", "Data/Forever/Recipes", "Data/Forever/TopSkills", "Craft", "Trainer", "Merchant", "AHPanel" }) do
  assert(loadfile(root .. (f:find("/") and f or ("Investments/" .. f)) .. ".lua"))("Valhalla", ns)
end
local mod = ns:GetModule("invest")
local I = mod.I
local Mk, Sc, V = I.Market, I.Scan, I.Views

local pass, fail = 0, 0
-- the load repair S.RepairQuickNone. Lua 5.1. Run: lua valhalla/tests/investments/quickkeep_test.lua [path to Valhalla/]

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
Mk.RESULTS_SYNC = true

local G, D, A, OTHER, QONLY, NEWQ = 8846, 13463, 12360, 2589, 777001, 777003
for id, n in pairs({ [G] = "Gromsblood", [D] = "Dreamfoil", [A] = "Arcanite Bar", [OTHER] = "Linen Cloth", [QONLY] = "Quick Only Thing", [NEWQ] = "Never Seen" }) do
  W.items[id] = { n, 134400 }
end

---------------------------------------------------------------------------
print("== 1. a quick scan that misses an item of the last full scan keeps its price")
local house = "Alliance"
local m = Sc.Market(house, true)
m.base = 29900000
m.scans = { { t = 100, kind = "full", n = 1000, items = 4 } }
m.cur = {
  [G] = "9399,4651,182,100",
  [D] = "8342,5902,150,100",
  [A] = "259999,399,316,100",
  [OTHER] = "100,50,5,100",
  [QONLY] = "0,0,q,90",
}
m.hist = {
  [G] = "100:9399:4651:182",
  [D] = "100:8342:5902:150",
  [A] = "100:259999:399:316",
  [OTHER] = "100:100:50:5",
  [QONLY] = "90:0:0:q",
}
-- Dreamfoil was updated by an earlier quick scan (a real quick price): still a full-scan member
m.cur[D] = "8000,6000,150,101,q"
I.char.bags = { [G] = 1, [D] = 1, [A] = 1, [OTHER] = 1, [QONLY] = 1, [NEWQ] = 1 }
I.char.bank = {}
I.ahOpen = true
Sc.House = function() return house end
local CA = C_AuctionHouse
local sent = {}
CA.SearchForItemKeys = function(keys) sent = {} for _, k in ipairs(keys) do sent[#sent + 1] = k.itemID end W.pending[#W.pending + 1] = "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" end
CA.HasFullBrowseResults = function() return true end
-- the quick search returns only Linen Cloth (a new quick price) and Quick Only Thing; the others are missing
CA.GetBrowseResults = function()
  return { { itemKey = { itemID = OTHER }, totalQuantity = 60, minPrice = 90 }, { itemKey = { itemID = QONLY }, totalQuantity = 2, minPrice = 250 } }
end
W.pending = {}
local listener = Sc.Listener()
local realTick
local function Run()
  for _ = 1, 2000 do
    if not Sc.Running() then return end
    local p = W.pending
    W.pending = {}
    for _, e in ipairs(p) do
      local l = Sc.Listener()
      if l and l._scripts.OnEvent then l._scripts.OnEvent(l, e) end
    end
    Sc.Tick()
  end
end
ns.printed = {}
local started = Sc.Start("quick")
Run()
ok(started and not Sc.Running(), "the quick scan ran and finished", table.concat(ns.printed, " || "))
ok(m.cur[G] == "9399,4651,182,100", "Gromsblood not returned: its full-scan line unchanged", m.cur[G])
ok(m.hist[G] == "100:9399:4651:182", "and its history unchanged", m.hist[G])
ok(m.cur[D] == "8000,6000,150,101,q", "Dreamfoil not returned: its earlier quick price (full-scan member) unchanged", m.cur[D])
ok(m.cur[A] == "259999,399,316,100", "Arcanite Bar not returned: unchanged", m.cur[A])
ok(m.cur[OTHER] == "90,60,5," .. tostring(select(4, Sc.ParseCur(m.cur[OTHER]))) .. ",q" and m.cur[OTHER]:match("^90,60,5,%-?%d+,q$"), "Linen Cloth returned: the 1.2.83 quick-price line", m.cur[OTHER])
ok(m.cur[QONLY] == "250,2,q," .. tostring(select(4, Sc.ParseCur(m.cur[QONLY]))), "a quick-only item returned: quick-only line with its price", m.cur[QONLY])
ok(m.cur[NEWQ] and m.cur[NEWQ]:match("^0,0,q,%-?%d+$"), "an item never in the full scan, not returned: quick-only none listed, as before", m.cur[NEWQ])
local low = Sc.Lowest(house, G)
ok(low == 9399, "S.Lowest (Watchlist signal): Gromsblood still 9399", low)
local last = m.scans[#m.scans]
ok(last.kind == "quick" and last.items == 2, "the done line counts what the quick search returned (2)", last.items)

---------------------------------------------------------------------------
print("== 2. the load repair: zeroed full-scan members get the last full scan's price back")
local H = "Horde"
local h = Sc.Market(H, true)
h.base = 29900000
h.scans = { { t = 100, kind = "full", n = 1000, items = 4 }, { t = 101, kind = "quick", n = 126, items = 48 } }
h.cur = {
  [G] = "0,0,182,101,q",          -- zeroed by a 1.2.83 quick scan
  [A] = "0,0,316,101,q",          -- zeroed
  [D] = "8000,6000,150,101,q",    -- a real quick price: stays
  [OTHER] = "100,50,5,100",       -- plain full line: stays
  [QONLY] = "0,0,q,101",          -- quick-only, never in the full scan: stays
  [NEWQ] = "0,0,316,101,q",       -- zeroed fullq but no full point at the last full scan: stays
}
h.hist = {
  [G] = "40:9000:4000:150;100:9399:4651:182",
  [A] = "100:259999:399:316",
  [D] = "100:8342:5902:150",
  [OTHER] = "100:100:50:5",
  [QONLY] = "101:0:0:q",
  [NEWQ] = "40:1:1:1",
}
-- Alliance as the 1.2.83 quick scan left it
m.scans = { { t = 100, kind = "full", n = 1000, items = 4 }, { t = 101, kind = "quick", n = 126, items = 48 } }
m.cur[G] = "0,0,182,101,q"
local n = Sc.RepairQuickNone()
ok(n == 3, "three lines restored (Horde Gromsblood and Arcanite Bar, Alliance Gromsblood)", n)
ok(h.cur[G] == "9399,4651,182,100", "Horde Gromsblood: the full scan's min, units, auctions and time", h.cur[G])
ok(h.cur[A] == "259999,399,316,100", "Horde Arcanite Bar restored", h.cur[A])
ok(m.cur[G] == "9399,4651,182,100", "Alliance Gromsblood restored (per house)", m.cur[G])
ok(h.cur[D] == "8000,6000,150,101,q", "a real quick price is left alone", h.cur[D])
ok(h.cur[OTHER] == "100,50,5,100" and h.cur[QONLY] == "0,0,q,101", "full lines and quick-only lines are left alone")
ok(h.cur[NEWQ] == "0,0,316,101,q", "no full-scan point at the last full scan: left as it is", h.cur[NEWQ])
local c = Sc.Cur(H, G)
ok(c and c.min == 9399 and c.quick == false and c.fullMember == true, "restored line reads as a full-scan line")
ok(Sc.Lowest(H, G) == 9399, "S.Lowest sees the restored price (Watchlist signal back)")
local again = Sc.RepairQuickNone()
ok(again == 0 and h.cur[G] == "9399,4651,182,100" and m.cur[G] == "9399,4651,182,100", "idempotent: a second run changes nothing", again)

print("== 3. load order")
local src = assert(io.open(root .. "Investments/Invest.lua")):read("*a")
local a = src:find("I.Scan.MigrateQuickCur", 1, true)
local b = src:find("I.Scan.RepairQuickNone", 1, true)
ok(a and b and b > a, "InitDB runs the repair after the 1.2.83 migration")

local toc = assert(io.open(root .. "Valhalla.toc")):read("*a")
ok(toc:find("## Version: 1.2.114", 1, true) ~= nil, "TOC: version 1.2.84")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
