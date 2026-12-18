-- Box tests for 1.2.83: a quick scan no longer hides items of the last full scan from Scan results and its search
-- (Investments/Scan.lua: S.ParseCur, S.QuickCurLine, S.MigrateQuickCur), and the name fallbacks (Market.lua
-- M.RowName). Lua 5.1. Run: lua valhalla/tests/investments/quickcur_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "stubs.lua")

local ns = { modules = {}, version = "v1.2.83", Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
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
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
Mk.RESULTS_SYNC = true

---------------------------------------------------------------------------
print("== 1. the stored line: three kinds, old lines read as before")
local function P(s) local a, b, c, d, k = Sc.ParseCur(s) return tostring(a) .. "/" .. tostring(b) .. "/" .. tostring(c) .. "/" .. tostring(d) .. "/" .. tostring(k) end
ok(P("7544,2647,149,43237") == "7544/2647/149/43237/full", "a full-scan line", P("7544,2647,149,43237"))
ok(P("7544,2647,q,43237") == "7544/2647/q/43237/quick", "a quick-only line", P("7544,2647,q,43237"))
ok(P("7544,2647,149,43237,q") == "7544/2647/149/43237/fullq", "a full-scan member a quick scan updated (trailing ,q)", P("7544,2647,149,43237,q"))
ok(P("1,2,3,-5") == "1/2/3/-5/full", "a negative time")
ok(Sc.ParseCur("nonsense") == nil and Sc.ParseCur(nil) == nil, "junk: nil")
ok(Sc.CurLine(1, 2, 3, 4) == "1,2,3,4" and Sc.CurLine(1, 2, "q", 4) == "1,2,q,4", "CurLine writes the old forms unchanged")

---------------------------------------------------------------------------
-- a house: full scan at t=100 with Gromsblood, Dreamfoil and others; then a quick scan at t=110 touched some
local house = "Alliance"
local m = Sc.Market(house, true)
m.base = 29900000
m.scans = { { t = 100, kind = "full", n = 1000, items = 5 } }
local G, D, OTHER, QONLY, NOHIST = 8846, 13463, 2589, 777001, 777002
W.items[G] = { "Gromsblood", 134400 }
W.items[D] = { "Dreamfoil", 134400 }
W.items[OTHER] = { "Linen Cloth", 134400 }
W.items[QONLY] = { "Quick Only Thing", 134400 }
W.items[NOHIST] = { "Never Full", 134400 }
m.cur = {
  [G] = "7000,200,149,100",
  [D] = "6000,9000,397,100",
  [OTHER] = "100,50,5,100",
}
m.hist = {
  [G] = "40:6000:150:100;100:7000:200:149",
  [D] = "40:5000:8000:300;100:6000:9000:397",
  [OTHER] = "100:100:50:5",
}

---------------------------------------------------------------------------
print("== 2. a quick scan after a full scan keeps the item a full-scan member and takes the quick price")
local line = Sc.QuickCurLine(m, G, 7544, 2647, 110)
ok(line == "7544,2647,149,110,q", "Gromsblood: quick min and units, the full-scan auctions count (149), marked quick price", line)
m.cur[G] = line
m.cur[D] = Sc.QuickCurLine(m, D, 6498, 10428, 110)
ok(m.cur[D] == "6498,10428,397,110,q", "Dreamfoil the same", m.cur[D])
m.scans[#m.scans + 1] = { t = 110, kind = "quick", n = 190, items = 96 }
local c = Sc.Cur(house, G)
ok(c.min == 7544 and c.units == 2647 and c.auctions == 149 and c.quick == true and c.quickOnly == false and c.fullMember == true,
  "S.Cur: quick price, full auctions count, quick = true (as before for a quick-touched item), quickOnly = false, fullMember = true")
-- a second quick scan
m.cur[G] = Sc.QuickCurLine(m, G, 7600, 2500, 120)
ok(m.cur[G] == "7600,2500,149,120,q", "another quick scan: still a full-scan member, newer quick price", m.cur[G])
m.cur[G] = line
-- quick-only items
m.cur[QONLY] = Sc.QuickCurLine(m, QONLY, 300, 4, 110)
ok(m.cur[QONLY] == "300,4,q,110", "an item with no full-scan entry: quick-only, as before", m.cur[QONLY])
m.hist[NOHIST] = "50:100:2:2"   -- an old full point, but not from the last full scan (t=100)
m.cur[NOHIST] = "50,2,q,110"
m.cur[NOHIST] = Sc.QuickCurLine(m, NOHIST, 60, 3, 110)
ok(m.cur[NOHIST] == "60,3,q,110", "a quick-only item whose only full point is from an older full scan: still quick-only", m.cur[NOHIST])
local cq = Sc.Cur(house, QONLY)
ok(cq.quick == true and cq.quickOnly == true and cq.fullMember == false, "S.Cur of a quick-only item")

---------------------------------------------------------------------------
print("== 3. Scan results and its search")
Mk.house = house
WorldMapFrame:Show()
mod:Slash("invest", "market")
local mp = I.Tabs.Views().invest.page.pages.market
I.S.sortResults = "min:desc"
Mk.ResultsDrop()
mp:ShowSub("results")
local rf = mp.subs.results
local function Ids(list) local t = {} for _, e in ipairs(list) do t[#t + 1] = e.id end table.sort(t) return table.concat(t, ",") end
local want = { G, D, OTHER } table.sort(want)
ok(Ids(rf.list) == table.concat(want, ",") and #rf.list == 3, "the list has Gromsblood and Dreamfoil (quick-updated) and the untouched item, not the quick-only ones", Ids(rf.list))
local function Row(id) for _, e in ipairs(rf.list) do if e.id == id then return e end end end
ok(Row(G) and Row(G).min == 7544 and Row(G).units == 2647 and Row(G).auctions == 149, "Gromsblood shows the newer quick min and units, and the full auctions count")
local function Search(q)
  rf.search:SetText(q)
  local t = {} for _, e in ipairs(rf.list) do t[#t + 1] = e.id end table.sort(t) return table.concat(t, ",")
end
ok(Search("groms") == tostring(G), "search 'groms' finds Gromsblood", Search("groms"))
ok(Search("Gromsblood") == tostring(G), "search with the exact full name 'Gromsblood'", Search("Gromsblood"))
ok(Search("dreamfoil") == tostring(D), "search 'dreamfoil'", Search("dreamfoil"))
ok(Search("Dreamfoil") == tostring(D), "search with the exact full name 'Dreamfoil'", Search("Dreamfoil"))
ok(Search("quick only") == "", "a quick-only item is not found by search", Search("quick only"))
Search("")

---------------------------------------------------------------------------
print("== 4. migration of lines saved before 1.2.83 (quick-only lines that were in the last full scan)")
-- saved as 1.2.82 left them: quick-only lines, history with the full point of the last full scan
m.scans = { { t = 100, kind = "full", n = 1000, items = 5 }, { t = 110, kind = "quick", n = 190, items = 96 } }
m.cur = {
  [G] = "7544,2647,q,110",
  [D] = "6498,10428,q,110",
  [OTHER] = "100,50,5,100",
  [QONLY] = "300,4,q,110",
  [NOHIST] = "60,3,q,110",
}
m.hist[G] = "40:6000:150:100;100:7000:200:149;110:7544:2647:q"
m.hist[D] = "100:6000:9000:397;110:6498:10428:q"
local before = {} for id, s in pairs(m.cur) do before[id] = s end
local n = Sc.MigrateQuickCur()
ok(n == 2, "two lines migrated (Gromsblood, Dreamfoil)", n)
ok(m.cur[G] == "7544,2647,149,110,q" and m.cur[D] == "6498,10428,397,110,q", "they are full-scan members with the quick price", m.cur[G] .. " | " .. m.cur[D])
ok(m.cur[OTHER] == before[OTHER] and m.cur[QONLY] == before[QONLY] and m.cur[NOHIST] == before[NOHIST], "full lines and quick-only items with no full point from the last full scan: untouched")
ok(Sc.MigrateQuickCur() == 0, "running it again changes nothing (idempotent)")
Mk.ResultsDrop()
mp:ShowSub("top") mp:ShowSub("results")
ok(Ids(rf.list) == table.concat(want, ",") , "after the migration Scan results lists them", Ids(rf.list))
ok(Search("gromsblood") == tostring(G) and Search("dreamfoil") == tostring(D), "and the search finds them")
Search("")
-- a house with no full scan at all
local nh = Sc.Market("Neutral", true)
nh.cur = { [G] = "4998,173,q,30197" }
nh.hist = {}
nh.scans = {}
ok(Sc.MigrateQuickCur() == 0 and nh.cur[G] == "4998,173,q,30197", "a house with no full scan: nothing migrated")

---------------------------------------------------------------------------
print("== 5. the load path")
local src = assert(io.open(root .. "Investments/Invest.lua")):read("*a")
ok(src:find("I.Scan.MigrateQuickCur", 1, true) ~= nil, "InitDB runs the migration at load")

---------------------------------------------------------------------------
print("== 6. each reader of cur")
-- tooltip lines (M.Lines) : wording for a quick price
Mk.house = house
local lines = Mk.Lines(G)
ok(lines[2] and lines[2]:find("quick scan", 1, true) ~= nil, "AH tooltip lines: a quick-updated item still says 'quick scan', as when it was quick-only", lines[2])
local lines2 = Mk.Lines(OTHER)
ok(lines2[2] and lines2[2]:find("full scan", 1, true) ~= nil, "an untouched full-scan item says 'full scan'", lines2[2])
local low = Sc.Lowest(house, G)
ok(low == 7544, "S.Lowest (tooltips, Craft, Watchlist, My items): the newer quick price", low)
-- realm merge
local o = { base = m.base, scans = {}, cur = { [G] = "1,1,9,50,q", [D] = "2,2,9,300,q" }, hist = {} }
Sc.MergeMarket(m, o)
ok(m.cur[G] == "7544,2647,149,110,q", "merge: an older imported line does not replace the newer one", m.cur[G])
ok(m.cur[D] == "2,2,9,300,q", "merge: a newer imported line (with the ,q mark) is taken", m.cur[D])
m.cur[D] = "6498,10428,397,110,q"
-- sold-now / trending: uses c.quick to skip a quick price
local sold = Sc.SoldNow and Sc.SoldNow(house)
ok(sold ~= nil, "S.SoldNow runs")

---------------------------------------------------------------------------
print("== 7. the name fallbacks: GetItemNameByID, then GetItemInfo, then I.KnownName")
local realName = C_Item.GetItemNameByID
local calls = { byid = 0 }
C_Item.GetItemNameByID = function(id) calls.byid = calls.byid + 1 return nil end
W.uncached[G] = true
I.db.account.names = I.db.account.names or {}
I.db.account.names[G] = "Gromsblood"
ok(Mk.RowName(G) == "Gromsblood", "GetItemNameByID nil, GetItemInfo nil: the name the scans remembered", Mk.RowName(G))
W.uncached[G] = nil
ok(Mk.RowName(G) == "Gromsblood" and calls.byid >= 1, "GetItemNameByID nil: GetItemInfo's name")
C_Item.GetItemNameByID = function() return "Byid Name" end
ok(Mk.RowName(G) == "Byid Name", "GetItemNameByID answers: its name first")
C_Item.GetItemNameByID = realName
-- search with only the remembered name
C_Item.GetItemNameByID = function() return nil end
W.uncached[D] = true
I.db.account.names[D] = "Dreamfoil"
Mk.ResultsDrop()
mp:ShowSub("top") mp:ShowSub("results")
ok(Search("dreamfoil") == tostring(D), "search finds an item the game has no name for, from the remembered name", Search("dreamfoil"))
Search("")
-- nothing known anywhere: not found, and no error
I.db.account.names[D] = nil
Mk.ResultsDrop()
mp:ShowSub("top") mp:ShowSub("results")
ok(Search("dreamfoil") == "", "no name from any source: not found (asked from the game), no error", Search("dreamfoil"))
Search("")
W.uncached[D] = nil
C_Item.GetItemNameByID = realName

---------------------------------------------------------------------------
print("== 8. the budget still holds with the new lines")
local clock = 0
ns.Util.MS = function() clock = clock + 1 return clock end
Mk.RESULTS_SYNC = false
local big = Sc.Market("Big", true)
big.scans = { { t = 100, kind = "full", n = 9, items = 1500 } }
for i = 1, 1500 do
  local id = 700000 + i
  W.items[id] = { ("Big Item %04d"):format(i), 134400 }
  if i % 8 == 0 then big.cur[id] = ("%d,%d,%d,%d,q"):format(100 + i, i, 5, 110)
  elseif i % 13 == 0 then big.cur[id] = ("%d,%d,q,%d"):format(100 + i, i, 110)
  else big.cur[id] = ("%d,%d,%d,%d"):format(100 + i, i, 5, 100) end
end
local expect = 0 for i = 1, 1500 do if i % 13 ~= 0 or i % 8 == 0 then expect = expect + 1 end end
Mk.house = "Big"
Mk.ResultsDrop()
mp:ShowSub("top") mp:ShowSub("results")
local drv = Mk.ResultsDriver()
local frames, worst = 0, 0
while drv:IsShown() and frames < 500 do
  local t0 = clock
  drv._scripts.OnUpdate(drv, 0.016)
  frames = frames + 1
  worst = math.max(worst, clock - t0)
end
ok(frames > 1 and worst <= Mk.RESULTS_BUDGET + 3, "spread over " .. frames .. " frames, longest frame " .. worst .. " looks at the clock (budget " .. Mk.RESULTS_BUDGET .. ")")
ok(#rf.list == expect, "every full-scan member (plain and quick-updated) listed, quick-only left out", #rf.list .. " of " .. expect)
Mk.RESULTS_SYNC = true

local toc = assert(io.open(root .. "Valhalla.toc")):read("*a")
ok(toc:find("## Version: 1.2.111", 1, true) ~= nil, "TOC: version 1.2.83")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
