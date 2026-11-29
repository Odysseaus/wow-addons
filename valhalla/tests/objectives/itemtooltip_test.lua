-- Box tests for 1.2.65: quest lines on bag/item tooltips (Objectives/ItemTooltip.lua).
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
	[285356] = "Advisor Emerson's Instructions", [8483] = "Wastewander Water Pouch" }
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
ok(text == "Quest finished" and r == 0.5, "completed leftover is grey Quest finished", text)
completed[2001] = nil
titles[2001] = nil

bags[1] = { [3] = { isQuestItem = true } }
text, r = T.Line(200, 1, 3)
ok(text == "No active quest" and r == 0.5, "isQuestItem with no log and no questID is grey No active quest", text)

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

print("== 4. cited table: Emerson 285356/93963, Water Pouch 8483/1707/1878")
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
ok(text == "Quest finished" and r == 0.5, "Emerson: completed is grey Quest finished", text)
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
ok(src:find('L["Quest: %s"]', 1, true) and src:find('L["Quest finished"]', 1, true)
	and src:find('L["Turn in: %s"]', 1, true) and src:find('L["Turn in: %s (repeatable)"]', 1, true),
	"source: wording keys")
ok(src:find('L["Starts a quest', 1, true) == nil, "source: no Starts a quest line")
ok(src:find("[285356]", 1, true) and src:find("93963", 1, true) and src:find("Exploring the Alliance", 1, true),
	"source: cited Emerson 285356 -> 93963")
ok(src:find("[8483]", 1, true) and src:find("1707", 1, true) and src:find("1878", 1, true)
	and src:find("Water Pouch Bounty", 1, true), "source: cited Water Pouch 8483 -> 1707/1878")
ok(src:find("1690", 1, true) == nil or (src:find("not Wastewander Justice 1690/1691", 1, true) ~= nil),
	"source: Justice quests are not table rows")
ok(src:find("wowhead.com/forever", 1, true), "source: Wowhead Forever cites")

local invest = read("Investments/Tooltip.lua")
ok(invest:find("ItemTooltip.LateHook", 1, true), "Investments tooltip hook calls ItemTooltip.LateHook")

local views = read("Investments/Views.lua")
ok(views:find('L["Quest on item tooltips"]', 1, true), "setting label is Quest on item tooltips")

local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.65", 1, true), "TOC: version 1.2.65")
ok(toc:find("Objectives\\ItemTooltip.lua", 1, true), "TOC loads ItemTooltip.lua")

print(("done: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
