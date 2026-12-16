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
ok(Has("1,700 experience") and Has("1|T") and Has("30|T") and not Has("Money:") and Has("1,000") == false, "XP and money, whole numbers (13000 copper = 1g 30s)")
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
ok(Has("1,111 experience") and Has("2|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 50|T") and not Has("Money:"), "XP and money from the log (it wins over the file's 900)")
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
ok(Has("640 experience") and Has("1|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 20|T") and not Has("Money:"), "XP and money read by quest id (GetQuestLogRewardXP(questID))")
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
ok(Has("777 experience") and Has("50|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t") and not Has("Money:") and #Items() >= 1, "QUEST_DATA_LOAD_RESULT: repainted with the game's rewards")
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
  GetItemInfoInstant = true, GetItemIconByID = true, GetItemNameByID = true, GetItemQualityByID = true, GetItemQualityColor = true, RequestLoadItemDataByID = true, IsItemDataCachedByID = true }   -- (C_Item's: an item's icon, name, quality; the request to load one)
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

print("== 15. 1.2.93: the money of the whole chain (coin icons); the detail window shows coin icons, no 'Money:' label")
local GOLD, SILVER, COPPER = "Interface\\MoneyFrame\\UI-GoldIcon", "Interface\\MoneyFrame\\UI-SilverIcon", "Interface\\MoneyFrame\\UI-CopperIcon"
local function Coin(g, s, c)
  local out = {}
  if g and g > 0 then out[#out + 1] = ("%s|T%s:0:0:2:0|t"):format(tostring(g), GOLD) end
  if s and s > 0 then out[#out + 1] = ("%d|T%s:0:0:2:0|t"):format(s, SILVER) end
  if c and c > 0 then out[#out + 1] = ("%d|T%s:0:0:2:0|t"):format(c, COPPER) end
  return table.concat(out, " ")
end
-- the icon string
ok(QD.Coins(13000) == Coin(1, 30), "Coins: 13000 copper = 1 gold 30 silver, each with its game texture (UI-GoldIcon, UI-SilverIcon), no copper")
ok(QD.Coins(5) == Coin(0, 0, 5) and QD.Coins(100) == Coin(0, 1) and QD.Coins(10000) == Coin(1), "Coins: a zero coin is left out")
ok(QD.Coins(0) == ("0|T%s:0:0:2:0|t"):format(COPPER), "Coins: nothing is 0 copper")
ok(QD.Coins(12345678) == ("1,234|T%s:0:0:2:0|t 56|T%s:0:0:2:0|t 78|T%s:0:0:2:0|t"):format(GOLD, SILVER, COPPER), "Coins: thousands in the gold")
ok(QD.Coins(nil) == "" and QD.Coins(-5) == "" and QD.Coins(1.5) == "", "Coins: nothing, a negative or a fraction gives no text")
ok(QD.Coins(13000):find("Interface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t", 1, true) ~= nil, "Coins: the texture string the game's own coins use")

-- the data: chain 40 (Alliance): 40 g13000 (level known), 35 only a description (money unknown), 37 optional, 45 level 12 and no money (none),
-- 71 / 72 (an 'or' step), 39
local Q15 = ns.QuestDetailData.q
Q15[500] = "dHorde copy" .. RS .. "l10" .. RS .. "g100" QD.ForgetStatic()
Q15[501] = "dAlliance copy" .. RS .. "l10" .. RS .. "g700" QD.ForgetStatic()
Q15[502] = "dBoth" .. RS .. "l10" .. RS .. "g50" QD.ForgetStatic()
local function Fresh(side)
  W.Reset() W.NewQuestLog() W.faction, W.class = side or "Alliance", "WARRIOR" W.done = {} W.logText = {} W.combat = false
  for k in pairs(QD.live) do QD.live[k] = nil end
  QD.ForgetIndexTrust()
  Start({ enabled = true, chainView = true, detailOnClick = true })
  QC.Close() QD.Close()
  QC.Build(ns.QuestChainData, side or "Alliance", "WARRIOR")
end
local function Chain(id) return QC.Of(id).chain end
Fresh()
local m = QD.ChainMoney(Chain(40))
ok(m.copper == 13000 and m.known == 2 and m.unknown == 3 and m.counted == 5, "sum: known money added (40: 13000, 45: none), 3 unknown (35, 71, 39), the optional step left out",
  ("copper %s known %s unknown %s counted %s"):format(m.copper, m.known, m.unknown, m.counted))
ok(m.optional == 1, "the optional step is counted as left out")
ok(QD.MoneyLine(m) == "Total Gold Reward: " .. Coin(1, 30) .. "  (3 quests not known yet)", "the line: the coins, then the short note with the number of quests not known",
  QD.MoneyLine(m))
Q15[39] = "dLast" .. RS .. "l12" .. RS .. "g250" QD.ForgetStatic()
local m2 = QD.ChainMoney(Chain(40))
ok(m2.copper == 13250 and m2.unknown == 2, "a quest with its page saved joins the sum (39: 250)")
-- 1 unknown reads as a singular
Q15[35] = "dOnly a description." .. RS .. "l9" QD.ForgetStatic()
local m3 = QD.ChainMoney(Chain(40))
ok(m3.unknown == 1 and QD.MoneyLine(m3):find("(1 quest not known yet)", 1, true), "one quest not known: '(1 quest not known yet)'")
-- nothing unknown: no note
Q15[71] = "dOr" .. RS .. "l10" .. RS .. "g200" QD.ForgetStatic()
local m4 = QD.ChainMoney(Chain(40))
ok(m4.unknown == 0 and m4.copper == 13450 and QD.MoneyLine(m4) == "Total Gold Reward: " .. Coin(1, 34, 50), "everything known: the total and no note", QD.MoneyLine(m4))
-- (an 'or' step counts one quest)
Q15[72] = "dOr other" .. RS .. "l10" .. RS .. "g9000" QD.ForgetStatic()
ok(QD.ChainMoney(Chain(40)).copper == 13450, "an 'or' step is counted once (the main quest), not both paths")
W.done[72] = true
ok(QD.ChainMoney(Chain(40)).copper == 13450 - 200 + 9000, "an 'or' quest you did stands in for its step")
W.done = {}
-- an optional step you did counts
Q15[37] = "dOptional" .. RS .. "l9" .. RS .. "g30" QD.ForgetStatic()
ok(QD.ChainMoney(Chain(40)).copper == 13450, "an optional step you have not done is not added")
W.done[37] = true
ok(QD.ChainMoney(Chain(40)).copper == 13480, "an optional step you did is added")
W.done = {}
-- none known / none at all
ok(QD.MoneyLine({ copper = 0, known = 0, unknown = 4, counted = 4, optional = 0 }) == "Total Gold Reward: not known yet", "nothing known: 'not known yet', not a guess")
ok(QD.MoneyLine({ copper = 0, known = 3, unknown = 0, counted = 3, optional = 0 }) == "Total Gold Reward: none", "all known and no money: 'none'")
ok(QD.MoneyLine({ copper = 0, known = 2, unknown = 2, counted = 4, optional = 0 }):find("none so far", 1, true) ~= nil, "some known with no money and some not known: 'none so far' and the note")
ok(QD.MoneyOf(999999) == nil, "a quest with no page and not in the log: not known (nil), never 0")
ok(QD.MoneyOf(700) == nil, "a quest with no data: nil")

-- the player's side: Horde and Alliance copies of one step are not both added up
Fresh("Alliance")
ok(QD.ChainMoney(Chain(502)).copper == 750 and QD.ChainMoney(Chain(502)).counted == 2, "Alliance: the Alliance copy (700) and the shared step (50), not the Horde copy")
Fresh("Horde")
ok(QD.ChainMoney(Chain(502)).copper == 150 and QD.ChainMoney(Chain(502)).counted == 2, "Horde: the Horde copy (100) and the shared step (50), not the Alliance copy")
-- one chain with both copies kept (no side set on them): counted once per step, not twice
do
  local c = { steps = { { id = 500, name = "a", alt = { { id = 501, name = "b" } } }, { id = 502, name = "c" } }, breaks = {} }
  ok(QD.ChainMoney(c).copper == 150 and QD.ChainMoney(c).counted == 2, "a step with two copies and no side: one of them, the step's own quest")
  local twice = { steps = { { id = 500, name = "a" }, { id = 500, name = "a again" } }, breaks = {} }
  ok(QD.ChainMoney(twice).copper == 100 and QD.ChainMoney(twice).counted == 1, "a quest id is never added twice")
end
ok(QD.ChainMoney(nil).copper == 0 and QD.ChainMoney({}).counted == 0, "no chain: nothing")

-- the quest log's number wins over the file's, and a log quest the game answers 0 for is a known none
Fresh("Alliance")
W.AddQuest(40, "Elwynn Forest", "A Fishy Peril", 8)
W.logText[40] = { desc = "Log text.", obj = "Obj.", items = {}, choices = {}, money = 777, xp = 0 }
ok(QD.MoneyOf(40) == 777, "a quest in your log: the game's money by quest ID (777), not the file's 13000")
W.AddQuest(35, "Elwynn Forest", "Further Concerns", 9)
W.logText[35] = { desc = "x", obj = "y", items = {}, choices = {}, money = 0, xp = 0 }
Q15[35] = "dOnly a description." QD.ForgetStatic()
for k in pairs(QD.live) do QD.live[k] = nil end
ok(QD.MoneyOf(35) == 0, "a log quest with no money and no page: the game answered, so none (0), not unknown")
W.combat = true
for k in pairs(QD.live) do QD.live[k] = nil end
ok(QD.MoneyOf(40) == 13000, "in combat the log is not read: the file's number")
ok(QD.MoneyOf(35) == nil, "in combat a log quest with no page: not known")
W.combat = false
ok(W.selEver == 0 and #W.selCalls == 0, "and no quest was ever selected (the total only reads)")
Fresh("Alliance")

-- the chain window: the line under the step count; the rows move down; nothing known says so
W.AddQuest(45, "Elwynn Forest", "Discover Rolf's Fate", 12)
W.logText[45] = { desc = "t", obj = "o", items = {}, choices = {}, money = 0, xp = 0 }
QC.Open(45)
local win15 = QC.Window()
ok(win15.money and win15.money._shown ~= false and win15.money._text == "Total Gold Reward: " .. Coin(1, 34, 50) .. "  (1 quest not known yet)", "the chain window shows the money line", tostring(win15.money and win15.money._text))
local r40 = RowFor(40)
local firstY
for _, pt in ipairs(r40._points) do if pt[1] == "TOPLEFT" then firstY = pt[5] end end
ok(firstY == -(win15.top or 0) - 52 - QC.MONEY_H, "the rows start below the money line", tostring(firstY))
QC.Close()
Q15[39], Q15[71], Q15[72], Q15[37] = nil, nil, nil, nil QD.ForgetStatic() QD.ForgetStatic()
for k in pairs(QD.live) do QD.live[k] = nil end
for _, k in ipairs({ 35, 45 }) do W.Drop(k) end
Fresh("Alliance")
QC.Open(40)
ok(QC.Window().money._text:find("quests not known yet)", 1, true) and QC.Window().money._text:find(Coin(1, 30), 1, true), "known total with the note in the window: " .. tostring(QC.Window().money._text))
-- money arrives later (the game loads a quest's data): the window follows
W.AddQuest(71, "Elwynn Forest", "Report to Thomas", 10)
W.logText[71] = { desc = "t", obj = "o", items = {}, choices = {}, money = 5000, xp = 0 }
local before = QC.Window().money._text
Fire("QUEST_DATA_LOAD_RESULT", 71)
ok(QC.Window().money._text ~= before and QC.Window().money._text:find(Coin(1, 80), 1, true), "QUEST_DATA_LOAD_RESULT: the chain's money line repainted")
QC.Close()

-- the detail window: coin icons instead of the 'Money:' label
Fresh("Alliance")
QC.Open(40) Click(40)
ok(Has(Coin(1, 30)) and not Has("Money:"), "detail window: the coins (1g 30s as icons), no 'Money:' label")
ok(Has("1|T" .. GOLD), "the coin text reaches the window's text raw (its | is not doubled)")
do
  local found
  for _, fs in ipairs(QD.pools.text) do if fs._text == Coin(1, 30) then found = fs end end
  ok(found ~= nil, "the money line is its own line: only the icons")
end
Fresh("Alliance")

-- the shipped data: A Supernatural Device's chain
do
  local shippedNs = { QuestDetailData = nil }
  local saved15 = ns.QuestDetailData
  assert(loadfile(root .. "Data/Forever/QuestDetails.lua"))("Valhalla", ns)
  local real = ns.QuestDetailData
  ns.QuestDetailData = real
  local savedChains = ns.QuestChainData
  ns.QuestChainData = shipped
  QC.Build(shipped, "Alliance", "WARRIOR")
  W.Reset() W.NewQuestLog() W.done = {}
  for k in pairs(QD.live) do QD.live[k] = nil end
  local entry = QC.Of(8924)
  ok(entry ~= nil and #entry.chain.steps == 5, "A Supernatural Device's chain is there for an Alliance player: 5 steps")
  local mm = QD.ChainMoney(entry.chain)
  local want, wantKnown = 0, 0
  for _, s in ipairs(entry.chain.steps) do
    local d = QD.Decode(real.q[s.id])
    if d then wantKnown = wantKnown + 1 want = want + (d.money or 0) end
  end
  ok(mm.counted == 5 and mm.known == wantKnown and mm.copper == want, ("the shipped chain: the sum of its saved pages' money (%d copper, %d of 5 known)"):format(mm.copper, mm.known))
  ok(mm.copper > 0, "and it pays money")
  local horde = QC.Build(shipped, "Horde", "WARRIOR") and QC.Of(8924)
  local mh = QD.ChainMoney(horde.chain)
  ok(mh.counted == 5, "Horde: also 5 quests (8923 stands in for 8922), not 6")
  QC.Build(shipped, "Alliance", "WARRIOR")
  ns.QuestChainData, ns.QuestDetailData = savedChains, saved15
end
Fresh("Alliance")
local src15 = Slurp(root .. "Objectives/QuestChainDetail.lua")
ok(not src15:find("SetSelectedQuest%(") and not src15:find("SelectQuestLogEntry"), "the money code is read only: no quest-selecting call")
local srcQC = Slurp(root .. "Objectives/QuestChains.lua")
ok(srcQC:find("QD.ChainMoney", 1, true) ~= nil, "the chain window asks for the chain's money")

print("== 16. 1.2.94: reward items show their icon, quality colour and count; the real item tooltip; items not loaded are asked for and repaint")
-- the game's item readers: GetItemInfoInstant answers at once (its FIFTH answer is the icon), the name and quality only for a loaded item
W.icons = { [1] = 111, [2] = 222, [7] = 777, [8] = 888, [903] = 903903, [904] = 904904 }
W.itemData = { [1] = { name = "Fish Hat", q = 3 }, [2] = { name = "Bait", q = 1 }, [7] = { name = "Big Axe", q = 4 }, [8] = { name = "Small Axe", q = 2 } }
W.itemReq, W.tipItem, W.tipLink = {}, nil, nil
local qcolor = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 } }
C_Item = {
  GetItemInfoInstant = function(id) if W.icons[id] then return id, "Armor", "Cloth", "INVTYPE_HEAD", W.icons[id], 4, 1 end end,
  GetItemNameByID = function(id) return W.itemData[id] and W.itemData[id].name end,
  GetItemQualityByID = function(id) return W.itemData[id] and W.itemData[id].q end,
  GetItemQualityColor = function(q) local c = qcolor[q] if c then return c[1], c[2], c[3], "ff" end end,
  RequestLoadItemDataByID = function(id) W.itemReq[#W.itemReq + 1] = id end,
}
GameTooltip.SetOwner = function(self, o) W.tipOwner = o end
GameTooltip.SetItemByID = function(self, id) W.tipItem = id end
GameTooltip.SetHyperlink = function(self, l) W.tipLink = l end
GameTooltip.Show = function() W.tipShown = true end
GameTooltip.Hide = function() W.tipShown = false end
local function Near(a, b) return a and b and math.abs(a[1] - b[1]) < 0.001 and math.abs(a[2] - b[2]) < 0.001 and math.abs(a[3] - b[3]) < 0.001 end

Fresh("Alliance")
QC.Open(40) Click(40)
local rows = Items()
ok(#rows == 4, "Hunting-style quest with 2 choose-one and 2 guaranteed items: four rows", #rows)
ok(rows[1].icon._tex == 777 and rows[2].icon._tex == 888 and rows[3].icon._tex == 111 and rows[4].icon._tex == 222,
  "every row has its item's icon (read from GetItemInfoInstant's fifth answer: the root cause was reading the first four)", tostring(rows[1].icon._tex) .. "," .. tostring(rows[3].icon._tex))
ok(rows[1].name._text == "Big Axe" and rows[3].name._text == "Fish Hat", "the item's name")
ok(Near(rows[1].name._tc, qcolor[4]) and Near(rows[2].name._tc, qcolor[2]) and Near(rows[3].name._tc, qcolor[3]) and Near(rows[4].name._tc, qcolor[1]),
  "the name in the item's quality colour (epic, uncommon, rare, common)")
ok(rows[4].name._text == "Bait  x5" and rows[3].name._text:find("x") == nil, "the count only when above 1 (Bait  x5; Fish Hat has none)")
ok(#W.itemReq == 0, "loaded items are not asked for again")
rows[1]._scripts.OnEnter(rows[1])
ok(W.tipItem == 7 and W.tipOwner == rows[1] and W.tipShown == true, "hover: the game's own item tooltip by item ID (GameTooltip:SetItemByID)")
rows[1]._scripts.OnLeave(rows[1])
ok(W.tipShown == false, "leaving hides it")
-- GetItemIconByID is used when the client has it
C_Item.GetItemIconByID = function(id) return (W.icons[id] or 0) + 1 end
QD.Refresh()
ok(Items()[1].icon._tex == 778, "the item icon reader by ID (C_Item.GetItemIconByID) when there is one")
C_Item.GetItemIconByID = nil

-- an item the client has not loaded: the game's question mark and 'Item <id>', asked for, repainted when it arrives
Q15[404] = "dTest items" .. RS .. "l10" .. RS .. "i903" .. GS .. "1" .. GS .. "" .. GS .. "" .. US .. "904" .. GS .. "3" .. GS .. "" .. GS .. ""
QD.ForgetStatic()
ns.QuestChainData.chains[#ns.QuestChainData.chains + 1] = { { 404, "Test items" }, { 405, "Test items 2" }, side = "A" }
Fresh("Alliance")
QC.Open(404) Click(404)
local r = Items()
ok(#r == 2 and r[1].name._text == "Item 903" and r[2].name._text == "Item 904  x3", "an item not loaded: 'Item <id>' and its count, never nothing")
ok(r[1].icon._tex == 903903, "its icon is known at once (client data)")
ok(Near(r[1].name._tc, { 1, 1, 1 }), "quality not known: white")
ok(#W.itemReq == 2 and W.itemReq[1] == 903 and W.itemReq[2] == 904, "both were asked for (C_Item.RequestLoadItemDataByID)", table.concat(W.itemReq, ","))
QD.Refresh()
ok(#W.itemReq == 2, "asked once, not on every repaint")
W.itemData[903] = { name = "Late Blade", q = 4 }
Fire("ITEM_DATA_LOAD_RESULT", 903)
r = Items()
ok(r[1].name._text == "Late Blade" and Near(r[1].name._tc, qcolor[4]), "ITEM_DATA_LOAD_RESULT: repainted with the name and the quality colour")
W.itemData[904] = { name = "Late Shield", q = 2 }
Fire("GET_ITEM_INFO_RECEIVED", 904)
r = Items()
ok(r[2].name._text == "Late Shield  x3" and Near(r[2].name._tc, qcolor[2]), "GET_ITEM_INFO_RECEIVED: repainted too")
local nreq = #W.itemReq
Fire("ITEM_DATA_LOAD_RESULT", 55555)
ok(#W.itemReq == nreq, "another item's load result does nothing")
-- the icon is unknown too (no client data): the question mark, then the icon
W.icons[904] = nil
W.itemData[904] = nil
QD.Refresh()
ok(Items()[2].icon._tex == QD.UNKNOWN_ICON and Items()[2].name._text == "Item 904  x3", "no icon known: the game's question-mark icon")
-- hovering an item not loaded yet asks for it and still shows the game's tooltip
W.clock = (W.clock or 0) + 31
W.itemReq = {}
Items()[2]._scripts.OnEnter(Items()[2])
ok(W.tipItem == 904 and W.itemReq[1] == 904, "hover on an unloaded item: the tooltip, and a request for it")
-- a client with no RequestLoadItemDataByID: Item:CreateFromItemID(id):ContinueOnItemLoad
do
  local keep = C_Item.RequestLoadItemDataByID
  C_Item.RequestLoadItemDataByID = nil
  local got, cb
  Item = { CreateFromItemID = function(self, id) got = id return { ContinueOnItemLoad = function(_, fn) cb = fn end } end }
  W.clock = W.clock + 31
  QD.Refresh()
  ok(got ~= nil and cb ~= nil, "no request function: Item:CreateFromItemID(id):ContinueOnItemLoad is used")
  W.icons[904], W.itemData[904] = 904904, { name = "Via Item", q = 3 }
  cb()
  ok(Items()[2].name._text == "Via Item  x3", "and the window repaints when it calls back")
  Item = nil
  C_Item.RequestLoadItemDataByID = keep
end
-- quality missing in the data: read by item id
Q15[406] = "dQ" .. RS .. "l10" .. RS .. "i8" .. GS .. "1" .. GS .. "" .. GS .. "Small Axe"
QD.ForgetStatic()
ns.QuestChainData.chains[#ns.QuestChainData.chains + 1] = { { 406, "Quality" }, { 407, "Quality 2" }, side = "A" }
Fresh("Alliance")
QC.Open(406) Click(406)
ok(Near(Items()[1].name._tc, qcolor[2]), "the page gave no quality: the game's quality by item ID (uncommon green)")
-- a quest in your log: the reward's own icon (GetQuestLogRewardInfo's second answer) and quality
Fresh("Alliance")
W.AddQuest(45, "Elwynn Forest", "Discover Rolf's Fate", 12)
W.logText[45] = { desc = "t", obj = "o", items = { { "Log Reward", 55501, 2, 4, true, 8888 } }, choices = { { "Log Pick", 55502, 1, 3, true, 8889 } }, money = 0, xp = 0 }
QC.Open(45) Click(45)
local lr = Items()
ok(#lr == 2 and lr[1].item.id == 8889 and lr[2].item.id == 8888, "a quest in the log: its choose-one and reward items")
ok(lr[1].icon._tex == 55502 and lr[2].icon._tex == 55501, "the game's own reward icon is used (GetQuestLogRewardInfo's texture)")
ok(lr[2].name._text == "Log Reward  x2" and Near(lr[2].name._tc, qcolor[4]) and Near(lr[1].name._tc, qcolor[3]), "name, count and quality from the game's answer")
ok(W.selEver == 0 and #W.selCalls == 0, "and still no quest selected")
-- the colour table without the game's colour function
C_Item.GetItemQualityColor = nil
ok(Near(QD.QualityColor(4), { 0.64, 0.21, 0.93 }) and Near(QD.QualityColor(nil), { 1, 1, 1 }) and Near(QD.QualityColor(99), { 1, 1, 1 }), "the colour table: epic purple; unknown quality white")
-- the label
Fresh("Alliance")
QC.Open(40)
ok(QC.Window().money._text:find("Total Gold Reward: ", 1, true) == 1 and not QC.Window().money._text:find("Chain money", 1, true), "the chain window label is 'Total Gold Reward'")
ok(QC.Window().money._text:find("quests not known yet)", 1, true) ~= nil, "with the coin icons and the unknown-count note still")
local src16 = Slurp(root .. "Objectives/QuestChainDetail.lua")
ok(src16:find("Chain money", 1, true) == nil, "no 'Chain money' text left in the code")
ok(not src16:gsub("%-%-[^\n]*", ""):find("%f[%w_]IsModifiedClick") and not src16:find("InsertLink", 1, true), "no shift-click chat linking (kept out: it calls the game's chat code)")
-- the reference case of the screenshot: A Supernatural Device's step 2, The Ectoplasmic Distiller (8921), from the shipped data
do
  local saved16, savedChains = ns.QuestDetailData, ns.QuestChainData
  assert(loadfile(root .. "Data/Forever/QuestDetails.lua"))("Valhalla", ns)
  local real16 = ns.QuestDetailData
  ns.QuestChainData = shipped
  QD.ForgetStatic()
  W.Reset() W.NewQuestLog() W.faction, W.class = "Alliance", "WARRIOR" W.done = {} W.logText = {} W.combat = false
  for k in pairs(QD.live) do QD.live[k] = nil end
  Start({ enabled = true, chainView = true, detailOnClick = true })
  QC.Close() QD.Close()
  QC.Build(shipped, "Alliance", "WARRIOR")
  W.icons[22320] = 133890
  W.itemData[22320] = nil   -- (not cached: the name and quality come from the page)
  W.itemReq, W.tipItem = {}, nil
  QC.Open(8921) Click(8921)
  local mux
  for _, b in ipairs(Items()) do if b.item.id == 22320 then mux = b end end
  ok(mux ~= nil and mux.name._text == "Mux's Quality Goods", "Mux's Quality Goods: a reward row with its name")
  ok(mux and mux.icon._tex == 133890, "its icon (never the blank grey square)")
  ok(mux and Near(mux.name._tc, qcolor[1]), "its quality colour (common, from the saved page)")
  ok(mux and W.itemReq[1] == 22320, "it is not cached: asked for")
  if mux then mux._scripts.OnEnter(mux) end
  ok(W.tipItem == 22320 and W.tipOwner == mux, "hover: the game's item tooltip for it")
  -- the tooltip is set again when the item arrives while the pointer is still on it
  GameTooltip.GetOwner = function() return W.tipOwner end
  W.tipItem = nil
  W.itemData[22320] = { name = "Mux's Quality Goods", q = 1 }
  Fire("ITEM_DATA_LOAD_RESULT", 22320)
  ok(W.tipItem == 22320, "the item loads while hovering: its tooltip is set again")
  GameTooltip.GetOwner = nil
  -- the requirement: Required money: 40 gold, as coin icons and no "(1)"
  ok(Has("Required money: " .. Coin(40)), "Required money: 40 gold as the gold coin icon", Joined():match("Required money[^\n]*") or "no such line")
  ok(not Has("Required money: 40 (1)") and not Has("Required money: @"), "no '40 (1)' and no raw marker")
  ok(Has("Delicate Arcanite Converter (1)"), "the item requirements keep their counts")
  QC.Close() QD.Close()
  ns.QuestDetailData, ns.QuestChainData = saved16, savedChains
  QD.ForgetStatic()
end
-- IsItemDataCachedByID decides "loaded" when the client has it
do
  C_Item.IsItemDataCachedByID = function(id) return id == 1 end
  W.itemReq = {} W.clock = W.clock + 31
  local info1, info7 = QD.ItemInfo(1, { name = "Fish Hat", icon = 1, quality = 3 }), QD.ItemInfo(7, { name = "Big Axe", icon = 1, quality = 4 })
  ok(info1.cached and info1.complete and not info7.cached and not info7.complete, "a name from the page does not make the item loaded: the client's own answer decides")
  C_Item.IsItemDataCachedByID = nil
end
-- the same line from a synthetic record, and an old-format line is shown as it is
Q15[408] = "dRequirement test" .. RS .. "l10" .. RS .. "rThing (2)" .. US .. "Required money: @12345"
QD.ForgetStatic()
ns.QuestChainData.chains[#ns.QuestChainData.chains + 1] = { { 408, "Req" }, { 409, "Req 2" }, side = "A" }
Fresh("Alliance")
QC.Open(408) Click(408)
ok(Has("Required money: " .. Coin(1, 23, 45)) and Has("Thing (2)") and not Has("@12345"), "Required money from copper: 1g 23s 45c as icons")
QC.Close()
Fresh("Alliance")
C_Item = nil

print("== 17. 1.2.95: versions of a quest that share a name are ONE row (Just Compensation, step 1 of In Search of Anthion)")
do
  local savedChains, savedData = ns.QuestChainData, ns.QuestDetailData
  ns.QuestChainData = shipped
  local function Rows(chain, cur) return (QC.Lines(chain, cur)) end
  local function Alliance()
    Fresh("Alliance")
    QC.Build(shipped, "Alliance", "WARRIOR")
  end
  Alliance()
  local e = QC.Of(8926)
  ok(e ~= nil and e.chain.steps[1].name == "Just Compensation", "Just Compensation (Alliance): step 1 of its chain")
  local st1 = e.chain.steps[1]
  ok(#st1.versions == 17, "its 17 Alliance versions are one entry", #st1.versions)
  ok(st1.alt == nil, "none of them is an 'or' alternative: no other name in the step")
  local rows = Rows(e.chain, 8926)
  ok(#rows == #e.chain.steps, "one row per step: " .. #rows .. " rows for " .. #e.chain.steps .. " steps (no 16 'or Just Compensation' rows)")
  local jc = 0
  for _, r in ipairs(rows) do if r.name == "Just Compensation" then jc = jc + 1 end end
  ok(jc == 1, "Just Compensation shows once", jc)
  ok(rows[1].id == 8926 and not rows[1].alt and rows[1].versions == 17, "the row is step 1, first version when nothing says otherwise")
  ok(QC.Of(84170) and QC.Of(84170).chain == e.chain and QC.Of(97448).step == 1 and QC.Of(8937).chain == e.chain, "every version opens the same chain, at step 1")
  ok(QC.Of(8927) == nil or QC.Of(8927).chain ~= e.chain or QC.Of(8938) == nil, "the Horde versions are not this character's")

  -- the representative: completed, then in the log, then the class / race by the data, then the first
  local Q = ns.QuestDetailData.q
  Q[84166] = "dWarrior copy" .. RS .. "l10" .. RS .. "cWarrior"
  Q[84167] = "dPaladin copy" .. RS .. "l10" .. RS .. "cPaladin"
  Q[8932] = "dHuman copy" .. RS .. "l10" .. RS .. "aHuman"
  QD.ForgetStatic()
  W.className, W.raceName = "Warrior", "Dwarf"
  function UnitClass() return W.className or "x", W.class, 1 end
  function UnitRace() return W.raceName or "x", W.raceName, 1 end
  ok(QC.Rep(st1).id == 84166, "no progress: the version Wowhead gives to your class (Warrior) is shown, not the first")
  ok(rows[1].id == 8926 and Rows(e.chain)[1].id == 84166, "the row follows it")
  W.className, W.raceName = "Mage", "Human"
  ok(QC.Rep(st1).id == 8932, "no class match: the version for your race (Human)")
  W.className, W.raceName = "Mage", "Orc"
  ok(QC.Rep(st1).id == 8926, "nothing matches: the first version")
  W.className, W.raceName = "Warrior", "Dwarf"
  W.AddQuest(8934, "Elwynn Forest", "Just Compensation", 10)
  ok(QC.Rep(st1).id == 8934, "a version in your log beats the class match")
  W.done[84170] = true
  ok(QC.Rep(st1).id == 84170, "a version you completed beats the one in your log")
  local r2, done2 = QC.Lines(e.chain, nil)
  ok(r2[1].done and r2[1].id == 84170 and done2 == 1 and #r2 == #e.chain.steps, "done when any version is done: the row is done, 1 step done")
  W.done = {}
  local r3 = QC.Lines(e.chain, nil)
  ok(r3[1].inLog and not r3[1].done and r3[1].id == 8934, "in the log when any version is: 'In your log'")
  W.Drop(8934)
  local r4 = QC.Lines(e.chain, 97448)
  ok(r4[1].here, "the quest clicked is any version: the row is the selected one")

  -- the window: one row, the name once, not "or ..."
  Alliance()
  QC.Open(8926)
  local texts = {}
  for _, f in ipairs(W.frames) do if f._parent == QC.Window() and rawget(f, "questID") and f.num and f._shown then texts[#texts + 1] = f.text._text end end
  local orJC = 0
  for _, t in ipairs(texts) do if t:find("or Just Compensation", 1, true) then orJC = orJC + 1 end end
  ok(#texts == #e.chain.steps and orJC == 0, "the chain window: " .. #texts .. " rows, no 'or Just Compensation'", #texts)
  ok(QC.Window().sub._text:find("Step 1 of " .. #e.chain.steps, 1, true) ~= nil, "'Step 1 of N' counts steps, not versions")

  -- the detail window: no "Or:" for same-name versions
  QC.Open(8926)
  Click(QC.Lines(QC.Of(8926).chain, nil)[1].id)
  ok(Has("First quest of this chain") and not Has("Or:"), "details: no 'Or:' line when only same-name versions are left")
  local info = QD.ChainInfo(8926)
  ok(info.others == nil, "ChainInfo: no 'others' for same-name versions")
  -- a detail window open on a version that is not the row's quest stays open
  QD.Open(97448)
  QC.Fill()
  ok(QD.ShownFor() == 97448, "a detail window open on another version of the row's quest is not closed by a repaint")
  QD.Close()
  QC.Close() QD.Close()

  -- different names still 'or' rows; same-name versions inside an alternative collapse too
  ns.QuestChainData = { chains = {
    { { 9001, "Same", alt = { { 9002, "Same" }, { 9003, "Other" }, { 9004, "Other" }, { 9006, "Other" } } }, { 9005, "Next" } },
  } }
  Fresh("Alliance")
  local c = QC.Of(9002).chain
  local rr = Rows(c)
  ok(#rr == 3 and rr[1].name == "Same" and rr[2].name == "Other" and rr[2].alt and rr[2].versions == 3 and rr[3].name == "Next", "an alternative with another name is still an 'or' row (once, its 3 versions collapsed)")
  ok(QC.Of(9006).alt == true and not QC.Of(9002).alt and QC.Of(9001).step == 1, "the versions of the alternative are on its step")
  local i9003 = QD.ChainInfo(9003)
  ok(i9003.others and #i9003.others == 1 and i9003.others[1] == "Same", "details of an 'or' quest: Or: lists the other NAME once")
  local i9001 = QD.ChainInfo(9002)
  ok(i9001.others and #i9001.others == 1 and i9001.others[1] == "Other", "details of a same-name version: Or: lists only 'Other' (not 'Same'), once")
  W.done[9004] = true
  local rd = QC.Lines(c, nil)
  ok(rd[2].done and rd[2].id == 9004 and not rd[1].done and rd[1].other, "an alternative done: its row is done, the other path is dimmed")
  W.done = {}

  -- the money: the collapsed step is counted once, unknown too
  ns.QuestChainData = { chains = {
    { { 9101, "Many", alt = { { 9102, "Many" }, { 9103, "Many" }, { 9104, "Many" } } }, { 9105, "Plain" } },
  } }
  ns.QuestDetailData = { version = 1, meta = {}, q = { [9101] = "dA" .. RS .. "l5" .. RS .. "g100", [9102] = "dB" .. RS .. "l5" .. RS .. "g200" .. RS .. "cWarrior",
    [9103] = "dC" .. RS .. "l5" .. RS .. "g300", [9104] = "dD" .. RS .. "l5" .. RS .. "g400" } }
  QD.ForgetStatic()
  Fresh("Alliance")
  local mc = QD.ChainMoney(QC.Of(9101).chain)
  ok(mc.counted == 2 and mc.copper == 200 and mc.known == 1 and mc.unknown == 1, "money: the 4 versions count as ONE quest (the Warrior version's 200), 'Plain' is the one unknown",
    ("counted %d copper %d known %d unknown %d"):format(mc.counted, mc.copper, mc.known, mc.unknown))
  W.done[9103] = true
  mc = QD.ChainMoney(QC.Of(9101).chain)
  ok(mc.counted == 2 and mc.copper == 300, "money: the version you did is the one counted (300), still once")
  W.done = {}
  ns.QuestDetailData = { version = 1, meta = {}, q = { [9101] = "dB" .. RS .. "l5" } }   -- (the version shown, 9101, has its page: no money)
  QD.ForgetStatic()
  mc = QD.ChainMoney(QC.Of(9101).chain)
  ok(mc.counted == 2 and mc.unknown == 1 and mc.known == 1 and mc.copper == 0, "money: the collapsed step is known (its shown version has a page, no money); 1 unknown ('Plain'), not 4")
  ns.QuestDetailData = { version = 1, meta = {}, q = {} }
  QD.ForgetStatic()
  mc = QD.ChainMoney(QC.Of(9101).chain)
  ok(mc.counted == 2 and mc.unknown == 2 and QD.MoneyLine(mc) == "Total Gold Reward: not known yet", "nothing known: 2 quests unknown (not 5), 'not known yet'")
  -- the shipped chain, whole
  ns.QuestChainData, ns.QuestDetailData = shipped, savedData
  QD.ForgetStatic()
  Alliance()
  local ms = QD.ChainMoney(QC.Of(8926).chain)
  ok(ms.counted + ms.optional == #QC.Of(8926).chain.steps, "the shipped chain: every step counted once (" .. ms.counted .. " + " .. ms.optional .. " optional of " .. #QC.Of(8926).chain.steps .. ")")
  ns.QuestChainData, ns.QuestDetailData = savedChains, savedData
  QD.ForgetStatic()
  function UnitClass() return "x", W.class, 1 end
  UnitRace = nil
  W.className, W.raceName = nil, nil
end
Fresh("Alliance")

print("== 11. the TOC, the version, the changelog")
local toc = Slurp(root .. "Valhalla.toc")
local a, c, e1 = toc:find("Data\\Forever\\QuestDetails.lua", 1, true), toc:find("Objectives\\QuestChains.lua", 1, true), toc:find("Objectives\\QuestChainDetail.lua", 1, true)
ok(a and c and e1 and a < e1 and c < e1, "TOC: the data file, then the chain window, then the detail window")
ok(toc:find("## Version: 1.2.104", 1, true) ~= nil, "TOC: version 1.2.95")
local cl = Slurp(root .. "Data/Forever/Changelog.lua")
ok(cl:find('version = "1.2.94"', 1, true) and cl:find('version = "1.2.93"', 1, true) and cl:find('version = "1.2.92"', 1, true) and cl:find('version = "1.2.91"', 1, true) and cl:find('version = "1.2.90"', 1, true) and cl:find("Quest details", 1, true) and cl:find('version = "1.2.89"', 1, true), "changelog has 1.2.92, 1.2.91, 1.2.90 (quest details) and keeps 1.2.89")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
