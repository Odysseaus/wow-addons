-- Box tests for the Valhalla Gold Tracker popup (1.2.141). Lua 5.1.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "../investments/stubs.lua")

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function ReadFile(path) local f = io.open(path, "r") if not f then return nil end local s = f:read("*a") f:close() return s end

local toc = ReadFile(root .. "Valhalla.toc")
ok(toc and toc:find("## Version: 1.2.143", 1, true), "TOC version is 1.2.143")
local pv, pt, ptv = toc:find("GoldFarm\\View.lua", 1, true), toc:find("GoldFarm\\Tracker.lua", 1, true), toc:find("GoldFarm\\TrackerView.lua", 1, true)
ok(pv and pt and ptv and pv < pt and pt < ptv, "Tracker.lua and TrackerView.lua in the TOC after GoldFarm\\View.lua")

local ns = { modules = {}, version = "v1.2.143", Media = { path = "" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Safe = { Value = function(v) return v end }
ns.Look = { Font = function(_, fs, size) fs._size = size return fs end }
ns.printed = {}
function ns:Print(fmt, ...) ns.printed[#ns.printed + 1] = fmt end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end
ns.modules.worldmap = { key = "worldmap", enabled = true, TabAway = function() end }
for _, f in ipairs({ "Util.lua", "UI/Style.lua", "Links.lua", "Investments/Invest.lua", "Investments/Scan.lua", "Investments/Tabs.lua", "Investments/Views.lua", "Investments/Market.lua", "Investments/Watch.lua", "Investments/Tooltip.lua", "Data/Forever/Recipes.lua", "Data/Forever/TopSkills.lua", "Investments/Craft.lua", "Investments/Trainer.lua", "Investments/Merchant.lua", "Investments/AHPanel.lua", "Data/Forever/GoldFarms.lua", "GoldFarm/Core.lua", "GoldFarm/View.lua", "GoldFarm/Tracker.lua", "GoldFarm/TrackerView.lua" }) do
  assert(loadfile(root .. f))("Valhalla", ns)
end
local mod = ns:GetModule("invest")
ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
local gm = ns:GetModule("goldfarm")
gm.db, gm.char, gm.enabled = { enabled = true }, {}, true
gm:OnEnable()
local C, K, TV = ns.GoldFarm, ns.GoldTracker, ns.GoldTrackerView

-- client strings (English)
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
LOOT_ITEM_PUSHED_SELF = "You receive item: %s."
LOOT_ITEM_CREATED_SELF = "You create: %s."
YOU_LOOT_MONEY = "You loot %s"
LOOT_MONEY_SPLIT = "Your share of the loot is %s."
GOLD, SILVER, COPPER = "Gold", "Silver", "Copper"

local clock = 1000000
GetServerTime = function() return clock end

-- items: id -> name, sell, bind
local ITEMS = {
  [14047] = { "Runecloth", 400, 0 },
  [2447] = { "Peacebloom", 10, 0 },
  [2770] = { "Copper Ore", 5, 0 },
  [2318] = { "Light Leather", 15, 0 },
  [2589] = { "Linen Cloth", 13, 0 },
  [6948] = { "Hearthstone", 0, 1 },
  [999001] = { "Unknown Thing", 0, 0 },
}
local unloaded = {}
C_Item = C_Item or {}
C_Item.GetItemInfo = function(id)
  local it = ITEMS[id]
  if not it or unloaded[id] then return nil end
  return it[1], "item:" .. id, 1, 1, 1, "", "", 20, "", 1, it[2], 7, 0, it[3]
end
local CLASS = { [7909] = { 3, 0 }, [7068] = { 7, 10 }, [2447] = { 7, 9 }, [2770] = { 7, 7 }, [2318] = { 7, 6 }, [14047] = { 7, 5 }, [2589] = { 7, 5 } }
C_Item.GetItemInfoInstant = function(id) local c = CLASS[id] or { 15, 0 } return id, "", "", "", 1, c[1], c[2] end
C_Item.GetItemIconByID = function(id) return 1000 + (id % 100) end
C_Item.RequestLoadItemDataByID = function() end
local AH = { [14047] = 536, [2447] = 300, [2770] = 250, [2318] = 150, [2589] = 100 }
C.AHPrice = function(id) return AH[id] end

local function link(id) return "|cffffffff|Hitem:" .. id .. ":0:0:0|h[" .. ITEMS[id][1] .. "]|h|r" end
local function loot(id, n) if n then return "You receive loot: " .. link(id) .. "x" .. n .. "." else return "You receive loot: " .. link(id) .. "." end end

print("== parsing")
local l, n = K.ParseLoot(loot(14047, 4))
ok(l and l:find("14047", 1, true) and n == 4, "multiple loot line parsed with count 4", tostring(n))
l, n = K.ParseLoot(loot(14047))
ok(l and l:find("14047", 1, true) and n == 1, "single loot line parsed with count 1", tostring(n))
ok(K.ParseLoot("Someone receives loot: " .. link(14047) .. ".") == nil, "another player's loot line ignored")
ok(K.ParseLoot("You create: " .. link(14047) .. ".") == nil, "crafted item line ignored")
ok(K.ParseLoot("You receive item: " .. link(14047) .. ".") == nil, "pushed item line (quest reward) ignored")
ok(K.ParseMoney("You loot 1 Gold, 23 Silver, 45 Copper") == 12345, "money line parsed", K.ParseMoney("You loot 1 Gold, 23 Silver, 45 Copper"))
ok(K.ParseMoney("You loot 13 Silver, 48 Copper") == 1348, "money line without gold parsed")
ok(K.ParseMoney("You loot 2|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 5|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t") == 205, "money line with coin icons parsed")
ok(K.ParseMoney("Your share of the loot is 50 Copper.") == 50, "group split share parsed")
ok(K.ParseMoney("Sold junk for 3 Gold") == nil, "other money text ignored")

print("== session")
K.Reset()
local t = K.DB()
ok(t.state == "idle" and K.Total() == 0, "starts idle at 0")
K.OnLoot(loot(14047, 4))
K.OnMoney("You loot 10 Silver")
ok(K.Total() == 0, "loot before Start is not counted", K.Total())
K.Start()
ok(K.DB().state == "running", "Start begins tracking")
K.OnMoney("You loot 2 Gold, 18 Silver, 40 Copper")
ok(K.DB().coin == 21840, "looted coin added", K.DB().coin)
K.OnLoot(loot(14047, 4))
ok(K.DB().items == 2144, "Runecloth x4 at full saved AH price 536 (no AH cut): 2144", K.DB().items)
K.OnLoot(loot(2589, 2))
ok(K.DB().items == 2144 + 200, "Linen Cloth x2 at full AH 100", K.DB().items)
AH[2589] = nil
K.OnLoot(loot(2589, 1))
ok(K.DB().items == 2344 + 13, "no AH price: vendor price 13 used", K.DB().items)
AH[6948] = 50000
K.OnLoot(loot(6948, 1))
ok(K.DB().items == 2357, "soulbound item with no vendor price adds nothing", K.DB().items)
ok(K.DB().recent[1].unpriced == true, "unpriced item is listed as no known price")
K.OnLoot(loot(999001, 1))
ok(K.DB().items == 2357 and K.DB().recent[1].unpriced, "unknown item with no price listed, adds nothing")
K.OnLoot("You create: " .. link(14047) .. ".")
K.OnMoney("Sold junk for 3 Gold")
ok(K.DB().items == 2357 and K.DB().coin == 21840, "crafted items and non-loot money are not counted")
ok(K.Total() == 21840 + 2357, "total = coin + item value", K.Total())

-- item not loaded yet: waits, then priced when data arrives
unloaded[999002] = true
local before = K.DB().items
ITEMS[999002] = { "Later Thing", 20, 0 }
K.OnLoot(loot(999002, 2))
ok(K.DB().recent[1].pending == true and K.DB().items == before, "item not loaded yet waits for its price")
unloaded[999002] = nil
K.RetryPending()
ok(K.DB().recent[1].pending == nil and K.DB().items == before + 40, "priced when its data arrives", K.DB().items)

print("== breakdown toggle")
K.Reset() K.Start()
K.OnLoot(loot(2447, 3))   -- herbs 900
K.OnLoot(loot(2770, 2))   -- ore 500
K.OnLoot(loot(2318, 4))   -- skinning 600
K.OnLoot(loot(14047, 1))  -- other 536
local g = K.DB().groups
ok(g.herbs == 900 and g.ore == 500 and g.skinning == 600 and g.other == 536, "gathered items split into Herbs, Ore, Skinning, Other", table.concat({ g.herbs, g.ore, g.skinning, g.other }, ","))
ok(g.herbs + g.ore + g.skinning + g.other == K.DB().items, "the split adds up to item value")
ok(K.Group(2447) == "herbs" and K.Group(2770) == "ore" and K.Group(2318) == "skinning" and K.Group(14047) == "other", "classification from the client's gathered item lists")
ok(not K.DB().breakdown, "breakdown off by default")

print("== timer, stop, reset, reload")
clock = clock + 1800
ok(K.Elapsed() == 1800, "elapsed 30 minutes", K.Elapsed())
ok(K.PerHour() == K.Total() * 2, "gold per hour after a minute", K.PerHour())
-- reload: saved state kept, timer continues from GetServerTime
local saved = { goldfarm = gm.char }
ok(saved.goldfarm.tracker.state == "running" and saved.goldfarm.tracker.startedAt ~= nil, "running session saved per character")
clock = clock + 60
ok(K.Elapsed() == 1860, "timer keeps counting across /reload", K.Elapsed())
K.Stop()
ok(K.DB().state == "stopped" and K.Elapsed() == 1860, "Stop keeps the results and freezes the timer")
local tot = K.Total()
K.OnLoot(loot(14047, 1))
clock = clock + 100
ok(K.Total() == tot and K.Elapsed() == 1860, "nothing counted after Stop")
K.Start()
ok(K.Total() == 0 and K.Elapsed() == 0 and K.DB().state == "running", "Start after Stop begins a new count")
K.Stop() K.Reset()
ok(K.DB().state == "idle" and K.Total() == 0 and K.Elapsed() == 0, "Reset clears count and timer")

print("== view")
local built, err = pcall(TV.Init)
ok(built, "tracker view builds", err)
ok(TV.launcher ~= nil, "launcher button created")
TV.Build() ok(TV.popup ~= nil and not TV.popup:IsShown(), "popup built, hidden at first")
TV.Show()
ok(TV.popup:IsShown() and K.DB().shown == true, "popup opens")
TV.popup.close:GetScript("OnClick")(TV.popup.close)
ok(not TV.popup:IsShown() and K.DB().shown == false, "popup close hides it")
TV.Show()
K.Start()
TV.popup.start:GetScript("OnClick")(TV.popup.start)
ok(K.DB().state == "running", "Start button")
local ct = TV.popup.big.parts.copper.tx
ok(ct:IsShown() and tostring(ct._tex):find("UI%-CopperIcon") ~= nil, "total uses the copper coin texture", ct._tex)
K.OnLoot(loot(2447, 1))
TV.popup.breakdownBtn:GetScript("OnClick")(TV.popup.breakdownBtn)
ok(K.DB().breakdown == true, "Breakdown button turns the split on")
local shownGroups = 0
for _, row in ipairs(TV.popup.brLines) do if row.k:IsShown() and (row.k:GetText() or ""):find("Herbs", 1, true) then shownGroups = shownGroups + 1 end end
ok(shownGroups == 1, "Herbs line shown when breakdown is on", shownGroups)
TV.popup.breakdownBtn:GetScript("OnClick")(TV.popup.breakdownBtn)
ok(K.DB().breakdown == false, "Breakdown button turns the split off")
TV.popup.stop:GetScript("OnClick")(TV.popup.stop)
ok(K.DB().state == "stopped", "Stop button")
TV.popup.reset:GetScript("OnClick")(TV.popup.reset)
ok(K.DB().state == "idle", "Reset button")


print("== breakdown classification and memory")
ok(K.Group(7909) == "ore", "a gem (class 3) counts as Ore")
ok(K.Group(7068) == "other", "an elemental trade good (7/10) counts as Other")
ok(K.Group(2318) == "skinning", "Light Leather is Skinning by subclass even though the skinning list leaves out recipe-made items")
TV.popup.breakdownBtn:GetScript("OnClick")(TV.popup.breakdownBtn)
ok(K.DB().breakdown == true, "breakdown on before reset")
K.Reset()
ok(K.DB().breakdown == true, "Reset keeps the breakdown choice")
ok(#TV.popup.brLines >= 7, "breakdown has room for coin, item value, four groups and gold per hour", #TV.popup.brLines)
TV.popup.breakdownBtn:GetScript("OnClick")(TV.popup.breakdownBtn)

print("== diagnostic")
local d = K.Diag()
ok(gm.char.trackerDiag == d and d.version == "1.2.143", "/vgold diag saved in ValhallaCharDB.goldfarm.trackerDiag")
ok(SlashCmdList and SlashCmdList.VALHALLAGOLD ~= nil, "/vgold registered")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
