-- Box tests for 1.2.68: quest lines on bag/item tooltips (Objectives/ItemTooltip.lua).
-- Late Flush post-call (no After(0)/Show); cited Wowhead Forever table (Emerson, Water Pouch).
-- Lua 5.1. Run: lua5.1 valhalla/tests/objectives/itemtooltip_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

local posted, scripts, timers, shows = {}, {}, {}, 0
Enum = { TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) posted[#posted + 1] = { kind, fn } end }
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local lines, otherLines = {}, {}
local function add(_, text, r, g, b) lines[#lines + 1] = { text, r, g, b } end
local function hook(self, ev, fn) scripts[#scripts + 1] = { self, ev, fn } end
GameTooltip = {
	AddLine = add,
	IsForbidden = function() return false end,
	HookScript = hook,
	IsShown = function() return true end,
	Show = function() shows = shows + 1 end,
	NumLines = function() return #lines end,
	GetName = function() return "GameTooltip" end,
}
ItemRefTooltip = {
	AddLine = add,
	IsForbidden = function() return false end,
	HookScript = hook,
	IsShown = function() return false end,
	Show = function() shows = shows + 1 end,
	NumLines = function() return #lines end,
	GetName = function() return "ItemRefTooltip" end,
}
local other = { AddLine = function(_, text, r, g, b) otherLines[#otherLines + 1] = { text, r, g, b } end }

local items = { [12345] = "Pest Parts", [99] = "Pest Parts", [200] = "Deserter Badge", [7] = "Linen Cloth", [8] = "Silk",
	[9978] = "Gahz'ridian Detector", [17781] = "The Pariah's Instructions",
	[285356] = "Advisor Emerson's Instructions", [8483] = "Wastewander Water Pouch",
	[9240] = "Mallet of Zul'Farrak", [9241] = "Sacred Mallet",
	[10444] = "Standard Issue Flare Gun", [10445] = "Drawing Kit" }
function GetItemInfo(id) return items[id] end

local log, objs, completed, titles, bags = {}, {}, {}, {}, {}
C_QuestLog = {
	GetNumQuestLogEntries = function() return #log end,
	GetInfo = function(i) return log[i] end,
	GetTitleForQuestID = function(id)
		if titles[id] then return titles[id] end
		for _, q in ipairs(log) do if q.questID == id then return q.title end end
	end,
	IsOnQuest = function(id)
		for _, q in ipairs(log) do if q.questID == id then return true end end
		return false
	end,
	IsQuestFlaggedCompleted = function(id) return completed[id] and true or false end,
	GetQuestObjectives = function(id) return objs[id] end,
}
function GetQuestLogSpecialItemInfo(i)
	local q = log[i]
	if q and q.special then return q.special end
end
C_Container = {
	GetContainerItemQuestInfo = function(bag, slot)
		return bags[bag] and bags[bag][slot]
	end,
}

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
local mod = { defaults = { questItemTooltip = true }, db = { questItemTooltip = true } }
function ns:GetModule(name)
	if name == "invest" then return nil end
	return mod
end
local events = {}
function ns.RegisterEvent(owner, event, fn) events[event] = fn end

local chunk, err = loadfile(root .. "Objectives/ItemTooltip.lua")
ok(type(chunk) == "function", "ItemTooltip.lua loads", err)
if chunk then chunk("Valhalla", ns) end
local T = mod.ItemTooltip
ok(type(T) == "table" and type(T.Line) == "function" and type(T.Flush) == "function" and type(T.LateHook) == "function",
	"module exposes Line, Flush, LateHook")

print("== 1. hook and setting")
ok(T.hooked == "processor", "hooked through TooltipDataProcessor at load")
ok(#posted == 1 and posted[1][1] == 0 and posted[1][2] == T.OnItem, "early post-call is OnItem only (Flush not yet)")
ok(T.LateHook() == "processor", "LateHook registers Flush")
ok(#posted == 2 and posted[2][2] == T.Flush, "Flush is the later post-call")
ok(T.LateHook() == "processor" and #posted == 2, "LateHook is idempotent")
ok(T.On() == true, "setting on by default")
mod.db.questItemTooltip = false
ok(T.On() == false, "setting off")
mod.db.questItemTooltip = true
mod.db = nil
ok(T.On() == true, "on when db is not yet ready")
mod.db = { questItemTooltip = true }

print("== 2. wording: active, leftover, starter, ordinary")
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0:0:0:0:0:0:0:0" } }
objs[100] = { { text = "Pest Parts: 3/8", type = "item", numFulfilled = 3, numRequired = 8 } }
T.Rebuild()
local text, r, g, b = T.Line(12345)
ok(text == "Quest: Pieces of the Pest (3/8)" and r == 0.1 and g == 1 and b == 0.1,
	"special item + progress is green Quest: name (3/8)", text)

log = { { questID = 100, title = "Pieces of the Pest" } }
T.Rebuild()
text, r = T.Line(99)
ok(text == "Quest: Pieces of the Pest (3/8)" and r == 0.1, "objective name match with 3/8", text)

log = { { questID = 47, title = "Noxious Lair Investigation", special = "item:555:0" } }
objs = {}
T.Rebuild()
items[555] = "Investigation Notes"
text, r = T.Line(555)
ok(text == "Quest: Noxious Lair Investigation" and r == 0.1, "special item with no count", text)

log, objs, completed = {}, {}, {}
titles[2001] = "The Deserter"
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
T.Rebuild()
ok(T.Line(200, 1, 2) == nil, "starter (questID, not in log) gets no Valhalla line")

completed[2001] = true
text, r, g, b = T.Line(200, 1, 2)
ok(text == "Quest done: The Deserter" and r == 0.5, "completed leftover is grey Quest done: name", text)
completed[2001] = nil
titles[2001] = nil

bags[1] = { [3] = { isQuestItem = true } }
text, r = T.Line(200, 1, 3)
ok(text == nil, "isQuestItem with no log and no questID gets no Valhalla line", text)
T.OnItem(GameTooltip, { id = 200, getterName = "GetBagItem", getterArgs = { 1, 3 } })
T.Flush(GameTooltip)
local leftover = T.HoverLog()[#T.HoverLog()]
ok(leftover and leftover.reason == "suppressed: unsure" and leftover.line == nil,
	"questtip records suppressed: unsure when the leftover line is held back", leftover and leftover.reason)

bags[0] = { [1] = { isQuestItem = false } }
ok(T.Line(7, 0, 1) == nil, "ordinary item gets no line")
ok(T.Line(7) == nil, "ordinary item with no bag slot gets no line")

print("== 3. title matching: carry item, exact name, short-title guard")
log = { { questID = 3161, title = "Gahz'ridian" } }
objs = { [3161] = { { text = "Gahz'ridian Ornament: 2/30", type = "item", numFulfilled = 2, numRequired = 30 } } }
bags[0] = { [1] = { isQuestItem = true } }
T.Rebuild()
text, r = T.Line(9978, 0, 1)
ok(text == "Quest: Gahz'ridian" and r == 0.1 and not tostring(text):find("%("),
	"carry item: Quest: title with no borrowed count", text)

log = { { questID = 7067, title = "The Pariah's Instructions" } }
objs, bags = {}, {}
T.Rebuild()
text, r = T.Line(17781)
ok(text == "Quest: The Pariah's Instructions" and r == 0.1, "exact item name = quest title", text)

log = { { questID = 9, title = "Silk" } }
objs = {}
items[8] = "Silken Thread"
T.Rebuild()
ok(T.Line(8) == nil, "short title Silk does not match Silken Thread")
items[8] = "Silk"
ok(select(1, T.Line(8)) == "Quest: Silk", "exact item name = short quest title still matches")

log = { { questID = 1, title = "Gahz'ridian" }, { questID = 2, title = "Gahz'ridian Ornaments" } }
T.Rebuild()
ok(T.Line(9978) == "Quest: Gahz'ridian", "Gahz'ridian Detector matches Gahz'ridian")
items[42] = "Gahz'ridian Ornaments Bag"
ok(T.Line(42) == "Quest: Gahz'ridian Ornaments", "longest matching title wins")

print("== 4. cited table: Emerson, Water Pouch, Mallet 9240/9241/2770, Flare Gun 10444/3449")
log, objs, completed, bags, titles = {}, {}, {}, {}, {}
T.Rebuild()
ok(T.Line(285356) == nil, "Emerson: no line if Exploring the Alliance is not in the log and not finished")
log = { { questID = 93963, title = "Exploring the Alliance" } }
T.Rebuild()
text, r = T.Line(285356)
ok(text == "Quest: Exploring the Alliance" and r == 0.1 and not tostring(text):find("%("),
	"Emerson: in-log is green Quest: Exploring the Alliance", text)
log = {}
completed[93963] = true
T.Rebuild()
text, r = T.Line(285356)
ok(text == "Quest done: Exploring the Alliance" and r == 0.5, "Emerson: completed is grey Quest done: name", text)
completed[93963] = nil

-- pouch in log: objective name match with count (existing FromLog path)
log = { { questID = 1707, title = "Water Pouch Bounty" } }
objs[1707] = { { text = "Wastewander Water Pouch: 3/5", type = "item", numFulfilled = 3, numRequired = 5 } }
T.Rebuild()
text, r = T.Line(8483)
ok(text == "Quest: Water Pouch Bounty (3/5)" and r == 0.1, "pouch in log keeps Quest: name (n/5)", text)

-- 1878 in log, same
log = { { questID = 1878, title = "Water Pouch Bounty" } }
objs = { [1878] = { { text = "Wastewander Water Pouch: 5/5", type = "item", numFulfilled = 5, numRequired = 5 } } }
T.Rebuild()
ok(T.Line(8483) == "Quest: Water Pouch Bounty (5/5)", "pouch with repeatable in log still uses green progress")

-- not in log, 1707 not finished
log, objs, completed = {}, {}, {}
T.Rebuild()
text, r, g, b = T.Line(8483)
ok(text == "Turn in: Water Pouch Bounty" and r == 0.4 and g == 0.8 and b == 1,
	"pouch not in log, first bounty not done: Turn in: Water Pouch Bounty", text)

completed[1707] = true
T.Rebuild()
text, r = T.Line(8483)
ok(text == "Turn in: Water Pouch Bounty (repeatable)" and r == 0.4,
	"pouch not in log, 1707 done: Turn in: Water Pouch Bounty (repeatable)", text)

-- Justice in the log must not be attributed to the pouch
log = { { questID = 1691, title = "More Wastewander Justice" } }
objs, completed = {}, {}
T.Rebuild()
text = T.Line(8483)
ok(text == "Turn in: Water Pouch Bounty", "pouch is not tied to Wastewander Justice", text)

-- Mallet of Zul'Farrak 9240 and Sacred Mallet 9241 -> 2770 Gahz'rilla
log, objs, completed, bags, titles = {}, {}, {}, {}, {}
T.Rebuild()
ok(T.Line(9240) == nil, "Mallet: no line if Gahz'rilla is not in the log and not finished")
ok(T.Line(9241) == nil, "Sacred Mallet: no line if Gahz'rilla is not in the log and not finished")
log = { { questID = 2989, title = "The Altar of Zul" } }
objs[2989] = { { text = "Search the Altar of Zul", type = "event", numFulfilled = 1, numRequired = 1 } }
T.Rebuild()
ok(T.Line(9240) == nil, "Mallet is not tied to The Altar of Zul 2989")
ok(T.Line(9241) == nil, "Sacred Mallet is not tied to The Altar of Zul 2989")
log = { { questID = 2770, title = "Gahz'rilla" } }
objs[2770] = { { text = "Gahz'rilla's Electrified Scale: 0/1", type = "item", numFulfilled = 0, numRequired = 1 } }
T.Rebuild()
text, r = T.Line(9240)
ok(text == "Quest: Gahz'rilla" and r == 0.1 and not tostring(text):find("%("),
	"Mallet in log is green Quest: Gahz'rilla with no borrowed count", text)
text, r = T.Line(9241)
ok(text == "Quest: Gahz'rilla" and r == 0.1 and not tostring(text):find("%("),
	"Sacred Mallet in log is green Quest: Gahz'rilla with no borrowed count", text)
-- cited still applies when the bag API does not flag a quest item (the live Mallet case)
bags[1] = { [2] = { isQuestItem = false } }
text, r = T.Line(9240, 1, 2)
ok(text == "Quest: Gahz'rilla" and r == 0.1, "Mallet line applies when isQuestItem is false", text)
log = {}
completed[2770] = true
T.Rebuild()
text, r = T.Line(9240)
ok(text == "Quest done: Gahz'rilla" and r == 0.5, "Mallet: completed is grey Quest done: name", text)
ok(T.Line(9241) == "Quest done: Gahz'rilla", "Sacred Mallet: completed is grey Quest done: name")
completed[2770] = nil

-- Flare Gun 10444 -> 3449 Arcane Runes
log, objs, completed, bags = {}, {}, {}, {}
T.Rebuild()
ok(T.Line(10444) == nil, "Flare Gun: no line if Arcane Runes is not in the log and not finished")
log = { { questID = 3449, title = "Arcane Runes" } }
objs[3449] = { { text = "Rubbing: Rune of Beth'Amara: 1/1", type = "item", numFulfilled = 1, numRequired = 1 } }
T.Rebuild()
text, r = T.Line(10444)
ok(text == "Quest: Arcane Runes" and r == 0.1 and not tostring(text):find("%("),
	"Flare Gun in log is green Quest: Arcane Runes", text)
-- cited runs before leftover suppression, even when isQuestItem is true with a nil questID
bags[0] = { [1] = { isQuestItem = true } }
text, r = T.Line(10444, 0, 1)
ok(text == "Quest: Arcane Runes" and r == 0.1,
	"Flare Gun cite applies before leftover suppression", text)
log = {}
completed[3449] = true
T.Rebuild()
text, r = T.Line(10444)
ok(text == "Quest done: Arcane Runes" and r == 0.5, "Flare Gun: completed is grey Quest done: name", text)
completed[3449] = nil

print("== 5. bag API, cache, setting")
log = { { questID = 300, title = "Tanaris Field Duty" } }
objs, titles, bags = {}, {}, {}
bags[0] = { [5] = { isQuestItem = true, questID = 300, isActive = true } }
T.Rebuild()
ok(select(1, T.Line(888, 0, 5)) == "Quest: Tanaris Field Duty", "bag isActive + in log")

log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
ok(T.Line(12345) == "Quest: Pieces of the Pest", "chat-link tooltip matches log by item id")
log = { { questID = 47, title = "Noxious Lair Investigation", special = "item:12345:0" } }
ok(T.Line(12345) == "Quest: Pieces of the Pest", "cache holds until QUEST_LOG_UPDATE")
T.OnQuestLogUpdate()
ok(T.Line(12345) == "Quest: Noxious Lair Investigation", "QUEST_LOG_UPDATE rebuilds the cache")
ok(type(events.QUEST_LOG_UPDATE) == "function", "registered QUEST_LOG_UPDATE")
ok(type(events.PLAYER_ENTERING_WORLD) == "function", "registered PLAYER_ENTERING_WORLD fallback")

mod.db.questItemTooltip = false
ok(T.Line(8483) == nil, "setting off: no pouch turn-in line")
ok(T.Line(285356) == nil, "setting off: no Emerson line")
ok(T.Line(9240) == nil, "setting off: no Mallet line")
ok(T.Line(10444) == nil, "setting off: no Flare Gun line")
mod.db.questItemTooltip = true

print("== 6. OnItem computes; Flush AddLine last; never Show()")
lines, otherLines, shows, timers = {}, {}, 0, {}
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
T.OnItem(GameTooltip, { id = 12345 })
ok(#lines == 0, "OnItem does not AddLine itself")
ok(shows == 0, "OnItem does not call Show")
lines[#lines + 1] = { "AH (1 h ago)", 1, 0.82, 0 }   -- later post-call already ran
T.Flush(GameTooltip)
ok(#lines == 2 and lines[2][1] == "Quest: Pieces of the Pest" and lines[1][1] == "AH (1 h ago)",
	"Flush adds the quest line last, after an AH line",
	lines[1] and lines[1][1] .. " / " .. tostring(lines[2] and lines[2][1]))
ok(shows == 0, "Flush does not call Show")
ok(#timers == 0, "no C_Timer.After from OnItem/Flush")
local n = #lines
T.Flush(GameTooltip)
ok(#lines == n, "second Flush in the same fill does not add another line")

-- a 0.2s bag refresh: ProcessInfo clears and refills; OnItem then Flush again
lines, shows = {}, 0
T.OnItem(GameTooltip, { id = 12345 })
lines[#lines + 1] = { "AH (1 h ago)", 1, 0.82, 0 }
T.Flush(GameTooltip)
ok(#lines == 2 and lines[2][1] == "Quest: Pieces of the Pest" and shows == 0,
	"a later fill (bag refresh) flushes once, still without Show")

lines, shows = {}, 0
T.OnItem(ItemRefTooltip, { id = 12345 })
T.Flush(ItemRefTooltip)
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest" and shows == 0, "Flush works on ItemRefTooltip")

lines, otherLines = {}, {}
T.OnItem(other, { id = 12345 })
T.Flush(other)
ok(#lines == 0 and #otherLines == 0, "OnItem/Flush ignore any tooltip other than GameTooltip and ItemRefTooltip")

bags[4] = { [8] = { isQuestItem = true, questID = 2001, isActive = false } }
titles[2001] = "The Deserter"
completed, log = {}, {}
T.Rebuild()
lines, shows = {}, 0
T.OnItem(GameTooltip, { id = 200, getterName = "GetBagItem", getterArgs = { 4, 8 } })
T.Flush(GameTooltip)
ok(#lines == 0 and shows == 0, "starter bag item: Flush adds no line")

C_Container.GetContainerItemQuestInfo = function() error("tainted") end
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
ok(T.Line(12345, 0, 1) == "Quest: Pieces of the Pest", "pcall: bag API error still yields the log line")
C_Container.GetContainerItemQuestInfo = function(bag, slot) return bags[bag] and bags[bag][slot] end

-- hook fallback
T.hooked, T.flushed = nil, nil
TooltipDataProcessor = nil
local before = #scripts
ok(T.Hook() == "script", "HookScript OnTooltipSetItem fallback when TooltipDataProcessor is missing")
ok(T.LateHook() == "script", "LateHook fallback hooks Flush on OnTooltipSetItem")
local setItem = 0
for i = before + 1, #scripts do
	if scripts[i][2] == "OnTooltipSetItem" then setItem = setItem + 1 end
end
ok(setItem == 4, "fallback: OnItem and Flush each hook both tooltips", setItem)

print("== 7. source: taint-safe, placement, table, TOC")
local function read(path)
	local f = io.open(root .. path, "r")
	ok(f ~= nil, "can read " .. path)
	if not f then return "" end
	local s = f:read("*a"); f:close(); return s
end
local src = read("Objectives/ItemTooltip.lua")
ok(src:find("TooltipDataProcessor", 1, true) and src:find("AddTooltipPostCall", 1, true), "source: TooltipDataProcessor post-call")
ok(src:find("T.Flush", 1, true) and src:find("function T.LateHook", 1, true), "source: Flush and LateHook")
ok(src:find('HookScript("OnTooltipSetItem"', 1, true), "source: HookScript fallback")
ok(src:find('HookScript("OnShow"', 1, true) == nil, "source: no HookScript OnShow")
ok(not src:find("T.Schedule", 1, true) and not src:find("T.OnShow", 1, true), "source: OnShow/Schedule path is gone")
ok(src:find("AddLine", 1, true) and src:find("AddDoubleLine", 1, true) == nil, "source: AddLine only")
ok(src:find("pcall", 1, true), "source: pcall around game reads")
ok(src:find("SetFrameLevel", 1, true) == nil and src:find("layoutIndex", 1, true) == nil
	and src:find("SetPoint", 1, true) == nil, "source: no SetFrameLevel, layoutIndex or SetPoint")
ok(src:find("C_Secrets", 1, true) == nil, "source: no C_Secrets")
ok(src:find('L["Quest: %s"]', 1, true) and src:find('L["Quest done: %s"]', 1, true)
	and src:find('L["Turn in: %s"]', 1, true) and src:find('L["Turn in: %s (repeatable)"]', 1, true),
	"source: wording keys")
ok(src:find('L["Starts a quest', 1, true) == nil, "source: no Starts a quest line")
ok(src:find('L["No active quest"]', 1, true) == nil, "source: No active quest line is gone")
ok(src:find("mod.QuestItems", 1, true) and src:find("QI.Verdict", 1, true), "source: the 1.2.85 table verdict follows the cited rows")
ok(src:find("suppressed: unsure", 1, true), "source: unsure leftovers are still held back when the table is not loaded")
ok(src:find("[285356]", 1, true) and src:find("93963", 1, true) and src:find("Exploring the Alliance", 1, true),
	"source: cited Emerson 285356 -> 93963")
ok(src:find("[8483]", 1, true) and src:find("1707", 1, true) and src:find("1878", 1, true)
	and src:find("Water Pouch Bounty", 1, true), "source: cited Water Pouch 8483 -> 1707/1878")
ok(src:find("[9240]", 1, true) and src:find("[9241]", 1, true) and src:find("2770", 1, true)
	and src:find("Gahz'rilla", 1, true), "source: cited Mallet 9240/9241 -> 2770")
ok(src:find("[10444]", 1, true) and src:find("3449", 1, true) and src:find("Arcane Runes", 1, true),
	"source: cited Flare Gun 10444 -> 3449")
ok(src:find("1690", 1, true) == nil or (src:find("not Wastewander Justice 1690/1691", 1, true) ~= nil),
	"source: Justice quests are not table rows")
ok(src:find("not The Altar of Zul 2989", 1, true) ~= nil, "source: Altar of Zul 2989 is not a table row")
ok(src:find("wowhead.com/forever", 1, true), "source: Wowhead Forever cites")

local invest = read("Investments/Tooltip.lua")
ok(invest:find("ItemTooltip.LateHook", 1, true), "Investments tooltip hook calls ItemTooltip.LateHook")

local views = read("Investments/Views.lua")
ok(views:find('L["Quest on item tooltips"]', 1, true), "setting label is Quest on item tooltips")

local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.128", 1, true), "TOC: version 1.2.85")
ok(toc:find("Objectives\\ItemTooltip.lua", 1, true), "TOC loads ItemTooltip.lua")


local cl = read("Data/Forever/Changelog.lua")
ok(cl:find('version = "1.2.66"', 1, true) and cl:find("/valhalla questtip", 1, true), "changelog has 1.2.66 questtip")
ok(cl:find('version = "1.2.67"', 1, true) and cl:find("suppressed: unsure", 1, true), "changelog has 1.2.67 leftover suppression")
ok(cl:find('version = "1.2.68"', 1, true) and cl:find("Mallet of Zul'Farrak", 1, true)
	and cl:find("Standard Issue Flare Gun", 1, true), "changelog has 1.2.68 cited mallet and flare gun")
ok(cl:find("an item that starts a quest you have not taken yet says so", 1, true) == nil,
	"changelog 1.2.63 no longer says starters get a Valhalla line")

local init = read("Init.lua")
ok(init:find('objWord == "questtip"', 1, true) and init:find("QT.Report", 1, true), "Init.lua wires /valhalla questtip")

print("== 8. /valhalla questtip report (read-only)")
ok(type(T.Report) == "function" and type(T.BuildReport) == "function" and type(T.HoverLog) == "function",
	"exposes Report, BuildReport, HoverLog")
ok(T.hookedAt ~= nil, "Hook timestamp recorded at load")
ok(type(T.HoverLog()) == "table" and #T.HoverLog() > 0, "earlier OnItem calls were recorded", #T.HoverLog())

bags[4] = { [8] = { isQuestItem = true, questID = 2001, isActive = false } }
T.OnItem(GameTooltip, { id = 200, getterName = "GetBagItem", getterArgs = { 4, 8 } })
T.Flush(GameTooltip)
local last = T.HoverLog()[#T.HoverLog()]
ok(last and last.reason == "starter_no_line", "starter hover reason is starter_no_line", last and last.reason)
ok(last and last.flush == "no_pending", "starter flush is no_pending (no line to add)", last and last.flush)
ok(last and last.bagSource == "getter GetBagItem", "bag source recorded from getterArgs", last and last.bagSource)
ok(type(last.questInfo) == "table" and last.questInfo.questID == 2001, "QuestInfo captured on the hover", last and last.questInfo and last.questInfo.questID)

T.OnItem(GameTooltip, { id = 12345 })
T.Flush(GameTooltip)
last = T.HoverLog()[#T.HoverLog()]
ok(last and last.line == "Quest: Pieces of the Pest" and last.flush == "added",
	"successful hover records the line and flush=added", last and (tostring(last.line).." "..tostring(last.flush)))
ok(last and last.cache and last.cache.built, "quest-log cache size recorded")
ok(last and last.itemID == 12345 and last.name == "Pest Parts", "hover records item id and name")
local function FindQ(list, qid)
	if type(list) ~= "table" then return end
	for _, q in ipairs(list) do if q.questID == qid then return q end end
end
local function Hit(h, name)
	if type(h.matchers) ~= "table" then return end
	for _, m in ipairs(h.matchers) do if m.name == name and m.hit then return m end end
end
local function Miss(h, name)
	if type(h.matchers) ~= "table" then return end
	for _, m in ipairs(h.matchers) do if m.name == name and not m.hit then return m end end
end
local q100 = FindQ(last.cacheQuests, 100)
ok(q100 and q100.title == "Pieces of the Pest", "cache entry has questID and title")
local hasSpecial = false
if q100 and type(q100.specialItems) == "table" then
	for _, sid in ipairs(q100.specialItems) do if sid == 12345 then hasSpecial = true end end
end
ok(hasSpecial, "Pieces of the Pest lists 12345 as its special item")
ok(type(last.matchers) == "table" and #last.matchers > 0, "hover records why each matcher hit or missed")
ok(Hit(last, "special_item"), "Pest Parts: special_item hit")

-- in-log provided/use item whose name is not in the objectives and is not the special item
-- (the friend's Standard Issue Flare Gun / Arcane Runes case)
items[10444] = "Standard Issue Flare Gun"
items[10445] = "Drawing Kit"
log = {
	{ questID = 3449, title = "Arcane Runes", special = "item:10445:0" },
}
objs[3449] = {
	{ text = "Rubbing: Rune of Beth'Amara: 1/1", type = "item", numFulfilled = 1, numRequired = 1 },
	{ text = "Rubbing: Rune of Jin'yael: 0/1", type = "item", numFulfilled = 0, numRequired = 1 },
}
T.OnQuestLogUpdate()
bags[0] = bags[0] or {}
bags[0][1] = { isQuestItem = true } -- questID nil, as Forever often reports for provided items
T.OnItem(GameTooltip, { id = 10445, getterName = "GetBagItem", getterArgs = { 0, 1 } })
T.Flush(GameTooltip)
local kit = T.HoverLog()[#T.HoverLog()]
ok(kit and kit.line == "Quest: Arcane Runes" and kit.flush == "added",
	"Drawing Kit (special item of Arcane Runes) gets the green Quest line", kit and tostring(kit.line))
ok(Hit(kit, "special_item"), "Drawing Kit: special_item hit")

T.OnItem(GameTooltip, { id = 10444, getterName = "GetBagItem", getterArgs = { 0, 1 } })
T.Flush(GameTooltip)
local flare = T.HoverLog()[#T.HoverLog()]
ok(flare and flare.itemID == 10444 and flare.name == "Standard Issue Flare Gun", "Flare Gun hover records id and name")
local q3449 = FindQ(flare.cacheQuests, 3449)
ok(q3449 and q3449.title == "Arcane Runes", "Flare Gun hover compared against Arcane Runes in the log")
ok(q3449 and type(q3449.objectives) == "table" and q3449.objectives[1] and tostring(q3449.objectives[1].text):find("Beth", 1, true),
	"Flare Gun hover cache includes objective text", q3449 and q3449.objectives and q3449.objectives[1] and q3449.objectives[1].text)
ok(Miss(flare, "special_item") and not Hit(flare, "special_item"), "Flare Gun: special_item missed (Drawing Kit is the special item)")
ok(Miss(flare, "objective_text") and not Hit(flare, "objective_text"), "Flare Gun: objective_text missed (objectives name the rubbings, not the gun)")
ok(Miss(flare, "exact_title") and not Hit(flare, "exact_title"), "Flare Gun: exact_title missed")
ok(Miss(flare, "title_in_item_name") and not Hit(flare, "title_in_item_name"), "Flare Gun: title_in_item_name missed")
ok(Miss(flare, "bag_quest_info") and flare.questInfo and flare.questInfo.isQuestItem == true and flare.questInfo.questID == nil,
	"Flare Gun: bag API isQuestItem with nil questID")
ok(flare.line == "Quest: Arcane Runes" and flare.flush == "added",
	"Flare Gun cite adds Quest: Arcane Runes even when isQuestItem with nil questID", flare and (tostring(flare.line).." "..tostring(flare.flush)))
ok(Hit(flare, "cited_table"), "Flare Gun: cited_table hit")
ok(flare.reason == "cited", "Flare Gun reason is cited", flare and flare.reason)

-- Mallet hover: isQuestItem false, Gahz'rilla in the log, cite still adds the line
items[9240] = "Mallet of Zul'Farrak"
log = { { questID = 2770, title = "Gahz'rilla" } }
objs[2770] = { { text = "Gahz'rilla's Electrified Scale: 0/1", type = "item", numFulfilled = 0, numRequired = 1 } }
T.OnQuestLogUpdate()
bags[1] = bags[1] or {}
bags[1][2] = { isQuestItem = false }
T.OnItem(GameTooltip, { id = 9240, getterName = "GetBagItem", getterArgs = { 1, 2 } })
T.Flush(GameTooltip)
local mallet = T.HoverLog()[#T.HoverLog()]
ok(mallet and mallet.itemID == 9240 and mallet.name == "Mallet of Zul'Farrak", "Mallet hover records id and name")
ok(mallet and mallet.questInfo and mallet.questInfo.isQuestItem == false and mallet.questInfo.questID == nil,
	"Mallet: bag API isQuestItem is false")
ok(mallet and mallet.line == "Quest: Gahz'rilla" and mallet.flush == "added",
	"Mallet cite adds Quest: Gahz'rilla when isQuestItem is false", mallet and tostring(mallet.line))
ok(Hit(mallet, "cited_table") and Miss(mallet, "special_item") and Miss(mallet, "objective_text"),
	"Mallet: cited hit after log matchers missed")

T.OnItem(other, { id = 12345 })
last = T.HoverLog()[#T.HoverLog()]
ok(last and last.reason == "ignored_frame", "non-GameTooltip frame is recorded as ignored_frame", last and last.reason)

mod.db.questItemTooltip = false
T.OnItem(GameTooltip, { id = 12345 })
last = T.HoverLog()[#T.HoverLog()]
ok(last and last.reason == "setting_off", "setting off is recorded", last and last.reason)
mod.db.questItemTooltip = true

-- uncited leftover still suppressed (and kept in the hover cap so the report includes it)
log, objs, completed = {}, {}, {}
T.OnQuestLogUpdate()
bags[1] = bags[1] or {}
bags[1][3] = { isQuestItem = true }
T.OnItem(GameTooltip, { id = 200, getterName = "GetBagItem", getterArgs = { 1, 3 } })
T.Flush(GameTooltip)
local leftover2 = T.HoverLog()[#T.HoverLog()]
ok(leftover2 and leftover2.reason == "suppressed: unsure" and leftover2.line == nil,
	"uncited leftover still records suppressed: unsure", leftover2 and leftover2.reason)

local printed = {}
function ns:Print(fmt, ...)
	printed[#printed + 1] = select("#", ...) > 0 and fmt:format(...) or tostring(fmt)
end
local nLines, nShows = #lines, shows
local okRep, rep = pcall(T.Report)
ok(okRep and type(rep) == "table" and type(rep.lines) == "table" and #rep.lines > 0, "Report is pcall-safe and returns lines")
ok(mod.db.questTip and type(mod.db.questTip.lines) == "table" and #mod.db.questTip.lines > 0,
	"saved to ValhallaDB.objectives.questTip (mod.db.questTip)")
ok(mod.db.questTip.davesSack ~= nil, "report includes Dave's Sack")
ok(mod.db.questTip.hooks ~= nil, "report includes tooltip hook probe")
ok(#lines == nLines and shows == nShows, "Report does not AddLine or Show")
ok(#printed >= 1 and printed[1]:find("questtip", 1, true), "chat summary printed", printed[1])
ok(printed[2] and printed[2]:find("ValhallaDB.objectives.questTip", 1, true),
	"points at the saved table", printed[2])
local blob = table.concat(rep.lines, "\n")
ok(blob:find("compared against", 1, true) and blob:find("matchers:", 1, true), "report text includes cache comparison and matchers")
ok(blob:find("Standard Issue Flare Gun", 1, true) and blob:find("special_item miss", 1, true),
	"report includes the Flare Gun matcher misses")
ok(blob:find("suppressed: unsure", 1, true), "report includes suppressed: unsure")

for i = 1, 12 do T.OnItem(GameTooltip, { id = 7 }) end
ok(#T.HoverLog() == 10, "hover log is capped at 10", #T.HoverLog())

ok(src:find("function T.Report", 1, true) and src:find("questTip", 1, true), "source: T.Report and questTip save")
ok(src:find("quietDavesSack", 1, true) and src:find("scansLive", 1, true), "source: Dave's Sack fields in the report")
ok(src:find("cacheQuests", 1, true) and src:find("function Explain", 1, true), "source: hover log captures cache entries and matcher explanations")

print(("done: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
