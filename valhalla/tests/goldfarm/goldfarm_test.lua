-- Box tests for Valhalla Gold Farm tab (1.2.131, Concept A; 1.2.132 layout fixes). Lua 5.1.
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
ok(toc and toc:find("## Version: 1.2.140", 1, true), "TOC version is 1.2.136")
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
local b = C.List({ mode = "all", bracket = "20-30" }, p)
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
  ok(ah == 900 and house == "Alliance", "AH price: the stored lowest price at the house Investments shows (Alliance)", ah)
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
  ok(root.dTitle._text == "WINTERFALL FURBOLGS" and root.gphBadge:IsShown(), "Winterfall detail title, with its gold/hr estimate badge (1.2.134)")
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
  root.tchips[3]:GetScript("OnClick")()   -- Dungeon
  ok(#root.list == 1 and root.list[1].key == "zf", "Dungeon chip filters the list", #root.list)
  root.tchips[3]:GetScript("OnClick")()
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


print("== 10. (1.2.132) layout fixes")
do
  -- text measurement like the game: GetStringWidth of a string anchored on both sides can come back cut to
  -- its box; GetUnboundedStringWidth is the whole text. Widths follow the in-game chip sizes from the
  -- 1.2.131 screenshots (about 0.62 em per character).
  local FM = debug.getmetatable(UIParent)
  local function Full(self)
    local t = tostring(self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
    local size = (self._font and self._font[2]) or self._size or 12
    return #t * size * 0.62
  end
  FM.GetUnboundedStringWidth = Full
  FM.GetStringWidth = function(self)
    local full = Full(self)
    local L, R = false, false
    for _, p in ipairs(self._points or {}) do
      if p[1] == "LEFT" or p[1] == "TOPLEFT" or p[1] == "BOTTOMLEFT" then L = true end
      if p[1] == "RIGHT" or p[1] == "TOPRIGHT" or p[1] == "BOTTOMRIGHT" then R = true end
    end
    if L and R and rawget(self, "_w") then return math.min(full, self._w) end
    return full
  end

  -- geometry: solve every frame's rectangle from its anchors (relative to its parent unless named)
  local ids = {}
  local function Rect(f, depth)
    depth = (depth or 0) + 1
    if depth > 40 then return 0, 0, 0, 0 end
    local par = f._parent
    local pl, pt, pw, ph = 0, 0, 0, 0
    if par then pl, pt, pw, ph = Rect(par, depth) end
    local pts = f._points or {}
    if pts[1] and pts[1][1] == "ALL" then
      local rel = pts[1][2]
      if type(rel) == "table" then return Rect(rel, depth) end
      return pl, pt, pw, ph
    end
    if #pts == 0 then
      if f._kind == "FontString" then
        local w = rawget(f, "_w") or Full(f)
        return pl, pt, w, rawget(f, "_h") or 14
      end
      -- scroll child with no points: top left of its scroll frame
      return pl, pt, rawget(f, "_w") or pw, rawget(f, "_h") or ph
    end
    local Lf, Rt, Tp, Bt, cx, cy
    for _, q in ipairs(pts) do
      local p, rel, rp, x, y = q[1], q[2], q[3], q[4], q[5]
      local rl, rt, rw, rh = pl, pt, pw, ph
      if type(rel) == "table" then rl, rt, rw, rh = Rect(rel, depth)
      elseif type(rel) == "number" then x, y = rel, rp; rel, rp = nil, p
      elseif rel == nil then rp = p end
      rp = rp or p
      local ax = rl + ((rp:find("RIGHT") and rw) or ((rp == "TOP" or rp == "BOTTOM" or rp == "CENTER") and rw / 2) or 0)
      local ay = rt + ((rp:find("BOTTOM") and rh) or ((rp == "LEFT" or rp == "RIGHT" or rp == "CENTER") and rh / 2) or 0)
      ax, ay = ax + (x or 0), ay - (y or 0)
      if p == "TOPLEFT" or p == "LEFT" or p == "BOTTOMLEFT" then Lf = ax end
      if p == "TOPRIGHT" or p == "RIGHT" or p == "BOTTOMRIGHT" then Rt = ax end
      if p == "TOPLEFT" or p == "TOP" or p == "TOPRIGHT" then Tp = ay end
      if p == "BOTTOMLEFT" or p == "BOTTOM" or p == "BOTTOMRIGHT" then Bt = ay end
      if p == "CENTER" then cx, cy = ax, ay end
    end
    local w, h = rawget(f, "_w"), rawget(f, "_h")
    if f._kind == "FontString" and not w then
      w = (Lf and Rt) and (Rt - Lf) or Full(f)
    end
    if f._kind == "FontString" and not h then h = ((f._font and f._font[2]) or f._size or 12) * 1.25 end
    if not w then w = (Lf and Rt) and (Rt - Lf) or 0 end
    if not h then h = (Tp and Bt) and (Bt - Tp) or 0 end
    local l = Lf or (Rt and Rt - w) or (cx and cx - w / 2) or pl
    local t = Tp or (Bt and Bt - h) or (cy and cy - h / 2) or pt
    return l, t, w, h
  end
  local function Box(f) local l, t, w, h = Rect(f) return { l = l, t = t, r = l + w, b = t + h, w = w, h = h } end
  local function Over(a, b) return a.l < b.r - 0.5 and b.l < a.r - 0.5 and a.t < b.b - 0.5 and b.t < a.b - 0.5 end

  local r = root
  local sizes = { { 1260, 692 }, { 480, 320 }, { 800, 500 }, { 1000, 600 }, { 1500, 800 }, { 1678, 900 }, { 2560, 1300 }, { 1100, 420 } }
  for _, sz in ipairs(sizes) do
    local SW, SH = sz[1], sz[2]
    WorldMapFrame:SetSize(SW, SH)
    r._w, r._h = SW - 2, SH - 2
    V.Layout()
    V.Refresh()
    local tag = SW .. "x" .. SH .. ": "
    local L = Box(r.left)
    -- chips: inside the left panel, each at least as wide as its whole label
    local bad, narrow = nil, nil
    local all = {}
    for _, c in ipairs(r.chips1) do if c:IsShown() then all[#all + 1] = c end end
    for _, c in ipairs(r.bchips) do all[#all + 1] = c end
    for _, c in ipairs(all) do
      local b = Box(c)
      if b.l < L.l - 0.5 or b.r > L.r + 0.5 then bad = (c.text._text or "?") .. " " .. math.floor(b.l) .. ".." .. math.floor(b.r) .. " panel " .. math.floor(L.l) .. ".." .. math.floor(L.r) end
      if b.w + 0.5 < Full(c.text) + 12 then narrow = (c.text._text or "?") .. " w=" .. math.floor(b.w) .. " label=" .. math.floor(Full(c.text)) end
    end
    -- chips never overlap each other
    local clash = nil
    for i = 1, #all do for j = i + 1, #all do if Over(Box(all[i]), Box(all[j])) then clash = (all[i].text._text or "") .. "/" .. (all[j].text._text or "") end end end
    if SW >= 800 then
      ok(bad == nil, tag .. "chips stay inside the left panel", bad)
      ok(narrow == nil, tag .. "every chip is at least as wide as its full label", narrow)
      ok(clash == nil, tag .. "chips do not overlap each other", clash)
    end
    -- header inside the detail panel
    local RS = Box(r.dscroll)
    local hb = nil
    for _, f in ipairs({ r.dIcon, r.dTitle, r.tierBadge, r.saleBadge }) do
      local b = Box(f)
      if b.t < RS.t - 0.5 then hb = math.floor(b.t) .. " < " .. math.floor(RS.t) end
    end
    ok(hb == nil, tag .. "detail header (icon, title, badges) is inside the top of the detail scroll", hb)
    local dch = r.detail
    local p1 = dch._points[1]
    ok(p1 and p1[1] == "TOPLEFT" and p1[2] == r.dscroll, tag .. "detail is pinned to the top of its scroll frame")
    -- list above the footnote
    local S, F = Box(r.scroll), Box(r.lfoot)
    if r.lfoot:IsShown() then
      ok(S.b <= F.t + 0.5, tag .. "farm list ends above the footnote", math.floor(S.b) .. " vs " .. math.floor(F.t))
    else
      ok(S.h >= 0, tag .. "short window: list has a non-negative height", S.h)
    end
    ok(S.h > 0, tag .. "farm list scroll has a positive height", S.h)
    -- buttons inside the right panel, full labels
    local R = Box(r.right)
    local bout = nil
    for _, b in ipairs({ r.pinBtn, r.sessBtn, r.favBtn }) do
      local bb = Box(b)
      if bb.l < R.l - 0.5 or bb.r > R.r + 0.5 or bb.b > R.b + 0.5 then bout = b.text._text end
      if bb.w + 0.5 < Full(b.text) + 12 then bout = (b.text._text or "") .. " narrow" end
    end
    ok(bout == nil, tag .. "Pin on Map, Start Session and Favorite stay inside the detail panel with full labels", bout)
    -- Favorite vs Sources
    local fav, src = Box(r.favBtn), Box(r.src)
    local srcLines = math.max(1, math.ceil(Full(r.src) / math.max(1, src.w) - 0.02))
    src.b = src.t + srcLines * 13
    ok(not Over(fav, src), tag .. "Favorite does not overlap Sources", math.floor(fav.l) .. "," .. math.floor(fav.t) .. " / " .. math.floor(src.l) .. "," .. math.floor(src.t))
    ok(not Over(Box(r.pinBtn), src) and not Over(Box(r.sessBtn), src), tag .. "Pin on Map and Start Session do not overlap Sources")
    -- search vs sort
    ok(not Over(Box(r.search), Box(r.sortBtn)), tag .. "search box and sort button do not overlap")
  end
  -- chips keep their full width after a shrink and grow back (the resize bug)
  WorldMapFrame:SetSize(1678, 900) r._w, r._h = 1676, 898 V.Layout() V.Refresh()
  local wide = r.chips1[1]._w
  WorldMapFrame:SetSize(1100, 640) r._w, r._h = 1098, 638 V.Layout() V.Refresh()
  WorldMapFrame:SetSize(1678, 900) r._w, r._h = 1676, 898 V.Layout() V.Refresh()
  ok(r.chips1[1]._w == wide and wide >= Full(r.chips1[1].text) + 12, "chip width survives shrink + grow back", tostring(wide) .. " -> " .. tostring(r.chips1[1]._w))
  -- default size: the filter chips stay on one row like the mockup
  WorldMapFrame:SetSize(1260, 692) r._w, r._h = 1258, 690 V.Layout() V.Refresh()
  local y0 = Box(r.chips1[1]).t
  local oneRow = true
  for _, c in ipairs(r.chips1) do if c:IsShown() and math.abs(Box(c).t - y0) > 1 then oneRow = false end end
  local dbg = {}
  for _, c in ipairs(r.chips1) do local b = Box(c) dbg[#dbg+1] = (c.text._text or "") .. "@" .. math.floor(b.l) .. "," .. math.floor(b.t) .. " w" .. math.floor(b.w) .. (c:IsShown() and "" or " hidden") end
  dbg[#dbg+1] = "left " .. math.floor(Box(r.left).w) .. " root " .. tostring(r:GetWidth())
  ok(oneRow, "1260x692: filter chips on one row like the mockup", table.concat(dbg, " | "))
end

print("== 11. (1.2.132) map minimize button only on Map & Quest Log")
do
  local mm = CreateFrame("Frame", nil, WorldMapFrame.BorderFrame)
  mm:Show()
  WorldMapFrame.BorderFrame.MaximizeMinimizeFrame = mm
  T.Select("map")
  T.UpdateMinimizeButton()
  ok(mm:IsShown(), "Map & Quest Log: minimize button shown", T.Current())
  for _, key in ipairs({ "invest", "gear", "goldfarm", "settings" }) do
    T.Select(key)
    ok(not mm:IsShown(), key .. ": minimize button hidden", key)
  end
  T.Select("goldfarm")
  mm:Show()
  ok(not mm:IsShown(), "Gold Farm: button shown again by the game is hidden again")
  WorldMapFrame:SetSize(1400, 800)
  T.Select("goldfarm")
  ok(not mm:IsShown(), "Gold Farm: stays hidden after a resize")
  T.Select("map")
  ok(mm:IsShown(), "back on Map & Quest Log: minimize button shown again")
  T.Select("gear")
  WorldMapFrame:Hide()
  WorldMapFrame:Show()
  ok(T.Current() == "map" and mm:IsShown(), "close and reopen: Map & Quest Log with the minimize button shown", T.Current())
end


print("== 12. (1.2.133) minimize / maximize button, with Blizzard's own behaviour")
do
  -- Blizzard's MaximizeMinimizeFrame (SharedUIPanelTemplates.xml/.lua, Camelot override only changes size):
  -- MaximizeButton hidden by default, MinimizeButton shown; SetMinimizedLook shows MinimizeButton,
  -- SetMaximizedLook shows MaximizeButton; Maximize()/Minimize() call the map's callbacks (they change the map).
  local border = WorldMapFrame.BorderFrame
  local mm = CreateFrame("Frame", nil, border)
  mm.MaximizeButton = CreateFrame("Button", nil, mm) mm.MaximizeButton:Hide()
  mm.MinimizeButton = CreateFrame("Button", nil, mm)
  local mapCalls = 0
  function mm:SetMinimizedLook() self.MaximizeButton:Hide() self.MinimizeButton:Show() end
  function mm:SetMaximizedLook() self.MaximizeButton:Show() self.MinimizeButton:Hide() end
  function mm:Maximize() mapCalls = mapCalls + 1 WorldMapFrame._max = true self:SetMinimizedLook() end
  function mm:Minimize() mapCalls = mapCalls + 1 WorldMapFrame._max = false self:SetMaximizedLook() end
  mm:SetMaximizedLook()   -- windowed map: the expand arrow (as in the 1.2.131 screenshot)
  mm:Show()
  border.MaximizeMinimizeFrame = mm
  WorldMapFrame.IsMaximized = function(self) return self._max and true or false end
  local rules, pad = false, false
  C_GameRules = { IsGameRuleActive = function() return rules end }
  Enum = Enum or {} Enum.GameRule = Enum.GameRule or {} Enum.GameRule.MaximizeWorldMapDisabled = 1
  InputUtil = { IsGamepadUIEnabled = function() return pad end }
  local function Visible()
    return mm:IsShown() and ((mm.MaximizeButton:IsShown() and not mm.MinimizeButton:IsShown()) or (mm.MinimizeButton:IsShown() and not mm.MaximizeButton:IsShown()))
  end
  T.Select("map")
  ok(Visible() and mm.MaximizeButton:IsShown(), "login / Map & Quest Log: button frame shown, maximize arrow visible", tostring(mm:IsShown()))
  -- tab switches
  for _, key in ipairs({ "invest", "gear", "goldfarm", "settings" }) do
    T.Select(key)
    ok(not mm:IsShown(), key .. ": button hidden", key)
  end
  T.Select("map")
  ok(Visible(), "back on Map & Quest Log after the other tabs: button visible again")
  -- close on another tab, reopen
  T.Select("goldfarm")
  WorldMapFrame:Hide()
  WorldMapFrame:Show()
  ok(T.Current() == "map" and Visible(), "closed on Gold Farm, reopened: Map & Quest Log with the button visible", T.Current())
  -- the case the 1.2.132 code gets wrong: the game hid the button itself while another tab was up
  -- (gamepad UI on), then the player left the gamepad UI on Map & Quest Log
  T.Select("invest")
  pad = true mm:Hide()
  T.Select("map")
  pad = false mm:Show()      -- WorldMapMixin:UninitializeGamepad shows it again
  ok(Visible(), "game hid the button on another tab, then showed it again on Map & Quest Log: visible", tostring(mm:IsShown()))
  -- game rules: the game itself keeps it off
  rules = true mm:Hide() T.UpdateMinimizeButton()
  ok(not mm:IsShown(), "MaximizeWorldMapDisabled: button stays hidden on Map & Quest Log")
  rules = false T.UpdateMinimizeButton()
  ok(Visible(), "game rule off again: button back on Map & Quest Log")
  pad = true mm:Hide() T.Select("map")
  ok(not mm:IsShown(), "gamepad UI on: button stays hidden on Map & Quest Log")
  pad = false mm:Show()
  ok(Visible(), "gamepad UI off: button visible")
  -- resize
  T.Select("goldfarm") WorldMapFrame:SetSize(1500, 900) T.Layout()
  ok(not mm:IsShown(), "resize on Gold Farm: still hidden")
  T.Select("map") WorldMapFrame:SetSize(1260, 692) T.Layout()
  ok(Visible(), "resize on Map & Quest Log: still visible")
  -- full screen and back: inner button matches the map state
  WorldMapFrame._max = true mm:SetMinimizedLook() T.Refresh()
  ok(mm:IsShown() and mm.MinimizeButton:IsShown() and not mm.MaximizeButton:IsShown(), "full screen map: minimize button visible")
  WorldMapFrame._max = false mm:SetMaximizedLook() T.Refresh()
  ok(Visible() and mm.MaximizeButton:IsShown(), "back to windowed: maximize arrow visible")
  -- both inner buttons hidden (bad state): fixed to match the windowed state
  mm.MaximizeButton:Hide() mm.MinimizeButton:Hide() T.UpdateMinimizeButton()
  ok(mm.MaximizeButton:IsShown() and not mm.MinimizeButton:IsShown(), "both inner buttons hidden: maximize arrow restored on the windowed map")
  ok(mapCalls == 0, "Valhalla never called Maximize() or Minimize() itself", mapCalls)
  -- clicking works both ways (Blizzard's OnClick calls Maximize / Minimize on the frame)
  mm:Maximize()
  ok(WorldMapFrame._max == true and mm.MinimizeButton:IsShown(), "click the maximize arrow: map full screen, minimize button shown")
  T.Refresh()
  mm:Minimize()
  ok(WorldMapFrame._max == false and mm.MaximizeButton:IsShown() and mm:IsShown(), "click minimize: windowed again, maximize arrow shown")
  T.Refresh()
  -- combat: protected frame waits for PLAYER_REGEN_ENABLED
  mm.IsProtected = function() return true end
  W.combat = true
  T.Select("goldfarm")
  ok(mm:IsShown(), "combat: protected button not changed on Gold Farm")
  W.combat = false
  for _, fr in ipairs(W.frames) do if fr._events and fr._events.PLAYER_REGEN_ENABLED and fr._scripts.OnEvent then fr._scripts.OnEvent(fr, "PLAYER_REGEN_ENABLED") end end
  ok(not mm:IsShown(), "after combat: button hidden on Gold Farm")
  W.combat = true T.Select("map")
  W.combat = false
  for _, fr in ipairs(W.frames) do if fr._events and fr._events.PLAYER_REGEN_ENABLED and fr._scripts.OnEvent then fr._scripts.OnEvent(fr, "PLAYER_REGEN_ENABLED") end end
  ok(Visible(), "after combat: button back on Map & Quest Log")
  mm.IsProtected = nil
end


print("== 13. (1.2.133) three filter rows")
do
  local r = root
  local function Click(list, i) list[i]:GetScript("OnClick")() end
  local function LitCount(list, isLit)
    local n = 0 for _, c in ipairs(list) do if isLit(c) then n = n + 1 end end return n
  end
  local function lit(c) return c.text._tc and c.text._tc[1] == 1 and c.text._tc[2] == 0.95 end
  -- lit state read from the filter itself, plus exactly one lit look per row
  local function State() local f = r.filter return (f.mode or "mine") .. "/" .. (f.kind or "all") .. "/" .. (f.bracket or "all") end
  local function OneEach()
    return LitCount(r.chips1, lit) == 1 and LitCount(r.tchips, lit) == 1 and LitCount(r.bchips, lit) == 1
  end
  level = 60
  r.filter = { mode = "mine" } r.search:SetText("") V.Refresh()
  ok(#r.chips1 == 3 and #r.tchips == 5 and #r.bchips == 7, "Show 3, Type 5, Bracket 7 buttons", #r.chips1 .. "/" .. #r.tchips .. "/" .. #r.bchips)
  ok(r.chips1[3].text._text == "All farms" and r.tchips[1].text._text == "All types" and r.bchips[1].bkey == "all", "new All farms / All types buttons, Bracket starts with All")
  ok(State() == "mine/all/all" and OneEach(), "defaults: For my level, All types, All brackets; one lit per row", State())
  ok(r.showLabel._text == "Show:" and r.typeLabel._text == "Type:" and r.bracketLabel._text == "Bracket:", "row labels Show:, Type:, Bracket:")
  local base = #r.list
  Click(r.tchips, 2)
  ok(State() == "mine/open/all" and OneEach(), "Open World: Show and Bracket unchanged", State())
  local openOnly = true for _, f in ipairs(r.list) do if f.kind ~= "open" then openOnly = false end end
  ok(openOnly and #r.list < base, "Open World lists only open world farms", #r.list)
  ok(r.lhead._text:find("shown: for my level, Open World", 1, true) ~= nil, "heading: 'N shown: for my level, Open World'", r.lhead._text)
  Click(r.tchips, 2)
  ok(State() == "mine/all/all", "clicking the lit Type button returns Type to All types", State())
  Click(r.tchips, 3)
  Click(r.chips1, 2)
  ok(State() == "profs/dungeon/all", "Show click keeps the Type choice", State())
  Click(r.bchips, 7)   -- 60
  ok(State() == "profs/dungeon/60", "bracket 60 keeps Show and Type", State())
  Click(r.bchips, 7)
  ok(State() == "profs/dungeon/all", "clicking the lit Bracket returns Bracket to All", State())
  Click(r.chips1, 1)
  ok(State() == "mine/dungeon/all", "For my level keeps Type", State())
  Click(r.tchips, 1)
  -- bracket without the player's level while For my level is lit
  Click(r.bchips, 2)   -- 10-20
  ok(State() == "all/all/10-20" and OneEach(), "bracket 10-20 while For my level: Show goes to All farms", State())
  ok(#r.list > 0, "bracket 10-20 list is not needlessly empty", #r.list)
  Click(r.chips1, 1)
  ok(State() == "mine/all/all", "For my level while bracket 10-20 is chosen: Bracket back to All", State())
  Click(r.bchips, 7)
  ok(State() == "mine/all/60", "bracket 60 (contains level 60) keeps For my level", State())
  Click(r.chips1, 3)
  ok(State() == "all/all/60", "All farms keeps bracket 60", State())
  Click(r.bchips, 1)
  Click(r.chips1, 1)
  ok(State() == "mine/all/all", "back to defaults", State())
  -- combined: matches my professions + weekly
  Click(r.chips1, 2) Click(r.tchips, 5)
  local okc = true for _, f in ipairs(r.list) do if f.kind ~= "weekly" then okc = false end end
  ok(okc, "Matches my professions + Weekly: every farm is weekly", #r.list)
  -- faction kept
  local fac = true for _, f in ipairs(C.List({ mode = "all" }, C.Player())) do if f.faction and f.faction ~= "Alliance" then fac = false end end
  ok(fac, "faction filtering kept for All farms")
  r.filter = { mode = "mine" } V.Refresh()
end

print("== 14. (1.2.133) resize only: detail elements, drop rows, character bar, all farms")
do
  local r = root
  local FM = debug.getmetatable(UIParent)
  local function Full(self)
    local t = tostring(self._text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "  ")
    local size = (self._font and self._font[2]) or self._size or 12
    return #t * size * 0.62
  end
  -- geometry from section 10's approach
  local function Rect(f, depth)
    depth = (depth or 0) + 1
    if depth > 40 then return 0, 0, 0, 0 end
    local par = f._parent
    local pl, pt, pw, ph = 0, 0, 0, 0
    if par then pl, pt, pw, ph = Rect(par, depth) end
    local pts = f._points or {}
    if pts[1] and pts[1][1] == "ALL" then
      local rel = pts[1][2]
      if type(rel) == "table" then return Rect(rel, depth) end
      return pl, pt, pw, ph
    end
    if #pts == 0 then
      if f._kind == "FontString" then return pl, pt, rawget(f, "_w") or Full(f), rawget(f, "_h") or 14 end
      return pl, pt, rawget(f, "_w") or pw, rawget(f, "_h") or ph
    end
    local Lf, Rt, Tp, Bt, cx, cy
    for _, q in ipairs(pts) do
      local p, rel, rp, x, y = q[1], q[2], q[3], q[4], q[5]
      local rl, rt, rw, rh = pl, pt, pw, ph
      if type(rel) == "table" then rl, rt, rw, rh = Rect(rel, depth)
      elseif type(rel) == "number" then x, y = rel, rp; rel, rp = nil, p
      elseif rel == nil then rp = p end
      x, y = x or 0, y or 0
      rp = rp or p
      local ax = rl + ((rp:find("RIGHT") and rw) or ((rp == "TOP" or rp == "BOTTOM" or rp == "CENTER") and rw / 2) or 0)
      local ay = rt + ((rp:find("BOTTOM") and rh) or ((rp == "LEFT" or rp == "RIGHT" or rp == "CENTER") and rh / 2) or 0)
      ax, ay = ax + x, ay - y
      if p:find("LEFT") then Lf = ax elseif p:find("RIGHT") then Rt = ax else cx = ax end
      if p:find("TOP") then Tp = ay elseif p:find("BOTTOM") then Bt = ay else cy = ay end
    end
    local w, h = rawget(f, "_w"), rawget(f, "_h")
    if f._kind == "FontString" and not w then w = (Lf and Rt) and (Rt - Lf) or Full(f) end
    if f._kind == "FontString" and not h then h = ((f._font and f._font[2]) or f._size or 12) * 1.25 end
    if not w then w = (Lf and Rt) and (Rt - Lf) or 0 end
    if not h then h = (Tp and Bt) and (Bt - Tp) or 0 end
    local l = Lf or (Rt and Rt - w) or (cx and cx - w / 2) or pl
    local t = Tp or (Bt and Bt - h) or (cy and cy - h / 2) or pt
    return l, t, w, h
  end
  local function Box(f) local l, t, w, h = Rect(f) return { l = l, t = t, r = l + w, b = t + h, w = w, h = h } end
  local function Over(a, b) return a.l < b.r - 0.5 and b.l < a.r - 0.5 and a.t < b.b - 0.5 and b.t < a.b - 0.5 end
  local function Size(SW, SH) WorldMapFrame:SetSize(SW, SH) r._w, r._h = SW - 2, SH - 2 end
  local function Resize(SW, SH) Size(SW, SH) V.Layout() end   -- resize only: no refresh

  local farms = {}
  for _, f in ipairs(ns.GoldFarms.FARMS) do farms[#farms + 1] = f.key end
  local seqs = {
    { { 1260, 692 }, { 1667, 1035 }, { 900, 600 }, { 2560, 1200 }, { 1260, 692 }, { 700, 450 }, { 1678, 820 } },
    { { 2560, 1200 }, { 1000, 700 }, { 1667, 1035 }, { 480, 320 }, { 1500, 800 } },
  }
  local problems = {}
  local function P(s) if #problems < 400 then problems[#problems + 1] = s end end
  local checks = 0
  for _, seq in ipairs(seqs) do
    for _, key in ipairs(farms) do
      Size(seq[1][1], seq[1][2])
      r.filter = { mode = "all" } r.shownKey = key r.userPicked = true V.Refresh()
      if r.selected and r.selected.key == key then
        for i = 2, #seq do
          Resize(seq[i][1], seq[i][2])
          local tag = key .. " " .. seq[i - 1][1] .. "->" .. seq[i][1] .. "x" .. seq[i][2]
          checks = checks + 1
          local D = Box(r.detail)
          local els = {}
          local function add(name, f) if f and f:IsShown() then els[#els + 1] = { name, Box(f) } end end
          add("icon", r.dIcon) add("title", r.dTitle) add("place", r.dPlace)
          add("tier", r.tierBadge) add("sale", r.saleBadge) add("gph", r.gphBadge)
          add("facts", r.facts) add("dropsTitle", r.dropsTitle)
          for k = 1, r.dropCount or 0 do add("drop" .. k, r.drops[k]) end
          add("stratTitle", r.stratTitle) add("strat", r.strat)
          add("altTitle", r.altTitle) add("alt", r.alt)
          for k, t in ipairs(r.tips) do add("tip" .. k, t) end
          for a = 1, #els do
            local b = els[a][2]
            if b.l < D.l - 1 or b.r > D.r + 1 then P(tag .. " " .. els[a][1] .. " outside detail") end
            for c = a + 1, #els do
              if Over(b, els[c][2]) then P(tag .. " " .. els[a][1] .. " overlaps " .. els[c][1]) end
            end
          end
          -- tips: same height
          local h1 = Box(r.tips[1]).h
          for k = 2, 3 do if math.abs(Box(r.tips[k]).h - h1) > 0.5 then P(tag .. " tip heights differ") end end
          -- drop rows: measured text widths, name and source end before the price
          for k = 1, r.dropCount or 0 do
            local row = r.drops[k]
            local rb = Box(row)
            local price = row.price
            local pw = (price._text or "") ~= "" and Full(price) or 0
            local pb = Box(price)
            for _, fs in ipairs({ row.name, row.note }) do
              local fb = Box(fs)
              if (fs._text or "") ~= "" then
                if not row.priceBelow and pw > 0 and fb.r > pb.l - 2 then P(tag .. " drop" .. k .. " text runs into the price") end
                if row.priceBelow and fb.b > pb.t + 0.5 then P(tag .. " drop" .. k .. " text runs into the price line") end
                if fb.r > rb.r - 2 then P(tag .. " drop" .. k .. " text past the row edge") end
                -- wrapped text fits the row height: lines needed vs room
                local lines = math.max(1, math.ceil(Full(fs) / math.max(1, fb.w) - 0.02))
                local size = (fs._font and fs._font[2]) or fs._size or 12
                if fs == row.note and fb.t + lines * size * 1.25 > rb.b + 1 and not row.priceBelow then P(tag .. " drop" .. k .. " source cut off") end
              end
            end
          end
          -- other detail text inside its box: subtitle, badges, facts values, alternative
          for _, fs in ipairs({ r.dTitle, r.dPlace }) do
            local b = Box(fs)
            if b.r > D.r - 4 then P(tag .. " header text past the panel") end
          end
          for _, bd in ipairs({ r.tierBadge, r.saleBadge, r.gphBadge }) do
            if bd:IsShown() and Full(bd.text) > Box(bd).w + 0.5 then P(tag .. " badge text wider than badge") end
          end
          local fb = Box(r.facts)
          for _, fr in ipairs(r.factRows) do
            local vb, kb = Box(fr.v), Box(fr.k)
            if vb.r > fb.r - 4 or vb.l < fb.l then P(tag .. " facts value past the facts box") end
            if Full(fr.v) <= vb.w + 0.5 and kb.r > vb.l + 0.5 then P(tag .. " facts key runs into value: " .. tostring(fr.k._text)) end
          end
          if r.alt:IsShown() then
            local ab = Box(r.alt)
            if Box(r.alt.text).r > ab.r + 0.5 then P(tag .. " alternative text past its box") end
          end
        end
      end
    end
  end
  ok(#problems == 0, "resize-only sequences, all " .. #farms .. " farms (" .. checks .. " layouts): no overlaps, inside the panel, drop text clear of prices", table.concat(problems, " | "))

  -- character bar labels
  local barProblems = {}
  for _, SW in ipairs({ 2560, 1667, 1500, 1260, 1100, 1000, 900, 800, 700, 600, 480 }) do
    Resize(SW, 700)
    local bar = Box(r.bar)
    local me = Box(r.me)
    local meEnd = me.l + Full(r.me)
    local shown = {}
    if r.auto:IsShown() then shown[#shown + 1] = { "auto", Box(r.auto) } end
    if r.farmDate:IsShown() then shown[#shown + 1] = { "date", Box(r.farmDate) } end
    for _, s in ipairs(shown) do
      if s[2].l < meEnd - 0.5 then barProblems[#barProblems + 1] = SW .. " " .. s[1] .. " overlaps professions" end
      if s[2].r > bar.r + 0.5 then barProblems[#barProblems + 1] = SW .. " " .. s[1] .. " past bar" end
    end
    if #shown == 2 and Over(shown[1][2], shown[2][2]) then barProblems[#barProblems + 1] = SW .. " labels overlap" end
    if r.auto:IsShown() and not r.farmDate:IsShown() then barProblems[#barProblems + 1] = SW .. " character info kept without the date" end
    local footerDate = (r.footer._text or ""):find("Last verified", 1, true) ~= nil
    if r.farmDate:IsShown() == footerDate then barProblems[#barProblems + 1] = SW .. " footer date rule" end
  end
  ok(#barProblems == 0, "character bar: top-right labels never overlap the professions text; date dropped last; footer date only when the top date is hidden", table.concat(barProblems, " | "))
  Resize(1260, 692)
  ok(r.auto._text == "Character info read from the game", "label reads 'Character info read from the game'", r.auto._text)
  ok(r.farmDate._text == "Farm list updated Dec 21", "farm list date built from LAST_VERIFIED: 'Farm list updated Dec 21'", r.farmDate._text)
  r.filter = { mode = "mine" } r.shownKey = nil r.userPicked = nil V.Refresh()
end


-- ===== (1.2.134) gold/hr estimates =====
do
  local E = G.EST
  ok(type(E) == "table", "1.2.134: estimate data G.EST present")
  local covered, kinds = 0, {}
  for _, f in ipairs(G.FARMS) do
    local e = E[f.key]
    if e then covered = covered + 1 kinds[e.kind] = (kinds[e.kind] or 0) + 1 end
    local tx = C.EstimateText(f.key)
    if not (tx.main and tx.main ~= "" and tx.short and tx.short ~= "") then ok(false, "estimate text for " .. f.key) end
    if e and (e.kind == "live" or e.kind == "fixed") and not tx.main:find("(est.)", 1, true) then ok(false, "(est.) on " .. f.key, tx.main) end
  end
  ok(#G.FARMS == 36 and covered == 36, "all 36 farms have estimate data", covered)
  ok(kinds.live == 19 and kinds.fixed == 3 and kinds.week == 1 and kinds.craft == 4 and kinds.none == 9, "19 live, 3 fixed/reported, 1 per week, 4 per craft, 9 without",
    ("live %s fixed %s week %s craft %s none %s"):format(tostring(kinds.live), tostring(kinds.fixed), tostring(kinds.week), tostring(kinds.craft), tostring(kinds.none)))
  local extra = 0
  for k in pairs(E) do local found = false for _, f in ipairs(G.FARMS) do if f.key == k then found = true end end if not found then extra = extra + 1 end end
  ok(extra == 0, "no estimate data for a farm that is not in the list (no new farms)", extra)
  for _, e in pairs(E) do if e.kind == "live" then ok(type(e.source) == "string", "live farm has a source") break end end
  -- tiers: only the four approved changes
  local want = { windshear = "medium", keltheril = "medium", condor = "medium", arathi_exiles = "medium",
    southsea = "medium", razormane = "medium", defias = "medium", ravenclaw = "medium", mosshide = "medium", mossspider = "medium",
    foulweald = "medium", riverglades = "medium", desolace = "medium", arathi_silk = "medium", nethergarde = "high", unseen = "high",
    tanaris_mageweave = "medium", darkiron = "medium", shatterspear = "medium", hyjal = "medium", twilight = "medium", wpl = "low",
    winterfall = "high", zf = "high", weekly = "varies", herbalism = "ah", mining = "ah", skinning = "ah", fishing_trunks = "medium",
    fishing_leveling = "low", fishing_azshara = "medium", cooking = "ah", cd_arcanite = "ah", cd_legionite = "ah", cd_mooncloth = "ah", cd_salt = "ah" }
  local badT
  for _, f in ipairs(G.FARMS) do if want[f.key] ~= f.tier then badT = f.key .. "=" .. tostring(f.tier) end end
  ok(badT == nil, "tiers: windshear, keltheril, condor Medium; arathi_exiles Medium (1.2.136); every other tier unchanged", badT)
  ok(E.arathi_exiles.reported.min == 14 and E.tanaris_mageweave.reported.min == 14 and E.tanaris_mageweave.reported.max == 17
    and E.winterfall.reported.min == 25 and E.winterfall.reported.max == 45, "reported figures: Arathi Exiles 14, Tanaris 14-17, Winterfall 25-45")
  ok(E.fishing_trunks.min == 12 and E.fishing_trunks.max == 25 and E.zf.min == 60 and E.zf.max == 70 and E.weekly.gold == 31, "fixed: trunks 12-25, Zul'Farrak 60-70, weekly 31")

  -- price choice
  local S = ns.Invest.Scan
  local keepL, keepC = S.Lowest, S.Cur
  local prices, houses, when = {}, {}, {}
  S.Lowest = function(house, id) local p = prices[house] return p and p[id] or nil end
  S.Cur = function(house, id) local p = prices[house] if p and p[id] then return { min = p[id], t = when[id] or 0 } end end
  prices = {}
  local v, from = C.ItemValue(14047)
  ok(v == 400 and from == "vendor", "no scan: vendor price (Runecloth 4s)", tostring(v) .. " " .. tostring(from))
  prices = { Alliance = { [14047] = 1000 } }
  v, from = C.ItemValue(14047)
  ok(math.abs(v - 950) < 0.01 and from == "ah", "AH 10s after 5% faction cut = 9.5s, higher than vendor 4s", v)
  prices = { Alliance = { [14047] = 410 } }
  v, from = C.ItemValue(14047)
  ok(v == 400 and from == "vendor", "AH 4.1s after cut is below vendor: vendor price used", v)
  prices = { Neutral = { [14047] = 1000 } }
  v, from = C.ItemValue(14047)
  ok(v == 400 and from == "vendor", "1.2.136: Investments shows Alliance, so a Neutral-only price is not used (vendor 4s)", tostring(v) .. " " .. tostring(from))
  I.S.marketHouse = "Neutral"
  v, from = C.ItemValue(14047)
  ok(math.abs(v - 850) < 0.01 and from == "ah", "Investments set to Neutral: Neutral house price after 15% cut = 8.5s", v)
  I.S.marketHouse = "Alliance"
  prices = { Alliance = { [14047] = 900 }, Neutral = { [14047] = 800 } }
  v = C.ItemValue(14047)
  ok(math.abs(v - 855) < 0.01, "1.2.136: the Investments house price (Alliance 9s x 0.95 cut), not the cheaper Neutral one", v)
  local _, _, _, missing = C.ItemValue(20742)
  ok(missing == true, "Winterfall Ritual Totem: no vendor and no scan price = missing")
  prices = {}

  -- live math, hand computed for mossspider? use winterfall vendor-only
  local r = C.Estimate("winterfall")
  local function expect(mob)
    local per = mob.coin
    for _, d in ipairs(mob.drops) do
      local vv = C.ItemValue(d[1], d[4])
      if vv then per = per + d[2] / 100 * d[3] * vv end
    end
    return mob.kph * per
  end
  local lo, hi = math.huge, -math.huge
  for _, m in ipairs(E.winterfall.mobs) do local x = expect(m) lo = math.min(lo, x) hi = math.max(hi, x) end
  ok(math.abs(r.min - lo) < 0.01 and math.abs(r.max - hi) < 0.01, "live: kills/hr x (coin + sum chance x stack x value), range across timed mobs", r.min .. " " .. r.max)
  ok(r.vendorOnly == true and r.missingCount == 2, "winterfall no scan: vendor prices only, 2 drops with no known price left out (Firewater, Ritual Totem)", tostring(r.missingCount))
  local tx = C.EstimateText("winterfall")
  ok(table.concat(tx.lines, " "):find("vendor prices only", 1, true) ~= nil, "winterfall no scan: says vendor prices only", table.concat(tx.lines, " ; "))
  ok(table.concat(tx.lines, " "):find("Reported 25-45", 1, true) ~= nil, "winterfall: reported 25-45 underneath")
  local before = r.min
  prices = { Alliance = { [12820] = 20000, [14047] = 600 } }
  when = { [12820] = time() - 7200, [14047] = time() - 600 }
  r = C.Estimate("winterfall")
  ok(r.min > before and r.usedAH == true and r.vendorOnly == false, "scan prices raise the Winterfall estimate", before .. " -> " .. r.min)
  tx = C.EstimateText("winterfall")
  ok(table.concat(tx.lines, " "):find("scan prices from", 1, true) ~= nil, "scan price age shown", table.concat(tx.lines, " ; "))

  -- sub 1 gold shows silver, never 0
  ok(C.EstAmount(4567) == "46 silver", "under 1 gold shown in silver", C.EstAmount(4567))
  ok(C.EstAmount(30) == "30 copper", "under 1 silver shown in copper, not 0", C.EstAmount(30))
  ok(C.EstAmount(12345) == "1 gold", "1 gold and up in whole gold", C.EstAmount(12345))
  prices = {}
  tx = C.EstimateText("southsea")
  ok(tx.main:find("silver", 1, true) and not tx.main:find("~0 ", 1, true), "low farm shows silver, not 0", tx.main)

  -- per craft
  tx = C.EstimateText("cd_mooncloth")
  ok(tx.main == "Per craft: needs scan prices", "mooncloth without scan prices: says scan prices needed", tx.main)
  prices = { Alliance = { [14256] = 5000, [14342] = 30000 } }
  r = C.Estimate("cd_mooncloth")
  ok(r.profit and math.abs(r.profit - (30000 * 0.95 - 2 * 5000)) < 0.01, "mooncloth profit per craft = sale after 5% cut - 2 x Felcloth", r.profit)
  tx = C.EstimateText("cd_mooncloth")
  ok(tx.main:find("per craft", 1, true) and not tx.main:find("/hr", 1, true), "craft labelled per craft, not per hour", tx.main)
  prices = { Alliance = { [14256] = 5000 } }
  r = C.Estimate("cd_mooncloth")
  ok(r.profit and math.abs(r.profit - (4000 - 10000)) < 0.01, "crafted item without scan price: vendor price for the sale", r.profit)
  tx = C.EstimateText("cd_mooncloth")
  ok(tx.main:sub(1, 1) == "-" and tx.short:sub(1, 2) == "-6", "loss per craft shown with one minus sign", tx.main .. " | " .. tx.short)
  prices = { Alliance = { [8150] = 300, [15409] = 20000 } }
  r = C.Estimate("cd_salt")
  ok(r.profit and math.abs(r.profit - (19000 - 300)) < 0.01, "salt shaker: 1 Deeprock Salt per Refined Deeprock Salt", r.profit)
  prices = { Alliance = { [12359] = 1000, [12363] = 150000, [12360] = 200000 } }
  r = C.Estimate("cd_arcanite")
  ok(r.profit and math.abs(r.profit - (190000 - 151000)) < 0.01, "arcanite: 1 Thorium Bar + 1 Arcane Crystal", r.profit)
  prices = { Alliance = { [251291] = 1000, [248819] = 50000, [251290] = 90000 } }
  r = C.Estimate("cd_legionite")
  ok(r.profit and math.abs(r.profit - (85500 - 51000)) < 0.01, "legionite: 1 Heavy Thorium Bar + 1 Fel Crystal", r.profit)

  -- fixed, weekly, none
  ok(C.EstimateText("zf").main == "~60-70 gold/hr (est.)", "Zul'Farrak stays ~60-70 gold/hr (est.)", C.EstimateText("zf").main)
  ok(C.EstimateText("weekly").main == "~31 gold per week (est.)", "weekly: ~31 gold per week", C.EstimateText("weekly").main)
  tx = C.EstimateText("herbalism")
  ok(tx.main == "No reliable estimate yet" and tx.lines[1]:find("Missing:", 1, true), "no estimate: says so and what is missing", tx.main)
  ok(C.EstimateText("fishing_azshara").main == "~20-25 gold/hr (est.)", "Azshara pools: reported ~20-25 gold/hr", C.EstimateText("fishing_azshara").main)

  -- view: badge, note and list rows; refresh after a scan
  if root then
    prices = { Alliance = { [12820] = 20000 } }
    root.filter = { mode = "all" } root.shownKey = "winterfall" root.userPicked = true V.Refresh()
    ok(root.gphBadge:IsShown() and root.gphBadge.text._text:find("(est.)", 1, true), "Winterfall detail shows an estimate badge", root.gphBadge.text._text)
    ok(root.estNote:IsShown() and root.estNote:GetText():find("Reported 25-45", 1, true), "Winterfall detail: reported figure in small text under the badge", root.estNote:GetText())
    local shownBefore = root.gphBadge.text._text
    prices = { Alliance = { [12820] = 60000 } }
    local I = ns.Invest
    I.Changed()
    ok(root.gphBadge.text._text ~= shownBefore, "estimate refreshes when a scan finishes (Investments change)", shownBefore .. " -> " .. root.gphBadge.text._text)
    local rowOk, rowBad = 0, nil
    for i, farm in ipairs(root.list) do
      local row = root.rows[i]
      if row and row.est and row.est:GetText() and row.est:GetText() ~= "" then rowOk = rowOk + 1 else rowBad = farm.key end
    end
    ok(rowBad == nil and rowOk == #root.list, "every list row shows a compact estimate beside the rating", rowBad)
    root.shownKey = "nethergarde" V.Refresh()
    ok(root.gphBadge.text._text == "No reliable estimate yet", "Nethergarde detail: No reliable estimate yet", root.gphBadge.text._text)
  end
  S.Lowest, S.Cur = keepL, keepC
end


print("== 15. (1.2.136) Gold Farm search lists every match with all three rows on All, even after scrolling")
do
  local _, F = debug.getupvalue(getmetatable(UIParent).__index, 1)
  F.GetVerticalScroll = function(self) return self._vscroll or 0 end
  F.SetVerticalScroll = function(self, v) self._vscroll = v end
  local r = V.root
  local function click(c) c:GetScript("OnClick")(c) end
  local function shown()
    local out = {}
    for _, row in ipairs(r.rows) do if row:IsShown() then out[#out + 1] = row.key end end
    return out
  end
  local function visible()
    local off = r.scroll:GetVerticalScroll() or 0
    local vh = r.scroll:GetHeight() or 0
    local out = {}
    for i, row in ipairs(r.rows) do
      if row:IsShown() then
        local top = (i - 1) * 46
        if top + 46 > off and top < off + vh then out[#out + 1] = row.key end
      end
    end
    return out
  end
  local function same(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
  end
  local function keys(list) local o = {} for _, f in ipairs(list) do o[#o + 1] = f.key end return o end
  -- every farm whose name, zone, place, mobs or drops contain the text, ignoring the filters (the expected matches)
  local function expect(text)
    local save = r.filter
    r.filter = { mode = "all", search = text }
    local l = keys(C.List(r.filter, C.Player(), r.sort))
    r.filter = save
    return l
  end
  local function allRows()
    for _, c in ipairs(r.chips1) do if c.def.key == "all" then click(c) end end
    for _, c in ipairs(r.tchips) do if c.def.key == "all" then click(c) end end
    for _, c in ipairs(r.bchips) do if c.bkey == "all" then click(c) end end
  end
  local function scrollDown() r.scroll._vscroll = 0 for _ = 1, 8 do r.scroll._vscroll = r.scroll._vscroll + 46 end end
  local function state() return ("mode=%s kind=%s bracket=%s search=%s scroll=%s"):format(tostring(r.filter.mode), tostring(r.filter.kind), tostring(r.filter.bracket), tostring(r.filter.search), tostring(r.scroll._vscroll)) end
  r:Show()
  r.search:SetText("")
  allRows()
  local arathi = expect("arathi")
  ok(#arathi == 2, "search 'arathi' matches the two Arathi farms in the data", table.concat(arathi, ","))
  local seqs = {}
  for _, c in ipairs(r.chips1) do seqs[#seqs + 1] = { "Show " .. c.def.key, c } end
  for _, c in ipairs(r.tchips) do seqs[#seqs + 1] = { "Type " .. c.def.key, c } end
  for _, c in ipairs(r.bchips) do seqs[#seqs + 1] = { "Bracket " .. c.bkey, c } end
  for _, text in ipairs({ "arathi", "Arathi", "ARATHI" }) do
    for _, sq in ipairs(seqs) do
      r.search:SetText("")
      allRows()
      scrollDown()
      click(sq[2])
      allRows()
      r.search:SetText(text)
      local vis = visible()
      ok(same(shown(), arathi) and same(vis, arathi) and r.filter.mode == "all" and not r.filter.kind and not r.filter.bracket,
        ("%s -> back to All, scrolled down, search %q: both Arathi farms listed and visible"):format(sq[1], text),
        "shown " .. table.concat(shown(), ",") .. " visible " .. table.concat(vis, ",") .. " " .. state())
    end
  end
  -- search first, then every filter and back to All
  for _, sq in ipairs(seqs) do
    r.search:SetText("")
    allRows()
    scrollDown()
    r.search:SetText("arathi")
    click(sq[2])
    allRows()
    ok(same(visible(), arathi), "search 'arathi' first, " .. sq[1] .. " then back to All: both Arathi farms visible", table.concat(visible(), ",") .. " " .. state())
  end
  -- clear and retype
  r.search:SetText("")
  allRows()
  scrollDown()
  r.search:SetText("arathi")
  r.search:SetText("")
  scrollDown()
  r.search:SetText("ara")
  r.search:SetText("arathi")
  ok(same(visible(), arathi), "clear and retype 'arathi' after scrolling: both Arathi farms visible", table.concat(visible(), ",") .. " " .. state())
  -- tab close and reopen
  scrollDown()
  r:Hide()
  r:Show()
  ok(same(visible(), arathi), "tab closed and reopened with 'arathi' still typed: both Arathi farms visible", table.concat(visible(), ",") .. " " .. state())
  -- every matching farm for other searches too, with all rows on All
  for _, text in ipairs({ "runecloth", "fishing", "dungeon", "winterfall" }) do
    r.search:SetText("")
    allRows()
    scrollDown()
    r.search:SetText(text)
    local e = expect(text)
    ok(#e > 0 and same(shown(), e), "all rows on All, search " .. text .. ": every matching farm listed", table.concat(shown(), ",") .. " vs " .. table.concat(e, ","))
    local vis = visible()
    ok(#vis > 0 and vis[1] == e[1], "search " .. text .. " after scrolling: the first match is in view", table.concat(vis, ","))
  end
  -- a refresh that doesn't change the search or filters keeps the scroll position
  r.search:SetText("")
  allRows()
  scrollDown()
  V.Refresh()
  ok((r.scroll:GetVerticalScroll() or 0) == 368, "a plain refresh keeps the list scroll position", r.scroll._vscroll)
  r.scroll._vscroll = 0
  r.search:SetText("")
end

print("== 16. (1.2.136) Auction House prices you look up yourself")
do
  local S = I.Scan
  UnitFactionGroup = function() return "Alliance" end
  W.Fire("AUCTION_HOUSE_SHOW")
  local house = S.House()
  ok(house == "Alliance" and I.ahOpen, "at the Alliance Auction House", house)
  local m = S.Market(house, true)
  local old = math.floor(os.time() / 60) - m.base - 120
  local scansBefore = #m.scans
  m.cur[14047] = S.CurLine(536, 400, 30, old)
  ok(C.AHPrice(14047) == 536, "Runecloth stored from a scan 2 hours ago: 5s 36c", C.AHPrice(14047))
  local CA = C_AuctionHouse
  CA.GetBrowseResults = function() return { { itemKey = { itemID = 14047, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }, totalQuantity = 380, minPrice = 524 } } end
  CA.HasFullBrowseResults = function() return true end
  W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  ok(C.AHPrice(14047) == 524, "searching Runecloth in the browse list (5s 24c) updates the Gold Farm AH price", C.AHPrice(14047))
  local c = S.Cur(house, 14047)
  ok(c and c.quick and math.abs(ns.Util.Time() - c.t) < 120, "the looked-up price is saved as a quick price with the current time", c and c.t)
  ok(#m.scans == scansBefore, "looking an item up adds no scan", #m.scans)
  -- commodity listings
  m.cur[14047] = S.CurLine(536, 400, 30, old)
  CA.GetNumCommoditySearchResults = function(id) return id == 14047 and 3 or 0 end
  CA.HasFullCommoditySearchResults = function() return true end
  CA.GetCommoditySearchResultInfo = function(id, i) return ({ { itemID = 14047, quantity = 20, unitPrice = 530 }, { itemID = 14047, quantity = 5, unitPrice = 524 }, { itemID = 14047, quantity = 1, unitPrice = 560 } })[i] end
  W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
  ok(C.AHPrice(14047) == 524, "opening Runecloth's commodity listings: lowest unit price 5s 24c saved", C.AHPrice(14047))
  -- item listings: buyout is for the stack
  m.cur[14047] = S.CurLine(536, 400, 30, old)
  local key = { itemID = 14047, itemLevel = 0, itemSuffix = 0, battlePetSpeciesID = 0 }
  CA.GetNumItemSearchResults = function() return 3 end
  CA.HasFullItemSearchResults = function() return true end
  CA.GetItemSearchResultInfo = function(_, i) return ({ { quantity = 20, buyoutAmount = 10480 }, { quantity = 5, buyoutAmount = 2700 }, { quantity = 1, buyoutAmount = 0 } })[i] end
  W.Fire("ITEM_SEARCH_RESULTS_UPDATED", key)
  ok(C.AHPrice(14047) == 524, "opening item auctions: lowest per-unit buyout (20 for 1g 4s 80c = 5s 24c) saved, bid-only skipped", C.AHPrice(14047))
  -- incomplete results never raise the price
  m.cur[14047] = S.CurLine(500, 400, 30, old)
  CA.HasFullCommoditySearchResults = function() return false end
  W.Fire("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
  ok(C.AHPrice(14047) == 500, "incomplete listings that only show higher prices leave the stored price", C.AHPrice(14047))
  CA.HasFullCommoditySearchResults = function() return true end
  -- a scan's own browse results are left to the scan
  m.cur[14047] = S.CurLine(536, 400, 30, old)
  S.run = {}
  W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  S.run = nil
  ok(C.AHPrice(14047) == 536, "browse results while a scan runs are not taken as a lookup", C.AHPrice(14047))
  -- away from the Auction House nothing is saved
  I.ahOpen = false
  W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  ok(C.AHPrice(14047) == 536, "browse results while the Auction House is closed change nothing", C.AHPrice(14047))
  I.ahOpen = true
  -- an item not in the results is untouched
  m.cur[2592] = S.CurLine(300, 10, 2, old)
  W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  ok(S.Cur(house, 2592).min == 300, "an item not in the looked-up results keeps its price", S.Cur(house, 2592).min)
  -- the Gold Farm drop row and the estimate see the new price
  local r = V.root
  r.filter = { mode = "all" } r.shownKey = "winterfall" r.userPicked = true
  m.cur[14047] = S.CurLine(536, 400, 30, old)
  V.Refresh()
  local function dropText()
    local t = {}
    for _, row in ipairs(r.drops or {}) do if row:IsShown() and row.id == 14047 then t[#t + 1] = row.price:GetText() end end
    return table.concat(t, " | ")
  end
  local before = dropText()
  CA.GetBrowseResults = function() return { { itemKey = { itemID = 14047 }, totalQuantity = 380, minPrice = 524 } } end
  W.Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  local after = dropText()
  ok(before:find(C.MoneyCoins(536), 1, true) ~= nil, "Winterfall drop row shows Runecloth AH 5s 36c before the lookup", before)
  ok(after:find(C.MoneyCoins(524), 1, true) ~= nil, "Winterfall drop row shows Runecloth AH 5s 24c right after the lookup", after)
end


print("== 17. (1.2.136) Gold Farm prices are the Investments house's stored prices; quick scans include Gold Farm items")
do
  local S = I.Scan
  local C = ns.GoldFarm
  local ids = C.ItemIDs()
  local has = {} for _, id in ipairs(ids) do has[id] = true end
  ok(#ids >= 100 and has[14047] and has[12360] and has[12359] and has[12363] and has[15846], "Gold Farm item list: G.ITEMS, drops, craft outputs, materials and tools", #ids)

  local keepHouse = I.S.marketHouse
  for hi, h in ipairs({ "Alliance", "Horde", "Neutral" }) do
    local m = S.Market(h, true)
    local tm = math.floor(os.time() / 60) - m.base - 30
    for k, id in ipairs(ids) do m.cur[id] = S.CurLine(1000 * hi + k, 5, 2, tm) end
  end
  for _, h in ipairs({ "Alliance", "Horde", "Neutral" }) do
    I.S.marketHouse = h
    local bad, n = nil, 0
    for _, id in ipairs(ids) do
      local ah, house = C.AHPrice(id)
      local low = S.Lowest(h, id)
      n = n + 1
      if ah ~= low or house ~= h then bad = bad or (id .. ": gold farm " .. tostring(ah) .. "@" .. tostring(house) .. " vs " .. tostring(low) .. "@" .. h) end
    end
    ok(bad == nil and C.AHHouse() == h, "Investments house " .. h .. ": every Gold Farm item's AH price is S.Lowest for that house (" .. n .. " items)", bad)
  end
  I.S.marketHouse = "Neutral"
  local ahN, hN = C.AHPrice(12360)
  ok(hN == "Neutral" and ahN == S.Lowest("Neutral", 12360), "craft output priced at the Investments house (Neutral)", tostring(ahN) .. "@" .. tostring(hN))
  I.S.marketHouse = "Alliance"

  local savedBags, savedBank, savedShown = I.char.bags, I.char.bank, S.shown
  I.char.bags, I.char.bank, S.shown = {}, {}, {}
  local savedList = I.ActiveList
  I.ActiveList = function() return { items = {} } end
  local savedWatch = I.Watch and I.Watch.InterestIDs
  if I.Watch then I.Watch.InterestIDs = function() return {} end end
  local interest = S.Interest("Alliance")
  local inI = {} for _, id in ipairs(interest) do inI[id] = true end
  local missing = nil
  for _, id in ipairs(ids) do if not inI[id] then missing = missing or id end end
  ok(inI[14047] and missing == nil, "quick scan list includes Runecloth and every Gold Farm item with no bags, bank or lists", missing or #interest)

  local bags = {}
  for id = 900000, 900000 + S.MAX_INTEREST + 20 do bags[id] = 1 end
  I.char.bags = bags
  interest = S.Interest("Alliance")
  local own, farm = 0, 0
  for _, id in ipairs(interest) do if id >= 900000 then own = own + 1 else farm = farm + 1 end end
  ok(#interest == S.MAX_INTEREST and own == S.MAX_INTEREST and farm == 0, "at the cap his own items fill the quick scan; Gold Farm items never push them out", own .. "/" .. farm)
  bags = {}
  for id = 900000, 900000 + 9 do bags[id] = 1 end
  I.char.bags = bags
  interest = S.Interest("Alliance")
  own = 0 for _, id in ipairs(interest) do if id >= 900000 then own = own + 1 end end
  ok(own == 10 and #interest > 10, "below the cap: his 10 items plus the Gold Farm items", own .. "/" .. #interest)
  I.char.bags, I.char.bank, S.shown = savedBags, savedBank, savedShown
  I.ActiveList = savedList
  if I.Watch then I.Watch.InterestIDs = savedWatch end
  I.S.marketHouse = keepHouse

  local r = V.root
  local n = 0
  local keepRefresh = V.Refresh
  V.Refresh = function(...) n = n + 1 return keepRefresh(...) end
  I.Changed()
  ok(n >= 1, "an Investments change (finished full or quick scan) redraws Gold Farm", n)
  V.Refresh = keepRefresh
  local fh = io.open((arg[1] or (here .. "../../Valhalla/")) .. "Investments/Market.lua") local src = fh:read("*a") fh:close()
  ok(src:find("M.house = h, nil page:Refresh() if I.Changed then I.Changed() end", 1, true) ~= nil, "changing the house in Investments notifies Gold Farm")
end

print("== (1.2.140) target drop prices with coin icons")
do
  local gold = "|TInterface\\MoneyFrame\\UI-GoldIcon:11:11:1:0|t"
  local silver = "|TInterface\\MoneyFrame\\UI-SilverIcon:11:11:1:0|t"
  local copper = "|TInterface\\MoneyFrame\\UI-CopperIcon:11:11:1:0|t"
  local function expected(g, s, c)
    local out = {}
    if g then out[#out + 1] = "|cffffd700" .. g .. gold .. "|r" end
    if s then out[#out + 1] = "|cffc7c7cf" .. s .. silver .. "|r" end
    if c then out[#out + 1] = "|cffeda55f" .. c .. copper .. "|r" end
    return table.concat(out, " ")
  end
  ok(C.MoneyCoins(12345) == expected(1, 23, 45), "coin icons: 1 gold 23 silver 45 copper", C.MoneyCoins(12345))
  ok(C.MoneyCoins(10005) == expected(1, nil, 5), "coin icons: zero silver left out", C.MoneyCoins(10005))
  ok(C.MoneyCoins(450.2) == expected(nil, 4, 50), "coin icons: rounded to whole copper", C.MoneyCoins(450.2))
  ok(C.MoneyCoins(0) == expected(nil, nil, 0), "coin icons: zero is 0 copper", C.MoneyCoins(0))
  ok(C.MoneyCoins(nil) == "-", "coin icons: no value stays a dash")

  local r = V.root
  local keepV, keepA = C.VendorPrice, C.AHPrice
  local f = keys.winterfall
  ok(f ~= nil and f.drops and #f.drops > 0, "(Winterfall farm with target drops)")
  local estBefore = V.EstimateText("zf")
  C.VendorPrice = function() return 12345 end
  C.AHPrice = function() return 20500 end
  V.RefreshDetail(f, C.Player())
  local row = r.drops[1]
  local want = "|cffb39e73" .. "Vendor|r " .. expected(1, 23, 45) .. "   |cffb39e73AH|r " .. expected(2, 5, nil)
  ok(row.price:GetText() == want, "target drop: vendor and Auction House prices use coin icons", row.price:GetText())
  C.VendorPrice = function() return nil end
  V.RefreshDetail(f, C.Player())
  ok(row.price:GetText() == "|cffb39e73AH|r " .. expected(2, 5, nil), "target drop: only the Auction House price when there is no vendor price", row.price:GetText())
  C.AHPrice = function() return nil end
  C.VendorPrice = function() return 33 end
  V.RefreshDetail(f, C.Player())
  ok(row.price:GetText() == "|cffb39e73Vendor|r " .. expected(nil, nil, 33), "target drop: only the vendor price when there is no Auction House price", row.price:GetText())
  C.VendorPrice = function() return nil end
  V.RefreshDetail(f, C.Player())
  ok(row.price:GetText() == "", "target drop: no price shown when neither price is known", row.price:GetText())
  C.VendorPrice, C.AHPrice = keepV, keepA
  local estAfter = V.EstimateText("zf")
  ok(estBefore and estAfter and estBefore.main == estAfter.main and not tostring(estAfter.main):find("|T", 1, true),
     "gold/hr estimate text unchanged", estAfter and estAfter.main)
  V.Refresh()
end

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
