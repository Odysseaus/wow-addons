-- Box tests for Valhalla/Objectives/QuestChainDetail.lua (1.2.90 and 1.2.91, the quest details window beside the chain window). Lua 5.1.
-- Run: lua valhalla/tests/questchains/detail_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "../objectives/stubs.lua")
local Frame = getmetatable(UIParent)

-- what the window paints, recorded (the stubs' frames do nothing with these)
function Frame.SetTextColor(self, r, g, b) self._tc = { r, g, b } end
function Frame.SetColorTexture(self, r, g, b, a) self._color = { r, g, b, a } end
function Frame.SetText(self, s) self._text = s end
function Frame.SetAlpha(self, a) self._alpha = a end
function Frame.SetClampedToScreen(self, v) self._clamped = v end
function Frame.SetFrameStrata(self, s) self._strata = s end
function Frame.GetTop(self) return rawget(self, "_top") or 700 end
function Frame.RegisterForClicks(self, ...) self._clicks = { ... } end
function Frame.HookScript(self, k, fn)
  self._hooked = (rawget(self, "_hooked") or 0) + 1
  local h = rawget(self, "_hk") or {} self._hk = h
  h[k] = h[k] or {} table.insert(h[k], fn)
end
local function RunHooks(f, k) for _, fn in ipairs((rawget(f, "_hk") or {})[k] or {}) do fn(f) end end
Frame.protectedCalls = 0

-- the game: quests completed, the player, the menu, Escape's list
W.done = {}
C_QuestLog.IsQuestFlaggedCompleted = function(id) return W.done[id] == true end
C_QuestLog.GetLogIndexForQuestID = function(id) for i, x in ipairs(W.order) do if x == id and W.quests[id] then return i end end return nil end
W.faction, W.class = "Alliance", "WARRIOR"
function UnitFactionGroup() return W.faction, W.faction end
function UnitClass() return "x", W.class, 1 end
W.menus = {}
Menu = { ModifyMenu = function(tag, fn) W.menus[#W.menus + 1] = { tag = tag, fn = fn } end }
UISpecialFrames = {}
tinsert = table.insert
_G.WorldMapFrame = W.NewFrame("Frame")
WorldMapFrame._top = 760

-- Valhalla's namespace: the Look (two themes), the Look's window
local ns = { modules = {}, Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.printed = {}
function ns:Print(fmt, ...) ns.printed[#ns.printed + 1] = select("#", ...) > 0 and fmt:format(...) or fmt end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} if m.defaults.enabled == nil then m.defaults.enabled = true end self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end
local THEMES = {
  profession = { key = "profession", text = { 1, 0.82, 0 }, selected = { 1, 1, 1 }, dim = { 0.72, 0.63, 0.45 }, highlight = { 1, 0.85, 0.45, 0.16 } },
  norse = { key = "norse", text = { 1, 0.82, 0 }, selected = { 1, 0.95, 0.72 }, dim = { 0.7, 0.62, 0.45 }, highlight = { 0.85, 0.6, 0.3, 0.18 } },
}
local look, listeners = "profession", {}
ns.Style = { Theme = function() return THEMES[look] end, OnLook = function(fn) listeners[#listeners + 1] = fn end }
local function SetLook(v) look = v for _, fn in ipairs(listeners) do fn(v) end end
local windows = {}
ns.Look = { Window = function(_, f, title, onClose) windows[#windows + 1] = { frame = f, title = title, onClose = onClose } return 21 end }

assert(loadfile(root .. "Data/Forever/QuestChains.lua"))("Valhalla", ns)
local shipped = ns.QuestChainData
-- the test chains (the shipped file's shape)
ns.QuestChainData = { meta = { source = "test", built = "now" }, noSeries = { 87 }, chains = {
  { { 40, "A Fishy Peril" }, { 35, "Further Concerns" }, { 37, "Find the Lost Guards", opt = true }, { 45, "Discover Rolf's Fate" },
    { 71, "Report to Thomas", alt = { { 72, "Report to Thomas (other)" } } }, { 39, "Deliver Thomas' Report" }, side = "A", breaks = { 3 }, src = { "40@x" } },
  { { 26, "A Lesson to Learn" }, { 29, "Trial of the Lake" }, side = "A", class = "DRUID" },
  { { 27, "A Lesson to Learn" }, { 28, "Trial of the Lake" }, side = "H", class = "DRUID" },
  { { 500, "Horde only", side = "H", alt = { { 501, "Alliance version", side = "A" } } }, { 502, "Both" } },
  { { 600, "Lonely" } },                                      -- (one step: no chain)
  { { 700, "Short" }, { 701, "Short 2" } },
  { { 700, "Short" }, { 701, "Short 2" }, { 702, "Short 3" } }, -- (700 in two: the longer chain wins)
} }
assert(loadfile(root .. "Util.lua"))("Valhalla", ns)   -- (1.2.26: the shared helpers, after Core.lua)
assert(loadfile(root .. "Objectives/QuestChains.lua"))("Valhalla", ns)
local mod = ns:GetModule("chains")
local QC = mod.QC

assert(loadfile(root .. "Objectives/QuestChainDetail.lua"))("Valhalla", ns)
local QD = mod.QD

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. detail) or "")) end
end
local function Start(db) mod.db = db or { enabled = true, chainView = true, detailOnClick = true } mod.char = {} mod.enabled = true mod:OnEnable() end
local function Fire(event, a1)
  for _, f in ipairs(W.frames) do
    if rawget(f, "_events") and f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, a1) end
  end
end
local function Shown(f) return f and f._shown end
local function Text()   -- every text line of the detail window, in order
  local out = {}
  for _, fs in ipairs(QD.pools.text) do if fs._shown ~= false and fs._text and fs._text ~= "" then out[#out + 1] = fs._text end end
  return out
end
local function Joined() return table.concat(Text(), "\n") end
local function Has(s) return Joined():find(s, 1, true) ~= nil end
local function Items() local out = {} for _, b in ipairs(QD.pools.item) do if b._shown then out[#out + 1] = b end end return out end
local function RowFor(id)
  for _, f in ipairs(W.frames) do if f._parent == QC.Window() and rawget(f, "questID") == id and f.num then return f end end
end
local function Click(id) local r = RowFor(id) r._scripts.OnClick(r) end

-- the game: the log's selection and readers
W.selected, W.selCalls = 0, {}
W.logText = {}      -- id -> { desc, obj, items = { {name, tex, n, quality, usable, id} }, choices, money, xp }
C_QuestLog.GetSelectedQuest = function() return W.selected end
C_QuestLog.SetSelectedQuest = function(id) W.selCalls[#W.selCalls + 1] = id W.selected = id end
C_QuestLog.GetInfo = function(i) local id = W.order[i] local q = id and W.quests[id] return q and { questID = id, title = q.title, level = q.level, isHeader = false } end
C_QuestLog.GetQuestObjectives = function(id) return W.objectives and W.objectives[id] end
W.selEver = 0
C_QuestLog.SetSelectedQuest = function(id) W.selEver = W.selEver + 1 W.selCalls[#W.selCalls + 1] = id W.selected = id end
-- the readers as the game answers them: the text by log index, the rewards by quest id (nothing by the selection)
function GetQuestLogQuestText(idx) local id = idx and W.order[idx] local t = id and W.logText[id] if t then return t.desc, t.obj end return "", "" end
function GetNumQuestLogRewards(id) local t = id and W.logText[id] return t and t.items and #t.items or 0 end
function GetQuestLogRewardInfo(i, id) local e = W.logText[id].items[i] return e[1], e[2], e[3], e[4], e[5], e[6] end
function GetNumQuestLogChoices(id) local t = id and W.logText[id] return t and t.choices and #t.choices or 0 end
function GetQuestLogChoiceInfo(i, id) local e = W.logText[id].choices[i] return e[1], e[2], e[3], e[4], e[5], e[6] end
function GetQuestLogRewardMoney(id) local t = id and W.logText[id] return t and t.money or 0 end
function GetQuestLogRewardXP(id) local t = id and W.logText[id] return t and t.xp or 0 end

local RS, US, GS = "\30", "\31", "\29"
-- the shipped data's shape: a few test quests
ns.QuestDetailData = { version = 1, meta = { source = "test" }, q = {
  [40] = "dA fish story.\n\nIt has a pipe | in it." .. RS .. "oFind the fish." .. RS .. "rFish (3)" .. US .. "Bait (1)" .. RS .. "l8" .. RS .. "m5" .. RS .. "tDungeon" ..
    RS .. "snpc" .. GS .. "10" .. GS .. "Old Pete" .. RS .. "enpc" .. GS .. "11" .. GS .. "Young Pete" .. RS .. "zThis quest starts and ends in Elwynn Forest." ..
    RS .. "i1" .. GS .. "1" .. GS .. "3" .. GS .. "Fish Hat" .. US .. "2" .. GS .. "5" .. GS .. "1" .. GS .. "Bait" .. RS ..
    "h7" .. GS .. "1" .. GS .. "4" .. GS .. "Big Axe" .. US .. "8" .. GS .. "1" .. GS .. "2" .. GS .. "Small Axe" ..
    RS .. "x1700" .. RS .. "g13000" .. RS .. "p72" .. GS .. "75" .. GS .. "Stormwind" .. US .. "47" .. GS .. "-50" .. GS .. "Ironforge" .. RS .. "nFishing",
  [35] = "dOnly a description.",
  [45] = "dFrom the shipped file." .. RS .. "x900" .. RS .. "l12",
} }
QD.Static(40) -- (decoded on demand)

---------------------------------------------------------------------------
print("== 1. the data: decode, whole numbers, only what is there")
local d = QD.Decode(ns.QuestDetailData.q[40])
ok(d.description:find("A fish story.", 1, true) and d.description:find("a pipe | in it", 1, true), "description kept whole (newlines, a pipe)")
ok(d.objectives == "Find the fish." and d.lines[1] == "Fish (3)" and d.lines[2] == "Bait (1)", "objectives and requirement lines")
ok(d.level == 8 and d.minLevel == 5 and d.type == "Dungeon", "level, required level, type")
ok(d.start[1].kind == "npc" and d.start[1].id == 10 and d.start[1].name == "Old Pete" and d.finish[1].name == "Young Pete", "start and end NPC")
ok(d.zone == "This quest starts and ends in Elwynn Forest.", "zone sentence")
ok(#d.items == 2 and d.items[1].id == 1 and d.items[1].quality == 3 and d.items[1].name == "Fish Hat" and d.items[2].count == 5, "reward items (id, count, quality, name)")
ok(#d.choices == 2 and d.choices[2].name == "Small Axe", "choose-one items")
ok(d.xp == 1700 and d.money == 13000, "XP and money as whole numbers (copper)")
ok(d.rep[1].amount == 75 and d.rep[1].name == "Stormwind" and d.rep[2].amount == -50, "reputation with a name; a loss is negative")
ok(d.learn[1] == "Fishing", "spells learned")
local e = QD.Decode("dText" .. RS .. "l12.5" .. RS .. "xabc" .. RS .. "g-4" .. RS .. "zzone" .. RS .. "qunknown key" .. RS .. "i" .. GS .. "x")
ok(e.description == "Text" and e.level == nil and e.xp == nil and e.money == nil and e.zone == "zone", "a malformed or negative number is dropped; an unknown key ignored")
ok(e.items == nil or #e.items == 0, "a malformed item entry is dropped")
ok(QD.Decode("") == nil and QD.Decode(nil) == nil, "no record: nil")
ok(QD.Static(999) == nil, "a quest with no record: nil")

-- the shipped file
do
  local real = {}
  local saved = ns.QuestDetailData
  assert(loadfile(root .. "Data/Forever/QuestDetails.lua"))("Valhalla", ns)
  real, ns.QuestDetailData = ns.QuestDetailData, saved
  local chainIds = {}
  local chainsrc = assert(io.open(root .. "Data/Forever/QuestChains.lua", "rb")):read("*a")
  for id in chainsrc:gmatch("{%s*(%d+),%s*\"") do chainIds[tonumber(id)] = true end
  local n, bad, notChain, noFields, nonWhole = 0, {}, {}, {}, {}
  for id, rec in pairs(real.q) do
    n = n + 1
    local r = QD.Decode(rec)
    if not r then bad[#bad + 1] = id
    else
      if not chainIds[id] then notChain[#notChain + 1] = id end
      if not (r.description or r.objectives or r.items or r.choices or r.xp or r.money or r.lines or r.level) then noFields[#noFields + 1] = id end
      for _, k in ipairs({ "level", "minLevel", "xp", "money" }) do if r[k] and (r[k] ~= math.floor(r[k]) or r[k] < 0) then nonWhole[#nonWhole + 1] = id end end
      for _, list in ipairs({ r.items or {}, r.choices or {} }) do
        for _, it in ipairs(list) do if not (it.id and it.id > 0 and it.count and it.count >= 1) then nonWhole[#nonWhole + 1] = id end end
      end
    end
  end
  ok(n > 0 and n == real.meta.quests, "shipped data: meta.quests matches the records (" .. n .. ")", tostring(real.meta.quests))
  ok(#bad == 0 and #noFields == 0, "shipped data: every record decodes and has real fields", table.concat(bad, " ") .. " / " .. table.concat(noFields, " "))
  ok(#notChain == 0, "shipped data: every record is a chain quest", table.concat(notChain, " "))
  ok(#nonWhole == 0, "shipped data: levels, XP, money, items and counts are whole numbers", table.concat(nonWhole, " "))
  ok(type(real.meta.source) == "string" and real.meta.source:find("Wowhead", 1, true), "shipped data: its source is named (Wowhead WoW Forever)")
  local sample = real.q[70] and QD.Decode(real.q[70])
  if sample then
    ok(sample.level == 28 and sample.minLevel == 22 and sample.xp == 1700 and sample.start[1].name == "Innkeeper Farley", "quest 70 (Wowhead page): level 28, requires 22, 1,700 XP, starts with Innkeeper Farley")
  end
end

---------------------------------------------------------------------------
print("== 2. the setting: on by default; the gear menu; Valhalla's menu")
W.Reset()
W.NewQuestLog()   -- (nothing in the log yet)
W.faction, W.class = "Alliance", "WARRIOR"
Start({ enabled = true, chainView = true, detailOnClick = mod.defaults.detailOnClick })
ok(mod.defaults.detailOnClick == true and QC.IsDetailOn(), "Quest details on click: on by default (the module's default, filled into an old save's missing key)")
local boxes = {}
W.menus[#W.menus].fn(nil, { CreateCheckbox = function(_, label, get, set) boxes[#boxes + 1] = { label = label, get = get, set = set } end })
ok(boxes[3] and boxes[3].label == "Quest details on click" and boxes[3].get() == true, "the quest log's gear menu: a checkbox 'Quest details on click', ticked")
local panel = assert(io.open(root .. "Map/Panel.lua", "rb")):read("*a")
ok(panel:find('"detailOnClick"', 1, true) and panel:find("QC.IsDetailOn", 1, true) and panel:find("QC.SetDetail", 1, true), "Valhalla's menu: a row next to Chain quest view and Ready to Turn In")

---------------------------------------------------------------------------
print("== 3. nothing until a click; a click opens the window to the right of the chain window")
local function ChainButton(id) for _, f in ipairs(W.frames) do if f.icon and f.questID == id and f.row then return f end end end
W.done = { [40] = true }
QC.Open(45)
local chain = QC.Window()
ok(Shown(chain) and QD.Window() == nil and QD.ShownFor() == nil, "the chain window opens; the detail window does not exist yet (nothing picked for you)")
ok(RowFor(45) and RowFor(40) and RowFor(39), "every line is a button")
ok(RowFor(40)._clicks[1] == "LeftButtonUp" and RowFor(40)._scripts.OnClick ~= nil and RowFor(40)._kind == "Button", "a line takes a left click")
Click(35)
local dw = QD.Window()
ok(Shown(dw) and QD.ShownFor() == 35, "a click on a quest: its detail window opens")
local p = dw._points[#dw._points]
ok(p[1] == "TOPLEFT" and p[2] == chain and p[3] == "TOPRIGHT" and p[4] > 0, "docked to the right of the chain window (its TOPLEFT on the chain window's TOPRIGHT)")
ok(windows[#windows].frame == dw and windows[#windows].title == "Quest details", "in the Look's window (ns.Look:Window): the same frame, title bar and X as the chain window")
ok(dw._strata == "DIALOG" and dw._clamped == true, "kept on the screen, above the map")
local esc = false for _, nm in ipairs(UISpecialFrames) do if nm == "ValhallaQuestChainDetail" then esc = true end end
ok(esc, "Escape closes it")
ok(Has("Only a description."), "its description shown")

---------------------------------------------------------------------------
print("== 4. a quest outside the log and not done: the shipped data, in order, with only what is known")
Click(40)
ok(QD.ShownFor() == 40, "another quest: the window switches to it")
ok(Has("Step 1 of 6"), "the chain line: Step 1 of 6")
ok(Has("Level 8") and Has("Requires level 5") and Has("Type: Dungeon"), "level, required level, type")
ok(Has("Starts: Old Pete") and Has("Ends: Young Pete") and Has("This quest starts and ends in Elwynn Forest."), "start and end NPC, the zone")
ok(Has("A fish story.") and Has("a pipe || in it"), "description (a pipe escaped for the FontString)")
ok(Has("Find the fish.") and Has("Fish (3)") and Has("Bait (1)"), "objectives and the requirement lines")
ok(Has("1,700 experience") and Has("Money: 1g 30s") and Has("1,000") == false, "XP and money, whole numbers (13000 copper = 1g 30s)")
ok(Has("75 reputation with Stormwind") and Has("50 reputation lost with Ironforge"), "reputation, with the faction's name")
ok(Has("You will learn:") and Has("Fishing"), "spells learned")
ok(Has("Choose one of these:") and Has("You will receive:"), "choose-one items and received items, labelled")
local items = Items()
ok(#items == 4 and items[1].item.name == "Big Axe" and items[3].item.name == "Fish Hat", "four item rows: the choices, then the rewards", #items)
ok(items[4].name._text:find("x5", 1, true), "a count above 1 shown (x5)")
ok(items[1]._scripts.OnEnter ~= nil, "an item shows its tooltip on hover")
ok(Has("Source: Wowhead (WoW Forever)") and not Has("quest log"), "the source line: Wowhead only (the quest is not in the log)")
ok(Has("After: A Fishy Peril") == false, "step 1 has no 'After' line")
Click(45)
ok(Has("After: Further Concerns") == false and Has("After:"), "a later step: 'After: <the quest before it in the chain>'")
ok(Has("From the shipped file.") and Has("12 experience") == false and Has("900 experience") and Has("Level 12"), "only the fields the record has: no requirements, no money, no rewards it lacks")
ok(not Has("Money") and not Has("Starts") and not Has("Requires level") and not Has("Type:"), "a field nobody has is left out (never guessed)")

---------------------------------------------------------------------------
print("== 5. a quest with no data at all: the plain words")
Click(71)
ok(Has("Not known yet"), "no record, not in the log: 'Not known yet'")
ok(not Has("Level") and not Has("experience") and #Items() == 0, "and nothing else invented")
ok(Has("After:"), "the chain's own order is still known: the quest before it")

---------------------------------------------------------------------------
print("== 6. switching, the same quest again, the X, Escape, closing the chain window")
Click(40) local first = QD.lastData
Click(40)
ok(QD.ShownFor() == 40 and QD.lastData == first and Shown(dw), "the same quest again: nothing happens (it does not close)")
Click(45)
ok(QD.ShownFor() == 45 and Shown(dw), "another quest: switched, still open")
local closeBtn = windows[#windows].onClose
closeBtn()
ok(not Shown(dw) and QD.ShownFor() == nil, "the X closes it")
ok(Shown(chain), "the chain window stays")
Click(40)
ok(Shown(dw), "a click opens it again")
QC.Close()
ok(not Shown(chain) and not Shown(dw) and QD.ShownFor() == nil, "closing the chain window closes it too")
QC.Open(45)
ok(Shown(chain) and not Shown(dw), "the chain window again: the detail window stays closed until a click")

---------------------------------------------------------------------------
print("== 7. the setting off: lines do not react; turning it off closes the window")
Click(40)
ok(Shown(dw), "on: open")
QC.SetDetail(false)
ok(not Shown(dw) and mod.db.detailOnClick == false, "turned off: closes at once, saved")
QC.OpenDetail(40)
ok(not Shown(dw) and QD.ShownFor() == nil, "off: a click opens nothing")
QC.SetDetail(true)
Click(40)
ok(Shown(dw) and QD.ShownFor() == 40, "on again: it works")

---------------------------------------------------------------------------
print("== 8. a quest in your log: the log's own text first, the file for the rest; the selection is put back")
W.AddQuest(45, "Elwynn Forest", "Discover Rolf's Fate", 10)
W.logText[45] = { desc = "The log's own description.", obj = "The log's objectives.", items = { { "Log Sword", 135274, 1, 4, true, 777 } },
  choices = { { "Log Choice", 1, 1, 2, true, 778 } }, money = 250, xp = 1111 }
W.objectives = { [45] = { { text = "Bring 2 fish: 1/2", finished = false }, { text = "Done thing", finished = true } } }
W.selected, W.selCalls = 4242, {}
Click(45)
ok(QD.ShownFor() == 45 and Has("The log's own description."), "in the log: the game's own description")
ok(Has("The log's objectives.") and Has("Bring 2 fish: 1/2") and Has("Done thing"), "its objectives text, and each objective's progress (C_QuestLog.GetQuestObjectives)")
ok(Has("1,111 experience") and Has("Money: 2s 50c"), "XP and money from the log (it wins over the file's 900)")
local it = Items()
ok(#it == 2 and it[1].item.name == "Log Choice" and it[2].item.id == 777, "reward and choose-one items from the log")
ok(Has("Source: your quest log, Wowhead (WoW Forever)") or Has("Source: your quest log"), "the source line names the quest log")
ok(#W.selCalls == 0 and W.selected == 4242, "the log's selection is never touched (still 4242, no SetSelectedQuest call)", table.concat(W.selCalls, ","))
local calls = #W.selCalls
Click(40) Click(45)
ok(#W.selCalls == calls, "read once, kept: no more selecting for a quest already read")

print("== 9. in combat: nothing selected, the file shows, the log's text comes when combat ends")
W.AddQuest(71, "Elwynn Forest", "Report to Thomas", 10)
W.logText[71] = { desc = "Combat quest text.", obj = "Obj.", items = {}, choices = {}, money = 0, xp = 0 }
W.selCalls = {}
W.combat = true
Click(71)
ok(#W.selCalls == 0, "in combat: the log's selection is not touched")
ok(Has("In combat: your quest log's own text shows when combat ends.") and not Has("Combat quest text."), "a note, no invented text")
W.combat = false
Fire("PLAYER_REGEN_ENABLED")
ok(Has("Combat quest text."), "combat ended: read, and shown")
ok(not Has("In combat: your quest log's own text"), "the note is gone")

print("== 10. one chain at a time; the Look; no Questie, nothing protected")
W.AddQuest(26, "Teldrassil", "A Lesson to Learn", 5)
QC.Build(ns.QuestChainData, "Alliance", "DRUID")
Click(45)
QC.Close()
QC.Build(ns.QuestChainData, "Alliance", "DRUID")
QC.Open(26)
ok(QD.ShownFor() == nil, "another chain opened: a detail window for a quest not in it is closed")
QC.Close()
QC.Build(ns.QuestChainData, "Alliance", "WARRIOR")
QC.Open(45)
Click(40)
SetLook("norse")
ok(QD.ShownFor() == 40 and Shown(dw), "the Look changed: still open")
SetLook("profession")
local function Slurp(path) local f = assert(io.open(path, "rb")) local s = f:read("*a") f:close() return s end
local src = Slurp(root .. "Objectives/QuestChainDetail.lua")
local code = src:gsub("%-%-[^\n]*", "")
ok(not code:find("Questie", 1, true) and not code:find("QuestieLoader", 1, true), "no Questie anywhere in the detail window's code")
ok(not code:find("hooksecurefunc", 1, true) and not code:find("SetAttribute", 1, true) and not code:find("QuestMapFrame_ShowQuestDetails", 1, true), "nothing hooked, no secure attribute, the game's own details panel untouched")
ok(not code:find("wowhead.com", 1, true) and not code:find("http", 1, true), "no web address in the code (nothing fetched at runtime)")
ok(not Slurp(root .. "Data/Forever/QuestDetails.lua"):find("Questie", 1, true), "the data file has no Questie data")


---------------------------------------------------------------------------
print("== 12. a Forever-style client (1.2.91): the log is read by index and by quest id; requirements for every quest")
W.Reset()
W.NewQuestLog()
W.faction, W.class = "Alliance", "WARRIOR"
Start({ enabled = true, chainView = true, detailOnClick = true })
-- the stubs of this section: the text reader wants the log INDEX (no index and a selection of another quest: nothing); the reward
-- readers want the QUEST ID; the lookup by id says nothing (so the tracker's own walk of the log has to find the quest)
local saved = { C_QuestLog.GetLogIndexForQuestID, C_QuestLog.GetInfo, GetQuestLogQuestText, GetNumQuestLogRewards, GetQuestLogRewardInfo,
  GetNumQuestLogChoices, GetQuestLogChoiceInfo, GetQuestLogRewardMoney, GetQuestLogRewardXP }
W.lookupWorks, W.loaded, W.requested, W.reads = false, {}, {}, {}
C_QuestLog.GetLogIndexForQuestID = function(id)
  if not W.lookupWorks then return nil end
  for i, x in ipairs(W.order) do if x == id and W.quests[id] then return i end end return nil
end
C_QuestLog.GetInfo = function(i) local id = W.order[i] local q = id and W.quests[id] return q and { questID = id, title = q.title, difficultyLevel = q.level, isHeader = false } end
C_QuestLog.RequestLoadQuestByID = function(id) W.requested[#W.requested + 1] = id end
function HaveQuestRewardData(id) return W.loaded[id] == true end
function GetQuestLogQuestText(idx) W.reads[#W.reads + 1] = "text:" .. tostring(idx) local id = idx and W.order[idx] local t = id and W.logText[id] if t then return t.desc, t.obj end return "", "" end
function GetNumQuestLogRewards(id) local t = id and W.loaded[id] and W.logText[id] return t and t.items and #t.items or 0 end
function GetQuestLogRewardInfo(i, id) local e = W.logText[id].items[i] return e[1], e[2], e[3], e[4], e[5], e[6] end
function GetNumQuestLogChoices(id) local t = id and W.loaded[id] and W.logText[id] return t and t.choices and #t.choices or 0 end
function GetQuestLogChoiceInfo(i, id) local e = W.logText[id].choices[i] return e[1], e[2], e[3], e[4], e[5], e[6] end
function GetQuestLogRewardMoney(id) local t = id and W.loaded[id] and W.logText[id] return t and t.money or 0 end
function GetQuestLogRewardXP(id) local t = id and W.loaded[id] and W.logText[id] return t and t.xp or 0 end

W.done = {}
W.AddQuest(29, "Teldrassil", "Trial of the Lake", 12)
W.AddQuest(26, "Teldrassil", "A Lesson to Learn", 5)
W.logText[26] = { desc = "Forever description.", obj = "Forever objectives.", items = { { "Moon Staff", 1, 1, 3, true, 901 } }, choices = { { "Pick A", 1, 1, 2, true, 902 }, { "Pick B", 1, 1, 2, true, 903 } }, money = 120, xp = 640 }
W.loaded[26] = true
W.selected, W.selCalls = 4242, {}
QC.Build(ns.QuestChainData, "Alliance", "DRUID")
QC.Open(26)
Click(26)
ok(QD.ShownFor() == 26 and Has("Forever description.") and Has("Forever objectives."), "in the log, the lookup by id says nothing: the quest is found by walking the log, and its text read by log index")
ok(Has("Level 5"), "the level comes from the log entry even when only difficultyLevel is there")
ok(Has("640 experience") and Has("Money: 1s 20c"), "XP and money read by quest id (GetQuestLogRewardXP(questID))")
local it12 = Items()
ok(#it12 == 3 and it12[1].item.id == 902 and it12[3].item.id == 901, "choose-one and reward items read by quest id")
ok(Has("Source: your quest log"), "the source: your quest log")
ok(#W.selCalls == 0 and W.selected == 4242, "the log's selection untouched", table.concat(W.selCalls, ","))
ok(W.reads[1] == "text:2", "the text reader was given the quest's log index", tostring(W.reads[1]))
ok(not Has("Not known yet"), "no 'Not known yet' for a quest in the log")

-- a quest NOT in the log: its rewards by quest id once the game has them, no selection
W.logText[40] = { desc = "(not used: not in the log)", obj = "", items = { { "Fish Hat", 1, 1, 3, true, 921 } }, choices = {}, money = 5000, xp = 777 }
QC.Close() QC.Build(ns.QuestChainData, "Alliance", "WARRIOR") QC.Open(45)
W.selCalls, W.reads, W.requested = {}, {}, {}
W.loaded[40] = false
Click(35)
ok(#W.selCalls == 0 and #W.reads == 0, "a quest not in the log: the log's selection and text reader are not touched")
ok(W.requested[1] == 35, "the game's data for it is asked for (C_QuestLog.RequestLoadQuestByID)")
Click(40)
ok(W.requested[2] == 40 and not Has("777 experience"), "not loaded yet: nothing shown that the game has not given")
W.loaded[40] = true
Fire("QUEST_DATA_LOAD_RESULT", 40)
ok(Has("777 experience") and Has("Money: 50s") and #Items() >= 1, "QUEST_DATA_LOAD_RESULT: repainted with the game's rewards")
ok(Has("Source: the game's quest data"), "the source: the game's quest data (not the quest log)")
ok(not Has("(not used"), "no log text for a quest that is not in the log")
local asked = #W.requested
QD.Close() Click(40)
ok(#W.requested == asked, "asked once, not at every click")

print("== 13. requirements for every quest, whatever the player's progress")
W.done = {}
local function Req(id) QD.Close() Click(id) return Joined() end
local r39 = Req(39)
ok(Has("Requirements") and Has("After: Report to Thomas") and Has("Faction: Alliance"), "a late quest, nothing done: the quest before it and the faction")
ok(Has("Not known yet"), "no description or rewards for it: 'Not known yet', next to its requirements")
W.done = { [71] = true, [39] = true }
r39 = Req(39)
ok(Has("Requirements") and Has("After: Report to Thomas  (done)"), "that quest done, and the one before it done: the requirements are still there, with the state of the one before it")
W.done = {}
local r37 = Req(37)
ok(Has("Optional quest") and Has("After: Further Concerns"), "an optional step: marked, and what comes before it")
Req(72)
ok(Has("Or: Report to Thomas"), "a quest that stands in for another one: 'Or: <the other>'")
ok(Has("After: Discover Rolf's Fate"), "its step's predecessor")
Req(40)
ok(Has("First quest of this chain") and Has("Level 8") and Has("Requires level 5"), "the first quest: said so, with the file's levels")
ok(Has("Next in the chain: Further Concerns"), "the next quest in the chain")
QC.Close() QC.Build(ns.QuestChainData, "Alliance", "DRUID") QC.Open(26) Req(29)
ok(Has("Faction: Alliance") and Has("Class: Druid"), "a class chain: its faction and class")
ok(Has("After: A Lesson to Learn"), "and the quest before it")
-- a quest the game numbers 0 for 'not in the log'
local zero = C_QuestLog.GetLogIndexForQuestID
C_QuestLog.GetLogIndexForQuestID = function() return 0 end
ok(QC.InLog(26) == false, "a lookup that answers 0 means: not in the log")
C_QuestLog.GetLogIndexForQuestID = zero

C_QuestLog.GetLogIndexForQuestID, C_QuestLog.GetInfo, GetQuestLogQuestText, GetNumQuestLogRewards, GetQuestLogRewardInfo,
  GetNumQuestLogChoices, GetQuestLogChoiceInfo, GetQuestLogRewardMoney, GetQuestLogRewardXP = (table.unpack or unpack)(saved)


print("== 14. 1.2.92: the detail code never selects a quest log entry (it blocked the tracker's quest item button)")
local codeOnly = src:gsub("%-%-[^\n]*", "")
ok(not codeOnly:find("SetSelectedQuest", 1, true) and not codeOnly:find("GetSelectedQuest", 1, true) and not codeOnly:find("SelectQuestLogEntry", 1, true), "the code has no SetSelectedQuest, GetSelectedQuest or SelectQuestLogEntry")
ok(not codeOnly:find("Select%w*Quest") and not codeOnly:find("Quest%w*Select"), "no quest-selecting call of any name")
-- every C_QuestLog function the code names is a read (or the data request the tracker also makes)
local okNames = { GetLogIndexForQuestID = true, GetNumQuestLogEntries = true, GetInfo = true, GetQuestObjectives = true, RequestLoadQuestByID = true, IsQuestFlaggedCompleted = true,
  GetItemInfoInstant = true }   -- (this one is C_Item's: an item's icon)
local bad = {}
for name in codeOnly:gmatch("C_QuestLog%.(%w+)") do if not okNames[name] then bad[#bad + 1] = name end end
for name in codeOnly:gmatch("%f[%w_]C%.(%w+)") do if not okNames[name] then bad[#bad + 1] = name end end
ok(#bad == 0, "only these quest log functions are named: lookups, GetInfo, GetQuestObjectives, RequestLoadQuestByID", table.concat(bad, ","))
ok(W.selEver == 0, "through every test above, SetSelectedQuest was never called (" .. W.selEver .. " calls)")
-- a client whose text reader ignores the index (it gives the selected quest's text for every entry): not used
W.Reset() W.NewQuestLog() W.faction, W.class = "Alliance", "WARRIOR" W.done = {}
Start({ enabled = true, chainView = true, detailOnClick = true })
W.AddQuest(35, "Elwynn Forest", "Further Concerns", 10)
W.AddQuest(45, "Elwynn Forest", "Discover Rolf's Fate", 10)
W.logText[35] = { desc = "Selected quest's text.", obj = "Sel obj.", items = {}, choices = {}, money = 0, xp = 0 }
W.selected = 35
local keepText = GetQuestLogQuestText
function GetQuestLogQuestText() local t = W.logText[W.selected] return t and t.desc or "", t and t.obj or "" end   -- (ignores the index)
QD.ForgetIndexTrust()
for k in pairs(QD.live) do QD.live[k] = nil end
QC.Build(ns.QuestChainData, "Alliance", "WARRIOR") QC.Open(45) QD.Close() Click(45)
ok(not Has("Selected quest's text."), "a text reader that ignores the index: its text is not shown as quest 45's")
ok(Has("From the shipped file."), "the shipped data's description is shown instead")
ok(W.selected == 35 and W.selEver == 0, "and still nothing selected")
GetQuestLogQuestText = keepText
QD.ForgetIndexTrust()

print("== 11. the TOC, the version, the changelog")
local toc = Slurp(root .. "Valhalla.toc")
local a, c, e1 = toc:find("Data\\Forever\\QuestDetails.lua", 1, true), toc:find("Objectives\\QuestChains.lua", 1, true), toc:find("Objectives\\QuestChainDetail.lua", 1, true)
ok(a and c and e1 and a < e1 and c < e1, "TOC: the data file, then the chain window, then the detail window")
ok(toc:find("## Version: 1.2.92", 1, true) ~= nil, "TOC: version 1.2.92")
local cl = Slurp(root .. "Data/Forever/Changelog.lua")
ok(cl:find('version = "1.2.92"', 1, true) and cl:find('version = "1.2.91"', 1, true) and cl:find('version = "1.2.90"', 1, true) and cl:find("Quest details", 1, true) and cl:find('version = "1.2.89"', 1, true), "changelog has 1.2.92, 1.2.91, 1.2.90 (quest details) and keeps 1.2.89")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
