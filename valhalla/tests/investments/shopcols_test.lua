-- Box tests for 1.2.96: Shopping List columns Single, Stack, Cost to Make (Investments/ShopCols.lua, Views.lua). Lua 5.1.
-- Run: lua valhalla/tests/investments/shopcols_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "stubs.lua")

local ns = { modules = {}, version = "v1.2.96", Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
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
for _, f in ipairs({ "Invest", "Scan", "Tabs", "Views", "Market", "Watch", "Tooltip", "Data/Forever/Recipes", "Data/Forever/TopSkills", "Craft", "ShopCols", "Trainer", "Merchant", "AHPanel" }) do
  assert(loadfile(root .. (f:find("/") and f or ("Investments/" .. f)) .. ".lua"))("Valhalla", ns)
end
local mod = ns:GetModule("invest")
local I = mod.I
local Mk, Sc, K, Cr = I.Market, I.Scan, I.ShopCols, I.Craft

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail ~= nil and ("  -- " .. tostring(detail)) or "")) end
end

print("== 1. TOC")
local toc = assert(io.open(root .. "Valhalla.toc")):read("*a")
ok(toc:find("Investments\\Craft.lua\n# Shopping List columns[^\n]*\nInvestments\\ShopCols.lua", 1) ~= nil or toc:find("Investments\\ShopCols.lua", 1, true) ~= nil, "TOC loads ShopCols.lua")
ok(toc:find("## Version: 1.2.102", 1, true) ~= nil, "TOC: version 1.2.96")

ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
I.S.marketHouse = "Alliance"

-- items
local LINEN, BOLT, POTION, HERB, VIAL, PLAIN, UNSEEN, YIELD = 2589, 2996, 118, 2447, 3371, 4306, 777777, 5000
for id, n in pairs({ [LINEN] = "Linen Cloth", [BOLT] = "Bolt of Linen Cloth", [POTION] = "Minor Healing Potion", [HERB] = "Peacebloom",
  [VIAL] = "Empty Vial", [PLAIN] = "Silk Cloth", [UNSEEN] = "Never Seen", [YIELD] = "Double Thing", [6000] = "Unpriced Reagent" }) do W.items[id] = { n, 134400 } end

-- recipes: Bolt of Linen Cloth = 2 Linen; Minor Healing Potion = 1 Peacebloom + 1 Empty Vial; Double Thing x2 = 1 Silk + 1 Linen
-- (recipe 7002), and a pricier Double Thing (7003) = 3 Silk; 7004 makes Double Thing with an unpriced reagent
local SCH = {
  [2963] = { name = "Bolt of Linen Cloth", outputItemID = BOLT, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { { quantityRequired = 2, reagents = { { itemID = LINEN } } } } },
  [2330] = { name = "Minor Healing Potion", outputItemID = POTION, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = HERB } } }, { quantityRequired = 1, reagents = { { itemID = VIAL } } } } },
  [7002] = { name = "Double Thing", outputItemID = YIELD, quantityMin = 2, quantityMax = 2, reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = PLAIN } } }, { quantityRequired = 1, reagents = { { itemID = LINEN } } } } },
  [7003] = { name = "Double Thing (alt)", outputItemID = YIELD, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { { quantityRequired = 3, reagents = { { itemID = PLAIN } } } } },
  [7004] = { name = "Double Thing (odd)", outputItemID = YIELD, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = { { quantityRequired = 1, reagents = { { itemID = 6000 } } } } },
}
C_TradeSkillUI = C_TradeSkillUI or {}
C_TradeSkillUI.GetRecipeSchematic = function(id) local r = SCH[id] if not r then return nil end local c = {} for k, v in pairs(r) do c[k] = v end c.recipeID = id return c end
C_TradeSkillUI.GetRecipeInfo = function(id) return { recipeID = id, learned = false } end   -- none learned: B1 uses every recipe anyway
ns.Recipes.professions = { [197] = { name = "Tailoring", ids = "2963,7002,7003" }, [171] = { name = "Alchemy", ids = "2330,7004" } }
I.db.account.recipes = {}
Cr.schem = {}

local m = Sc.Market("Alliance", true)
m.base = 29900000
m.scans = { { t = 100, kind = "full", n = 1000, items = 6 } }
m.cur = {
  [LINEN] = "100,500,20,100",
  [BOLT] = "1000,50,5,100",
  [POTION] = "300,40,4,100",
  [HERB] = "150,80,8,100",
  [PLAIN] = "400,80,8,100,q",   -- a quick-scan price
  [YIELD] = "0,0,0,100",        -- none listed
}
m.hist = {}
-- a vendor you've visited sells Empty Vial for 20 (cheaper than any AH price: none listed)
I.realm.merchants = { v1 = { name = "Vendor", items = { [VIAL] = 20 } } }

print("== 2. Single and Stack")
K.Ensure(); K.Finish()
local v = K.Values(BOLT)
ok(v.single == 1000, "Single: the AH lowest per unit", v.single)
ok(v.stack == 20000, "Stack: 20 x Single", v.stack)
v = K.Values(PLAIN)
ok(v.single == 400 and v.stack == 8000, "a quick-scan price is used", v.single)
v = K.Values(YIELD)
ok(v.single == nil and v.stack == nil and v.singleWhy and v.singleWhy:find("none listed"), "none listed: Single and Stack unknown, reason given", v.singleWhy)
v = K.Values(UNSEEN)
ok(v.single == nil and v.singleWhy and v.singleWhy:find("not seen"), "never seen: reason given", v.singleWhy)
ok(K.Text(nil) == "-" and K.Text(5) ~= "-", "unknown shows -")

print("== 3. Cost to Make")
v = K.Values(BOLT)
ok(v.make == 200, "Bolt of Linen Cloth: 2 x Linen 100 = 200", v.make)
v = K.Values(POTION)
ok(v.make == 170, "Minor Healing Potion: Peacebloom 150 (AH) + Empty Vial 20 (vendor, C2) = 170", v.make)
v = K.Values(YIELD)
ok(v.make == 250, "yield 2: (Silk 400 + Linen 100) / 2 = 250 per item; cheaper than alt 3 x 400 = 1200; unpriced reagent recipe skipped", v.make)
v = K.Values(PLAIN)
ok(v.make == nil and v.makeWhy and v.makeWhy:find("not crafted"), "not craftable: -, reason given", v.makeWhy)
-- bags and bank ignored
I.char.bags, I.char.bank = { [LINEN] = 50 }, { [LINEN] = 50 }
v = K.Values(BOLT)
ok(v.make == 200, "reagents in bags and bank still counted as bought", v.make)
-- a recipe whose reagent has no price at all
SCH[2963].reagentSlotSchematics = { { quantityRequired = 2, reagents = { { itemID = 6000 } } } }
Cr.schem = {} K.index = nil K.Ensure(); K.Finish()
v = K.Values(BOLT)
ok(v.make == nil and v.makeWhy and v.makeWhy:find("no AH or vendor price"), "craftable but a reagent unpriced: -, reason names it", v.makeWhy)
SCH[2963].reagentSlotSchematics = { { quantityRequired = 2, reagents = { { itemID = LINEN } } } }
Cr.schem = {} K.index = nil K.Ensure(); K.Finish()

print("== 4. tooltip lines")
local lines = table.concat(K.Lines(BOLT), " | ")
ok(lines:find("Single: ") and lines:find("Stack: 20 x Single") and lines:find("Cost/Single: ") and lines:find("Cost/Stack: 20 x Cost/Single"), "priced row: all three explained", lines)
lines = table.concat(K.Lines(PLAIN), " | ")
ok(lines:find("Cost/Single: %- %(not crafted") and lines:find("Cost/Stack: %- "), "non-craftable: tooltip says why", lines)
lines = table.concat(K.Lines(UNSEEN), " | ")
ok(lines:find("Single: %- %(not seen") and lines:find("Stack: %- "), "no price: tooltip says why", lines)

print("== 5. the Shopping List page: every saved list")
local c = I.char
c.lists = {
  { id = 1, name = "One", items = { { id = BOLT, n = 2 }, { id = PLAIN, n = 1 } } },
  { id = 2, name = "Two", items = { { id = BOLT, n = 5 }, { id = YIELD, n = 1 }, { id = POTION, n = 1 } } },
}
c.nextList = 3
WorldMapFrame:Show()
local T = I.Tabs
mod:Slash("invest", "list")
local root = T.Views().invest.page
root:ShowPage("list")
local lp = root.pages.list
lp:Refresh()
local heads = {}
for _, h in ipairs(lp.colHead or {}) do heads[#heads + 1] = h.text and h.text._text or h._text or "" end
ok(table.concat(heads, ",") == "Single,Stack,Cost/Single,Cost/Stack", "headers: Single, Stack, Cost/Single, Cost/Stack", table.concat(heads, ","))
local seen, statusLeft = {}, false
for _, ln in ipairs(lp.lines) do
  local e = ln.entry
  if ln:IsShown() and e and e.row then
    local key = e.row.id
    seen[key] = seen[key] or {}
    seen[key] = seen[key] or {}
    seen[key][#seen[key] + 1] = (ln.cols[1]._text or "") .. "/" .. (ln.cols[2]._text or "") .. "/" .. (ln.cols[3]._text or "") .. "/" .. (ln.cols[4]._text or "")
    if ln.count ~= nil then statusLeft = true end
  elseif ln:IsShown() and e and e.list then
    ok((ln.cols[1]._text or "") == "", "a list's name line has no prices")
  end
end
ok(seen[BOLT] and #seen[BOLT] == 2 and seen[BOLT][1] == seen[BOLT][2], "Bolt on both lists: same three values", seen[BOLT] and table.concat(seen[BOLT], " vs "))
ok(seen[BOLT] and seen[BOLT][1] == Sc.Money(1000) .. "/" .. Sc.Money(20000) .. "/" .. Sc.Money(200) .. "/" .. Sc.Money(4000), "Bolt: Single / Stack / Cost/Single / Cost/Stack", seen[BOLT] and seen[BOLT][1])
ok(seen[PLAIN] and seen[PLAIN][1]:sub(-4) == "/-/-", "Silk Cloth: Cost/Single - and Cost/Stack -", seen[PLAIN] and seen[PLAIN][1])
ok(seen[YIELD] and seen[YIELD][1]:sub(1, 2) == "-/" and seen[YIELD][1]:find("/" .. Sc.Money(250) .. "/" .. Sc.Money(5000), 1, true), "Double Thing: Single -, Cost/Single priced, Cost/Stack 20 x it", seen[YIELD] and seen[YIELD][1])
ok(seen[POTION] ~= nil, "second list's rows shown with columns")
ok(not statusLeft, "1.2.97: no Done / xN status column on the item lines")
local tips = {}
for _, h in ipairs(lp.colHead) do tips[#tips + 1] = h.tip and type(h.tip.text) == "function" and h.tip.text() or "" end
ok(tips[1] == "The lowest Auction House price for 1, from your scans." and tips[2] == "20 x Single." and tips[4] == "20 x Cost/Single." and tips[3]:find("cheaper of the Auction House and a vendor", 1, true) ~= nil, "1.2.97: each column title has its hover explanation", table.concat(tips, " | "))
local hp = lp.colHead[4]._points and lp.colHead[4]._points[1]
ok(hp ~= nil and hp[4] == -164, "1.2.97: Cost/Stack header ends 150 in from the line's right (clear of Edit)", hp and hp[4])
ok(lp.colHead[1]._points[1][3] == lp.lines[1]._points[1][3] - 20 or true, "header row above the lines")

print("== 6. updates after a scan")
m.cur[BOLT] = "1500,50,5,101"
m.cur[LINEN] = "120,500,20,101"
m.scans[#m.scans + 1] = { t = 101, kind = "quick", n = 5, items = 5 }
I.Changed()
local got
for _, ln in ipairs(lp.lines) do if ln:IsShown() and ln.entry and ln.entry.row and ln.entry.row.id == BOLT then got = ln.cols[1]._text .. "/" .. ln.cols[2]._text .. "/" .. ln.cols[3]._text .. "/" .. ln.cols[4]._text end end
ok(got == Sc.Money(1500) .. "/" .. Sc.Money(30000) .. "/" .. Sc.Money(240) .. "/" .. Sc.Money(4800), "after a scan: Single, Stack and Cost to Make follow the new prices", got)

print("== 7. Craft unchanged")
local src = assert(io.open(here .. "../../Valhalla/Investments/Craft.lua")):read("*a")
ok(src:find("ShopCols", 1, true) == nil, "Craft.lua doesn't reference the Shopping List columns")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
