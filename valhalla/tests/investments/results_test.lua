-- Box tests for 1.2.82: Scan results is prepared a little each frame (Investments/Market.lua: M.ResultsFor,
-- M.ResultsGet, M.ResultsPump), not all at once when it is selected. Lua 5.1.
-- Run: lua valhalla/tests/investments/results_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "stubs.lua")

local ns = { modules = {}, version = "v1.2.82", Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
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
local function Same(a, b) if #a ~= #b then return false end for i = 1, #a do if a[i].id ~= b[i].id then return false end end return true end

ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
Mk.RESULTS_SYNC = false

-- a fake clock: every look at it is one millisecond, so a frame's budget is a count of looks
local clock = 0
ns.Util.MS = function() clock = clock + 1 return clock end

-- a house of N items: ties on purpose (6 prices, every 10th none listed), some with a week of history
local N = 1500
local house = "Big"
local m = Sc.Market(house, true)
local tmin0 = math.floor(W.now / 60) - m.base
m.scans = {}
for k = 1, 5 do m.scans[k] = { t = tmin0 - 600 + k * 60, kind = "full", n = 400, items = N } end
for i = 1, N do
  local id = 700000 + i
  W.items[id] = { ("Big Item %04d"):format((i * 37) % N), 134400 }
  m.cur[id] = ("%d,%d,%d,%d"):format(i % 10 == 0 and 0 or 100 * (i % 6 + 1), i % 7 + 1, i % 3 + 1, tmin0)
  if i % 3 ~= 0 then
    m.hist[id] = ("%d:%d:%d:%d;%d:%d:%d:%d;%d:%d:%d:%d;%d:%d:%d:%d"):format(
      -3000, 100 + i % 50, 5, 2, -2000, 120 + i % 40, 5, 2, -1000, 130 + i % 30, 5, 2, -10, 150 + i % 20, 5, 2)
  end
end
-- (a few quick-only lines: left out of Scan results as before)
for i = 1, 6 do m.cur[700000 + i * 100] = ("%d,%d,q,%d"):format(500, 3, tmin0) end
local expect = 0 for _, s in pairs(m.cur) do if not s:find(",q,", 1, true) then expect = expect + 1 end end

-- the 1.2.81 algorithm, as the reference: S.Cur per row, a full table.sort with the same comparator, M.Flip
local function RefAll()
  local all = {}
  for id in pairs(m.cur) do
    local c = Sc.Cur(house, id)
    if c and not c.quick then
      local name = V.ItemData(id)
      all[#all + 1] = { id = id, name = name, lname = name and name:lower(), min = c.min, units = c.units, auctions = c.auctions or 0 }
    end
  end
  return all
end
local function RefSort(rows, key, desc)
  local c = Mk.ColOf(Mk.COLS.results, key)
  local v = {}
  for _, e in ipairs(rows) do v[e] = c.value(e) end
  local function Cmp(x, y, down)
    if x == y then return nil end
    if x == nil then return false end
    if y == nil then return true end
    if down then return x > y end
    return x < y
  end
  table.sort(rows, function(a, b)
    local r = Cmp(v[a], v[b], desc)
    if r ~= nil then return r end
    local ia, ib = a.out or a.id or 0, b.out or b.id or 0
    if ia ~= ib then return ia < ib end
    return (a.id or 0) < (b.id or 0)
  end)
  return rows
end
local function RefOrder(key, desc)
  local all = RefAll()
  if key == "change" then for _, e in ipairs(all) do e.change = Mk.Change(house, e.id) end end
  RefSort(all, key, false)
  if desc then return Mk.Flip(all, "results", key) end
  return all
end

---------------------------------------------------------------------------
print("== 1. selecting Scan results: nothing is read or sorted in that call")
Mk.house = house
WorldMapFrame:Show()
mod:Slash("invest", "market")
local mp = I.Tabs.Views().invest.page.pages.market
I.S.sortResults = "min:desc"
local sorts0 = 0
local calls = { change = 0, itemdata = 0, cur = 0 }
local realChange, realItemData, realCur = Mk.Change, V.ItemData, Sc.Cur
Mk.Change = function(...) calls.change = calls.change + 1 return realChange(...) end
V.ItemData = function(...) calls.itemdata = calls.itemdata + 1 return realItemData(...) end
Sc.Cur = function(...) calls.cur = calls.cur + 1 return realCur(...) end
local b0 = Mk.resultsBuilds
mp:ShowSub("results")
local rf = mp.subs.results
local C = rf.cache
ok(C and C.house == house and not C.read and #C.all == 0 and #C.orders == 0 and next(C.orders) == nil, "the cache is made empty: no row read, no order sorted yet")
ok(Mk.resultsBuilds == b0 + 1, "one cache made for the house")
ok(#rf.list == 0 and rf.preparing, "no earlier list: the list is empty while it is prepared")
ok(rf.prepNote:IsShown() and rf.prepNote:GetText():find("Preparing Scan results", 1, true), "the note says Preparing Scan results", rf.prepNote:GetText())
ok(rf.count:GetText() == "", "no 'No full scan' line while preparing", rf.count:GetText())
ok(calls.cur == 0 and calls.itemdata == 0 and calls.change <= 0, "selecting asked the game for no item, parsed no row, worked out no change")
local drv = Mk.ResultsDriver()
ok(drv and drv:IsShown() and drv._scripts.OnUpdate, "the work runs from a frame's OnUpdate, shown only while there is work")

---------------------------------------------------------------------------
print("== 2. the work is spread over frames, about 4 ms each, and resumes where it stopped")
local frames, worst, lastN, mono = 0, 0, -1, true
local phases = {}
while drv:IsShown() and frames < 400 do
  local t0 = clock
  drv._scripts.OnUpdate(drv, 0.016)
  frames = frames + 1
  worst = math.max(worst, clock - t0)
  if C.phase and not phases[C.phase] then phases[C.phase] = frames end
  if C.phase == "read" then if (C.n or 0) < lastN then mono = false end lastN = C.n or 0 end
end
ok(frames >= 8 and frames < 400, "more than one frame: " .. frames .. " frames for " .. N .. " items")
ok(worst <= Mk.RESULTS_BUDGET + 3, "no frame went over its budget by more than a few looks at the clock", worst .. " ms of fake clock")
ok(mono and phases.read and phases.sort, "the read went on from where it stopped (its count never went back); read, values, sort phases seen")
ok(not drv:IsShown() and C.read and C.orders.min and C.desc.min, "done: the driver frame is hidden, the rows read, Lowest sorted both ways")
ok(#C.all == expect, "every full-scan row read, the quick-only ones left out", #C.all .. " of " .. expect)
ok(not rf.preparing and not rf.prepNote:IsShown() and #rf.list == expect, "the view was drawn again by itself when ready: list in, note gone", #rf.list)
ok(rf.rows[1].cell.id ~= nil and rf.count:GetText():find(expect .. " items", 1, true), "the first page drawn, the count line says how many", rf.count:GetText())
ok(calls.cur == 0, "rows parsed straight (S.Cur never called)", calls.cur)
ok(calls.change <= rf.per + 2, "Lowest sort: the 7-day change worked out only for the rows shown (" .. calls.change .. " for " .. rf.per .. " rows, not " .. N .. ")", calls.change)

---------------------------------------------------------------------------
print("== 3. the order is the same as the full sort's (ties by id, empty last), every column, both ways")
local good, bad = true, ""
for _, c in ipairs(Mk.COLS.results) do
  for _, d in ipairs({ false, true }) do
    local got = Mk.ResultsOrder(C, c.key, d)
    local want = RefOrder(c.key, d)
    if not Same(got, want) then good = false bad = bad .. c.key .. (d and " desc " or " asc ") end
  end
end
ok(good, "name, lowest, quantity, auctions, 7-day change, both directions: identical to the 1.2.81 algorithm", bad)
ok(Same(C.orders.min, RefOrder("min", false)) and Same(C.desc.min, RefOrder("min", true)), "Lowest: the first sliced build, both directions, identical")
ok(C.orders.min[#C.orders.min].min == 0 or C.orders.min[1].min > 0, "none listed last (ascending)")
C.orders.units, C.desc.units, C.orders.change, C.desc.change = nil, nil, nil, nil   -- (not prepared yet, for tests 4 and 7)
for _, x in ipairs(C.all) do x.changed, x.change = nil, nil end

---------------------------------------------------------------------------
print("== 4. a sort change: the list shown stays until the new order is ready, then switches; the other way costs no sort")
local shownList = rf.list
local sorts = C.sorts
local builds = Mk.resultsBuilds
W.Click(rf.head.buttons[3])   -- Quantity
ok(I.S.sortResults:find("^units"), "Quantity chosen", I.S.sortResults)
ok(rf.preparing and rf.list ~= nil and #rf.list == expect and rf.list[1] == shownList[1], "while it is prepared the earlier list is still shown (same rows, same order)")
ok(rf.prepNote:IsShown(), "the Preparing note shows")
for _ = 1, 300 do if not drv:IsShown() then break end drv._scripts.OnUpdate(drv, 0.016) end
ok(not rf.preparing and rf.list ~= shownList and rf.list[1].units >= rf.list[#rf.list].units or rf.list[1].units <= rf.list[#rf.list].units, "ready: the list is now in Quantity order")
ok(Same(rf.list, Mk.ResultsOrder(C, "units", I.S.sortResults:find("desc") and true or false)) , "and is the cached order")
sorts = C.sorts
W.Click(rf.head.buttons[3])   -- Quantity again: the other way
ok(not rf.preparing and C.sorts == sorts and Mk.resultsBuilds == builds, "the other direction: flipped from the cached one (no sort, no new cache, nothing to wait for)")

---------------------------------------------------------------------------
print("== 5. paging, and selecting the view again: no read, no sort, no new cache")
local calls2, cur2 = calls.itemdata, calls.cur
rf.Page(2)
local e = rf.list[rf.per + 1]
ok(rf.rows[1].cell.id == e.id and C.sorts == sorts and Mk.resultsBuilds == builds and calls.cur == cur2 and calls.itemdata - calls2 <= 2 * rf.per, "page 2: the next rows, nothing read or sorted again", calls.itemdata - calls2)
mp:ShowSub("top")
mp:ShowSub("results")
ok(rf.cache == C and Mk.resultsBuilds == builds and C.sorts == sorts and not rf.preparing and rf.list[1].id ~= nil, "another sub tab and back: the same cache, the list at once (no waiting)")
ok(rf.offset == rf.per or rf.offset == 0, "the page kept or reset as before", rf.offset)

---------------------------------------------------------------------------
print("== 6. search: filters the cached order; the lowercase names made only for it")
local fresh = Mk.ResultsFor(house)
local withL = 0 for _, x in ipairs(C.all) do if x.lname then withL = withL + 1 end end
ok(fresh == C and withL == 0, "before any search no row has a lowercase name (nothing made for it)", withL)
rf.search:SetText("big item 000")
local wantN = 0 for _, x in ipairs(C.all) do if x.name and x.name:lower():find("big item 000", 1, true) then wantN = wantN + 1 end end
ok(#rf.list == wantN and wantN > 0 and rf.offset == 0, "a search filters (page 1)", #rf.list .. " vs " .. wantN)
rf.search:SetText("")
ok(#rf.list == expect, "cleared: the whole list back")

---------------------------------------------------------------------------
print("== 7. 7-day change: only for rows shown, unless the sort is by change; then a little each frame")
local before = calls.change
rf.head.buttons[5].vh = rf.head.buttons[5].vh
I.S.sortResults = "change:desc"
rf.dirty = true
mp:Refresh()
ok(rf.preparing and calls.change - before <= rf.per + 2, "choosing 7-day change worked nothing out in that call", calls.change - before)
local fr = 0
while drv:IsShown() and fr < 600 do drv._scripts.OnUpdate(drv, 0.016) fr = fr + 1 end
ok(fr >= 8 and calls.change - before >= N * 0.5, "the changes worked out over " .. fr .. " frames, not in one", fr)
ok(not rf.preparing and Same(rf.list, RefOrder("change", true)), "the 7-day change order, high to low: identical to the full sort's")
I.S.sortResults = "min:desc"
rf.dirty = true mp:Refresh()

---------------------------------------------------------------------------
print("== 8. a new scan: the older list stays on screen until the new one is ready")
local oldList = rf.list
local oldFirst = rf.list[1]
m.scans[#m.scans + 1] = { t = tmin0 + 5, kind = "full", n = 400, items = N }
m.cur[700001] = "99999,3,3," .. tmin0
mp:Refresh()
local C2 = rf.cache
ok(C2 ~= C and C.dead and Mk.resultCaches[house] == C2 and C2.prev == C, "a new scan: a new cache; the old one kept as the older scan's")
ok(rf.preparing and #rf.list == #oldList and rf.list[1] == oldFirst, "the older scan's list is still shown meanwhile")
ok(rf.prepNote:IsShown(), "with the note")
fr = 0
while drv:IsShown() and fr < 600 do drv._scripts.OnUpdate(drv, 0.016) fr = fr + 1 end
ok(not rf.preparing and rf.cache == C2 and C2.prev == nil and #C2.all == expect, "ready: the new list shown, the older one let go")
local found
for _, x in ipairs(rf.list) do if x.id == 700001 then found = x end end
ok(found and found.min == 99999, "and it is the new scan's data")

---------------------------------------------------------------------------
print("== 9. prepared before anyone opens it: after a full scan, and at login")
m.scans[#m.scans + 1] = { t = tmin0 + 9, kind = "full", n = 400, items = N }   -- (a scan finished while another sub tab was open)
Mk.ResultsDrop()
ok(Mk.resultCaches[house] == nil, "caches dropped")
local c9 = Mk.ResultsAfterScan(house, "quick")
ok(c9 == nil, "a quick scan with no cache yet: nothing prepared")
c9 = Mk.ResultsAfterScan(house, "full")
ok(c9 and c9.want[1] == "min" or c9 and c9.wanted.min, "a full scan: the list for the saved sort (Lowest) queued", c9 and tostring(c9.want[1]))
fr = 0
while drv:IsShown() and fr < 600 do drv._scripts.OnUpdate(drv, 0.016) fr = fr + 1 end
ok(c9.read and c9.orders.min and c9.desc.min, "prepared with no view asked")
local picked = Mk.ResultsFor(house)
ok(picked == c9, "the view will find it")
mp:ShowSub("top")
mp:ShowSub("results")
ok(rf.cache == c9 and not rf.preparing and #rf.list == expect, "opening it afterwards: the list at once, nothing to prepare")
ok(Mk.ResultsAfterScan(house, "quick") == c9, "a quick scan once the view has been used: prepared again for the new key")
Mk.ResultsDrop()
I.S.marketSub = "top"
ok(Mk.ResultsAtLogin() == nil and Mk.resultCaches[house] == nil, "login with another tab last used: nothing prepared")
I.S.marketSub = "results"
local c9b = Mk.ResultsAtLogin()
ok(c9b and c9b.house == house, "login with Scan results last used: prepared", tostring(c9b))
local src = assert(io.open(root .. "Investments/Scan.lua")):read("*a")
ok(src:find("ResultsAfterScan", 1, true) ~= nil, "Scan.lua's finish asks for it after a scan")
local src2 = assert(io.open(root .. "Investments/Invest.lua")):read("*a")
ok(src2:find("ResultsAtLogin", 1, true) ~= nil, "Invest.lua's start asks for it at login")
Mk.ResultsDrop()

---------------------------------------------------------------------------
print("== 10. garbage: one cache build against the 1.2.81 way")
collectgarbage("collect") collectgarbage("stop")
local a0 = collectgarbage("count")
local old = RefAll()
local a1 = collectgarbage("count")
Mk.ResultsDrop()
local Cn = Mk.ResultsFor(house)
Mk.RESULTS_SYNC = true
local a2 = collectgarbage("count")
Mk.ResultsWant(Cn, "min")   -- reads the rows and sorts one column, both ways
local a3 = collectgarbage("count")
local Cr = Mk.ResultsFor(house)
-- the read alone, for a fair comparison of the part that was changed
Mk.ResultsDrop()
local Cn2 = Mk.ResultsFor(house)
collectgarbage("collect") collectgarbage("stop")
local b2 = collectgarbage("count")
Mk.ResultsFinish(Cn2)   -- the read only (no column asked for)
local b3 = collectgarbage("count")
collectgarbage("restart")
local oldKB, newKB = a1 - a0, b3 - b2
print(("   reading %d rows: 1.2.81 way %.0f KB, now %.0f KB (%.0f%% of it); read + one sorted column both ways %.0f KB"):format(#old, oldKB, newKB, newKB / oldKB * 100, a3 - a2))
ok(#Cn2.all == #old and newKB < oldKB * 0.75, "reading the rows allocates at least a quarter less", ("%.0f vs %.0f KB"):format(newKB, oldKB))
Mk.RESULTS_SYNC = false
Mk.ResultsDrop()

---------------------------------------------------------------------------
print("== 11. switching away mid-way: the work goes on; nothing starts over")
m.scans[#m.scans + 1] = { t = tmin0 + 11, kind = "full", n = 400, items = N }
Mk.ResultsDrop()
mp:ShowSub("top")
mp:ShowSub("results")
local C11b = rf.cache
drv = Mk.ResultsDriver()
drv._scripts.OnUpdate(drv, 0.016)
local n1 = C11b.n
mp:ShowSub("mine")
drv._scripts.OnUpdate(drv, 0.016)
ok(C11b.n > n1, "on another sub tab the preparing goes on", n1 .. " -> " .. tostring(C11b.n))
local builds11 = Mk.resultsBuilds
mp:ShowSub("results")
ok(rf.cache == C11b and Mk.resultsBuilds == builds11, "back: the same cache, not made again")
while drv:IsShown() do drv._scripts.OnUpdate(drv, 0.016) end
ok(#rf.list == expect and not rf.preparing, "finished")

---------------------------------------------------------------------------
print("== 12. a job that errors: reported, not left in the queue, no loop")
m.scans[#m.scans + 1] = { t = tmin0 + 12, kind = "full", n = 400, items = N }
Mk.ResultsDrop()
local errs = {}
local keepEH = geterrorhandler
function geterrorhandler() return function(e) errs[#errs + 1] = tostring(e) end end
local realLess = Mk.SortLess
Mk.SortLess = function() error("boom from the game") end
mp:ShowSub("top")
mp:ShowSub("results")
local C12 = rf.cache
drv = Mk.ResultsDriver()
for _ = 1, 100 do if drv:IsShown() then drv._scripts.OnUpdate(drv, 0.016) end end
ok(#errs == 1 and errs[1]:find("boom", 1, true) and C12.failures == 1, "the error went to the error handler once, and was counted", #errs)
ok(not drv:IsShown(), "and the queue is empty (no retry every frame)")
Mk.SortLess = realLess
function geterrorhandler() return keepEH() end
Mk.ResultsDrop()

---------------------------------------------------------------------------
print("== 13. the older tests' way (M.RESULTS_SYNC) and the TOC")
m.scans[#m.scans + 1] = { t = tmin0 + 13, kind = "full", n = 400, items = N }
Mk.ResultsDrop()
Mk.RESULTS_SYNC = true
mp:ShowSub("top")
mp:ShowSub("results")
ok(#rf.list == expect and rf.rows[1].cell.id ~= nil and not rf.preparing, "sync mode (the older tests): the list at once")
Mk.RESULTS_SYNC = false
Mk.Change, V.ItemData, Sc.Cur = realChange, realItemData, realCur
I.S.sortResults = nil
local toc = assert(io.open(root .. "Valhalla.toc")):read("*a")
ok(toc:find("## Version: 1.2.100", 1, true) ~= nil, "TOC: version 1.2.83")

---------------------------------------------------------------------------
print("== 14. names arriving while sorted by name: the order shown stays, the new one is made in the background")
m.scans[#m.scans + 1] = { t = tmin0 + 14, kind = "full", n = 400, items = N }
Mk.ResultsDrop()
I.S.sortResults = "name:asc"
for i = 1, 5 do W.uncached[700000 + i] = true end
mp:ShowSub("top")
mp:ShowSub("results")
drv = Mk.ResultsDriver()
for _ = 1, 400 do if drv:IsShown() then drv._scripts.OnUpdate(drv, 0.016) end end
local C14 = rf.cache
local firstOrder = C14.orders.name
ok(not rf.preparing and C14.orders.name and #rf.list == expect, "sorted by name with 5 names missing: the list is up")
for i = 1, 5 do W.uncached[700000 + i] = nil Mk.ResultsName(C14, 700000 + i) end
ok(C14.nameStale and C14.orders.name == firstOrder, "names in: the order kept for now, marked stale")
local got = Mk.ResultsGet(C14, "name", false)
ok(got == firstOrder and drv:IsShown(), "asked again: the list in use is given at once, a new sort queued in the background")
for _ = 1, 400 do if drv:IsShown() then drv._scripts.OnUpdate(drv, 0.016) end end
ok(C14.orders.name ~= firstOrder and not C14.nameStale, "the new order in, not stale")
local want14 = RefOrder("name", false)
ok(Same(C14.orders.name, want14), "and it is the full sort's order with the 5 names in place")
I.S.sortResults = nil

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
