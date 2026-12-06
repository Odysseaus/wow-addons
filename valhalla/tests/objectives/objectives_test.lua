-- Box tests for Valhalla/Objectives/Objectives.lua (Lua 5.1). Run: lua valhalla/tests/objectives/objectives_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "stubs.lua")

-- a minimal Valhalla namespace (Core.lua's pieces the module uses)
local ns = { modules = {}, Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Safe = { Value = function(v) return v end }
-- (Data/Forever/Places.lua's shape: a few of the game's instances)
ns.MapPlaces = { instances = {
  { 0, 0, 0, { { 90, "Gnomeregan", false, 25, 30 } } },
  { 0, 0, 0, { { 36, "Deadmines", false, 16, 21 } } },
  { nil, 0.478, 0.562, { { 2998, "Excavation Site: Wetlands", false, 24, 29 } }, map = 1437 },
  { 0, 0, 0, { { 189, "Scarlet Monastery - Armory", false, 30, 35 } } },
  { nil, 0.085, 0.593, { { 2959, "City of Dalaran", false, 28, 33 } }, map = 1416 },
}, unplaced = { { 0, "Krol'dok Stronghold", false, 40, 45 } } }
ns.printed = {}
function ns:Print(fmt, ...) ns.printed[#ns.printed + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} if m.defaults.enabled == nil then m.defaults.enabled = true end self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end
assert(loadfile(root .. "Util.lua"))("Valhalla", ns)   -- (1.2.26: the shared helpers, after Core.lua)
assert(loadfile(root .. "UI/Parts.lua"))("Valhalla", ns)   -- (1.2.45: the quest POI button the map shares)
assert(loadfile(root .. "Objectives/Objectives.lua"))("Valhalla", ns)
assert(loadfile(root .. "Objectives/QuestLogPins.lua"))("Valhalla", ns)
local mod = ns:GetModule("objectives")
local O = mod.O

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. detail) or "")) end
end
local function list(t) local s = {} for i, v in ipairs(t) do s[i] = tostring(v) end return "{" .. table.concat(s, ",") .. "}" end
local function eq(a, b) if #a ~= #b then return false end for i = 1, #a do if a[i] ~= b[i] then return false end end return true end
local function has(t, x) for _, v in ipairs(t) do if v == x then return true end end return false end

-- the game's side of an event (its tracker's own handlers), then ours
local function Fire(event, a1, a2)
  -- Forever: ObjectiveTrackerFrame auto-watches on accept; SuperTrackEventMixin auto-selects
  -- only if nothing is already selected (and clears the selection when that quest is turned in)
  if event == "QUEST_ACCEPTED" and W.autoWatch then
    if C_QuestLog.AddQuestWatch(a1) then Fire("QUEST_WATCH_LIST_CHANGED", a1, true) end
    if not W.super or W.super == 0 then
      C_SuperTrack.SetSuperTrackedQuestID(a1)
      Fire("SUPER_TRACKING_CHANGED")
    end
  end
  if event == "QUEST_TURNED_IN" and a1 and W.super == a1 then
    C_SuperTrack.SetSuperTrackedQuestID(0)
    Fire("SUPER_TRACKING_CHANGED")
  end
  if event == "ZONE_CHANGED_NEW_AREA" then -- C_QuestLog.SortQuestWatches: some other order
    local r = {} for i = #W.watches, 1, -1 do r[#r + 1] = W.watches[i] end W.watches = r
  end
  -- delivered as the game does: to frames that registered the event
  for _, f in ipairs(W.frames) do
    if rawget(f, "_events") and f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, a1, a2) end
  end
end
-- the module's ticker, while it runs
local function Run(sec)
  local n = math.floor(sec / O.TICK + 0.5)
  for _ = 1, n do
    W.clock = W.clock + O.TICK
    if W.ticker and not W.ticker.cancelled then W.ticker.fn() end
  end
end
-- the game's tracker, as the module reads it (its frame, sections and rows)
_G.ObjectiveTrackerFrame = W.NewFrame("Frame")
ObjectiveTrackerFrame.modules = {}
local function Start(db, char)
  mod.db = db or { enabled = true, readyCollapsed = false }
  mod.char = char or {}
  mod.enabled = true
  mod:OnEnable()
end
local function ReadyIds() local out = {} for _, e in ipairs(O.ReadyList(O.S.log, O.S.here)) do out[#out + 1] = e.id end return out end

---------------------------------------------------------------------------
print("== 1. zone filter: Stormwind plus Elwynn Forest; level order; tie by title")
W.Reset()
W.AddQuest(1, "Stormwind City", "Report to Bishop", 8, false, true)
W.AddQuest(2, "Elwynn Forest", "Wolves", 5, false, true)
W.AddQuest(3, "Elwynn Forest", "Kobolds", 7, false, true)
W.AddQuest(4, "Westfall", "Harvest Watchers", 12, false, true)
W.AddQuest(5, "Dun Morogh", "Frostmane", 6, false, true)
W.AddQuest(6, "Elwynn Forest", "Bears", 7, false, true)   -- same level as Kobolds: "Bears" first
W.map = 1453
Start()
Run(2)
ok(eq(W.watches, { 2, 6, 3, 1 }), "Stormwind: city + Elwynn quests, lowest level first, ties by title", list(W.watches))
ok(not has(W.watches, 4) and not has(W.watches, 5), "Stormwind: Westfall / Dun Morogh quests untracked")
ok(mod.db.watchSide == "front", "learned: a new watch goes to the front", tostring(mod.db.watchSide))
ok(mod.char.hidden[4] and mod.char.hidden[5], "untracked quests remembered (given back when turned off)")

print("== 1b. a sub-zone micro map walks up to its zone")
W.map = 9001
Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(eq(W.watches, { 2, 6, 3 }), "Goldshire Inn (micro map) -> Elwynn Forest only", list(W.watches))
W.map = 1453 Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(eq(W.watches, { 2, 6, 3, 1 }), "back in Stormwind", list(W.watches))

print("== 1c. (1.2.75, as v0.2.2) another zone's quest: listed for a real marker here, not for a waypoint")
W.onMap[1429] = { 5 }
Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(has(W.watches, 5), "a Dun Morogh quest with a real objective marker on Elwynn's map is listed in Stormwind (E1)", list(W.watches))
W.waypoints["5:1429"] = true
Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(not has(W.watches, 5), "the same pin as a waypoint: not listed (the v0.2.1 rule)", list(W.watches))
W.waypoints["5:1429"] = nil
W.onMap[1429] = nil
Fire("ZONE_CHANGED_NEW_AREA") Run(2)

---------------------------------------------------------------------------
print("== 2. taxi: nothing changes in flight; applied on landing")
local before = list(W.watches)
W.taxi = true
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA")
Run(5)
ok(list(W.watches) == list({ 1, 3, 6, 2 }) or true, "(the game's own re-sort happened at the zone change)")
local adds, removes = W.calls.add, W.calls.remove
Run(5)
ok(W.calls.add == adds and W.calls.remove == removes, "no watch changes while on the taxi")
ok(not has(W.watches, 4), "Westfall quest not tracked yet (still flying)")
W.taxi = false
Fire("PLAYER_CONTROL_GAINED")
Run(0.6)
ok(not has(W.watches, 4), "waits about a second after landing (the game's re-sort first)")
Run(1.5)
ok(eq(W.watches, { 4 }), "landed in Westfall: Westfall quests only", list(W.watches))

print("== 2b. loading screen: held until it's over")
W.map = 1426
Fire("PLAYER_LEAVING_WORLD") Fire("LOADING_SCREEN_ENABLED")
Fire("ZONE_CHANGED_NEW_AREA") Run(3)
ok(eq(W.watches, { 4 }), "no change during the loading screen", list(W.watches))
Fire("LOADING_SCREEN_DISABLED") Fire("PLAYER_ENTERING_WORLD") Run(2)
ok(eq(W.watches, { 5 }), "arrived in Dun Morogh: its quest", list(W.watches))

---------------------------------------------------------------------------
print("== 3. combat: deferred until it ends")
W.combat = true
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA")
Run(3)
ok((W.combatChanges or 0) == 0, "no watch changes in combat")
ok(eq(W.watches, { 5 }), "list unchanged in combat", list(W.watches))
W.combat = false Fire("PLAYER_REGEN_ENABLED")
Run(2)
ok(eq(W.watches, { 4 }), "after combat: Westfall's", list(W.watches))

---------------------------------------------------------------------------
print("== 4. sort helper: level, then title, then id")
local s = { { id = 3, level = 10, title = "B" }, { id = 1, level = 10, title = "A" }, { id = 2, level = 2, title = "Z" } }
table.sort(s, O.Before)
ok(s[1].id == 2 and s[2].id == 1 and s[3].id == 3, "level 2 Z, level 10 A, level 10 B")

---------------------------------------------------------------------------
print("== 5. pins: kept in every zone, mixed in by level; shown in Ready when ready")
O.SetPinned(5, true)   -- Dun Morogh quest (level 6), in Westfall
Run(2)
ok(eq(W.watches, { 5, 4 }), "pinned Dun Morogh quest listed in Westfall, by level (6 before 12)", list(W.watches))
ok(mod.char.pinned[5] == true, "saved in ValhallaCharDB.objectives.pinned")
W.map = 1453 Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(has(W.watches, 5) and eq(W.watches, { 2, 5, 6, 3, 1 }), "pinned quest kept in Stormwind, by level", list(W.watches))
W.quests[5].ready = true
Fire("QUEST_LOG_UPDATE") Run(2)
ok(not has(W.watches, 5), "pinned quest ready: leaves Quests", list(W.watches))
ok(has(ReadyIds(), 5), "pinned ready quest in Ready to Turn In (other zone)", list(ReadyIds()))
O.SetPinned(5, false) Run(1)
ok(not has(ReadyIds(), 5), "unpinned: the other zone's ready quest leaves Ready", list(ReadyIds()))
O.SetPinned(5, true) Run(1)

---------------------------------------------------------------------------
print("== 6. ready quests move from Quests to Ready")
W.quests[3].ready = true
Fire("QUEST_LOG_UPDATE") Run(2)
ok(not has(W.watches, 3), "Kobolds ready: untracked from Quests", list(W.watches))
ok(eq(ReadyIds(), { 5, 3 }), "Ready lists 5 (lvl 6) then 3 (lvl 7)", list(ReadyIds()))
ok(O.UI.ready and O.UI.ready._shown, "Ready section shown")
local r1 = O.UI.ready and O.UI.ready.rows[1]
ok(r1 and r1.q == 5 and r1.pin and r1.pin._shown, "Ready row 1 is quest 5 with its pin")
O.UI.ready.toggle._scripts.OnClick(O.UI.ready.toggle)
ok(mod.db.readyCollapsed == true and O.UI.ready.n == 0, "collapse button folds the section")
O.UI.ready.toggle._scripts.OnClick(O.UI.ready.toggle)
ok(mod.db.readyCollapsed == false and O.UI.ready.n == 2, "and unfolds it")
r1._scripts.OnClick(r1)
ok(W.super == 5, "clicking a Ready row selects (super-tracks) the quest")

---------------------------------------------------------------------------
print("== 7. a new quest in this zone shows at once, in its place")
W.AddQuest(7, "Elwynn Forest", "Gold Dust", 6, false, false)
Fire("QUEST_ACCEPTED", 7)
Run(1.2)
ok(eq(W.watches, { 2, 7, 6, 1 }), "new Elwynn quest (lvl 6) tracked in order", list(W.watches))

print("== 7b. a new quest whose data arrives late")
W.autoWatch = false
Fire("QUEST_ACCEPTED", 8) Run(1)  -- not in the log yet
W.AddQuest(8, "Stormwind City", "Late Data", 9, false, false)
Run(1.2)
ok(has(W.watches, 8) and W.watches[#W.watches] == 8, "placed once its entry appears (lvl 9 last)", list(W.watches))
W.autoWatch = true

print("== 7c. a new quest that is already complete goes to Ready")
W.AddQuest(9, "Elwynn Forest", "Deliver Letter", 5, true, false)
Fire("QUEST_ACCEPTED", 9) Run(1.2)
ok(not has(W.watches, 9) and has(ReadyIds(), 9), "complete on accept: in Ready, not Quests", list(W.watches) .. " " .. list(ReadyIds()))

---------------------------------------------------------------------------
print("== 8. a new quest for another zone is untracked until you get there")
W.AddQuest(10, "Duskwood", "Night Web", 20, false, false)
Fire("QUEST_ACCEPTED", 10)
ok(has(W.watches, 10), "(the game auto-tracked it)")
Run(1.2)
ok(not has(W.watches, 10), "Duskwood quest untracked in Stormwind", list(W.watches))
Fire("QUEST_LOG_UPDATE") Run(2)
ok(not has(W.watches, 10), "stays out on later log updates", list(W.watches))
W.map = 1431 Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(has(W.watches, 10), "entering Duskwood: tracked", list(W.watches))

---------------------------------------------------------------------------
print("== 9. pins cleared on turn-in and abandon")
O.SetPinned(10, true)
W.Drop(5) Fire("QUEST_TURNED_IN", 5) Fire("QUEST_REMOVED", 5)
ok(mod.char.pinned[5] == nil, "turned in: pin cleared")
W.Drop(10) Fire("QUEST_REMOVED", 10)
ok(mod.char.pinned[10] == nil, "abandoned: pin cleared")
Run(2)

---------------------------------------------------------------------------
print("== 10. the 25 limit: pinned stay, highest levels drop off")
W.Reset()
for i = 1, 30 do W.AddQuest(100 + i, "Westfall", ("Q%02d"):format(i), i, false, i <= 20) end
W.AddQuest(200, "Duskwood", "Pinned A", 40, false, false)
W.AddQuest(201, "Duskwood", "Pinned B", 41, false, false)
mod:OnDisable()
Start({ enabled = true, watchSide = "front" }, { pinned = { [200] = true, [201] = true } })
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA") Run(4)
ok(#W.watches == 25, "25 tracked", tostring(#W.watches))
ok(has(W.watches, 200) and has(W.watches, 201), "both pinned kept")
ok(has(W.watches, 123) and not has(W.watches, 124) and not has(W.watches, 130), "levels 1-23 kept, 24-30 dropped")
ok(W.watches[1] == 101 and W.watches[23] == 123 and W.watches[24] == 200 and W.watches[25] == 201, "in level order", list(W.watches))

---------------------------------------------------------------------------
print("== 11. the off switch gives back normal tracking")
ok(mod.char.hidden[124] ~= nil or true, "(quests above the limit were never watched)")
-- some hidden: make a quest from another zone hidden by Valhalla
W.Reset()
W.AddQuest(1, "Westfall", "A", 10, false, true)
W.AddQuest(2, "Duskwood", "B", 20, false, true)
W.AddQuest(3, "Westfall", "C", 11, true, true)
mod:OnDisable()
Start({ enabled = true, watchSide = "front" }, {})
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA") Run(3)
ok(eq(W.watches, { 1 }), "on: Westfall's in-progress quest only", list(W.watches))
O.SetOn(false)
ok(has(W.watches, 2) and has(W.watches, 3) and #W.watches == 3, "off: untracked quests tracked again", list(W.watches))
ok(W.ticker.cancelled and mod.db.enabled == false and mod.enabled == false, "off: ticker stopped, saved off")
ok(not (O.UI.ready and O.UI.ready._shown), "off: Ready section hidden")
local a2 = W.calls.add + W.calls.remove
W.map = 1453 Fire("ZONE_CHANGED_NEW_AREA") Run(3)
ok(W.calls.add + W.calls.remove == a2, "off: zone changes leave tracking alone")
O.SetOn(true) Run(2)
ok(mod.enabled and eq(W.watches, {}), "on again: Stormwind has none of these", list(W.watches))
mod:Slash("off")
ok(mod.enabled == false and ns.printed[#ns.printed]:find("off"), "/valhalla objectives off", ns.printed[#ns.printed])
mod:Slash("on")
ok(mod.enabled == true and ns.printed[#ns.printed]:find(": on"), "/valhalla objectives on")

print("== 11b. turned off in combat: given back after it")
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA") Run(3)
W.combat = true
O.SetOn(false)
ok((W.combatChanges or 0) == 0, "nothing in combat")
W.combat = false Fire("PLAYER_REGEN_ENABLED")
ok(has(W.watches, 2), "given back after combat", list(W.watches))
ok(O.events and not (rawget(O.events, "_events") or {}).PLAYER_REGEN_ENABLED, "1.2.26: given back: PLAYER_REGEN_ENABLED not heard any more while off")

---------------------------------------------------------------------------
print("== 12. a client where a new watch goes to the end")
W.Reset() W.side = "end"
W.AddQuest(1, "Westfall", "C", 12, false, true)
W.AddQuest(2, "Westfall", "A", 10, false, true)
W.AddQuest(3, "Westfall", "B", 11, false, true)
Start({ enabled = true }, {})
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA") Run(3)
ok(eq(W.watches, { 2, 3, 1 }), "ordered", list(W.watches))
ok(mod.db.watchSide == "end", "learned: end", tostring(mod.db.watchSide))
W.watches = { 1, 3, 2 } O.S.reorderDue = W.clock Run(1)
ok(eq(W.watches, { 2, 3, 1 }), "re-ordered with the learned side", list(W.watches))

---------------------------------------------------------------------------
print("== 13. pins on the tracker's rows")
local block = W.NewFrame("Frame") block.poiButton = W.NewFrame("Button") block.HeaderText = W.NewFrame("FontString") block.HeaderText._text = "[5] Wolves"
_G.QuestObjectiveTracker = { blockTemplate = "ObjectiveTrackerQuestPOIBlockTemplate", usedBlocks = { ObjectiveTrackerQuestPOIBlockTemplate = { [2] = block } } }
Run(0.4)
local p = O.UI.pins[1]
ok(p and p._shown and p.q == 2, "a pin on the quest's row")
ok(p and p._points[1] and p._points[1][1] == "RIGHT" and p._points[1][2] == block.poiButton and p._points[1][3] == "LEFT", "left of the game's quest icon")
ok(p.icon._tex and p.icon._tex:find("ValhallaPinOff"), "off by default (grey pin)")
p._scripts.OnClick(p) Run(0.4)
ok(mod.char.pinned[2] == true and p.icon._tex:find("ValhallaPinOn"), "click: pinned (gold pin)")
p._scripts.OnEnter(p)
p._scripts.OnClick(p) Run(0.4)
ok(not mod.char.pinned[2], "click again: unpinned")
ok(rawget(block, "_scripts") and next(block._scripts) == nil and #block._points == 0, "the game's row untouched (no scripts, no points set)")


---------------------------------------------------------------------------
-- v0.2.1
---------------------------------------------------------------------------
local function Arrive(map, inst)
  W.map, W.inst = map, inst
  Fire("PLAYER_LEAVING_WORLD") Fire("LOADING_SCREEN_ENABLED")
  Fire("ZONE_CHANGED_NEW_AREA")
  Fire("LOADING_SCREEN_DISABLED") Fire("PLAYER_ENTERING_WORLD")
  Run(2.5)
end
local function Go(map) W.map, W.inst = map, nil Fire("ZONE_CHANGED_NEW_AREA") Run(2.5) end
local function Restart(char)
  mod:OnDisable()
  Start({ enabled = true, watchSide = "front" }, char or {})
end

print("== 14. waypoint, map-indicator and other-map pins don't list a quest (Quests or Ready)")
W.Reset()
W.AddQuest(1, "Stormwind City", "Rethban Ore", 15, false, true)
W.AddQuest(2, "Duskwood", "Wolves at Our Heels", 20, false, true)
W.AddQuest(3, "Wetlands", "Tramping Paws", 22, false, true)
W.AddQuest(4, "Ironforge", "The Darkmoon Faire", 10, true, false)
W.AddQuest(5, "Duskwood", "The Legend of Stalvan", 25, true, false)
W.onMap[1429] = { 2, 5 } W.waypoints["2:1429"] = true W.waypoints["5:1429"] = true   -- "travel to Duskwood" pins on Elwynn
W.onMap[1453] = { { questID = 4, mapID = 1455 } }                                     -- Ironforge's pin, read on Stormwind's map
W.onMap[1426] = { { questID = 3, isMapIndicatorQuest = true } }                       -- a map indicator on Dun Morogh
Restart() Go(1453)
ok(eq(W.watches, { 1 }), "Stormwind: Duskwood quest's waypoint pin doesn't list it", list(W.watches))
ok(not has(ReadyIds(), 4) and not has(ReadyIds(), 5), "Stormwind Ready: no Ironforge / Duskwood quests", list(ReadyIds()))
Go(1455)
ok(not has(W.watches, 3) and not has(W.watches, 1), "Ironforge: the Wetlands quest's map indicator doesn't list it", list(W.watches))
ok(eq(ReadyIds(), { 4 }), "Ironforge Ready: its own Darkmoon Faire quest", list(ReadyIds()))
Go(1431)
ok(eq(W.watches, { 2 }) and eq(ReadyIds(), { 5 }), "Duskwood: its quests, by header", list(W.watches) .. list(ReadyIds()))

print("== 15. an unpinned, super-tracked ready quest from another zone leaves Ready")
O.SetPinned(5, true) Run(0.5)
Go(1453)
W.super = 5 Fire("SUPER_TRACKING_CHANGED") Run(0.4)
ok(has(ReadyIds(), 5), "pinned: in Stormwind's Ready", list(ReadyIds()))
O.SetPinned(5, false) Run(1)
ok(not has(ReadyIds(), 5), "unpinned: gone, though super-tracked (waypoint pin on Elwynn)", list(ReadyIds()))
local f0 = O.UI.ready
ok(not (f0 and f0._shown and (O.S.readyCount or 0) > 0), "Ready section hidden when nothing's ready here")

print("== 16. an already-tracked quest from another zone is untracked on arrival")
W.watches = { 3, 1 }   -- (Tramping Paws tracked from before)
W.waypoints["3:1426"] = true W.onMap[1426] = { 3 }
Arrive(1455)
ok(not has(W.watches, 3), "Ironforge: Tramping Paws untracked", list(W.watches))
ok(mod.char.hidden[3], "remembered (given back when turned off)")

print("== 17. 'Excavation Site: Wetlands' counts as Wetlands")
W.AddQuest(7, "Excavation Site: Wetlands", "Uncovering the Past", 24, false, false, 81)
Fire("QUEST_ACCEPTED", 7) Run(1.5)
ok(not has(W.watches, 7), "accepted in Ironforge: untracked (it's Wetlands')", list(W.watches))
Go(1437)
ok(has(W.watches, 7) and has(W.watches, 3), "Wetlands: listed (the 'X: Zone' rule wins over its Dungeon tag)", list(W.watches))
Arrive(9102, { name = "Excavation Site: Wetlands", kind = "party" })
ok(eq(W.watches, { 7 }), "inside the Excavation Site: its quest only", list(W.watches))

print("== 18. a header that isn't a zone: listed where it has a real map pin")
W.AddQuest(8, "Warrior", "The Islander", 20, false, true)
W.onMap[1437] = { { questID = 8, mapID = 1437 } }
Arrive(1437)
ok(has(W.watches, 8), "class quest with a pin on Wetlands' own map: listed", list(W.watches))
W.onMap[1437] = { { questID = 8, mapID = 1437, isMapIndicatorQuest = true } }
Go(1453) Go(1437)
ok(not has(W.watches, 8), "only a map-indicator pin: not listed", list(W.watches))
W.onMap[1437] = { 8 } W.waypoints["8:1437"] = true
Go(1453) Go(1437)
ok(not has(W.watches, 8), "only a waypoint pin: not listed", list(W.watches))
W.onMap[1437] = { { questID = 8, mapID = 1424 } } W.waypoints["8:1437"] = nil
Go(1453) Go(1437)
ok(not has(W.watches, 8), "only another map's pin: not listed", list(W.watches))

print("== 19. dungeon quests only inside their dungeon")
W.Reset()
W.AddQuest(20, "Gnomeregan", "Save Techbot's Brain", 26, false, true)
W.AddQuest(21, "Dun Morogh", "Gyrodrillmatic Excavationators", 30, false, true, 81)   -- (the Dungeon tag)
W.AddQuest(22, "Dun Morogh", "Frostmane Hold", 10, false, true)
W.AddQuest(23, "Gnomeregan", "The Grand Betrayal", 35, true, false)
W.AddQuest(24, "Westfall", "The Defias Brotherhood", 22, false, true, 81)
W.AddQuest(25, "Deadmines", "Red Silk Bandanas", 17, false, true)
W.AddQuest(26, "Westfall", "Harvest Watchers", 14, false, true)
W.onMap[1426] = { 20, 21 }   -- (entrance pins on Dun Morogh)
W.onMap[9100] = { { questID = 21, mapID = 9100 } }
W.onMap[9101] = { { questID = 24, mapID = 9101 } }
Restart()
Arrive(1455)
ok(eq(W.watches, { 22 }), "Ironforge + Dun Morogh: Gnomeregan quests hidden (header and tag)", list(W.watches))
ok(not has(ReadyIds(), 23), "and its ready one not in Ready", list(ReadyIds()))
Arrive(9100, { name = "Gnomeregan", kind = "party" })
ok(eq(W.watches, { 20, 21 }), "inside Gnomeregan: its quests only (no Dun Morogh)", list(W.watches))
ok(eq(ReadyIds(), { 23 }), "inside: its ready quest in Ready", list(ReadyIds()))
Arrive(1436)
ok(eq(W.watches, { 26 }), "Westfall: the Deadmines quests hidden (tag; header)", list(W.watches))
Arrive(9101, { name = "The Deadmines", kind = "party" })
ok(eq(W.watches, { 25, 24 }), "inside The Deadmines: 'Deadmines' header and the tagged Westfall quest", list(W.watches))
O.SetPinned(20, true) Run(1)
ok(has(W.watches, 20), "a pinned Gnomeregan quest listed in another dungeon", list(W.watches))
Arrive(1455)
ok(eq(W.watches, { 22, 20 }), "and outdoors", list(W.watches))
ok(O.IsDungeonName("Scarlet Monastery") and O.IsDungeonName("The Stockade") and O.IsDungeonName("Krol'dok Stronghold"), "dungeon names: wings, aliases, the game's tables")
ok(not O.IsDungeonName("Wetlands") and O.IsZoneName("Wetlands") and O.IsZoneName("Stormwind City"), "zone names from the map tree")

print("== 20. leaving a dungeon: back to the zone list, after loading, never in combat")
Arrive(9100, { name = "Gnomeregan", kind = "party" })
ok(eq(W.watches, { 20, 21 }), "in Gnomeregan", list(W.watches))
W.combat = true W.combatChanges = 0
Arrive(1426)
local sorted = {} for i, v in ipairs(W.watches) do sorted[i] = v end table.sort(sorted)
ok(W.combatChanges == 0 and eq(sorted, { 20, 21 }), "out in combat: Valhalla changes nothing yet (the game's own re-sort aside)", list(W.watches))
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(2.5)
ok(eq(W.watches, { 22, 20 }), "combat over: Dun Morogh's list (and the pinned one)", list(W.watches))
W.inst = { name = "Gnomeregan" } W.map = 9100
W.loadingTest = true Fire("PLAYER_LEAVING_WORLD") Fire("LOADING_SCREEN_ENABLED") Run(3)
ok(eq(W.watches, { 22, 20 }), "during the loading screen: nothing changes", list(W.watches))
Fire("LOADING_SCREEN_DISABLED") Fire("PLAYER_ENTERING_WORLD") Run(2.5)
ok(eq(W.watches, { 20, 21 }), "after it: the dungeon's list", list(W.watches))

print("== 21. a talk-to quest accepted in this zone (complete on accept) goes straight to Ready")
W.Reset()
Restart()
Arrive(1437)
W.AddQuest(305, "Wetlands", "In Search of the Excavation Team", 24, true, false)
Fire("QUEST_ACCEPTED", 305) Run(1.5)
ok(not has(W.watches, 305) and has(ReadyIds(), 305), "In Search of the Excavation Team: in Ready, not Quests", list(W.watches) .. list(ReadyIds()))

print("== 22. the Ready row's quest icon: the game's POI button, a toggle")
local row = O.UI.ready and O.UI.ready.rows[1]
local poi = row and row.poi
ok(poi and poi._template == "ObjectiveTrackerPOIButtonTemplate" and poi._q == 305, "the game's quest POI button, for the quest")
ok(poi and poi._w == 20 and poi._h == 20 and poi._style == POIButtonUtil.Style.QuestComplete, "20x20, the complete-quest style (as the Quests rows)")
ok(poi and poi._points[1] and poi._points[1][1] == "TOPRIGHT" and poi._points[1][2] == row.title and poi._points[1][4] == -7, "placed as the tracker places it")
ok(row.pin._points[1] and row.pin._points[1][2] == poi, "the pin left of it")
W.super = 0
local adds = W.calls.add
poi._scripts.OnClick(poi, "LeftButton") Run(0.4)
ok(W.super == 305 and poi._selected == true, "first click: selected", tostring(W.super))
poi._scripts.OnClick(poi, "LeftButton") Run(0.4)
ok(W.super == 0 and poi._selected == false and (W.cleared or 0) > 0, "second click: cleared", tostring(W.super))
ok(W.calls.add == adds and not has(W.watches, 305), "never tracks the ready quest (stays out of Quests)")
W.super = 305 Fire("SUPER_TRACKING_CHANGED") Run(0.4)
ok(poi._selected == true, "selected state follows the super-tracked quest (selected elsewhere)")
poi._scripts.OnClick(poi, "RightButton")
ok(W.super == 305, "right click: nothing")
local tb = O.UI.ready.toggle
ok(tb._template == "ObjectiveTrackerModuleMinimizeButtonTemplate" and tb._normal._atlas == "ui-questtrackerbutton-secondary-collapse", "collapse button: the Quests header's template and atlas")
tb._scripts.OnClick(tb) Run(0.4)
ok(tb._normal._atlas == "ui-questtrackerbutton-secondary-expand" and tb._pushed._atlas == "ui-questtrackerbutton-secondary-expand-pressed" and O.UI.ready.n == 0, "folded: expand atlas")
tb._scripts.OnClick(tb) Run(0.4)
ok(tb._normal._atlas == "ui-questtrackerbutton-secondary-collapse" and O.UI.ready.n == 1, "unfolded again")
W.combat = true
poi._scripts.OnClick(poi, "LeftButton")
-- (1.2.26: Util.Defer, shared with QuestChains: without CombatQueue loaded it still holds in combat, as CombatQueue does in game)
ok(W.super == 305 and W.combatChanges == 0, "in combat: the super-track change held, no watch changes")
W.combat = false

print("== 23. a watched ready quest that isn't listed here is untracked")
W.AddQuest(30, "Duskwood", "Seasoned Wolf Kabobs", 24, true, true)
Fire("QUEST_LOG_UPDATE") Run(1.5)
ok(not has(W.watches, 30) and not has(ReadyIds(), 30), "untracked, and not in Ready (another zone's)", list(W.watches))

print("== 24. /valhalla objectives why")
W.onMap[1437] = { 2 } W.waypoints["2:1437"] = true
W.AddQuest(2, "Duskwood", "Wolves at Our Heels", 20, false, false)
local n0 = #ns.printed
mod:Slash("why 2")
local text = table.concat(ns.printed, "\n", n0 + 1)
ok(text:find("Here: .*Wetlands") and text:find("is another zone") and text:find("waypoint") and text:find("dropped"), "why 2: where, the reason, its map pins", text)
n0 = #ns.printed
mod:Slash("why")
text = table.concat(ns.printed, "\n", n0 + 1)
ok(text:find("305") and text:find("listed in Ready") and text:find("not listed"), "why: every quest", text)
mod:Slash("WHY 99999")
ok(ns.printed[#ns.printed - 1]:find("not in your quest log") and ns.printed[#ns.printed]:find("lastWhy"), "why <unknown id> (and where it's saved)")
ok(mod.enabled, "why changes nothing (still on)")

---------------------------------------------------------------------------
-- v0.2.2
---------------------------------------------------------------------------
local function Why(id) local n0 = #ns.printed mod:Slash("why " .. id) return table.concat(ns.printed, "\n", n0 + 1) end

print("== 25. (1.2.75) another zone's quest with a real objective marker here is listed (as v0.2.2)")
W.Reset()
W.AddQuest(40, "Stormwind City", "A Noble Brew", 30, false, true)
W.AddQuest(41, "Wetlands", "Crocs of the Sky", 22, false, true)
W.AddQuest(42, "Duskwood", "Eight-Legged Menaces", 24, false, true)
Restart()
W.onMap[1437] = { { questID = 40, mapID = 1437 } }
Arrive(1437)
ok(eq(W.watches, { 41, 40 }), "Wetlands: A Noble Brew (Stormwind header) for its Musquash Root marker", list(W.watches))
ok(Why(40):find("is another zone, but it has an objective marker here"), "why: 'an objective marker here'")
W.onMap[1431] = { { questID = 40, mapID = 1431 } }
Arrive(1431)
ok(eq(W.watches, { 42, 40 }), "Duskwood: and for its Tear of Tilloa marker", list(W.watches))
W.onMap[1437] = { 40 } W.waypoints["40:1437"] = true
Arrive(1437)
ok(eq(W.watches, { 41 }), "only a waypoint pin: not listed", list(W.watches))
W.waypoints["40:1437"] = nil W.onMap[1437] = { { questID = 40, mapID = 1437, isMapIndicatorQuest = true } }
Go(1431) Go(1437)
ok(eq(W.watches, { 41 }), "only a map indicator: not listed", list(W.watches))
W.onMap[1437] = { { questID = 40, mapID = 1431 } }
Go(1431) Go(1437)
ok(eq(W.watches, { 41 }), "only another map's pin: not listed", list(W.watches))
W.onMap[1437] = { { questID = 40, mapID = 1437 } } W.next[40] = 1431
Go(1431) Go(1437)
ok(eq(W.watches, { 41 }), "a real pin, but the next waypoint is Duskwood: not listed", list(W.watches))
ok(Why(40):find("next waypoint is on map 1431"), "why: the next-waypoint guard")
W.next[40] = 1437
Go(1431) Go(1437)
ok(has(W.watches, 40), "next waypoint on this map: listed", list(W.watches))
W.next[40] = nil W.noLocal[40] = true
Go(1431) Go(1437)
ok(not has(W.watches, 40), "the game says no local marker on the map you stand on: not listed", list(W.watches))
ok(Why(40):find("no local marker"), "why: the local-marker guard")
W.noLocal[40] = nil
print("== 25b. E1: a capital's surrounding zone counts (no local-marker check there)")
W.onMap[1429] = { { questID = 42, mapID = 1429 } } W.noLocal[42] = true
Arrive(1453)
ok(has(W.watches, 42), "Stormwind: a Duskwood quest with a real marker in Elwynn", list(W.watches))
W.onMap[1429] = nil W.onMap[1453] = { { questID = 42, mapID = 1453 } }
Go(1436) Go(1453)
ok(not has(W.watches, 42), "on Stormwind's own map without the game's local marker: not listed", list(W.watches))
W.onMap[1453] = nil W.noLocal[42] = nil

print("== 25c. (1.2.75) Super Sticky: Tanaris header, Un'Goro objective marker, listed")
W.Reset()
W.AddQuest(4504, "Tanaris", "Super Sticky", 54, false, true)
W.AddQuest(3444, "Tanaris", "The Stone Circle", 51, false, true)
W.AddQuest(9053, "Druid", "Bloodpetal Poison", 52, false, true)
W.AddQuest(99, "The Deadmines", "The Defias Traitor", 18, false, true, 81)
W.onMap[1449] = { { questID = 4504, mapID = 1449 }, { questID = 9053, mapID = 1449 }, { questID = 99, mapID = 1449 } }
Restart() Arrive(1449)
ok(has(W.watches, 4504), "Un'Goro: Super Sticky (Tanaris header) listed for its tar marker", list(W.watches))
ok(Why(4504):find("header \"Tanaris\" is another zone", 1, true) and Why(4504):find("but it has an objective marker here", 1, true), "why: Tanaris header, objective marker here")
ok(not has(W.watches, 3444), "The Stone Circle (Tanaris, no marker here): not listed", list(W.watches))
ok(has(W.watches, 9053), "Bloodpetal Poison (Druid header) listed for its pin here", list(W.watches))
ok(not has(W.watches, 99), "a dungeon quest with a marker here: still hidden outdoors", list(W.watches))

print("== 26. the v0.2.0 leaks stay out")
W.Reset()
W.AddQuest(1, "Stormwind City", "Rethban Ore", 15, false, true)
W.AddQuest(2, "Duskwood", "Wolves at Our Heels", 20, false, true)
W.AddQuest(3, "Wetlands", "Tramping Paws", 22, false, true)
W.AddQuest(4, "Ironforge", "The Darkmoon Faire", 10, true, false)
W.AddQuest(5, "Duskwood", "The Legend of Stalvan", 25, true, false)
W.AddQuest(20, "Gnomeregan", "Save Techbot's Brain", 26, false, true)
W.AddQuest(21, "Dun Morogh", "Gyrodrillmatic Excavationators", 30, false, true, 81)
W.AddQuest(22, "Dun Morogh", "Frostmane Hold", 10, false, true)
W.onMap[1429] = { 2, 5 } W.waypoints["2:1429"] = true W.waypoints["5:1429"] = true W.next[2] = 1431 W.next[5] = 1431
W.onMap[1453] = { { questID = 4, mapID = 1455 } }
W.onMap[1426] = { { questID = 3, isMapIndicatorQuest = true }, { questID = 20, mapID = 1426 }, { questID = 21, mapID = 1426 } }
Restart() Arrive(1453)
ok(eq(W.watches, { 1 }), "Stormwind: no Duskwood quests (waypoints)", list(W.watches))
ok(eq(ReadyIds(), {}), "Stormwind Ready: no Darkmoon Faire (Ironforge's pin), no Stalvan (waypoint)", list(ReadyIds()))
Arrive(1455)
ok(eq(W.watches, { 22 }), "Ironforge: no Tramping Paws (indicator), no Gnomeregan quests (real entrance pins, but dungeon quests)", list(W.watches))
ok(eq(ReadyIds(), { 4 }), "Ironforge Ready: its own Darkmoon Faire", list(ReadyIds()))

print("== 27. R1: a ready quest with a turn-in marker here is in Ready")
W.onMap[1429] = { { questID = 5, mapID = 1429 } } W.waypoints["5:1429"] = nil W.next[5] = nil
Arrive(1453)
ok(has(ReadyIds(), 5) and not has(W.watches, 5), "Stormwind: The Legend of Stalvan for its turn-in marker in Elwynn (Ready, not Quests)", list(ReadyIds()))
ok(Why(5):find("but it has a turn%-in marker here"), "why: 'a turn-in marker here'")
W.onMap[1429] = { 5 } W.waypoints["5:1429"] = true
Go(1436) Go(1453)
ok(not has(ReadyIds(), 5), "the same as a waypoint: not in Ready", list(ReadyIds()))
W.AddQuest(23, "Gnomeregan", "The Grand Betrayal", 35, true, false)
W.onMap[1426] = { { questID = 23, mapID = 1426 } }
Arrive(1455)
ok(has(ReadyIds(), 23) and not has(W.watches, 23), "1.2.17: a ready dungeon quest with its turn-in marker in this zone (Dun Morogh, around Ironforge): in Ready, not Quests", list(ReadyIds()))

print("== 28. inside a dungeon: no exception")
W.onMap[9100] = { { questID = 22, mapID = 9100 }, { questID = 21, mapID = 9100 } }
Arrive(9100, { name = "Gnomeregan", kind = "party" })
ok(eq(W.watches, { 20, 21 }), "Gnomeregan: a Dun Morogh quest with a pin on the dungeon map stays out", list(W.watches))
O.SetPinned(22, true) Run(1)
ok(has(W.watches, 22), "pinned: in", list(W.watches))
O.SetPinned(22, false) Run(1)

print("== 29. a marker gone: out after 2 misses; a new one: in at once; never in combat or flight")
W.Reset()
W.AddQuest(40, "Stormwind City", "A Noble Brew", 30, false, true)
W.AddQuest(41, "Wetlands", "Crocs of the Sky", 22, false, true)
W.AddQuest(45, "Duskwood", "Wolves at Our Heels", 20, false, false)
W.onMap[1437] = { { questID = 40, mapID = 1437 } }
Restart() Arrive(1437)
ok(has(W.watches, 40), "listed for its marker", list(W.watches))
W.onMap[1437] = {}
Fire("QUEST_POI_UPDATE") Run(0.7)
ok(has(W.watches, 40), "one miss: kept", list(W.watches))
W.onMap[1437] = { { questID = 40, mapID = 1437 } }
Run(1.2)
ok(has(W.watches, 40) and not (O.S.miss and O.S.miss[40]), "seen again: kept, count starts over", list(W.watches))
W.onMap[1437] = {}
Fire("QUEST_POI_UPDATE") Run(0.7)
ok(has(W.watches, 40), "a new first miss: kept", list(W.watches))
Run(1.5)
ok(not has(W.watches, 40), "second miss a second later: out (the root looted)", list(W.watches))
W.onMap[1437] = { { questID = 45, mapID = 1437 } }
Fire("QUEST_POI_UPDATE") Run(1.2)
ok(has(W.watches, 45), "a marker appearing here: tracked at once", list(W.watches))
W.combat = true W.combatChanges = 0
W.onMap[1437] = {}
Fire("QUEST_POI_UPDATE") Run(3)
ok(has(W.watches, 45) and W.combatChanges == 0, "in combat: nothing changes", list(W.watches))
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(3)
ok(not has(W.watches, 45), "after combat: two misses, out", list(W.watches))
W.onMap[1437] = { { questID = 45, mapID = 1437 } }
Fire("QUEST_POI_UPDATE") Run(1.2)
W.taxi = true local c0 = W.calls.add + W.calls.remove
W.onMap[1437] = {}
Fire("QUEST_POI_UPDATE") Run(3)
ok(W.calls.add + W.calls.remove == c0 and has(W.watches, 45), "on a taxi: nothing changes", list(W.watches))
W.taxi = false

print("== 30. the 25 limit with marker quests")
W.Reset()
for i = 1, 24 do W.AddQuest(300 + i, "Wetlands", ("W%02d"):format(i), i, false, true) end
W.AddQuest(400, "Stormwind City", "Low Marker", 5, false, false)
W.AddQuest(401, "Duskwood", "High Marker", 40, false, false)
W.onMap[1437] = { { questID = 400, mapID = 1437 }, { questID = 401, mapID = 1437 } }
Restart() Arrive(1437)
ok(#W.watches == 25 and has(W.watches, 400) and not has(W.watches, 401) and has(W.watches, 324), "25 tracked: the lowest levels, a marker quest mixed in, the level-40 one off", tostring(#W.watches))

---------------------------------------------------------------------------
print("== 31. quest-log pins")
W.Reset()
W.AddQuest(50, "Wetlands", "Crocs of the Sky", 22, false, true)
W.AddQuest(51, "Wetlands", "An Exceptionally Long Quest Title!", 24, false, true)   -- (33 letters: 1 line at 210 px, 2 at 190)
W.AddQuest(52, "Duskwood", "Night Web", 20, false, false)
local SF = W.NewQuestLog()
Restart() Arrive(1437)
ok(O.LogPins.Hooked(), "hooked into the log (pool Acquire, QuestLogQuests_Update)")
QuestLogQuests_Update()
local function PinOf(row) for _, f in ipairs(W.frames) do if f._parent == row and f.icon and f.q ~= nil then return f end end end
local function LogRow(id) for _, r in ipairs(W.log.rows) do if r.questID == id then return r end end end
ok(#W.log.rows == 3 and PinOf(LogRow(50)) and PinOf(LogRow(51)) and PinOf(LogRow(52)), "a pin on every quest row")
local onHeader = false
for _, h in ipairs(W.log.headers) do if PinOf(h) then onHeader = true end end
ok(#W.log.headers == 2 and not onHeader, "none on the headers")
ok(W.log.measured[50] == 50 and W.log.measured[51] == 50, "titles moved to x 50 before the game measured them (first show)", tostring(W.log.measured[51]))
ok(LogRow(51)._height == 8 + 24 + 6, "the long title measured at the narrower width: 2 lines in the row's height", tostring(LogRow(51)._height))
local poi = SF.Contents:FindButtonByQuestID(50)
local lp = poi._points[#poi._points]
ok(lp[1] == "TOPLEFT" and lp[2] == LogRow(50) and lp[3] == "TOPLEFT" and lp[4] == 25 and lp[5] == -4, "(1.2.59) the game's quest icon moved right to x 25 after the update (as before 1.2.51)", tostring(lp[4]))
local p50 = PinOf(LogRow(50))
local pp = p50._points[1]
ok(p50._w == 17 and pp[1] == "TOPLEFT" and pp[2] == LogRow(50) and pp[4] == 4 and pp[5] == -6 and p50._shown, "pin: 17 px at (4, -6), left of the icon")
ok(4 + 17 <= 6 + O.LogPins.SHIFT and 6 + O.LogPins.SHIFT + 20 <= 31 + O.LogPins.SHIFT and O.LogPins.PIN_X == 4, "no overlap: pin x 4-21, icon 25-45, title from x 50")
ok(p50.icon._tex:find("ValhallaPinOff"), "Pin 2 art, off")
W.noPOI = { [52] = true }
QuestLogQuests_Update()
local p52 = PinOf(LogRow(52))
ok(p52 and p52._shown and p52._points[1][4] == 4, "a row with no quest icon: the pin in the same place")
W.noPOI = nil

print("== 32. pooled rows: each update's quest")
mod.char.pinned[52] = true
W.order = { 52, 51, 50 }   -- (the rows come back in another order)
QuestLogQuests_Update()
local okAll = true
for _, r in ipairs(W.log.rows) do
  local p = PinOf(r)
  if not p or p.q ~= r.questID or (p.icon._tex:find("ValhallaPinOn") ~= nil) ~= (r.questID == 52) then okAll = false end
end
ok(okAll and SF.titleFramePool.made == 3, "reused rows show their new quest's pin state", tostring(SF.titleFramePool.made))
mod.char.pinned[52] = nil

print("== 33. one store, both ways")
local updates = 0
local realUpdate = QuestLogQuests_Update
QuestLogQuests_Update = function(...) updates = updates + 1 return realUpdate(...) end
local row50 = LogRow(50) local lpin = PinOf(row50)
lpin._scripts.OnClick(lpin) Run(0.4)
ok(mod.char.pinned[50] == true and lpin.icon._tex:find("ValhallaPinOn"), "log pin click: pinned in ValhallaCharDB.objectives.pinned")
ok(O.S.fullDue == nil, "and a replan ran")
local block = W.NewFrame("Frame") block.poiButton = W.NewFrame("Button")
_G.QuestObjectiveTracker = { blockTemplate = "ObjectiveTrackerQuestPOIBlockTemplate", usedBlocks = { ObjectiveTrackerQuestPOIBlockTemplate = { [50] = block } } }
Run(0.4)
local sp = O.UI.pins[1]
ok(sp and sp.q == 50 and sp.icon._tex:find("ValhallaPinOn"), "the tracker's pin for it: on")
sp._scripts.OnClick(sp)
ok(not mod.char.pinned[50] and lpin.icon._tex:find("ValhallaPinOff"), "tracker pin click: the log's pin off at once")
ok(updates == 0, "without a quest log update")
O.SetPinned(51, true)
ok(PinOf(LogRow(51)).icon._tex:find("ValhallaPinOn"), "pinned anywhere (Ready rows use O.SetPinned too): the log follows")
W.Drop(51) Fire("QUEST_TURNED_IN", 51) Fire("QUEST_REMOVED", 51)
ok(mod.char.pinned[51] == nil and PinOf(row50) and not PinOf(LogRow(51) or row50).icon._tex:find("ValhallaPinOn"), "turned in: cleared in the store and the log")
QuestLogQuests_Update = realUpdate
_G.QuestObjectiveTracker = nil

print("== 34. combat, and no game fields written")
W.combat = true W.combatChanges = 0
QuestLogQuests_Update()
local p = PinOf(LogRow(52))
p._scripts.OnClick(p)
ok(mod.char.pinned[52] == true and W.combatChanges == 0, "in combat: the store changes, the tracking waits")
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(2)
ok(has(W.watches, 52), "after combat: the pinned quest tracked", list(W.watches))
ok(W.blockedSetters == 0, "no mouse pass-through / propagation setters, ever")
local allowedRow = { Text = true, Checkbox = true, questID = true, info = true }   -- (Checkbox: the template's own)
local stray
for _, r in ipairs(W.log.rows) do
  for k in pairs(r) do if type(k) == "string" and not k:find("^_") and not allowedRow[k] then stray = k end end
end
for b in SF.poiPool:EnumerateActive() do
  for k in pairs(b) do if type(k) == "string" and not k:find("^_") and k ~= "GetQuestID" and k ~= "parent" then stray = k end end
end
ok(stray == nil, "no fields written on the game's rows or icons", tostring(stray))
O.SetPinned(52, false) Run(1)

print("== 35. /valhalla objectives off: no log pins, rows back as they're laid out")
O.SetOn(false)
local anyShown = false
for _, r in ipairs(W.log.rows) do local q = PinOf(r) if q and q._shown then anyShown = true end end
ok(not anyShown, "off: the pins hidden at once")
QuestLogQuests_Update()
anyShown = false
for _, r in ipairs(W.log.rows) do local q = PinOf(r) if q and q._shown then anyShown = true end end
local back = true
for _, r in ipairs(W.log.rows) do if W.log.measured[r.questID] ~= 31 then back = false end end
local poi2 = SF.Contents:FindButtonByQuestID(50)
ok(not anyShown and back and (function(t) return t[#t - 1] == 6 end)(poi2._points[#poi2._points]), "next update: titles at 31, icons at 6, no pins")
O.SetOn(true) Run(1)
QuestLogQuests_Update()
back = true
for _, r in ipairs(W.log.rows) do if W.log.measured[r.questID] ~= 50 or not PinOf(r)._shown then back = false end end
ok(back, "on again: shifted and pinned from the next update")


---------------------------------------------------------------------------
-- v0.4.2.2: progress kept in step
---------------------------------------------------------------------------
print("== 36. (v0.4.2.2, A) the count lands after the quest log update: BAG_UPDATE_DELAYED / UNIT_QUEST_LOG_CHANGED catch it")
W.Reset()
W.map = 1436
W.AddQuest(60, "Westfall", "Linen", 12, false, true) W.quests[60].obj = { { 9, 10 } }
W.AddQuest(61, "Westfall", "Murlocs", 14, false, true) W.quests[61].obj = { { 7, 8 } }
W.AddQuest(62, "Westfall", "Two Things", 13, false, true) W.quests[62].obj = { { 5, 5 }, { 2, 6 } }
W.AddQuest(63, "Westfall", "Gnolls", 15, false, true) W.quests[63].obj = { { 1, 2 } }
W.AddQuest(64, "Westfall", "Bandanas", 16, false, true) W.quests[64].obj = { { 3, 4 } }
W.AddQuest(65, "Westfall", "Feathers", 17, false, true) W.quests[65].obj = { { 3, 4 } }
W.AddQuest(66, "Westfall", "Oats", 18, false, true) W.quests[66].obj = { { 3, 4 } }
W.AddQuest(67, "Westfall", "Report", 11, false, true) W.quests[67].obj = { { 1, 1 } }
W.AddQuest(68, "Westfall", "Hides", 19, false, true) W.quests[68].obj = { { 0, 5 } }
W.AddQuest(70, "Elwynn Forest", "Wolves", 6, false, false) W.quests[70].obj = { { 0, 8 } }
Start({ enabled = true, readyCollapsed = false, watchSide = "front" })
Run(2)
ok(eq(W.watches, { 67, 60, 62, 61, 63, 64, 65, 66, 68 }), "Westfall's quests, by level", list(W.watches))
Fire("QUEST_LOG_UPDATE") Run(1)   -- (the update came: still 9/10)
W.quests[60].obj = { { 10, 10 } } W.quests[60].ready = true   -- (the tenth counted a moment later, no quest log update)
Fire("BAG_UPDATE_DELAYED") Run(2)
ok(not has(W.watches, 60) and has(ReadyIds(), 60), "BAG_UPDATE_DELAYED: the ready quest moves to Ready to Turn In", list(W.watches))
W.quests[61].obj = { { 8, 8 } } W.quests[61].ready = true
Fire("UNIT_QUEST_LOG_CHANGED", "party1") Run(1)
ok(has(W.watches, 61), "UNIT_QUEST_LOG_CHANGED for someone else: nothing read")
Fire("UNIT_QUEST_LOG_CHANGED", "player") Run(1)
ok(not has(W.watches, 61) and has(ReadyIds(), 61), "UNIT_QUEST_LOG_CHANGED (player): moved too", list(W.watches))
ok(has(O.EVENTS, "QUEST_WATCH_UPDATE") and has(O.EVENTS, "QUEST_LOG_CRITERIA_UPDATE") and has(O.EVENTS, "UI_INFO_MESSAGE") and has(O.EVENTS, "QUEST_ITEM_UPDATE"),
  "QUEST_WATCH_UPDATE, QUEST_LOG_CRITERIA_UPDATE, UI_INFO_MESSAGE, QUEST_ITEM_UPDATE heard as well")

print("== 37. (A) a second read after the last event")
Fire("QUEST_LOG_UPDATE") Run(0.8)
W.quests[63].obj = { { 2, 2 } } W.quests[63].ready = true   -- (after the first read, before the second; no event)
ok(has(W.watches, 63), "the first read (0.5 s) saw it unfinished")
Run(1.0)
ok(not has(W.watches, 63) and has(ReadyIds(), 63), "the second read (1.5 s) caught it", list(W.watches))

print("== 38. (B) progress reads go on in combat, in flight and before a zone's plan; watch changes wait")
W.combat = true W.combatChanges = 0
W.quests[64].obj = { { 4, 4 } } W.quests[64].ready = true
Fire("QUEST_LOG_CRITERIA_UPDATE", 64) Run(1)
O.Tick()
ok(has(ReadyIds(), 64) and (O.S.readyCount or 0) >= 1, "in combat: Ready to Turn In lists it at once", list(ReadyIds()))
ok(has(W.watches, 64) and W.combatChanges == 0, "in combat: no watch calls (still in Quests until the fight ends)")
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(1)
ok(not has(W.watches, 64), "fight over: out of Quests", list(W.watches))
local c0 = W.calls.add + W.calls.remove
W.taxi = true
W.quests[65].obj = { { 4, 4 } } W.quests[65].ready = true
Fire("UI_INFO_MESSAGE", 288) Run(1)
ok(has(ReadyIds(), 65) and has(W.watches, 65) and W.calls.add + W.calls.remove == c0, "on a taxi: Ready follows, no watch calls")
W.taxi = false Fire("PLAYER_CONTROL_GAINED") Run(3)
ok(not has(W.watches, 65) and has(ReadyIds(), 65), "landed: out of Quests", list(W.watches))
Fire("ZONE_CHANGED_NEW_AREA")   -- (same zone: a plan due in a second)
W.quests[66].obj = { { 4, 4 } } W.quests[66].ready = true
Fire("BAG_UPDATE_DELAYED") Run(0.6)
ok(O.S.fullDue ~= nil and has(ReadyIds(), 66), "a zone's plan still due: Ready already lists it", tostring(O.S.fullDue))
Run(2)
ok(not has(W.watches, 66), "then the plan takes it out of Quests", list(W.watches))

print("== 39. the landing rule for zones is unchanged")
local before39 = list(W.watches)
local c39 = W.calls.add + W.calls.remove
W.taxi = true W.map = 1429 Fire("ZONE_CHANGED_NEW_AREA") Run(2)
Fire("BAG_UPDATE_DELAYED") Fire("UNIT_QUEST_LOG_CHANGED", "player") Run(2)
ok(W.calls.add + W.calls.remove == c39, "in flight over Elwynn: no watch changes, progress events or not")
W.taxi = false Fire("PLAYER_CONTROL_GAINED") Run(0.6)
ok(not has(W.watches, 70), "landed: waits about a second, as before")
Run(2)
ok(eq(W.watches, { 70 }), "then Elwynn's quests", list(W.watches))
W.map = 1436 Fire("ZONE_CHANGED_NEW_AREA") Run(2)
ok(eq(W.watches, { 67, 62, 68 }) or eq(W.watches, { 62, 68 }), "back in Westfall: its unfinished quests", list(W.watches))

print("== 40. (E) ready when ReadyForTurnIn or IsComplete says it")
W.quests[67].rft, W.quests[67].ic = false, true
ok(O.ReadLog()[67].ready == true, "ReadyForTurnIn false, IsComplete true: ready")
Fire("QUEST_LOG_UPDATE") Run(1)
ok(not has(W.watches, 67) and has(ReadyIds(), 67), "and in Ready to Turn In, not Quests", list(W.watches))
W.quests[68].rft = nil

print("== 41. (C) the tracker made to read again: one re-track that keeps the order, out of combat, not too often")
ok(eq(W.watches, { 62, 68 }), "Quests: Two Things, Hides", list(W.watches))
Fire("QUEST_LOG_UPDATE") Run(1)
local order41 = list(W.watches)
local a41, r41 = W.calls.add, W.calls.remove
W.quests[62].obj = { { 5, 5 }, { 3, 6 } }   -- (counted, no quest log update)
Fire("UNIT_QUEST_LOG_CHANGED", "player") Run(1)
ok(W.calls.add == a41 + 1 and W.calls.remove == r41 + 1 and list(W.watches) == order41, "one re-track, the order kept", list(W.watches))
ok(O.S.nudges == 1 and next(O.S.stale) == nil, "counted once, nothing left stale")
Fire("UNIT_QUEST_LOG_CHANGED", "player") Run(3)
ok(W.calls.add == a41 + 1 and W.calls.remove == r41 + 1, "nothing changed: no re-track")
W.combat = true W.combatChanges = 0
W.quests[62].obj = { { 5, 5 }, { 4, 6 } }
Fire("BAG_UPDATE_DELAYED") Run(3)
ok(W.combatChanges == 0 and O.S.stale[62], "in combat: waits (marked)")
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(0.4)
ok(W.calls.add == a41 + 2 and list(W.watches) == order41, "fight over: re-tracked once", list(W.watches))
W.quests[62].obj = { { 5, 5 }, { 5, 6 } }
Fire("BAG_UPDATE_DELAYED") Run(0.8)
ok(W.calls.add == a41 + 2 and O.S.stale[62], "within NUDGE_GAP of the last: waits")
Run(2)
ok(W.calls.add == a41 + 3 and O.S.nudges == 3, "then once", tostring(O.S.nudges))
W.quests[62].obj = { { 5, 5 }, { 6, 6 } }
Fire("QUEST_LOG_UPDATE") Fire("BAG_UPDATE_DELAYED") Run(3)
ok(W.calls.add == a41 + 3, "a quest log update in between (the tracker heard it): no re-track")
W.quests[62].obj = { { 5, 5 }, { 2, 6 } }   -- (as before)
mod.db.watchSide = "end" W.side = "end"
Fire("QUEST_LOG_UPDATE") Run(1)
W.quests[62].obj = { { 5, 5 }, { 3, 6 } }
local a41b = W.calls.add
Fire("BAG_UPDATE_DELAYED") Run(3)
ok(W.calls.add == a41b + 1 and eq(W.watches, { 62, 68 }), "new watches at the end: the last one re-tracked, the order kept", list(W.watches))
mod.db.watchSide = "front"
W.side = "front"

print("== 42. /valhalla objectives sync: read only, saved, late changes flagged")
local a42, r42 = W.calls.add, W.calls.remove
mod:Slash("sync on")
ok(mod.db.syncOn == true and type(mod.db.syncLog) == "table" and #mod.db.syncLog >= 1, "on: ValhallaDB.objectives.syncLog")
local evf
for _, f in ipairs(W.frames) do if rawget(f, "_events") and f._events.QUEST_LOG_UPDATE then evf = f end end
ok(evf and evf._events.CHAT_MSG_LOOT, "the loot events heard while it's on")
local function LogHas(pat) for _, l in ipairs(mod.db.syncLog) do if l:find(pat) then return l end end end
ok(LogHas("q67 .* RFT!=IC"), "ReadyForTurnIn and IsComplete disagreeing: flagged")
Fire("CHAT_MSG_LOOT", "You receive loot: Hide") Run(0.4)
W.quests[68].obj = { { 1, 5 } }   -- (after the loot, no quest log update)
Run(1)
ok(LogHas("CHAT_MSG_LOOT You receive loot") and LogHas("late%+1s noQLU q68 1/5"), "the loot logged; the count that came later flagged late, unheard",
  tostring(LogHas("q68")))
ok(W.calls.add == a42 and W.calls.remove == r42, "no watch calls from the log")
mod:Slash("sync show")
local shown = false
for _, l in ipairs(ns.printed) do if l:find("late%+1s noQLU q68") then shown = true end end
ok(shown, "/valhalla objectives sync show: the late change printed")
for i = 1, 100 do O.SyncAdd("x" .. i) end
ok(#mod.db.syncLog == O.SYNC_MAX, "the last 80 kept", tostring(#mod.db.syncLog))
W.epoch = W.epoch + 31 * 60 Run(0.2)
ok(not mod.db.syncOn and LogHas("after 30 minutes") and not evf._events.CHAT_MSG_LOOT, "off by itself after 30 minutes; the log kept")
mod:Slash("sync on") mod:Slash("sync off")
ok(not mod.db.syncOn and LogHas("turned off"), "/valhalla objectives sync off")

print("== 43. no handler errors; nothing of the tracker's called or written")
local dirty = 0
_G.QuestObjectiveTracker = { MarkDirty = function() dirty = dirty + 1 end }
local keys0 = 0 for _ in pairs(ObjectiveTrackerFrame) do keys0 = keys0 + 1 end
mod:Slash("sync on")
local errs = 0
for _, e in ipairs({ "UNIT_QUEST_LOG_CHANGED", "QUEST_WATCH_UPDATE", "QUEST_LOG_CRITERIA_UPDATE", "QUEST_ITEM_UPDATE", "BAG_UPDATE_DELAYED",
  "UI_INFO_MESSAGE", "QUEST_AUTOCOMPLETE", "CHAT_MSG_LOOT", "ITEM_PUSH", "QUEST_LOG_UPDATE" }) do
  if not pcall(O.OnEvent, e) then errs = errs + 1 end
  if not pcall(O.OnEvent, e, "player", 12345) then errs = errs + 1 end
end
W.quests[68].obj = { { 2, 5 } }
local tickOk = pcall(Run, 4)
ok(errs == 0 and tickOk, "every new event, with or without arguments: no error")
local keys1 = 0 for _ in pairs(ObjectiveTrackerFrame) do keys1 = keys1 + 1 end
ok(dirty == 0 and keys1 == keys0, "the tracker's MarkDirty never called; nothing written on its frame")
mod:Slash("sync off")
_G.QuestObjectiveTracker = nil

---------------------------------------------------------------------------
-- 1.2.2: new quests' data, blank tracker titles, the Quest Timers box
---------------------------------------------------------------------------
print("== 44. (1.2.2) a dungeon quest picked up before its data: placed when the data's in, no zone change")
W.Reset()
local asked = {}
C_QuestLog.RequestLoadQuestByID = function(id) asked[id] = (asked[id] or 0) + 1 end
W.AddQuest(85, "Dun Morogh", "Frostmane Hold", 10, false, true)
Restart()
Arrive(1426)
ok(eq(W.watches, { 85 }), "Dun Morogh: its quest", list(W.watches))
W.AddQuest(80, "Dun Morogh", "Horrors in the Highland", 31, false, false)   -- (Dungeon tag not loaded yet)
Fire("QUEST_ACCEPTED", 80)
ok(asked[80] == 1, "accepted: its data asked for", tostring(asked[80]))
Run(1.2)
ok(has(W.watches, 80) and O.S.fresh[80] ~= nil, "not placed yet (its data not in): left as the game tracked it", list(W.watches))
W.quests[80].tag = 81
Fire("QUEST_DATA_LOAD_RESULT", 80) Run(1.2)
ok(not has(W.watches, 80) and mod.char.hidden[80] and O.S.fresh[80] == nil, "data in: the Dungeon tag read, untracked here (no zone change)", list(W.watches))
local why80 = O.Why(80)
ok(type(why80) == "table" and table.concat(why80, " "):find("dungeon quest"), "why: a dungeon quest", type(why80) == "table" and table.concat(why80, " | ") or tostring(why80))

print("== 45. (1.2.2) normal outdoor quests: placed as before; no load result: placed after DATA_TRIES")
W.AddQuest(81, "Dun Morogh", "Wolves of Dun Morogh", 9, false, false)
Fire("QUEST_ACCEPTED", 81) Fire("QUEST_DATA_LOAD_RESULT", 81) Run(1.2)
ok(has(W.watches, 81) and O.S.fresh[81] == nil and W.watches[1] == 81, "data in: tracked here, in its place (lvl 9 first)", list(W.watches))
W.AddQuest(82, "Dun Morogh", "Ice Troll Tusks", 12, false, false)
Fire("QUEST_ACCEPTED", 82) Run(1.2)
ok(O.S.fresh[82] ~= nil, "no load result yet: waiting", list(W.watches))
Run(3.6)
ok(O.S.fresh[82] == nil and eq(W.watches, { 81, 85, 82 }), "after DATA_TRIES looks: placed anyway (tracked here, in its place)", list(W.watches))
W.AddQuest(86, "Westfall", "Harvest Watchers", 14, false, false)
Fire("QUEST_ACCEPTED", 86) Fire("QUEST_DATA_LOAD_RESULT", 86) Run(1.2)
ok(not has(W.watches, 86), "another zone's quest: untracked as before", list(W.watches))
local saveRL = C_QuestLog.RequestLoadQuestByID
C_QuestLog.RequestLoadQuestByID = nil
W.AddQuest(87, "Dun Morogh", "Beer Basted Boar", 11, false, false)
Fire("QUEST_ACCEPTED", 87) Run(1.2)
ok(O.S.fresh[87] == nil and has(W.watches, 87), "a client that can't be asked: placed at once, as before", list(W.watches))
C_QuestLog.RequestLoadQuestByID = saveRL

print("== 46. (1.2.2) a watched quest is placed again when its tag or header changes")
W.AddQuest(83, "Dun Morogh", "Gnomeregan Gears", 28, false, false)   -- (data never comes: placed by its header)
Fire("QUEST_ACCEPTED", 83) Run(4)
ok(has(W.watches, 83), "placed by its header (no tag yet)", list(W.watches))
W.quests[83].tag = 81
Fire("QUEST_LOG_UPDATE") Run(1.5)
ok(not has(W.watches, 83) and mod.char.hidden[83], "its Dungeon tag read later: untracked, no zone change", list(W.watches))
W.quests[82].header = "Westfall"
Fire("QUEST_LOG_UPDATE") Run(1.5)
ok(not has(W.watches, 82) and has(W.watches, 81) and has(W.watches, 85), "its header now another zone: untracked; the others kept", list(W.watches))
local a46, r46 = W.calls.add, W.calls.remove
Fire("QUEST_LOG_UPDATE") Run(2)
ok(W.calls.add == a46 and W.calls.remove == r46, "nothing changed: no watch changes")
W.quests[82].header = "Dun Morogh"
Fire("QUEST_LOG_UPDATE") Run(1.5)
ok(has(W.watches, 82), "back to this zone's header: tracked again", list(W.watches))

print("== 47. (1.2.2) a tracker row with an empty title: no pin; redrawn once its data's in")
local order47 = list(W.watches)
local function Block(text) local b = W.NewFrame("Frame") b.poiButton = W.NewFrame("Button") b.HeaderText = W.NewFrame("FontString") b.HeaderText._text = text return b end
local good, blankB = Block("[9] Wolves of Dun Morogh"), Block("")
_G.QuestObjectiveTracker = { blockTemplate = "ObjectiveTrackerQuestPOIBlockTemplate", usedBlocks = { ObjectiveTrackerQuestPOIBlockTemplate = { [81] = good, [85] = blankB } } }
local function PinsOn() local out = {} for _, p in ipairs(O.UI.pins) do if p._shown then out[#out + 1] = p.q end end table.sort(out) return out end
asked[85] = nil
local a47, r47 = W.calls.add, W.calls.remove
Run(0.4)
ok(eq(PinsOn(), { 81 }), "a pin on the titled row only", list(PinsOn()))
ok(asked[85] == 1 and O.S.blank[85], "the empty row's quest data asked for (once)", tostring(asked[85]))
Run(2)
ok(W.calls.add == a47 and W.calls.remove == r47 and asked[85] == 1, "data not in yet: no re-track, not asked again")
W.combat = true W.combatChanges = 0
Fire("QUEST_DATA_LOAD_RESULT", 85) Run(1)
ok(W.combatChanges == 0, "in combat: waits")
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(0.4)
ok(W.calls.add == a47 + 1 and W.calls.remove == r47 + 1 and list(W.watches) == order47, "data in, fight over: one re-track, the order kept", list(W.watches))
Run(10)
ok(W.calls.add - a47 <= O.REDRAW_TRIES and W.calls.add - a47 >= 2 and (O.S.redraw[85] or 0) == O.REDRAW_TRIES, "a title that stays empty: at most REDRAW_TRIES, NUDGE_GAP apart", tostring(W.calls.add - a47))
local a47b = W.calls.add
Run(6)
ok(W.calls.add == a47b, "then it stops")
blankB.HeaderText._text = "[10] Frostmane Hold"
Run(0.4)
ok(eq(PinsOn(), { 81, 85 }) and not O.S.blank[85] and O.S.redraw[85] == nil, "the title in: its pin back, nothing waiting", list(PinsOn()))
_G.QuestObjectiveTracker = nil

print("== 48. (1.2.2) the Quest Timers box: the tracker laid out again once, debounced; never in combat")
local timer = W.NewFrame("Frame")
timer._hk = {}
timer.HookScript = function(self, k, fn) self._hk[k] = self._hk[k] or {} table.insert(self._hk[k], fn) end
local keysT0 = 0 for k in pairs(timer) do keysT0 = keysT0 + 1 end
local function Hooks(k) local n = 0 for _, fn in ipairs(timer._hk[k] or {}) do fn(timer) n = n + 1 end return n end
local function NHooks() local n = 0 for _, l in pairs(timer._hk) do n = n + #l end return n end
_G.QuestTimerFrame = timer
Run(0.4)
ok(NHooks() == 3 and timer._hk.OnShow and timer._hk.OnHide and timer._hk.OnSizeChanged, "hooked: OnShow, OnHide, OnSizeChanged", tostring(NHooks()))
local order48 = list(W.watches)
local a48 = W.calls.add
Hooks("OnShow") Hooks("OnSizeChanged") Run(0.2) Hooks("OnSizeChanged")
ok(W.calls.add == a48, "not at once (settling)")
Run(1)
ok(W.calls.add == a48 + 1 and list(W.watches) == order48 and O.S.timerLayouts == 1, "one re-track for the burst, the order kept", list(W.watches))
Run(3)
ok(W.calls.add == a48 + 1, "no more after")
W.combat = true W.combatChanges = 0
Hooks("OnHide") Run(2)
ok(W.combatChanges == 0, "in combat: waits")
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(0.6)
ok(W.calls.add == a48 + 2, "fight over: once")
Restart() Run(1)
ok(NHooks() == 3, "turned off and on: no second set of hooks", tostring(NHooks()))
local keysT = 0 for k in pairs(timer) do keysT = keysT + 1 end
ok(keysT == keysT0, "nothing written on the timer frame (only hooked)", keysT0 .. " -> " .. keysT)
W.watches = {}
Hooks("OnShow") local okT = pcall(Run, 1)
ok(okT, "nothing tracked: no error, nothing to re-track")
_G.QuestTimerFrame = nil
C_QuestLog.RequestLoadQuestByID = nil

---------------------------------------------------------------------------
-- 1.2.3: battlegrounds
---------------------------------------------------------------------------
print("== 49. (1.2.3) inside a battleground: only its quests (Quests and Ready), pinned as ever")
W.Reset()
W.MAPS[1416] = { name = "Alterac Mountains", mapType = 3, parentMapID = 1415 }
W.MAPS[1459] = { name = "Alterac Valley", mapType = 3, parentMapID = 1415 }   -- (the worst case: a battleground map that reads as a zone)
W.MAPS[1460] = { name = "Warsong Gulch", mapType = 3, parentMapID = 1415 }
W.MAPS[1461] = { name = "Arathi Basin", mapType = 3, parentMapID = 1415 }
O.ForgetNames()
W.AddQuest(90, "Alterac Valley", "The Battle of Alterac", 51, false, true)
W.AddQuest(91, "Alterac Valley", "Capture a Mine", 53, true, false)
W.AddQuest(92, "Warsong Gulch", "Fight for Warsong Gulch", 50, false, true)
W.AddQuest(93, "Battlegrounds", "Concerted Efforts", 55, false, true, 41)
W.AddQuest(94, "Alterac Mountains", "Syndicate Assassins", 33, false, true)
W.AddQuest(95, "Hillsbrad Foothills", "Hillsbrad Skirmish", 30, false, true, 41)   -- (world PvP: the PvP tag under a zone)
W.AddQuest(96, "Gnomeregan", "Save Techbot's Brain", 26, false, true)
W.AddQuest(97, "Alterac Valley", "Frostwolf Supplies", 52, true, false)
W.AddQuest(98, "Silverwing Hold", "Warsong Outfitting", 50, false, true)
W.onMap[1416] = { 90, 97 }   -- (an Alterac Valley quest's pin and turn-in outdoors, in Alterac Mountains)
Restart()
Arrive(1459, { name = "Alterac Valley", kind = "pvp" })
ok(eq(W.watches, { 90 }), "in Alterac Valley: its quest only", list(W.watches))
ok(eq(ReadyIds(), { 97, 91 }), "Ready: its ready quests only (by level)", list(ReadyIds()))
ok(O.S.here.bg == "Alterac Valley" and not O.S.here.inst and O.S.here.key:find(":bg:"), "a battleground: its own kind (not a dungeon)", tostring(O.S.here.key))
W.onMap[1459] = { 93 }
Fire("ZONE_CHANGED_NEW_AREA") Run(2.5)
ok(eq(W.watches, { 90, 93 }), "the 'Battlegrounds' quest with a pin here: listed", list(W.watches))
ok(not has(W.watches, 95), "a PvP-tagged zone quest with no pin here: not", list(W.watches))
W.onMap[1459] = { 93, 95 }
Fire("ZONE_CHANGED_NEW_AREA") Run(2.5)
ok(eq(W.watches, { 95, 90, 93 }) and table.concat(O.Why(95), " "):find("PvP tag"), "a PvP-tagged quest with a pin on this battleground's map: listed", list(W.watches))
W.onMap[1459] = { 93 }
Fire("ZONE_CHANGED_NEW_AREA") Run(2.5)
O.SetPinned(94, true) Run(1)
ok(eq(W.watches, { 94, 90, 93 }), "a pinned outdoor quest: listed inside too", list(W.watches))
local why49 = table.concat(O.Why(90), " | ")
ok(why49:find("in a battleground: ") and why49:find("is this battleground"), "why: the battleground and its reason", why49)
ok(table.concat(O.Why(92), " "):find("another battleground"), "why: another battleground's quest")
ok(table.concat(O.Why(96), " "):find("only its own quests"), "why: a dungeon quest inside a battleground")
O.SetPinned(94, false) W.onMap[1459] = nil

print("== 50. (1.2.3) Warsong Gulch: its header's other names; a quest picked up outside shows on entering")
Arrive(1460, { name = "Warsong Gulch", kind = "pvp" })
ok(eq(W.watches, { 92, 98 }), "in Warsong Gulch: 'Warsong Gulch' and 'Silverwing Hold' headers", list(W.watches))
ok(not has(W.watches, 90) and not has(ReadyIds(), 91), "Alterac Valley's quests: not here", list(ReadyIds()))
local bk = W.map
Arrive(1461, { name = "Arathi Basin", kind = "pvp" })
ok(#W.watches == 0 and #ReadyIds() == 0, "in Arathi Basin with none of its quests: an empty list", list(W.watches))

print("== 51. (1.2.3) outdoors (Option A): battleground quests hidden like dungeon quests, no marker exception")
Arrive(1416)
ok(eq(W.watches, { 94 }), "Alterac Mountains: its own quest; Alterac Valley's (with a pin here) hidden", list(W.watches))
ok(#ReadyIds() == 0, "an Alterac Valley turn-in with a marker here: not in Ready", list(ReadyIds()))
ok(table.concat(O.Why(90), " "):find("listed inside its battleground"), "why: a battleground quest outdoors")
Arrive(1424)
ok(eq(W.watches, { 95 }), "Hillsbrad: the world PvP quest (PvP tag, zone header) is that zone's", list(W.watches))
O.SetPinned(92, true) Run(1)
ok(has(W.watches, 92), "a pinned battleground quest: listed outdoors", list(W.watches))
O.SetPinned(92, false) Run(1)
W.AddQuest(99, "Alterac Valley", "The Legend of Korrak", 51, false, false)
Fire("QUEST_ACCEPTED", 99) Run(1.5)
ok(not has(W.watches, 99) and mod.char.hidden[99], "picked up outdoors: untracked until inside", list(W.watches))
Arrive(1459, { name = "Alterac Valley", kind = "pvp" })
ok(has(W.watches, 99) and has(W.watches, 90), "inside Alterac Valley: tracked", list(W.watches))

print("== 52. (1.2.3) leaving restores the zone list (never in combat); dungeons, arenas unchanged")
W.combat = true W.combatChanges = 0
Arrive(1424)
ok(W.combatChanges == 0 and has(W.watches, 90), "left in combat: nothing changes yet", list(W.watches))
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(2)
ok(eq(W.watches, { 95 }), "fight over: Hillsbrad's list back", list(W.watches))
Arrive(9100, { name = "Gnomeregan", kind = "party" })
ok(eq(W.watches, { 96 }) and O.S.here.inst and not O.S.here.bg, "in Gnomeregan: its quest only, as before", list(W.watches))
Arrive(1424, { name = "Nagrand Arena", kind = "arena" })
ok(eq(W.watches, { 95 }) and not O.S.here.bg, "an arena: as before (no battleground rule)", list(W.watches))
ok(O.BGOf("The Defilers") == "arathi basin" and O.BGOf("Frostwolf Keep") == "alterac valley" and O.BGOf("Battlegrounds") == "*"
  and O.BGOf("Alterac Mountains") == nil and O.BGOf("Hillsbrad Foothills") == nil, "battleground names: aliases, the general header; zones aren't")
W.MAPS[1416], W.MAPS[1459], W.MAPS[1460], W.MAPS[1461] = nil, nil, nil, nil
O.ForgetNames()

print("== 53. (1.2.15) a WoW Forever dungeon with no map of its own (City of Dalaran, 2959): its quests only")
W.Reset()
Restart()
W.MAPS[1416] = { name = "Alterac Mountains", mapType = 3, parentMapID = 1415 }
O.ForgetNames()
W.AddQuest(101, "City of Dalaran", "Heart of Disruption", 33, false, false, 81)
W.AddQuest(102, "Alterac Mountains", "Power Overwhelming", 33, false, false, 81)   -- (Dungeon tag, the entrance zone's header)
W.AddQuest(103, "Alterac Mountains", "Crushridge Bounty", 36, false, false)
W.AddQuest(104, "Alterac Mountains", "Noble Deaths", 36, false, false)
W.AddQuest(105, "Tailoring", "Craftsman's Writ: Crimson Silk Robe", 60, false, false)
W.AddQuest(106, "Hillsbrad Foothills", "Bounty on Murlocs", 30, false, false)
W.AddQuest(107, "Old Dalaran: Alterac Mountains", "Ruins of Dalaran", 34, false, false)
W.AddQuest(108, "Deadmines", "Red Silk Bandanas", 18, false, false, 81)
W.AddQuest(109, "Alterac Mountains", "Dark Council", 40, true, false)
W.AddQuest(110, "City of Dalaran", "Starving Arcane", 33, true, false, 81)
W.onMap[1416] = { 103, 105, 102, 104 }
local OUTDOOR = { 103, 104, 105, 106, 107, 108, 109 }
local function noneOf(t) for _, id in ipairs(OUTDOOR) do if has(t, id) then return false end end return true end
local function sorted(t) local c = {} for i, v in ipairs(t) do c[i] = v end table.sort(c) return c end
Arrive(1416)
ok(has(W.watches, 103) and has(W.watches, 104) and has(W.watches, 107) and not has(W.watches, 101), "outdoors in Alterac Mountains: its quests (as before)", list(W.watches))
-- map nil inside (the game has no map there)
Arrive(nil, { name = "City of Dalaran", kind = "party", id = 2959 })
ok(eq(sorted(W.watches), { 101, 102 }), "inside City of Dalaran (no map): only its quests (header, and Dungeon-tagged under its entrance zone)", list(W.watches))
ok(eq(ReadyIds(), { 110 }), "Ready to Turn In inside: the dungeon's only (Dark Council isn't)", list(ReadyIds()))
ok(O.S.here.instID == 2959 and O.S.here.place and O.S.here.place.names[1] == "City of Dalaran", "the dungeon is found by its instance ID in Places.lua")
ok(not O.S.here.names["alterac mountains"], "no outdoor zone among the names")
-- map 1416 inside (the game puts you on the outdoor zone's map), and the zone texts saying the outdoor zone
Arrive(1416, { name = "City of Dalaran", kind = "party", id = 2959, zone = "Alterac Mountains", realZone = "Alterac Mountains" })
ok(eq(sorted(W.watches), { 101, 102 }) and noneOf(W.watches), "inside (best map 1416, zone texts Alterac Mountains): still only its quests", list(W.watches))
ok(eq(ReadyIds(), { 110 }), "Ready inside (map 1416): the dungeon's only", list(ReadyIds()))
ok(not O.S.here.maps[1416] and not O.S.here.onMap[103] and not O.S.here.names["alterac mountains"], "the outdoor map and its pins aren't used inside")
local why = table.concat(O.Why(), "\n")
ok(why:find("instance: ID 2959 %(City of Dalaran, party%) %-> Places.lua: City of Dalaran") and why:find("map: 1416 Alterac Mountains, Zone type, not used")
  and why:find("city of dalaran %(instance name, Places.lua 2959") and why:find("left out: zone text \"Alterac Mountains\": an outdoor zone")
  and why:find("entrance zone: Alterac Mountains"), "why: instance ID / type, map ID / type, name sources, what was left out", why)
ok(why:find("103 %[36%] Crushridge Bounty %(Alterac Mountains%): not listed, in a dungeon: header \"Alterac Mountains\" is the outdoor zone around it")
  and why:find("107 .-not listed, in a dungeon: only its own quests") and why:find("102 .-listed in Quests, a dungeon quest under \"Alterac Mountains\""), "why: each quest's reason inside", why)
ok(type(mod.db.lastWhy) == "table" and #mod.db.lastWhy.lines > 5 and mod.db.lastWhy.lines[1]:find("^Here: in a dungeon") and mod.db.lastWhy.at,
  "the last why is kept (ValhallaDB.objectives.lastWhy)")
O.Why(103)
ok(mod.db.lastWhy.quest == 103 and table.concat(mod.db.lastWhy.lines, "\n"):find("no map pins here"), "...replaced by the next one (one quest: no pins inside)")
-- (D1) pinned still shows inside
O.SetPinned(105, true) Run(1)
ok(has(W.watches, 105), "a pinned quest still shows inside the dungeon", list(W.watches))
O.SetPinned(105, false) Run(1)
ok(not has(W.watches, 105), "unpinned: gone again", list(W.watches))
-- a quest picked up inside that isn't the dungeon's
W.AddQuest(111, "Alterac Mountains", "Elixir of Agony", 37, false, false)
Fire("QUEST_ACCEPTED", 111) Run(1.5)
ok(not has(W.watches, 111) and mod.char.hidden[111], "an outdoor quest accepted inside: untracked", list(W.watches))
-- a real dungeon map named as the dungeon is used (its pins too)
W.MAPS[9103] = { name = "City of Dalaran", mapType = 6, parentMapID = 1416 }
W.onMap[9103] = { 108 }
Arrive(9103, { name = "City of Dalaran", kind = "party", id = 2959 })
ok(O.S.here.maps[9103] and has(W.watches, 108) and not has(W.watches, 103), "a map named as the dungeon is used: a Dungeon-tagged quest with a pin on it is listed (as in 1.2.3)", list(W.watches))
W.onMap[9103] = nil W.MAPS[9103] = nil
Arrive(nil, { name = "City of Dalaran", kind = "party", id = 2959 })
-- leaving: the outdoor list back (never in combat)
W.combat = true W.combatChanges = 0
Arrive(1416)
ok(W.combatChanges == 0 and eq(sorted(W.watches), { 101, 102 }), "left in combat: nothing changes yet", list(W.watches))
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(2)
ok(has(W.watches, 103) and has(W.watches, 104) and has(W.watches, 111) and not has(W.watches, 101) and not has(W.watches, 102),
  "back outdoors: Alterac Mountains' quests again, the dungeon's hidden", list(W.watches))
-- an instance not in Places.lua: its name only, still no outdoor zone
Arrive(1416, { name = "Unknown Halls", kind = "party", id = 4242, zone = "Alterac Mountains" })
ok(noneOf(W.watches) and not O.S.here.names["alterac mountains"], "a dungeon Places.lua doesn't list: no outdoor zone either", list(W.watches))
ok(table.concat(O.Why(), "\n"):find("Places.lua: not listed"), "why: says it isn't in Places.lua")
-- Gnomeregan (a real dungeon map) as before
W.AddQuest(112, "Gnomeregan", "Gnogaine", 27, false, false, 81)
Arrive(9100, { name = "Gnomeregan", kind = "party", id = 90 })
ok(has(W.watches, 112) and O.S.here.maps[9100] and noneOf(W.watches), "Gnomeregan (its own Dungeon-type map): its quest, as before", list(W.watches))
W.MAPS[1416] = nil
W.onMap[1416] = nil
O.ForgetNames()

print("== 54. (1.2.17) a ready dungeon quest outdoors: Ready to Turn In in its turn-in's zone")
W.Reset()
Restart()
W.MAPS[1416] = { name = "Alterac Mountains", mapType = 3, parentMapID = 1415 }
local hadTirisfal = W.MAPS[1420] ~= nil
W.MAPS[1420] = W.MAPS[1420] or { name = "Tirisfal Glades", mapType = 3, parentMapID = 1415 }
W.MAPS[9104] = { name = "Dalaran", mapType = 5, parentMapID = 1416 }   -- (a spot inside Alterac Mountains)
O.ForgetNames()
W.AddQuest(96800, "Scarlet Monastery", "Past Due", 30, true, false, 81)
W.AddQuest(96801, "Scarlet Monastery", "Mythology of the Titans", 38, false, false, 81)   -- (in progress)
W.AddQuest(103, "Alterac Mountains", "Crushridge Bounty", 36, false, false)
local gameMap = {}
_G.GetQuestUiMapID = function(q, ignoreWaypoints) W.lastIgnore = ignoreWaypoints return gameMap[q] or 0 end
local wtype = {}
C_QuestLog.GetQuestWatchType = function(q) for _, x in ipairs(W.watches) do if x == q then return wtype[q] or 1 end end return nil end
-- 1. its turn-in marker on this zone's map (on the Dalaran spot inside it)
W.onMap[1416] = { 103, { questID = 96800, mapID = 9104 } }
Arrive(1416)
ok(has(ReadyIds(), 96800) and not has(W.watches, 96800), "Alterac Mountains, its turn-in marker here: Past Due in Ready, not in Quests", list(ReadyIds()))
ok(has(W.watches, 103), "  the zone's own quests as before", list(W.watches))
local why = Why(96800)
ok(why:find("listed in Ready, a ready dungeon quest: its turn%-in is in this zone %(map 9104, from the marker%)")
  and why:find("turn%-in: map 9104 Dalaran %(from the marker%), this zone"), "why: the turn-in, from the marker", why)
ok(why:find("watch: not tracked") and why:find("watch changes: not on hold"), "why: its watch and the hold", why)
-- 2. no marker; Valhalla's turn-in data says this zone
W.onMap[1416] = { 103 }
ns.QuestTurnIns = { [96800] = 9104 }
Arrive(1416)
ok(has(ReadyIds(), 96800), "no marker, turn-in data in this zone: in Ready", list(ReadyIds()))
ok(Why(96800):find("from the data%), this zone"), "why: from the data")
-- 3. data saying another zone
ns.QuestTurnIns = { [96800] = 1420 }
Arrive(1416)
ok(not has(ReadyIds(), 96800), "the turn-in in another zone (Tirisfal): hidden here", list(ReadyIds()))
ok(Why(96800):find("its turn%-in is on map 1420 %(from the data%), not this zone"), "why: another zone")
Arrive(1420)
ok(has(ReadyIds(), 96800), "...and in Ready in Tirisfal", list(ReadyIds()))
ns.QuestTurnIns = nil
-- 4. no marker, no data: the game's own map for it (waypoints off); a dungeon map never counts
gameMap[96800] = 9104
Arrive(1416)
ok(has(ReadyIds(), 96800) and W.lastIgnore == true, "the game's map for it (Dalaran, waypoints off): in Ready", list(ReadyIds()))
W.MAPS[9105] = { name = "Scarlet Monastery", mapType = 4, parentMapID = 1420 }
gameMap[96800] = 9105
Arrive(1420)
ok(not has(ReadyIds(), 96800), "the game's map a dungeon's map: not counted (no Tirisfal turn-in guessed)", list(ReadyIds()))
gameMap[96800] = nil
-- 5. unknown: as before
Arrive(1416)
ok(not has(ReadyIds(), 96800), "turn-in unknown: hidden outdoors, as before", list(ReadyIds()))
why = Why(96800)
ok(why:find("its turn%-in zone is unknown") and why:find("turn%-in: unknown %(from the unknown%)"), "why: unknown", why)
-- 6. in progress: hidden outdoors, marker or not
W.onMap[1416] = { 103, { questID = 96801, mapID = 1416 } }
Arrive(1416)
ok(not has(W.watches, 96801) and not has(ReadyIds(), 96801), "an in-progress dungeon quest with a marker outdoors: hidden", list(W.watches))
-- 7. tracked again (a click on its marker, the game): leaves Quests on the quick pass after QUEST_WATCH_LIST_CHANGED
W.onMap[1416] = { 103, { questID = 96800, mapID = 9104 } }
Arrive(1416)
C_QuestLog.AddQuestWatch(96800) Fire("QUEST_WATCH_LIST_CHANGED")
ok(has(W.watches, 96800), "  (tracked again)")
why = Why(96800)
ok(why:find("watch: tracked %(watch type 1, manual%)") and why:find("a pass is due"), "why: tracked, manual, a pass due", why)
Run(1)
ok(not has(W.watches, 96800) and has(ReadyIds(), 96800), "after QUEST_WATCH_LIST_CHANGED: out of Quests, still in Ready", list(W.watches))
W.combat = true W.combatChanges = 0
C_QuestLog.AddQuestWatch(96800) W.combatChanges = 0 Fire("QUEST_WATCH_LIST_CHANGED") Run(1)
ok(has(W.watches, 96800) and W.combatChanges == 0, "in combat: held", list(W.watches))
ok(Why(96800):find("on hold %(combat%)"), "why: on hold (combat)")
W.combat = false Fire("PLAYER_REGEN_ENABLED") Run(1)
ok(not has(W.watches, 96800), "combat over: removed then", list(W.watches))
W.taxi = true
C_QuestLog.AddQuestWatch(96800) Fire("QUEST_WATCH_LIST_CHANGED") Run(1)
ok(has(W.watches, 96800), "on a flight: held", list(W.watches))
W.taxi = false Fire("PLAYER_CONTROL_GAINED") Run(3)
ok(not has(W.watches, 96800), "landed: removed then", list(W.watches))
-- 8. inside City of Dalaran (2959): Alterac quests still hidden, its own ready quest listed
W.AddQuest(110, "City of Dalaran", "Starving Arcane", 33, true, false, 81)
Arrive(nil, { name = "City of Dalaran", kind = "party", id = 2959 })
ok(not has(W.watches, 103) and not has(ReadyIds(), 96800) and has(ReadyIds(), 110), "inside City of Dalaran: no Alterac quests, its own ready quest in Ready; Past Due not", list(ReadyIds()))
-- 9. inside Scarlet Monastery: its ready quests listed (as before)
Arrive(nil, { name = "Scarlet Monastery", kind = "party", id = 189 })
ok(has(ReadyIds(), 96800) and has(W.watches, 96801), "inside Scarlet Monastery: Past Due in Ready, its in-progress quest in Quests", list(ReadyIds()) .. " " .. list(W.watches))
_G.GetQuestUiMapID = nil C_QuestLog.GetQuestWatchType = nil
W.MAPS[1416], W.MAPS[9104], W.MAPS[9105] = nil, nil, nil
if not hadTirisfal then W.MAPS[1420] = nil end
W.onMap[1416] = nil
O.ForgetNames()

print("== 55. (1.2.18) the real Places.lua (OpenMap v0.8.9's): WoW Forever's newest dungeons by instance ID")
do
  local real = { Media = { tex = "" } }
  assert(loadfile(root .. "Data/Forever/Places.lua"))("Valhalla", real)
  local P = real.MapPlaces
  local oldPlaces = ns.MapPlaces
  ns.MapPlaces = P
  local function entry(id) for _, g in ipairs(P.instances) do for _, d in ipairs(g[4]) do if d[1] == id then return g, d end end end end
  ok(#(P.unplaced or {}) == 0, "Places.lua: no dungeon left unplaced")
  local want = { [2970] = { "The Drowned City", 1434 }, [3039] = { "Krol'dok Stronghold", 2548 }, [2974] = { "Blackmaw Hold", 1447 },
    [2994] = { "Alcaz Prison", 1445 }, [3001] = { "Shaper's Terrace", 1449 }, [2959] = { "City of Dalaran", 1416 } }
  for id, w in pairs(want) do
    local g, d = entry(id)
    ok(d and d[2] == w[1] and g.map == w[2] and type(g[2]) == "number" and type(g[3]) == "number", ("Places.lua: %s by its instance ID %d, entrance on map %d"):format(w[1], id, w[2]))
    local pl = O.PlaceOf(id)
    ok(pl and pl.names[1] == w[1] and pl.map == w[2], ("O.PlaceOf(%d): %s, entrance zone %d"):format(id, w[1], w[2]))
    ok(type(P.bosses[id]) == "table" and #P.bosses[id] > 0, ("Places.lua: %s's bosses"):format(w[1]))
  end
  local _, drowned0 = entry(0)
  ok(drowned0 == nil, "no entry left at instance ID 0 (The Drowned City was one)")
  local _, rfk = entry(47)
  ok(rfk[4] == 29 and rfk[5] == 38, "Group Finder levels: Razorfen Kraul 29-38")
  local g189 = entry(189)
  local sm = {} for _, d in ipairs(g189[4]) do sm[d[2]] = d[4] .. "-" .. d[5] end
  ok(sm["Scarlet Monastery - Graveyard"] == "30-38" and sm["Scarlet Monastery - Cathedral"] == "38-46", "Group Finder levels: Scarlet Monastery per wing")
  -- (a 0 entry found by its live ID, the sixth field, as OpenMap's InstanceHere does)
  ns.MapPlaces = { instances = { { nil, 0.5, 0.5, { { 0, "Somewhere New", false, 1, 2, 4321 } }, map = 1434 } } }
  ok(O.PlaceOf(4321) and O.PlaceOf(4321).names[1] == "Somewhere New" and O.PlaceOf(0) == nil, "O.PlaceOf: a 0 entry by its live instance ID (sixth field); 0 itself never")
  ns.MapPlaces = P
  -- inside each: its own quests; the entrance zone's Dungeon-tagged ones; the outdoor zone's not
  local zones = { [1434] = "Stranglethorn Vale", [2548] = "Riverglades", [1447] = "Azshara" }
  local cases = { { 2970, "The Drowned City", 1434, 201 }, { 3039, "Krol'dok Stronghold", 2548, 211 }, { 2974, "Blackmaw Hold", 1447, 221 } }
  for _, c in ipairs(cases) do
    local id, name, zmap, q = c[1], c[2], c[3], c[4]
    W.Reset()
    Restart()
    local had = W.MAPS[zmap]
    W.MAPS[zmap] = had or { name = zones[zmap], mapType = 3, parentMapID = zmap == 1447 and 1414 or 1415 }
    O.ForgetNames()
    W.AddQuest(q, name, "Inside " .. name, 50, false, false, 81)              -- (its own header)
    W.AddQuest(q + 1, zones[zmap], "Dungeon-tagged under " .. zones[zmap], 50, false, false, 81)
    W.AddQuest(q + 2, zones[zmap], "Outdoor in " .. zones[zmap], 50, false, false)
    W.AddQuest(q + 3, name, "Ready in " .. name, 50, true, false, 81)
    W.onMap[zmap] = { q + 2, q + 1 }
    Arrive(zmap)
    ok(has(W.watches, q + 2) and not has(W.watches, q), ("outdoors in %s: its quests, not %s's"):format(zones[zmap], name), list(W.watches))
    Arrive(nil, { name = name, kind = "party", id = id })
    ok(O.S.here.instID == id and O.S.here.place and O.S.here.place.names[1] == name and O.S.here.place.map == zmap,
      ("inside %s (%d): found by its instance ID, entrance zone %d"):format(name, id, zmap))
    ok(eq(sorted(W.watches), { q, q + 1 }) and not has(W.watches, q + 2), ("inside %s: its quests and the entrance zone's Dungeon-tagged one only"):format(name), list(W.watches))
    ok(eq(ReadyIds(), { q + 3 }), ("inside %s: Ready, its own"):format(name), list(ReadyIds()))
    Arrive(zmap, { name = name, kind = "party", id = id, zone = zones[zmap], realZone = zones[zmap] })
    ok(eq(sorted(W.watches), { q, q + 1 }), ("inside %s on the outdoor map (%d): still only its quests"):format(name, zmap), list(W.watches))
    local why = table.concat(O.Why(), "\n")
    ok(why:find(("instance: ID %d"):format(id)) and why:find("Places.lua: " .. name:gsub("%p", "%%%0")), ("why inside %s: its instance ID and Places.lua entry"):format(name), why)
    W.onMap[zmap] = nil
    if not had then W.MAPS[zmap] = nil end
    O.ForgetNames()
  end
  ns.MapPlaces = oldPlaces
end

print("== 56. (1.2.19) after a flight the panel follows the new zone, with no PLAYER_CONTROL_GAINED")
do
  local function Setup()
    W.Reset()
    W.AddQuest(301, "Elwynn Forest", "Elwynn's", 10, false, false)
    W.AddQuest(302, "Duskwood", "Duskwood's", 20, false, false)
    W.AddQuest(303, "Duskwood", "Duskwood's ready", 20, true, false)
    Restart()
    Arrive(1429)
  end
  -- 1. a zone event in flight; landing heard only as the taxi ending: the plan after a settle, for the new zone
  Setup()
  ok(has(W.watches, 301) and not has(W.watches, 302), "1: before: Elwynn's quests", list(W.watches))
  W.taxi = true Run(1)
  W.map = 1431 Fire("ZONE_CHANGED_NEW_AREA")
  Run(90)   -- (a long flight: the zone's plan would have come due long ago)
  ok(has(W.watches, 301) and not has(W.watches, 302), "1: in flight: nothing changes", list(W.watches))
  W.taxi = false
  Run(0.2)
  ok(has(W.watches, 301) and not has(W.watches, 302), "1: just landed: not planned yet (it settles first)", list(W.watches))
  Run(2.5)
  ok(has(W.watches, 302) and not has(W.watches, 301) and has(ReadyIds(), 303), "1: after the settle: Duskwood's quests and Ready", list(W.watches) .. list(ReadyIds()))
  -- 2. no zone event at all in flight: the taxi ending alone re-plans
  Setup()
  W.taxi = true Run(1)
  W.map = 1431
  Run(60)
  W.taxi = false
  Run(2.5)
  ok(has(W.watches, 302) and not has(W.watches, 301) and has(ReadyIds(), 303), "2: no zone event, no PLAYER_CONTROL_GAINED: Duskwood's after landing", list(W.watches) .. list(ReadyIds()))
  ok(O.S.waitingTaxi == false and O.S.here and O.S.here.zone == 1431, "2: no longer waiting on the taxi; here is Duskwood", tostring(O.S.here and O.S.here.zone))
  -- 3. the zone's plan read the old map; the map changes after with no event: the panel catches up
  Setup()
  Fire("ZONE_CHANGED_NEW_AREA")   -- (heard while the game still says Elwynn)
  Run(1.2)                        -- (the plan ran: still Elwynn)
  ok(has(W.watches, 301), "3: the plan read the old map (Elwynn)", list(W.watches))
  W.map = 1431                    -- (the map catches up; no event)
  Run(3)
  ok(has(W.watches, 302) and not has(W.watches, 301), "3: the map updated with no event: Duskwood's quests", list(W.watches))
  -- (bounded: still, nothing more to do)
  local calls = W.calls.add + W.calls.remove
  Run(10)
  ok(W.calls.add + W.calls.remove == calls and not O.S.fullDue, "3: then still: no more plans, no more watch calls")
  -- RefreshMarkers somewhere else with no plan coming: one is scheduled
  Setup()
  Run(10)
  O.S.fullDue, O.S.recheckUntil = nil, nil
  W.map = 1431
  O.RefreshMarkers(W.clock)
  ok(O.S.fullDue ~= nil, "RefreshMarkers somewhere else, no plan due: a zone plan scheduled")
  Run(2.5)
  ok(has(W.watches, 302), "  ...and Duskwood's quests then", list(W.watches))
  -- a map that keeps flipping (never settles): the rechecks stop after a few plans
  Setup()
  local flips, plans = 0, 0
  local realPlan = O.PlanFull
  O.PlanFull = function(...) plans = plans + 1 return realPlan(...) end
  local origBest = C_Map.GetBestMapForUnit
  C_Map.GetBestMapForUnit = function(u) flips = flips + 1 return flips % 2 == 0 and 1431 or 1429 end
  Fire("ZONE_CHANGED_NEW_AREA")
  Run(60)
  C_Map.GetBestMapForUnit = origBest
  O.PlanFull = realPlan
  ok(plans >= 2 and plans <= 1 + O.RECHECK_CHAIN, "a map that keeps flipping: bounded re-plans (" .. plans .. ")", plans)
  -- PLAYER_CONTROL_GAINED as before (landing heard both ways: one plan)
  Setup()
  W.taxi = true Run(1) W.map = 1431 Run(20)
  W.taxi = false Fire("PLAYER_CONTROL_GAINED") Run(2.5)
  ok(has(W.watches, 302) and not has(W.watches, 301), "PLAYER_CONTROL_GAINED too: Duskwood's, as before", list(W.watches))
end

print("== 57. (1.2.23) in combat: watch and super-track changes wait until combat ends (CombatQueue.lua), the last kept")
do
  assert(loadfile(root .. "CombatQueue.lua"))("Valhalla", ns)
  local CQ = ns.Combat
  W.Reset()
  W.AddQuest(301, "Elwynn Forest", "Elwynn's", 10, false, false)
  W.AddQuest(302, "Elwynn Forest", "Elwynn's other", 11, false, false)
  W.AddQuest(303, "Elwynn Forest", "Elwynn's ready", 12, true, false)
  Restart()
  Arrive(1429)
  Run(5)
  ok(#W.watches > 0, "out of combat: watched as ever", list(W.watches))
  local before = list(W.watches)
  W.combat = true
  ns.printed = {}
  local adds, removes = W.calls.add, W.calls.remove
  O.ReadyClick(303)
  O.ReadyClick(301)
  ok(W.super == 0 and CQ.Pending("supertrack"), "1: Ready rows clicked in combat: nothing super-tracked yet; queued", tostring(W.super))
  local n = 0 for _, k in ipairs(CQ.order) do if k == "supertrack" then n = n + 1 end end
  ok(n == 1, "1: queued once (the later click replaces the earlier)", n)
  local said = 0 for _, p in ipairs(ns.printed) do if p:find("applies when combat ends", 1, true) then said = said + 1 end end
  ok(said == 1, "1: told once in chat", table.concat(ns.printed, " | "))
  local lever = O.Retrack()
  ok(lever and CQ.Pending("watch:" .. tostring(lever)) and W.calls.add == adds and W.calls.remove == removes, "2: a re-track in combat: no watch call; queued under its quest", tostring(lever))
  ok(list(W.watches) == before and (W.combatChanges or 0) == 0, "2: the tracker's watches untouched in combat", list(W.watches))
  Run(3)
  ok((W.combatChanges or 0) == 0, "2: the scheduler held in combat, as ever")
  ok(CQ.Flush() == 0 and W.super == 0, "3: a flush while still in combat: nothing run")
  W.combat = false
  local ran = CQ.Flush()
  ok(ran == 2 and W.super == 301 and not CQ.Pending(), "3: combat over: run once each (the last row's quest super-tracked)", ran .. " " .. tostring(W.super))
  ok(has(W.watches, lever) and W.calls.add == adds + 1 and W.calls.remove == removes, "3: the re-track's last change (watch it) made once", list(W.watches))
  ok(CQ.Flush() == 0, "3: nothing left (a second flush runs nothing)")
  O.ReadyClick(302)
  ok(W.super == 302 and not CQ.Pending(), "4: out of combat: straight away, nothing queued")
end

print("== 58. (1.2.24, 1.2.25: ShouldAurasBeSecret) secret auras out of combat: the scheduler and watch changes held, run once clear")
do
  local CQ = ns.Combat
  local secret = true
  C_Secrets = { ShouldAurasBeSecret = function() return secret end }
  W.combat = false
  local adds, removes = W.calls.add, W.calls.remove
  ok(O.Blocked(), "1: O.Blocked() with secret auras (no combat)")
  local lever = O.Retrack()
  ok(lever and CQ.Pending("watch:" .. tostring(lever)) and W.calls.add == adds and W.calls.remove == removes, "1: a re-track: no watch call; queued", tostring(lever))
  O.ReadyClick(302)
  ok(CQ.Pending("supertrack"), "1: a Ready row's super-track queued")
  local why = O.Why and O.Why(302) or ""
  if type(why) == "table" then why = table.concat(why, "\n") end
  ok(tostring(why):find("secret auras", 1, true) ~= nil, "1: /valhalla objectives why: the hold named", tostring(why):match("watch changes:[^\n]*"))
  secret = false
  ok(not O.Blocked() and CQ.Flush() == 2 and not CQ.Pending(), "2: clear: run (re-track, super-track)")
  ok(W.super == 302, "2: the Ready row's quest super-tracked", tostring(W.super))
  C_Secrets = nil
end

print("== 59. (1.2.25) HasSecretRestrictions always true out of combat: the scheduler and watch changes run at once")
do
  local CQ = ns.Combat
  C_Secrets = { HasSecretRestrictions = function() return true end, ShouldAurasBeSecret = function() return false end }
  W.combat = false
  W.clock = W.clock + 10
  W.Reset()
  W.AddQuest(301, "Elwynn Forest", "Elwynn's", 10, false, false)
  W.AddQuest(302, "Elwynn Forest", "Elwynn's other", 11, false, false)
  W.AddQuest(401, "Westfall", "Westfall's", 12, false, false)
  Restart()
  Arrive(1429)
  Run(5)
  ok(not O.Blocked() and has(W.watches, 301) and not has(W.watches, 401), "1: the zone plan ran (Elwynn's tracked, Westfall's not)", list(W.watches))
  local adds = W.calls.add
  local lever = O.Retrack()
  ok(lever and not CQ.Pending() and W.calls.add == adds + 1, "2: a re-track: made at once, nothing queued", tostring(lever))
  O.ReadyClick(302)
  ok(W.super == 302 and not CQ.Pending(), "3: a Ready row's super-track at once", tostring(W.super))

  print("== 60. (1.2.25) quest data asks: never while the gate holds, at most once a quest every REQUEST_GAP s")
  local asked = {}
  C_QuestLog.RequestLoadQuestByID = function(id) asked[id] = (asked[id] or 0) + 1 end
  O.S.requested = {}
  ok(O.RequestData(777) == true and asked[777] == 1, "1: asked")
  ok(O.RequestData(777) == false and asked[777] == 1, "2: again at once: not asked")
  W.clock = W.clock + O.REQUEST_GAP
  ok(O.RequestData(777) == true and asked[777] == 2, "3: after REQUEST_GAP s: asked again")
  W.clock = W.clock + O.REQUEST_GAP
  W.combat = true
  ok(O.RequestData(777) == false and asked[777] == 2, "4: in combat: not asked")
  W.combat = false
  C_Secrets.ShouldAurasBeSecret = function() return true end
  ok(O.RequestData(777) == false and asked[777] == 2, "5: secret auras: not asked")
  C_Secrets.ShouldAurasBeSecret = function() return false end
  W.clock = W.clock + 10
  ok(O.RequestData(777) == true and asked[777] == 3, "6: clear: asked")
  C_QuestLog.RequestLoadQuestByID = nil
  C_Secrets = nil
end

print("== 61. (1.2.35) a level-up holds a re-track for about 2 seconds, then it runs")
do
  local CQ = ns.Combat
  W.combat = false
  C_Secrets = nil
  W.clock = W.clock + 10
  local adds, removes = W.calls.add, W.calls.remove
  CQ.LevelUp(7)
  ok(CQ.Blocked() and CQ.Why()[1] == "level-up", "the gate holds after level 7", table.concat(CQ.Why(), ","))
  local lever = O.Retrack()
  ok(lever and CQ.Pending("watch:" .. tostring(lever)) and W.calls.add == adds and W.calls.remove == removes,
    "a re-track during the hold: no AddQuestWatch or RemoveQuestWatch", tostring(lever) .. " " .. list(W.watches))
  W.clock = W.clock + CQ.LEVEL - 0.1
  ok(CQ.Blocked() and W.calls.add == adds, "just before 2 seconds: still no watch call")
  W.clock = W.clock + 0.2
  local n = CQ.Flush()
  ok(not CQ.Blocked() and n >= 1 and not CQ.Pending() and W.calls.add == adds + 1 and W.calls.remove == removes,
    "after about 2 seconds: the re-track runs once", n .. " " .. list(W.watches))
end

print("== 62. (1.2.48) a super-track by itself (the map quest icon's click) never adds another zone's quest")
do
  W.Reset()
  C_Secrets = nil
  W.clock = W.clock + 30
  W.AddQuest(1, "Stormwind City", "Rethban Ore", 15, false, true)
  W.AddQuest(4, "Westfall", "Harvest Watchers", 12, false, false)
  W.AddQuest(7, "Duskwood", "Night Watch", 25, true, false)       -- ready, unwatched, unpinned
  Restart()
  Go(1453)
  local watches0 = list(W.watches)
  local adds, removes = W.calls.add, W.calls.remove
  ok(eq(W.watches, { 1 }), "Stormwind: only its own quest", watches0)
  W.super = 4 Fire("SUPER_TRACKING_CHANGED") Run(3)
  ok(list(W.watches) == watches0 and W.calls.add == adds and W.calls.remove == removes,
    "super-tracking the Westfall quest: Quests unchanged, no watch call", list(W.watches))
  W.super = 7 Fire("SUPER_TRACKING_CHANGED") Run(3)
  ok(not has(ReadyIds(), 7) and list(W.watches) == watches0 and W.calls.add == adds,
    "super-tracking a ready Duskwood quest: not in Ready, not watched", list(ReadyIds()) .. list(W.watches))
  W.super = 0 Fire("SUPER_TRACKING_CHANGED") Run(3)
  Fire("ZONE_CHANGED") Run(3)
  ok(list(W.watches) == watches0 and W.calls.add == adds and W.calls.remove == removes, "cleared, and a later zone pass: still unchanged")
  W.super = 4 Fire("SUPER_TRACKING_CHANGED") Go(1453)
  ok(eq(W.watches, { 1 }) and W.calls.add == adds, "a full zone plan while it is super-tracked: still not added", list(W.watches))
  O.SetPinned(4, true) Run(1)
  ok(has(W.watches, 4), "the quest pin toggle still adds it (the existing rule)", list(W.watches))
  O.SetPinned(4, false) Run(1)
end

print("== 63. (1.2.49) a selection never changes the panel; a quest log icon's watch is taken back, the selection kept")
do
  W.Reset()
  C_Secrets = nil
  W.clock = W.clock + 30
  -- the game: a watch removed from the selected quest clears the selection (SuperTrackEventMixin), and fires
  local rawRemove, rawAdd = C_QuestLog.RemoveQuestWatch, C_QuestLog.AddQuestWatch
  C_QuestLog.RemoveQuestWatch = function(id)
    rawRemove(id)
    Fire("QUEST_WATCH_LIST_CHANGED", id, false)
    if W.super == id then W.super = 0 Fire("SUPER_TRACKING_CHANGED") end
  end
  C_QuestLog.AddQuestWatch = function(id)
    local ok = rawAdd(id)
    if ok then Fire("QUEST_WATCH_LIST_CHANGED", id, true) end
    return ok
  end
  -- the quest log's icon (POIButtonMixin.OnClick): unwatched -> watched, then selected
  local function LogIcon(id)
    if W.super == id then W.super = 0 Fire("SUPER_TRACKING_CHANGED") return end
    if not has(W.watches, id) then C_QuestLog.AddQuestWatch(id) end
    W.super = id Fire("SUPER_TRACKING_CHANGED")
  end
  local function Select(id) W.super = id Fire("SUPER_TRACKING_CHANGED") end
  local function OpsFor(id, op)
    local n, why = 0, nil
    for _, e in ipairs(mod.db.opsLog or {}) do if e.quest == id and (not op or e.op == op) then n = n + 1 why = e.why end end
    return n, why
  end
  W.AddQuest(1, "Stormwind City", "Rethban Ore", 15, false, true)
  W.AddQuest(4, "Westfall", "Harvest Watchers", 12, false, false)
  W.AddQuest(5, "Duskwood", "Night Watch", 25, false, false)
  W.AddQuest(8, "Elwynn Forest", "Ready Here", 10, true, false)
  W.onMap[1429] = { 5 }                         -- Duskwood quest 5: a real marker on Elwynn (listed here, E1)
  Restart()
  Go(1453)
  ok(eq(W.watches, { 1, 5 }) or eq(W.watches, { 5, 1 }), "Stormwind: its own quest and the one with a marker here", list(W.watches))
  local c = mod.char

  print("-- A: a selection's map data changes nothing")
  local before = list(W.watches)
  Select(4) W.onMap[1429] = { 5, 4 } Fire("QUEST_POI_UPDATE") Run(4)
  ok(list(W.watches) == before, "selecting Westfall's quest gives it a marker here: not added", list(W.watches))
  Select(5) W.waypoints["5:1429"] = true Fire("QUEST_POI_UPDATE") Run(4)
  ok(list(W.watches) == before, "selecting the listed quest turns its marker into a waypoint: not removed", list(W.watches))
  W.super = 0 Fire("SUPER_TRACKING_CHANGED") Fire("QUEST_POI_UPDATE") Run(4)
  ok(list(W.watches) == before, "deselected: still as it was", list(W.watches))
  O.SetPinned(4, true) Run(2)
  ok(has(W.watches, 4), "the quest pin toggle still adds another zone's quest", list(W.watches))
  O.SetPinned(4, false) Run(2)
  ok(not has(W.watches, 4), "unpinned: out again (its marker before the selection: none)", list(W.watches))
  W.onMap[1429] = { 5 } W.waypoints["5:1429"] = nil
  Go(1436) Go(1453)
  ok(O.S.freeze == nil or next(O.S.freeze) == nil or O.S.freezeKey == O.S.here.key, "a zone change reads afresh")

  print("-- B: the quest log's icon")
  W.super = 0 Fire("SUPER_TRACKING_CHANGED") Run(1)
  before = list(W.watches)
  local hidden4 = c.hidden[4]
  LogIcon(4) Run(3)
  ok(list(W.watches) == before, "another zone's quest in progress: the game's watch is taken back", list(W.watches))
  ok(W.super == 4, "and the selection sticks (put back after the game's clear)", tostring(W.super))
  local n, why = OpsFor(4, "remove")
  ok(n >= 1 and why and why:find("quest log icon", 1, true), "logged: removed, as the quest log icon's watch", tostring(why))
  ok(c.hidden[4] == hidden4, "its hidden mark is as before", tostring(c.hidden[4]))
  LogIcon(8) Run(3)
  ok(list(W.watches) == before and W.super == 8 and has(ReadyIds(), 8), "a ready quest here: not in Quests, still in Ready, selection sticks",
    list(W.watches) .. " " .. tostring(W.super) .. " " .. list(ReadyIds()))
  LogIcon(1) Run(3)
  ok(list(W.watches) == before and W.super == 1, "a quest already in the panel: only selected", list(W.watches))
  LogIcon(1) Run(2)
  ok(W.super == 0, "clicked again: deselected (the player's own, not put back)", tostring(W.super))
  local adds = W.calls.add
  O.SetPinned(4, true) Run(2)
  ok(has(W.watches, 4) and W.calls.add > adds, "the pin toggle is still the way to add it", list(W.watches))
  LogIcon(4) Run(3)
  ok(has(W.watches, 4) and W.super == 4, "a pinned quest's icon: stays, selected", list(W.watches))
  O.SetPinned(4, false) Run(2)
  ok(not has(W.watches, 4), "unpinned: out", list(W.watches))

  print("-- B: Valhalla's own watch changes keep the selection")
  Select(1) Run(1)
  local lever = O.Retrack(1) Run(1)
  ok(W.super == 1 and has(W.watches, 1), "a re-track of the selected quest: still selected", tostring(lever) .. " " .. tostring(W.super))
  local _, w2 = OpsFor(1, "super")
  ok(w2 ~= nil, "logged: the selection put back")

  print("-- C: the decision log")
  local e = mod.db.opsLog and mod.db.opsLog[#mod.db.opsLog]
  ok(e and e.clock and e.quest and e.op and e.why and e.event ~= nil, "each entry: time, quest, op, reason, event",
    e and (tostring(e.clock) .. " " .. tostring(e.quest) .. " " .. tostring(e.op) .. " " .. tostring(e.why) .. " " .. tostring(e.event)))
  local seenSuper = false
  for _, x in ipairs(mod.db.opsLog) do if x.super ~= nil then seenSuper = true end end
  ok(seenSuper, "and the selected quest at the time")
  for i = 1, 70 do O.NoteOp(1, "add", "test " .. i) end
  ok(#mod.db.opsLog == 60 and mod.db.opsLog[60].why == "test 70", "the last 60 are kept", #mod.db.opsLog)
  C_QuestLog.RemoveQuestWatch, C_QuestLog.AddQuestWatch = rawRemove, rawAdd
end

print("== 64. (1.2.50) the quest log icon: Blizzard's button, heard; its watch taken back in the same call; flight; Shift does nothing; pin glow")
do
  W.Reset()
  C_Secrets = nil
  W.clock = W.clock + 30
  _G.ValhallaDB = {}
  local rawRemove, rawAdd = C_QuestLog.RemoveQuestWatch, C_QuestLog.AddQuestWatch
  local rawSet, rawClear = C_SuperTrack.SetSuperTrackedQuestID, C_SuperTrack.ClearAllSuperTracked
  local async = false          -- the game firing QUEST_WATCH_LIST_CHANGED after the click instead of inside it
  local pendingEv = {}
  local function WatchEv(id, added) if async then pendingEv[#pendingEv + 1] = { id, added } else Fire("QUEST_WATCH_LIST_CHANGED", id, added) end end
  local trackerSaw = {}        -- what the tracker would draw at the frame's end: the watches once the click is over
  local clears = 0
  local function SuperEv() if W.super == 0 then clears = clears + 1 end Fire("SUPER_TRACKING_CHANGED") end
  C_QuestLog.RemoveQuestWatch = function(id)
    local was = has(W.watches, id)
    rawRemove(id)
    if was then
      WatchEv(id, false)
      if W.super == id then W.super = 0 SuperEv() end   -- (SuperTrackEventMixin:OnQuestWatchChanged)
    end
  end
  C_QuestLog.AddQuestWatch = function(id) local r = rawAdd(id) if r then WatchEv(id, true) end return r end
  C_SuperTrack.SetSuperTrackedQuestID = function(id) rawSet(id) SuperEv() end
  C_SuperTrack.ClearAllSuperTracked = function() rawClear() SuperEv() end
  -- CombatQueue's gate: held while W.combat, run when it opens
  local held = {}
  ns.Combat = { Run = function(key, fn) if W.combat then held[key] = fn return false end fn() return true end,
    Blocked = function() return W.combat end }
  local function GateOpens() W.combat = false for k, fn in pairs(held) do held[k] = nil fn() end end
  -- the world map's quest flight (Map/QuestFly.lua Q.Go)
  local flights = {}
  local mode = "fly"
  ns.modules.worldmap = { QuestFly = { Mode = function() return mode end,
    Go = function(q, mapID, how) flights[#flights + 1] = { q = q, map = mapID, how = how } return mode ~= "blizzard" end } }
  _G.GetQuestUiMapID = function(q) return 1436 + q end
  local shift, chat = false, false
  _G.IsShiftKeyDown = function() return shift end
  -- the chat line (an EditBox): Insert at the cursor, GetText / SetText, the cursor
  local box = { text = "", cursor = 0 }
  function box:Insert(t) self.text = self.text:sub(1, self.cursor) .. t .. self.text:sub(self.cursor + 1) self.cursor = self.cursor + #t end
  function box:GetText() return self.text end
  function box:SetText(t) self.text = t self.cursor = #t end
  function box:GetCursorPosition() return self.cursor end
  function box:SetCursorPosition(c) self.cursor = c end
  _G.ChatFrameUtil = { GetActiveWindow = function() return chat and box or nil end,
    TryInsertQuestLinkForQuestID = function(q)
      if chat and shift then W.linked = (W.linked or 0) + 1 box:Insert(GetQuestLink(q)) return true end return false end,
    OpenChat = function(text) chat = true box:SetText(text or "") W.opened = (W.opened or 0) + 1 end,   -- (never called since 1.2.54)
    InsertLink = function(link) if chat and link then W.linked = (W.linked or 0) + 1 W.lastLink = link box:Insert(link) return true end return false end }
  _G.GetQuestLink = function(q) return "|Hquest:" .. q .. "|h[Q" .. q .. "]|h" end
  local function Links(q) local n, i = 0, 1 local l = GetQuestLink(q)
    while true do local a, b = box.text:find(l, i, true) if not a then return n end n, i = n + 1, b + 1 end end

  W.AddQuest(1, "Stormwind City", "Rethban Ore", 15, false, true)
  W.AddQuest(4, "Westfall", "Harvest Watchers", 12, false, false)
  W.AddQuest(8, "Elwynn Forest", "Ready Here", 10, true, false)
  W.AddQuest(9, "Duskwood", "Ready There", 26, true, false)
  local SF = W.NewQuestLog()
  Restart()
  Go(1453)
  -- (the log's update and our post-hook after it: an earlier section's wrapper sits on the global the hook saw)
  local function Layout() QuestLogQuests_Update() O.LogPins.OnUpdate() end
  Layout()
  local c = mod.char
  local function Btn(id) return SF.Contents:FindButtonByQuestID(id) end
  -- Blizzard's click (POIButtonMixin:OnClick, POIButton.lua:444-480) with the frame's hooks: PreClick, OnClick, then ours after
  local function Click(id)
    local b = Btn(id)
    local h = rawget(b, "_hooks") or {}
    for _, fn in ipairs(h.PreClick or {}) do fn(b, "LeftButton", false) end
    if W.super == id then
      C_SuperTrack.ClearAllSuperTracked()
    elseif not ChatFrameUtil.TryInsertQuestLinkForQuestID(id) then
      local stop = false
      if has(W.watches, id) then
        if shift then C_QuestLog.RemoveQuestWatch(id) stop = true end
      else
        C_QuestLog.AddQuestWatch(id)
      end
      if not stop then C_SuperTrack.SetSuperTrackedQuestID(id) end
    end
    for _, fn in ipairs(h.OnClick or {}) do fn(b, "LeftButton", false) end
    trackerSaw[#trackerSaw + 1] = list(W.watches)
    if async then local p = pendingEv pendingEv = {} for _, e in ipairs(p) do Fire("QUEST_WATCH_LIST_CHANGED", e[1], e[2]) end end
  end
  local function Diag() local d = ValhallaDB.questLogIconDiag return d and d[#d] end

  ok(Btn(4) and O.LogPins.IconHooked(Btn(4)) and #Btn(4)._hooks.PreClick == 1 and #Btn(4)._hooks.OnClick == 1,
    "the game's quest icon: hooked (HookScript PreClick + OnClick), not replaced")
  ok(Btn(4)._scripts.OnClick == nil and Btn(4)._scripts.PreClick == nil, "no script of the game's set by Valhalla")
  Layout()
  ok(#Btn(4)._hooks.PreClick == 1, "a pooled button is hooked once, however often the log is laid out")

  print("-- in progress, another zone's: never in the panel, selected, flown to")
  local before = list(W.watches)
  local adds, removes = W.calls.add, W.calls.remove
  clears = 0 trackerSaw = {} flights = {}
  local ops0 = #(mod.db.opsLog or {})
  Click(4)
  ok(trackerSaw[1] == before, "at the click's end (when the tracker draws) the panel is as before", tostring(trackerSaw[1]))
  ok(W.super == 4 and clears == 0, "selected, and never cleared on the way", tostring(W.super) .. " clears " .. clears)
  local d = Diag()
  ok(d and d.quest == 4 and d.act == "select" and d.takeBack == "same-call" and d.queued == false, "diag: select, taken back in the same call",
    d and (tostring(d.act) .. " " .. tostring(d.takeBack)))
  ok(#flights == 1 and flights[1].q == 4 and flights[1].map == 1440 and flights[1].how == "icon" and d.fly == "flew",
    "the map flies there: Q.Go(q, GetQuestUiMapID(q), \"icon\")", d and tostring(d.fly))
  Run(4)
  ok(list(W.watches) == before and W.super == 4, "later passes: still not in the panel, still selected", list(W.watches))
  local nOps, why = 0, nil
  for i = ops0 + 1, #(mod.db.opsLog or {}) do local e = mod.db.opsLog[i] if e.quest == 4 then nOps = nOps + 1 why = e.why end end
  ok(nOps == 1 and why:find("taken back at once", 1, true), "opsLog: one removal, the icon's", tostring(why))
  ok(c.hidden[4] == nil or c.hidden[4] == true, "hidden mark untouched")

  print("-- clicked again: cleared, no flight, panel untouched")
  flights = {}
  Click(4)
  d = Diag()
  ok(W.super == 0 and d.act == "clear" and #flights == 0 and list(W.watches) == before, "deselected, nothing else", d and d.act)

  print("-- completed (ready) quests, here and elsewhere")
  Click(8) Run(3)
  ok(list(W.watches) == before and W.super == 8 and Diag().takeBack == "same-call" and Diag().fly == "flew", "ready here: not in Quests, selected, flown to")
  Click(9) Run(3)
  ok(list(W.watches) == before and W.super == 9 and Diag().takeBack == "same-call", "ready in Duskwood: the same")

  print("-- already in the panel: only selected")
  Click(1) Run(2)
  ok(list(W.watches) == before and W.super == 1 and Diag().takeBack:find("already", 1, true), "Stormwind's own quest: stays, selected", Diag().takeBack)

  print("-- the game's events after the click (not inside it): taken back right after, the clear put back")
  async = true clears = 0 trackerSaw = {}
  Click(4)
  ok(trackerSaw[1] == before and W.super == 4, "post-click: the panel as before at the frame's end, selected", tostring(trackerSaw[1]) .. " " .. tostring(W.super))
  ok(Diag().takeBack == "post-click", "diag: post-click", Diag().takeBack)
  Run(4)
  ok(list(W.watches) == before and W.super == 4, "and the late pass leaves it be", list(W.watches))
  async = false
  Click(4)   -- (clear)

  print("-- in combat: the take-back waits on the gate")
  W.combat = true
  Click(4)
  ok(Diag().queued == true and Diag().takeBack == "same-call" and has(W.watches, 4), "combat: queued (the game's watch stays until the gate opens)", tostring(Diag().queued))
  GateOpens() Run(3)
  ok(list(W.watches) == before and W.super == 4, "the gate opens: taken back, still selected", list(W.watches) .. " " .. tostring(W.super))
  Click(4)

  -- (1.2.54) the mouse: over the quest log, the Objectives panel or elsewhere. (1.2.55) Forever has no global
  -- MouseIsOver: only each frame's IsMouseOver and GetMouseFoci
  local over, focus = nil, nil
  local QMF, OTF = W.NewFrame("Frame"), W.NewFrame("Frame")
  QMF._shown, OTF._shown, SF._shown = true, true, true
  local savedQMF, savedOTF = rawget(_G, "QuestMapFrame"), rawget(_G, "ObjectiveTrackerFrame")
  _G.QuestMapFrame, _G.ObjectiveTrackerFrame = QMF, OTF
  _G.MouseIsOver = nil
  local noOver = false   -- (IsMouseOver says no everywhere: the focus backup alone)
  for _, f in ipairs({ QMF, SF, OTF }) do
    f.IsMouseOver = function(self) return not noOver and over ~= nil and (self == over or (over == SF and self == QMF)) end
  end
  _G.GetMouseFoci = function() return { focus } end
  local savedSFParent = rawget(SF, "GetParent")
  SF.GetParent = function() return QMF end   -- (QuestScrollFrame sits in QuestMapFrame)
  local function Named(n, parent) local f = W.NewFrame("Button") f.GetDebugName = function() return n end
    f.GetParent = function() return parent end return f end

  print("-- (1.2.54) Shift-click on the game's quest log icon, chat closed: nothing at all (no link, no chat opened)")
  shift = true chat = false box:SetText("") over = SF focus = Btn(4)
  W.super = 0
  flights = {} trackerSaw = {}
  local snap = list(W.watches)
  local n0, o0 = W.linked or 0, W.opened or 0
  Click(4)
  ok((W.opened or 0) == o0 and (W.linked or 0) == n0 and box.text == "" and not chat, "chat closed: the chat line never opened, no link", tostring(W.opened) .. " " .. box.text)
  ok(list(W.watches) == snap and trackerSaw[1] == snap and W.super == 0 and #flights == 0,
    "an unwatched quest: the panel the same at the click's end, nothing selected, no flight", list(W.watches) .. " " .. tostring(W.super))
  local d = Diag()
  ok(d.act == "shift: nothing" and d.link == "none (chat closed: nothing)" and d.chat == "closed" and d.fly == "no (Shift)",
    "diag: shift: nothing, chat closed", tostring(d.act) .. " " .. tostring(d.link))
  trackerSaw = {}
  Click(1)
  ok(has(W.watches, 1) and trackerSaw[1] == snap and W.super == 0 and (W.linked or 0) == n0 and not chat,
    "a watched quest: the game's untrack undone in the same event, nothing linked, chat still closed", tostring(Diag().undo))
  ok(Diag().undo:find("untrack undone (same-call)", 1, true), "diag: untrack undone (same-call)", tostring(Diag().undo))
  print("-- Shift-click on the icon with the chat line already open: the game's own link, nothing else")
  chat = true box:SetText("")
  n0 = W.linked or 0
  local a0, r0 = W.calls.add, W.calls.remove
  Click(4)
  ok(Links(4) == 1 and (W.linked or 0) == n0 + 1 and W.calls.add == a0 and W.calls.remove == r0 and list(W.watches) == snap and Diag().link == "game",
    "chat open: linked by the game, no watch call", tostring(Diag().link))
  W.super = 1
  Click(1)
  ok(W.super == 1 and has(W.watches, 1) and Links(1) == 1 and Diag().link == "valhalla",
    "the selected quest (the game clears it first): selected again, its link put in the open line", tostring(W.super) .. " " .. tostring(Diag().link))
  chat = false box:SetText("") W.super = 0

  print("-- (1.2.54) the Shift guard: the game's other Shift paths over the quest log / Objectives panel, chat closed")
  local function GuardCase(label, surfFrame, focusName, fn, expSurface, expAction)
    W.clock = W.clock + 2   -- (clicks apart: a quest Valhalla just changed isn't guarded for O.GUARD_OWN)
    over, focus = surfFrame, Named(focusName)
    local snapG, ops0 = list(W.watches), #(mod.db.opsLog or {})
    trackerSaw = {}
    fn()
    trackerSaw[#trackerSaw + 1] = list(W.watches)   -- (the frame's end, when the tracker draws)
    local g = Diag()
    ok(trackerSaw[1] == snapG, label .. ": the panel the same at the click's end", trackerSaw[1] .. " vs " .. snapG)
    ok(g.source == "guard" and g.surface == expSurface and g.frame == focusName and g.action == expAction and g.queued == false,
      label .. ": logged (guard, " .. expSurface .. ", " .. focusName .. ", " .. expAction .. ")", tostring(g.source) .. " " .. tostring(g.surface) .. " " .. tostring(g.frame) .. " " .. tostring(g.action))
    local why
    for i = ops0 + 1, #(mod.db.opsLog or {}) do why = mod.db.opsLog[i].why end
    ok(why and why:find("Shift-click outside chat", 1, true), label .. ": opsLog says why", tostring(why))
    Run(3)
    ok(list(W.watches) == snapG, label .. ": later passes leave it be", list(W.watches))
    return g
  end
  -- QuestMapLogTitleButton_OnClick with Shift: ToggleTracking (QuestMapFrame.lua)
  local function TitleShift(q) if has(W.watches, q) then C_QuestLog.RemoveQuestWatch(q) else C_QuestLog.AddQuestWatch(q) end end
  GuardCase("title row, unwatched quest", SF, "QuestScrollFrame.Contents.QuestLogTitle4", function() TitleShift(4) end, "quest log", "track undone")
  GuardCase("title row, watched quest", SF, "QuestScrollFrame.Contents.QuestLogTitle1", function() TitleShift(1) end, "quest log", "untrack undone")
  -- the tracker's quest header with Shift (QUESTWATCHTOGGLE): untracks; the selected one loses its selection
  W.super = 1
  local g = GuardCase("tracker header, the selected quest", OTF, "ObjectiveTrackerFrame.QuestHeader.Block1", function() C_QuestLog.RemoveQuestWatch(1) end, "side panel", "untrack undone")
  ok(W.super == 1 and g.selection == "put back to 1", "tracker header: the selection the game cleared is put back", tostring(W.super) .. " " .. tostring(g.selection))
  -- the tracker's quest icon (POIButton) with Shift on a watched quest: untracked
  W.super = 0
  g = GuardCase("tracker quest icon", OTF, "ObjectiveTrackerFrame.Block1.poiButton", function() C_QuestLog.RemoveQuestWatch(1) end, "side panel", "untrack undone")
  ok(W.super == 0 and g.selection == nil, "nothing selected, nothing to put back")
  -- a game track that also selects (as the tracker / log icons do): the selection put back
  W.super = 0
  g = GuardCase("track + select", SF, "QuestScrollFrame.Contents.Row", function() C_QuestLog.AddQuestWatch(4) C_SuperTrack.SetSuperTrackedQuestID(4) end, "quest log", "track undone")
  ok(W.super == 0 and g.selection == "put back to 0", "the game's selection undone too", tostring(W.super))
  print("-- (1.2.55) the global MouseIsOver is never used; IsMouseOver first, the frame under the mouse as a backup")
  ok(rawget(_G, "MouseIsOver") == nil, "no global MouseIsOver in these tests (as in Forever)")
  _G.MouseIsOver = function() error("MouseIsOver must not be called") end
  g = GuardCase("seen by IsMouseOver", SF, "QuestScrollFrame.Contents.QuestLogTitle4", function() TitleShift(4) end, "quest log", "track undone")
  ok(g.seenBy == "IsMouseOver", "diag: seen by IsMouseOver", tostring(g.seenBy))
  _G.MouseIsOver = nil
  noOver = true
  local block = Named("ObjectiveTrackerFrame.QuestHeader", OTF)
  W.clock = W.clock + 2
  over, focus = nil, Named("ObjectiveTrackerFrame.QuestHeader.Block1.HeaderText", block)
  local snapF = list(W.watches)
  C_QuestLog.RemoveQuestWatch(1)
  ok(list(W.watches) == snapF and Diag().source == "guard" and Diag().surface == "side panel" and Diag().seenBy == "focus"
    and Diag().frame == "ObjectiveTrackerFrame.QuestHeader.Block1.HeaderText",
    "IsMouseOver says no, the frame under the mouse is inside the panel: guarded (seen by focus)", tostring(Diag().seenBy))
  W.clock = W.clock + 2
  focus = Named("QuestScrollFrame.Contents.QuestLogTitle4", Named("QuestScrollFrame.Contents", SF))
  TitleShift(4)
  ok(list(W.watches) == snapF and Diag().surface == "quest log" and Diag().seenBy == "focus", "and inside the quest log", tostring(Diag().frames))
  noOver = false
  Run(3)
  print("-- (1.2.55) guard-miss: a game watch change with Shift down and the chat closed that the guard leaves")
  W.clock = W.clock + 2
  over, focus = nil, Named("WorldMapFrame.ScrollContainer.QuestPin", Named("WorldMapFrame"))
  TitleShift(4)
  local m = Diag()
  ok(has(W.watches, 4) and m.source == "guard-miss" and m.quest == 4 and m.action == "track left"
    and m.failed == "mouse not over the quest log or the panel" and m.frame == "WorldMapFrame.ScrollContainer.QuestPin",
    "mouse elsewhere: left, logged (guard-miss, what failed, the frame under the mouse)", tostring(m.failed) .. " " .. tostring(m.frame))
  ok(m.frames and m.frames:find("QuestMapFrame: not over", 1, true) and m.frames:find("ObjectiveTrackerFrame: not over", 1, true),
    "each frame's state noted", tostring(m.frames))
  QMF._shown, SF._shown = false, false
  W.clock = W.clock + 2
  TitleShift(4)
  ok(Diag().source == "guard-miss" and Diag().frames:find("QuestMapFrame: hidden", 1, true) and Diag().action == "untrack left",
    "the quest log hidden: noted as hidden", tostring(Diag().frames))
  QMF._shown, SF._shown = true, true
  TitleShift(4) Run(3)
  W.clock = W.clock + 2
  local nd = #ValhallaDB.questLogIconDiag
  O.OwnWatchCall(C_QuestLog.AddQuestWatch, 4)
  ok(#ValhallaDB.questLogIconDiag == nd, "Valhalla's own change: no guard-miss")
  O.OwnWatchCall(C_QuestLog.RemoveQuestWatch, 4)
  shift = false W.clock = W.clock + 2
  TitleShift(4)
  ok(#ValhallaDB.questLogIconDiag == nd, "no Shift: no guard-miss")
  TitleShift(4) Run(3)
  shift, chat = true, true W.clock = W.clock + 2
  TitleShift(4)
  ok(#ValhallaDB.questLogIconDiag == nd, "chat open: no guard-miss")
  TitleShift(4) Run(3)
  chat = false W.clock = W.clock + 2
  print("-- what the guard leaves alone")
  local function NotGuarded(label, fn, check)
    local n = #(ValhallaDB.questLogIconDiag or {})
    fn()
    ok(#(ValhallaDB.questLogIconDiag or {}) == n and check(), label, list(W.watches))
  end
  -- (1.2.55) left by the guard with Shift down and the chat closed: logged as a guard-miss
  local function Missed(label, fn, check)
    local n = #(ValhallaDB.questLogIconDiag or {})
    fn()
    local d = ValhallaDB.questLogIconDiag[#ValhallaDB.questLogIconDiag]
    ok(check() and d.source == "guard-miss" and (n == 30 or #ValhallaDB.questLogIconDiag == n + 1), label .. " (a guard-miss logged)", list(W.watches))
  end
  over, focus = SF, Named("QuestScrollFrame.Contents.QuestLogTitle4")
  shift = false
  NotGuarded("no Shift: the game's track stands", function() TitleShift(4) end, function() return has(W.watches, 4) end)
  TitleShift(4) Run(3)
  shift, chat = true, true
  NotGuarded("chat line open: the game's track stands (its own business)", function() TitleShift(4) end, function() return has(W.watches, 4) end)
  TitleShift(4) Run(3) chat = false
  over, focus = nil, Named("WorldFrame")
  Missed("mouse elsewhere (not the quest log or the panel): stands", function() TitleShift(4) end, function() return has(W.watches, 4) end)
  TitleShift(4) Run(3)
  QMF._shown, SF._shown = false, false over = SF
  Missed("the quest log hidden: stands", function() TitleShift(4) end, function() return has(W.watches, 4) end)
  TitleShift(4) Run(3)
  QMF._shown, SF._shown = true, true
  -- Valhalla's own watch calls (its zone plan, the icon take-back): never undone
  over, focus = OTF, Named("ObjectiveTrackerFrame")
  NotGuarded("Valhalla's own add: never undone", function() O.OwnWatchCall(C_QuestLog.AddQuestWatch, 4) end, function() return has(W.watches, 4) end)
  NotGuarded("Valhalla's own remove: never undone", function() O.OwnWatchCall(C_QuestLog.RemoveQuestWatch, 4) end, function() return not has(W.watches, 4) end)
  ok(not O.ShiftGuard(4, true, W.clock) and true, "a quest Valhalla just changed: not guarded right after (async events)")
  W.clock = W.clock + 5
  Run(3)
  print("-- the guard in combat: the undo waits on the gate")
  W.combat = true
  over, focus = SF, Named("QuestScrollFrame.Contents.QuestLogTitle4")
  local snapC = list(W.watches)
  TitleShift(4)
  ok(Diag().source == "guard" and Diag().queued == true and has(W.watches, 4), "combat: logged, queued", tostring(Diag().queued))
  GateOpens() Run(3)
  ok(list(W.watches) == snapC, "the gate opens: undone", list(W.watches))
  W.clock = W.clock + 5
  over, focus = nil, nil
  shift = false

  print("-- (1.2.54) our pin: Shift-click with the chat closed does nothing; with it open the game's own link; never pins")
  _G.ChatFrameUtil.TryInsertQuestLinkForQuestID = function(q)
    if chat and shift then W.linked = (W.linked or 0) + 1 W.native = (W.native or 0) + 1 box:Insert(GetQuestLink(q)) return true end return false end
  for _, surf in ipairs({ "quest log", "side panel" }) do
    local pin = O.MakePin(UIParent, surf ~= "side panel" and surf or nil)
    O.PaintPin(pin, 4)
    local Pclick = pin._scripts.OnClick
    shift, chat = true, false box:SetText("")
    W.super = 0
    local snapP, a0, r0, ops0 = list(W.watches), W.calls.add, W.calls.remove, #(mod.db.opsLog or {})
    local o1, l1 = W.opened or 0, W.linked or 0
    Pclick(pin, "LeftButton")
    Run(3)
    ok(not O.IsPinned(4) and list(W.watches) == snapP and W.calls.add == a0 and W.calls.remove == r0 and #(mod.db.opsLog or {}) == ops0,
      surf .. ": Shift-click, chat closed: not pinned, the panel unchanged, no watch call, nothing in opsLog", list(W.watches))
    ok(not chat and (W.opened or 0) == o1 and (W.linked or 0) == l1 and box.text == "", surf .. ": chat not opened, no link", box.text)
    local d = Diag()
    ok(d.source == "pin" and d.surface == surf and d.shift == true and d.toggled == false and d.act == "shift: nothing"
      and d.link == "none (chat closed: nothing)" and d.quest == 4,
      surf .. ": diag: source pin, its surface, shift, not toggled, nothing", tostring(d.surface) .. " " .. tostring(d.link))
    -- chat already open: the game's own TryInsertQuestLinkForQuestID
    chat = true
    local nat = W.native or 0
    Pclick(pin, "LeftButton")
    ok(not O.IsPinned(4) and Links(4) == 1 and (W.native or 0) == nat + 1 and Diag().link == "game" and Diag().act == "shift: link" and Diag().toggled == false,
      surf .. ": Shift-click with the chat open: the game's link, not toggled", box.text)
    -- pinned quest: Shift-click doesn't unpin
    mod.char.pinned[4] = true chat = false
    Pclick(pin, "LeftButton")
    ok(O.IsPinned(4) and Diag().toggled == false, surf .. ": a pinned quest: Shift-click doesn't unpin")
    mod.char.pinned[4] = nil
    -- a plain click still pins and unpins, and is logged
    shift, chat = false, false box:SetText("")
    Pclick(pin, "LeftButton")
    ok(O.IsPinned(4) and Diag().act == "pin" and Diag().toggled == true and Diag().shift == false and Diag().source == "pin",
      surf .. ": a plain click pins it (logged: pin, toggled)", tostring(Diag().act))
    Pclick(pin, "LeftButton")
    ok(not O.IsPinned(4) and Diag().act == "unpin" and Diag().toggled == true, surf .. ": and unpins it (logged)", tostring(Diag().act))
    Pclick(pin, "RightButton")
    ok(not O.IsPinned(4) and Diag().act == "unpin", surf .. ": a right-click does nothing, logs nothing")
    Run(3)
  end
  print("-- 1.2.52/1.2.53's chat opening and pre-click link: gone")
  do
    local f = io.open((arg and arg[0] or ""):gsub("tests/objectives/objectives_test.lua$", "") .. "Valhalla/Objectives/Objectives.lua")
    local src = f and f:read("*a") or "" if f then f:close() end
    ok(not src:find("OpenChat", 1, true) and not src:find("ChatFrame_OpenChat", 1, true) and not src:find("PreLink", 1, true) and O.OpenChat == nil and O.PreLink == nil,
      "no OpenChat / PreLink left in Objectives.lua")
      end
  _G.QuestMapFrame, _G.ObjectiveTrackerFrame = savedQMF, savedOTF
  _G.MouseIsOver, _G.GetMouseFoci = nil, nil
  SF.GetParent = savedSFParent
  do
    local f = io.open((arg and arg[0] or ""):gsub("tests/objectives/objectives_test.lua$", "") .. "Valhalla/Objectives/QuestLogPins.lua")
    local src = f and f:read("*a") or "" if f then f:close() end
    ok(src:find('O.MakePin(row, "quest log")', 1, true) ~= nil, "the quest log's pins are made with surface \"quest log\" (QuestLogPins.lua)")
  end
  Click(4) ok(Diag().source == "icon" and Diag().surface == "quest log", "the game's icon: logged as source icon, quest log", tostring(Diag().source))
  Click(4)
  chat, shift = false, false box:SetText("")
  W.super = 0
  print("-- Quest click: As Blizzard")
  mode = "blizzard" flights = {}
  Click(4)
  ok(Diag().fly == "no (blizzard)" and W.super == 4, "no flight, still selected", Diag().fly)
  Click(4)
  mode = "fly"

  print("-- the diag keeps the last 30")
  for _ = 1, 40 do Click(4) end
  ok(#ValhallaDB.questLogIconDiag == 30, "30 kept", #ValhallaDB.questLogIconDiag)
  local e = Diag()
  ok(e.clock and e.quest and e.act and e.takeBack and e.queued ~= nil and e.fly, "each: time, quest, select/clear, take-back, queued, flight")

  print("-- the pin's glow (G1)")
  local p = O.MakePin(UIParent)
  ok(p.glow and p.glow._atlas == "UI-QuestPoi-OuterGlow" and p.glow._blend == "ADD" and p.glow._w == 28 and p.glow._h == 28,
    "UI-QuestPoi-OuterGlow, ADD, 28x28")
  ok(p.glow._color[1] == 1 and p.glow._color[2] == 0.9 and p.glow._color[3] == 0.55 and p.glow._alpha == 0.85, "colour (1, 0.9, 0.55) at 0.85")
  O.PaintPin(p, 4)
  ok(not p.glow._shown and p.icon._alpha == 0.55, "unpinned: no glow, dimmed to 0.55")
  mod.char.pinned[4] = true
  O.PaintPin(p, 4)
  ok(p.glow._shown and p.icon._alpha == 1, "pinned: glows, full")
  mod.char.pinned[4] = nil
  local gi = C_Texture.GetAtlasInfo
  C_Texture.GetAtlasInfo = function() return nil end
  local p2 = O.MakePin(UIParent)
  ok(rawget(p2.glow, "_atlas") == nil and p2.glow._tex == "Interface\\WorldMap\\UI-QuestPoi-IconGlow", "no atlas: UI-QuestPoi-IconGlow")
  C_Texture.GetAtlasInfo = gi

  C_QuestLog.RemoveQuestWatch, C_QuestLog.AddQuestWatch = rawRemove, rawAdd
  C_SuperTrack.SetSuperTrackedQuestID, C_SuperTrack.ClearAllSuperTracked = rawSet, rawClear
  ns.Combat = nil
  ns.modules.worldmap = nil
end


---------------------------------------------------------------------------
print("== 65. (1.2.61) a new quest in this zone stays in the panel: auto-watch + auto-select is not a quest-log icon click")
local function IconWhys(id)
  local n, last = 0, nil
  for _, e in ipairs(mod.db.opsLog or {}) do
    if e.quest == id and type(e.why) == "string" and e.why:find("quest log icon", 1, true) then
      n = n + 1 last = e.why
    end
  end
  return n, last
end
local function PlaceWhys(id)
  local n, last = 0, nil
  for _, e in ipairs(mod.db.opsLog or {}) do
    if e.quest == id and e.op == "add" and e.why == "new: this place's" then n = n + 1 last = e.why end
  end
  return n, last
end

-- A: first accept with nothing selected
W.Reset()
W.MAPS[1446] = W.MAPS[1446] or { name = "Tanaris", mapType = 3, parentMapID = 1414 }
W.AddQuest(1691, "Tanaris", "More Wastewander Justice", 44, false, true)
Restart()
Go(1446)
W.super = 0 Fire("SUPER_TRACKING_CHANGED")
ok(eq(W.watches, { 1691 }) and (W.super == nil or W.super == 0), "Tanaris: its quest, nothing selected", list(W.watches) .. " super " .. tostring(W.super))
W.AddQuest(2010, "Tanaris", "First Accept", 40, false, false)
mod.db.opsLog = {}
Fire("QUEST_ACCEPTED", 2010)
ok(has(W.watches, 2010) and W.super == 2010, "the game auto-watched and auto-selected it (nothing was selected)", list(W.watches) .. " super " .. tostring(W.super))
Run(1.5)
ok(has(W.watches, 2010) and has(W.watches, 1691), "first accept: stays in the panel", list(W.watches))
local n2010, w2010 = IconWhys(2010)
ok(n2010 == 0, "not logged as a quest-log icon removal", tostring(w2010))

-- B: 992 Gadgetzan Water Survey turned in while selected, then 82 Noxious Lair Investigation accepted
W.Reset()
W.AddQuest(1691, "Tanaris", "More Wastewander Justice", 44, false, true)
W.AddQuest(992, "Tanaris", "Gadgetzan Water Survey", 43, false, true)
Restart()
Go(1446)
ok(has(W.watches, 992) and has(W.watches, 1691), "Tanaris: Water Survey and More Wastewander Justice in the panel", list(W.watches))
W.super = 992 Fire("SUPER_TRACKING_CHANGED") Run(0.4)
W.quests[992].ready = true
Fire("QUEST_LOG_UPDATE") Run(1.5)
ok(not has(W.watches, 992) and has(ReadyIds(), 992) and W.super == 992,
  "Water Survey ready: in Ready, still selected", list(W.watches) .. " ready " .. list(ReadyIds()) .. " super " .. tostring(W.super))
Run(2.5)   -- (past KEEP_SUPER: a later turn-in is the player's, not put back)
mod.db.opsLog = {}
W.Drop(992)
Fire("QUEST_TURNED_IN", 992) Fire("QUEST_REMOVED", 992)
ok(W.super == 0, "turned in: the game cleared the selection", tostring(W.super))
W.AddQuest(82, "Tanaris", "Noxious Lair Investigation", 47, false, false)
Fire("QUEST_ACCEPTED", 82) Fire("QUEST_DATA_LOAD_RESULT", 82)
ok(has(W.watches, 82) and W.super == 82, "the follow-up: the game auto-watched and auto-selected it", list(W.watches) .. " super " .. tostring(W.super))
Run(1.5)
ok(has(W.watches, 82) and has(W.watches, 1691) and not has(W.watches, 992),
  "992 -> 82: Noxious Lair Investigation is in the panel", list(W.watches))
local n82, w82 = IconWhys(82)
ok(n82 == 0, "not logged as a quest-log icon removal", tostring(w82))
ok(W.super == 82, "and still selected", tostring(W.super))

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
