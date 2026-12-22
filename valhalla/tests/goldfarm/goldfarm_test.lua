-- Box tests for Valhalla Gold Farm tab (1.2.131, Concept A). Lua 5.1.
-- Run: lua valhalla/tests/goldfarm/goldfarm_test.lua
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "../investments/stubs.lua")

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function ReadFile(path)
  local f = io.open(path, "r") if not f then return nil end
  local s = f:read("*a") f:close() return s
end

print("== 1. TOC, files, guardrails")
local toc = ReadFile(root .. "Valhalla.toc")
ok(toc and toc:find("## Version: 1.2.131", 1, true), "TOC version is 1.2.131")
local pd, pc, pv, pi = toc:find("Data\\Forever\\GoldFarms.lua", 1, true), toc:find("GoldFarm\\Core.lua", 1, true), toc:find("GoldFarm\\View.lua", 1, true), toc:find("\nInit.lua", 1, true)
ok(pd and pc and pv and pi and pd < pc and pc < pv and pv < pi, "GoldFarms data, GoldFarm core and view in the TOC, in order, before Init.lua")
local files = { "Data/Forever/GoldFarms.lua", "GoldFarm/Core.lua", "GoldFarm/View.lua" }
local bad, phrase, quest = nil, nil, nil
for _, f in ipairs(files) do
  local src = ReadFile(root .. f)
  if not src then bad = f .. " missing" else
    local fn, err = loadstring(src, "@" .. f) if not fn then bad = err end
    if src:lower():find("paper doll", 1, true) then phrase = f end
    if src:find("SetSelectedQuest", 1, true) or src:find("SelectQuestLogEntry", 1, true) then quest = f end
  end
end
ok(bad == nil, "the 3 new Lua files compile under Lua 5.1", bad)
ok(phrase == nil, "no forbidden phrase", phrase)
ok(quest == nil, "no SetSelectedQuest / SelectQuestLogEntry", quest)
local tabsSrc = ReadFile(root .. "Investments/Tabs.lua")
ok(tabsSrc:find('key = "goldfarm", label = L["Gold Farm"]', 1, true) and not tabsSrc:find('key = "professions"', 1, true), "Tabs.lua: Gold Farm replaces the Professions entry")
ok(not tabsSrc:find("soon = true", 1, true), "Tabs.lua: no tab marked soon")

-- load
local ns = { modules = {}, version = "v1.2.131", Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Safe = { Value = function(v) return v end }
ns.Look = { Font = function(_, fs, size) fs._size = size return fs end }
ns.printed = {}
function ns:Print(fmt, ...) ns.printed[#ns.printed + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} if m.defaults.enabled == nil then m.defaults.enabled = true end self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end
ns.modules.worldmap = { key = "worldmap", enabled = true }
function ns.modules.worldmap.TabAway(away) ns.modules.worldmap.away = away end
assert(loadfile(root .. "Util.lua"))("Valhalla", ns)
assert(loadfile(root .. "UI/Style.lua"))("Valhalla", ns)
assert(loadfile(root .. "Links.lua"))("Valhalla", ns)
for _, f in ipairs({ "Invest", "Scan", "Tabs", "Views", "Market", "Watch", "Tooltip", "Data/Forever/Recipes", "Data/Forever/TopSkills", "Craft", "Trainer", "Merchant", "AHPanel" }) do
  assert(loadfile(root .. (f:find("/") and f or ("Investments/" .. f)) .. ".lua"))("Valhalla", ns)
end
for _, f in ipairs({ "Data/Forever/GearBiS", "Data/Forever/GearSets", "Gear/Data", "Gear/Core", "Gear/Tooltip", "Gear/View", "Gear/Phase2Views" }) do
  pcall(function() assert(loadfile(root .. f .. ".lua"))("Valhalla", ns) end)
end
assert(loadfile(root .. "Data/Forever/GoldFarms.lua"))("Valhalla", ns)
assert(loadfile(root .. "GoldFarm/Core.lua"))("Valhalla", ns)
assert(loadfile(root .. "GoldFarm/View.lua"))("Valhalla", ns)

local mod = ns:GetModule("invest")
local I = mod.I
local T = I.Tabs
ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
local gm = ns:GetModule("goldfarm")
gm.db, gm.char, gm.enabled = { enabled = true }, {}, true
gm:OnEnable()
local C, V, G = ns.GoldFarm, ns.GoldFarmView, ns.GoldFarms

print("== 2. data integrity")
ok(G.LAST_VERIFIED == "2026-12-21", "LAST_VERIFIED is 2026-12-21", G.LAST_VERIFIED)
ok(#G.BRACKETS == 6, "six level brackets", #G.BRACKETS)
local keys, brackets, kinds, profsSeen = {}, {}, {}, {}
local dupKey, badItem, badCoord, badMap, blackmaw, badTier = nil, nil, nil, nil, nil, nil
local knownMaps = { [1413]=1,[1436]=1,[1421]=1,[1437]=1,[1424]=1,[1433]=1,[1442]=1,[1440]=1,[2548]=1,[1443]=1,[1417]=1,[1419]=1,[1431]=1,[1446]=1,[1427]=1,[1439]=1,[2482]=1,[1451]=1,[1422]=1,[1452]=1,[1434]=1,[1447]=1 }
local tiers = { high = 1, medium = 1, low = 1, varies = 1, ah = 1 }
for _, f in ipairs(G.FARMS) do
  if keys[f.key] then dupKey = f.key end
  keys[f.key] = f
  brackets[f.bracket] = (brackets[f.bracket] or 0) + 1
  kinds[f.kind] = true
  if f.profReq then profsSeen[f.profReq] = true end
  for _, p in ipairs(f.profs or {}) do profsSeen[p] = true end
  if not tiers[f.tier] then badTier = f.key end
  for _, d in ipairs(f.drops or {}) do if not G.ITEMS[d[1]] then badItem = f.key .. ":" .. tostring(d[1]) end end
  if type(f.icon) == "number" and not G.ITEMS[f.icon] then badItem = f.key .. ":icon" end
  if f.x and (f.x <= 0 or f.x >= 1 or f.y <= 0 or f.y >= 1) then badCoord = f.key end
  for _, p in ipairs(f.pins or {}) do if p[1] <= 0 or p[1] >= 1 or p[2] <= 0 or p[2] >= 1 then badCoord = f.key end end
  if f.map and not knownMaps[f.map] then badMap = f.key end
  if (f.name .. (f.place or "")):find("Blackmaw Hold devotees") then blackmaw = f.key end
end
ok(#G.FARMS >= 35, "at least 35 farms", #G.FARMS)
ok(dupKey == nil, "farm keys unique", dupKey)
ok(badItem == nil, "every drop and icon item ID is in ITEMS", badItem)
ok(badCoord == nil, "coordinates are 0..1 map fractions", badCoord)
ok(badMap == nil, "every map ID is a known zone uiMapID", badMap)
ok(badTier == nil, "every tier is high/medium/low/varies/ah", badTier)
local allBrackets = true
for _, b in ipairs(G.BRACKETS) do if not brackets[b.key] then allBrackets = false end end
ok(allBrackets, "every level bracket has farms")
local profsAll = true
for _, p in ipairs({ "herbalism", "mining", "skinning", "fishing", "alchemy", "tailoring", "leatherworking", "cooking" }) do if not profsSeen[p] then profsAll = false print("  missing " .. p) end end
ok(profsAll, "profession farms cover Herbalism, Mining, Skinning, Fishing, Alchemy, Tailoring, Leatherworking, Cooking")
ok(keys.cd_arcanite and keys.cd_arcanite.skill == 275 and keys.cd_mooncloth and keys.cd_mooncloth.skill == 230 and keys.cd_salt and keys.cd_salt.skill == 250, "cooldowns: Alchemy 275, Tailoring 230, Leatherworking 250")
ok(keys.zf and keys.zf.gph and keys.zf.gph.min == 60 and keys.zf.gph.max == 70 and keys.zf.sale == "vendor", "Solo Zul'Farrak: 60-70 gold/hr, vendor gold")
local gphOnly = true
for _, f in ipairs(G.FARMS) do if f.gph and f.key ~= "zf" then gphOnly = false end end
ok(gphOnly, "gold/hr range only where a source gives one (Zul'Farrak)")
ok(#G.RETIRED == 1 and G.RETIRED[1].name:find("Blackmaw"), "Blackmaw Hold listed as retired")
local listed = false
for _, f in ipairs(G.FARMS) do if f.key == "blackmaw" then listed = true end end
ok(not listed, "Blackmaw Hold farm not offered")
ok(keys.mosshide.x == 0.575 and keys.mosshide.y == 0.735 and keys.keltheril.x == 0.503 and keys.condor.x == 0.415, "listed /way points stored for Mosshide, Kel'Theril, Condors")
ok(G.ITEMS[14047].n == "Runecloth" and G.ITEMS[272001].sell == 1000000 and G.ITEMS[272016].sell == 100000, "item data: Runecloth; Gold Ring 100g, Gold Nugget 10g vendor")

print("== 3. auto-detection")
local level, class = 60, "Druid"
UnitLevel = function() return level end
UnitClass = function() return class, class:upper() end
UnitFactionGroup = function() return "Alliance" end
local skills = { { "Herbalism", false, false, 300 }, { "Skinning", false, false, 285 } }
GetNumSkillLines = function() return #skills + 1 end
GetSkillLineInfo = function(i) if i == 1 then return "Professions", true end local s = skills[i - 1] return s[1], s[2], s[3], s[4] end
C_SkillInfo = nil
local p = C.Player()
ok(p.level == 60 and p.class == "Druid" and p.faction == "Alliance", "level, class, faction read")
ok(p.profs.herbalism == 300 and p.profs.skinning == 285 and p.profs.alchemy == nil, "professions and ranks from the skill list", p.profs.herbalism)
C_SkillInfo = { GetSkillLineInfoByID = function(id) local m = { [356] = 300, [185] = 240 } return m[id] and { rank = m[id] } or { rank = 0 } end }
p = C.Player()
ok(p.profs.fishing == 300 and p.profs.cooking == 240 and p.profs.herbalism == nil, "professions from C_SkillInfo.GetSkillLineInfoByID when it answers")
C_SkillInfo = nil
ok(C.BracketFor(5) == "10-20" and C.BracketFor(20) == "10-20" and C.BracketFor(21) == "20-30" and C.BracketFor(45) == "40-50" and C.BracketFor(59) == "50-60" and C.BracketFor(60) == "60", "bracket for a level")

print("== 4. filtering and sorting")
local function Keys(list) local t = {} for _, f in ipairs(list) do t[#t + 1] = f.key end return table.concat(t, ",") end
local function Has(list, key) for _, f in ipairs(list) do if f.key == key then return true end end return false end
p = C.Player()
local mine = C.List({ mode = "mine" }, p, "best")
ok(Has(mine, "winterfall") and Has(mine, "keltheril") and Has(mine, "zf") and Has(mine, "weekly"), "level 60: Winterfall, Kel'Theril, ZF, weekly shown for my level", Keys(mine))
ok(not Has(mine, "southsea") and not Has(mine, "windshear"), "level 60: low-level farms hidden for my level")
ok(Has(mine, "herbalism") and Has(mine, "skinning") and not Has(mine, "mining"), "level 60: your gathering professions shown, Mining (not learned) not")
ok(not Has(mine, "cd_arcanite") and not Has(mine, "fishing_trunks"), "profession farms you can't do are not in 'for my level'")
ok(not Has(mine, "defias"), "level 60: Defias (level 10-20) not in for my level")
local profs = C.List({ mode = "profs" }, p, "best")
ok(Has(profs, "herbalism") and Has(profs, "winterfall") and not Has(profs, "cd_mooncloth"), "Matches my professions: herbalism farms and gathering camps, not Tailoring", Keys(profs))
local b = C.List({ mode = "mine", bracket = "20-30" }, p)
ok(Has(b, "windshear") and Has(b, "mosshide") and not Has(b, "winterfall"), "bracket 20-30 chip lists 20-30 farms", Keys(b))
local all = C.List({ mode = "all" }, p)
ok(#all > #mine and Has(all, "southsea"), "All lists every farm for your faction", #all)
local hordeOnly = C.List({ mode = "all" }, p)
ok(Has(hordeOnly, "defias") and not Has(hordeOnly, "ravenclaw"), "Alliance sees Defias, not the Horde Ravenclaw camps")
local dung = C.List({ mode = "all", kind = "dungeon" }, p)
ok(#dung == 1 and dung[1].key == "zf", "Dungeon chip: Solo Zul'Farrak")
local weekly = C.List({ mode = "all", kind = "weekly" }, p)
ok(#weekly == 1 and weekly[1].key == "weekly", "Weekly chip")
local srch = C.List({ mode = "all", search = "runecloth" }, p)
ok(Has(srch, "winterfall") and Has(srch, "shatterspear") and not Has(srch, "southsea"), "search by drop item", Keys(srch))
local srch2 = C.List({ mode = "all", search = "silithus" }, p)
ok(#srch2 == 1 and srch2[1].key == "twilight", "search by zone")
local byName = C.List({ mode = "all" }, p, "name")
local sorted = true
for i = 2, #byName do if byName[i - 1].name > byName[i].name then sorted = false end end
ok(sorted, "sort by name")
local byVal = C.List({ mode = "mine" }, p, "value")
ok(byVal[1].tier == "high", "sort by value: High first", byVal[1].key)
level = 22
local low = C.List({ mode = "mine" }, C.Player())
ok(Has(low, "windshear") and Has(low, "mosshide") and not Has(low, "winterfall"), "level 22: 20-30 farms for my level", Keys(low))
level = 60

print("== 5. prices")
GetItemInfo = function(id) if id == 14047 then return "Runecloth", "|cffffffff|Hitem:14047::::::::|h[Runecloth]|h|r", 1, 50, 0, "", "", 20, "", 1, 450 end end
C_Item = nil
local v, src = C.VendorPrice(14047)
ok(v == 450 and src == "game", "vendor price from the game when loaded", v)
v, src = C.VendorPrice(2592)
ok(v == 33 and src == "bundled", "vendor price from bundled Wowhead Forever data when not loaded", v)
ok(C.Money(12345) == "|cffffd7001g|r |cffc7c7cf23s|r |cffeda55f45c|r", "money text 1g 23s 45c", C.Money(12345))
ok(C.AHPrice(14047) == nil, "no AH price before any scan")
ns.Invest = ns.Invest or I
if I.Scan then
  local keep = I.Scan.Lowest
  I.Scan.Lowest = function(house, id) if house == "Alliance" and id == 14047 then return 900 end end
  local ah, house = C.AHPrice(14047)
  ok(ah == 900 and house == "Alliance", "AH price: lowest from your own scans at your faction's house", ah)
  I.Scan.Lowest = keep
end

print("== 6. Shift-click drop links")
local inserted = {}
ChatFrameUtil = { InsertLink = function(link) inserted[#inserted + 1] = link return true end }
IsShiftKeyDown = function() return false end
ok(C.HandleShiftClick(14047) == false and #inserted == 0, "normal click: not a link")
IsShiftKeyDown = function() return true end
ok(C.HandleShiftClick(14047) == true and inserted[1] and inserted[1]:find("|Hitem:14047", 1, true), "Shift-click: game link inserted", inserted[1])
GetItemInfo = nil
inserted = {}
ok(C.HandleShiftClick(12820) == true and inserted[1] == "|cffffffff|Hitem:12820::::::::|h[Winterfall Firewater]|h|r", "Shift-click: bundled link when the item isn't loaded", inserted[1])

print("== 7. Pin on Map")
local tracked, shown = nil, nil
ns.modules.worldmap.TrackPoint = function(m, x, y, title) tracked = { m, x, y, title } end
ns.modules.worldmap.ToWorld = function(m, x, y) return x, y end
ns.modules.worldmap.ShowNow = function(u, v, z) shown = { u, v, z } end
ns.MapStitch = { Rect = function(m) return 0, 1, 0, 1 end }
local okp, how = C.Pin(keys.mosshide)
ok(okp and how == "waypoint" and tracked and tracked[1] == 1437 and math.abs(tracked[2] - 0.575) < 1e-9, "listed spot: waypoint set", how)
tracked = nil
okp, how = C.Pin(keys.winterfall)
ok(okp and how == "zone" and tracked == nil and shown ~= nil, "no listed spot: opens the zone, no invented waypoint", how)
okp, how = C.Pin(keys.herbalism)
ok(not okp and how == "nomap", "farm without a zone: no pin")

print("== 8. tab replacement, view, live refresh")
WorldMapFrame:Show()
ok(#T.Buttons() == 5 and T.Buttons()[4].label._text == "Gold Farm" and not T.Buttons()[4].tag, "fourth tab is Gold Farm, no soon tag")
W.Click(T.Buttons()[4])
local view = T.Views().goldfarm
ok(T.Current() == "goldfarm" and view and view:IsShown() and not view.buildError, "Gold Farm tab opens without a build error", view and view.buildError)
local root = V.root
ok(root ~= nil, "view built")
if root then
  ok(root.selected and root.selected.key ~= nil, "a farm is selected", root.selected and root.selected.key)
  ok(root.footer._text and root.footer._text:find("Last verified", 1, true) and root.footer._text:find("2026-12-21", 1, true), "footer shows Last verified 2026-12-21", root.footer._text)
  ok(root.me._text and root.me._text:find("60", 1, true) and root.me._text:find("Herbalism 300", 1, true), "character bar: level and professions", root.me._text)
  ok(#root.list > 0 and root.list[1] ~= nil, "list filled", #root.list)
  -- select Zul'Farrak and check gph badge
  root.shownKey = "zf" root.userPicked = true V.Refresh()
  ok(root.selected.key == "zf" and root.gphBadge:IsShown() and root.gphBadge.text._text:find("60-70", 1, true), "Zul'Farrak detail: ~60-70 gold/hr (est.)", root.gphBadge.text._text)
  root.shownKey = "winterfall" V.Refresh()
  ok(root.dTitle._text == "WINTERFALL FURBOLGS" and not root.gphBadge:IsShown(), "Winterfall detail title, no gold/hr badge")
  ok(root.drops[1] and root.drops[1].id == 14047, "target drops listed")
  inserted = {}
  IsShiftKeyDown = function() return true end
  root.drops[1]:GetScript("OnClick")(root.drops[1])
  ok(#inserted == 1 and root.selected.key == "winterfall", "Shift-click on a drop links it", inserted[1])
  IsShiftKeyDown = function() return false end
  ok(root.alt:IsShown() and root.alt.farm == "keltheril", "alternative shown")
  root.alt:GetScript("OnClick")(root.alt)
  ok(root.selected.key == "keltheril", "clicking the alternative opens it", root.selected.key)
  root.favBtn:GetScript("OnClick")()
  ok(C.IsFavorite("keltheril"), "Favorite toggles on")
  -- filters via chips
  root.filter = { mode = "all" } root.shownKey = nil V.Refresh()
  local nAll = #root.list
  root.chips1[4]:GetScript("OnClick")()   -- Dungeon
  ok(#root.list == 1 and root.list[1].key == "zf", "Dungeon chip filters the list", #root.list)
  root.chips1[4]:GetScript("OnClick")()
  ok(#root.list == nAll, "Dungeon chip again: back to all")
  root.search:SetText("silithus")
  ok(#root.list == 1 and root.list[1].key == "twilight", "search box filters", #root.list)
  root.search:SetText("")
  -- live refresh on level up
  root.filter = { mode = "mine" } root.shownKey = nil root.userPicked = nil
  level = 22
  C.events:GetScript("OnEvent")(C.events, "PLAYER_LEVEL_UP", 22)
  ok(root.me._text:find("|cffffd10022|r", 1, true) ~= nil, "PLAYER_LEVEL_UP refreshes the character bar", root.me._text)
  ok(Has(root.list, "windshear") and not Has(root.list, "winterfall"), "PLAYER_LEVEL_UP: list now shows level 22 farms", Keys(root.list))
  level = 60
  skills = { { "Herbalism", false, false, 300 }, { "Alchemy", false, false, 275 } }
  C.events:GetScript("OnEvent")(C.events, "SKILL_LINES_CHANGED")
  ok(root.me._text:find("Alchemy 275", 1, true) ~= nil and Has(root.list, "cd_arcanite"), "SKILL_LINES_CHANGED: new profession appears, its cooldown listed", Keys(root.list))
end

print("== 9. slash command alias")
mod:Slash("tab", "professions")
ok(T.Current() == "goldfarm", "/valhalla tab professions opens Gold Farm", T.Current())
T.Select("map")
mod:Slash("tab", "goldfarm")
ok(T.Current() == "goldfarm", "/valhalla tab goldfarm opens Gold Farm", T.Current())
mod:Slash("tab", "bogus")
ok((function() for _, s in ipairs(ns.printed) do if s:find("tab map|invest|gear|goldfarm|settings", 1, true) then return true end end end)(), "unknown tab: usage names goldfarm")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
