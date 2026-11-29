-- Box tests for 1.2.64: quest lines on bag/item tooltips (Objectives/ItemTooltip.lua).
-- Matching: special/objective, title phrase in item name, exact title; no count on carry items;
-- no gold starter line; line added on OnShow (after other lines). Lua 5.1.
-- Run: lua5.1 valhalla/tests/objectives/itemtooltip_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

-- --- stubs before load (Hook runs at file end) ---
local posted, scripts, timers = {}, {}, {}
Enum = { TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) posted[#posted + 1] = { kind, fn } end }
C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
local lines, otherLines = {}, {}
local shown = false
local function add(self, text, r, g, b)
	self.lines = self.lines or lines
	lines[#lines + 1] = { text, r, g, b }
end
local function hook(self, ev, fn) scripts[#scripts + 1] = { self, ev, fn } end
GameTooltip = {
	AddLine = add,
	IsForbidden = function() return false end,
	HookScript = hook,
	IsShown = function() return shown end,
	Show = function(self)
		shown = true
		for _, s in ipairs(scripts) do
			if s[1] == self and s[2] == "OnShow" then s[3](self) end
		end
	end,
	Hide = function(self)
		shown = false
		for _, s in ipairs(scripts) do
			if s[1] == self and s[2] == "OnHide" then s[3](self) end
		end
	end,
	NumLines = function() return #lines end,
	GetName = function() return "GameTooltip" end,
	lines = nil,
}
ItemRefTooltip = {
	AddLine = add,
	IsForbidden = function() return false end,
	HookScript = hook,
	IsShown = function() return false end,
	Show = function() end,
	NumLines = function() return #lines end,
	GetName = function() return "ItemRefTooltip" end,
}
local other = { AddLine = function(_, text, r, g, b) otherLines[#otherLines + 1] = { text, r, g, b } end }

local items = { [12345] = "Pest Parts", [99] = "Pest Parts", [200] = "Deserter Badge", [7] = "Linen Cloth", [8] = "Silk",
	[9978] = "Gahz'ridian Detector", [17781] = "The Pariah's Instructions", [285356] = "Advisor Emerson's Instructions" }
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
function ns:GetModule() return mod end
local events = {}
function ns.RegisterEvent(owner, event, fn) events[event] = fn end

local chunk, err = loadfile(root .. "Objectives/ItemTooltip.lua")
ok(type(chunk) == "function", "ItemTooltip.lua loads", err)
if chunk then chunk("Valhalla", ns) end
local T = mod.ItemTooltip
ok(type(T) == "table" and type(T.Line) == "function", "module is on objectives.ItemTooltip")

local function fireTimers()
	local batch = timers
	timers = {}
	for _, fn in ipairs(batch) do fn() end
end

print("== 1. hook and setting")
ok(T.hooked == "processor", "hooked through TooltipDataProcessor at load")
ok(#posted == 1 and posted[1][1] == 0 and posted[1][2] == T.OnItem, "post-call is OnItem for items")
local onShow, onHide = 0, 0
for _, s in ipairs(scripts) do
	if s[2] == "OnShow" then onShow = onShow + 1 end
	if s[2] == "OnHide" then onHide = onHide + 1 end
end
ok(onShow == 2 and onHide == 2, "HookScript OnShow and OnHide on GameTooltip and ItemRefTooltip",
	"OnShow=" .. onShow .. " OnHide=" .. onHide)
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
text, r, g, b = T.Line(99)
ok(text == "Quest: Pieces of the Pest (3/8)" and r == 0.1, "objective name match with 3/8", text)

log = { { questID = 47, title = "Noxious Lair Investigation", special = "item:555:0" } }
objs = {}
T.Rebuild()
items[555] = "Investigation Notes"
text, r = T.Line(555)
ok(text == "Quest: Noxious Lair Investigation" and r == 0.1, "special item with no count", text)

-- 1.2.64: starter — no Valhalla line (the game already says so)
log, objs, completed = {}, {}, {}
titles[2001] = "The Deserter"
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
T.Rebuild()
text = T.Line(200, 1, 2)
ok(text == nil, "starter (questID, not in log) gets no Valhalla line", text)

titles[2001] = "The Deserter"
completed[2001] = true
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
text, r, g, b = T.Line(200, 1, 2)
ok(text == "Quest finished" and r == 0.5 and g == 0.5 and b == 0.5, "completed leftover is grey Quest finished", text)
completed[2001] = nil
titles[2001] = nil

bags[1] = { [3] = { isQuestItem = true } }
text, r, g, b = T.Line(200, 1, 3)
ok(text == "No active quest" and r == 0.5, "isQuestItem with no log and no questID is grey No active quest", text)

bags[0] = { [1] = { isQuestItem = false } }
text = T.Line(7, 0, 1)
ok(text == nil, "ordinary item gets no line")
text = T.Line(7)
ok(text == nil, "ordinary item with no bag slot gets no line")

titles[2001] = nil
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
text = T.Line(200, 1, 2)
ok(text == nil, "starter with no title still gets no line", text)

-- unknown readable (no isQuestItem, no log match): no line, never a false leftover
bags, titles = {}, {}
text = T.Line(285356)
ok(text == nil, "unknown item (Advisor Emerson's Instructions) gets no line")

print("== 3. 1.2.64 title matching: carry item, exact name, short-title guard")
-- detector: objective is the ornaments; item name contains the quest title; no (2/30)
log = { { questID = 3161, title = "Gahz'ridian" } }
objs = { [3161] = { { text = "Gahz'ridian Ornament: 2/30", type = "item", numFulfilled = 2, numRequired = 30 } } }
bags[0] = { [1] = { isQuestItem = true } }   -- questID nil, as Forever often returns for Classic provided items
T.Rebuild()
text, r, g, b = T.Line(9978, 0, 1)
ok(text == "Quest: Gahz'ridian" and r == 0.1 and not tostring(text):find("%("),
	"carry item: Quest: title with no borrowed count", text)

-- exact item name = log quest title (The Pariah's Instructions), not an objective
log = { { questID = 7067, title = "The Pariah's Instructions" } }
objs, bags = {}, {}
T.Rebuild()
text, r = T.Line(17781)
ok(text == "Quest: The Pariah's Instructions" and r == 0.1 and not tostring(text):find("%("),
	"exact item name = quest title", text)

-- short title "Silk" must not match "Silken Thread"
log = { { questID = 9, title = "Silk" } }
objs, bags = {}, {}
items[8] = "Silken Thread"
T.Rebuild()
ok(T.Line(8) == nil, "short title Silk does not match Silken Thread")

-- exact item name = short quest title is still a match (the guard is only for phrase-in-name)
items[8] = "Silk"
ok(select(1, T.Line(8)) == "Quest: Silk", "exact item name = short quest title still matches")

-- longest title wins when two would match
log = {
	{ questID = 1, title = "Gahz'ridian" },
	{ questID = 2, title = "Gahz'ridian Ornaments" },
}
objs = {}
T.Rebuild()
text = T.Line(9978)
ok(text == "Quest: Gahz'ridian", "Gahz'ridian Detector matches Gahz'ridian, not a longer unrelated title that isn't in the name", text)
-- "Gahz'ridian Ornaments" is NOT a phrase in "Gahz'ridian Detector" — good.
-- An item that contains both: "Gahz'ridian Ornaments Bag" should pick the longer
items[42] = "Gahz'ridian Ornaments Bag"
text = T.Line(42)
ok(text == "Quest: Gahz'ridian Ornaments", "longest matching title wins", text)

print("== 4. bag API, chat links, cache refresh, setting")
log = { { questID = 300, title = "Tanaris Field Duty" } }
objs, titles, bags = {}, {}, {}
bags[0] = { [5] = { isQuestItem = true, questID = 300, isActive = true } }
T.Rebuild()
text, r = T.Line(888, 0, 5)
ok(text == "Quest: Tanaris Field Duty" and r == 0.1, "bag isActive + in log, even without item-name match", text)

log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
text = T.Line(12345)
ok(text == "Quest: Pieces of the Pest", "chat-link tooltip matches log by item id", text)

log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
log = { { questID = 47, title = "Noxious Lair Investigation", special = "item:12345:0" } }
ok(select(1, T.Line(12345)) == "Quest: Pieces of the Pest", "cache holds until QUEST_LOG_UPDATE")
T.OnQuestLogUpdate()
ok(select(1, T.Line(12345)) == "Quest: Noxious Lair Investigation", "QUEST_LOG_UPDATE rebuilds the cache")
ok(type(events.QUEST_LOG_UPDATE) == "function", "registered QUEST_LOG_UPDATE")
events.QUEST_LOG_UPDATE()

mod.db.questItemTooltip = false
bags[1] = { [3] = { isQuestItem = true } }
ok(T.Line(200, 1, 3) == nil, "setting off: no leftover line")
ok(T.Line(12345) == nil, "setting off: no active-quest line")
mod.db.questItemTooltip = true

print("== 5. OnItem defers to OnShow; line is last; no recursion")
lines, otherLines, timers = {}, {}, {}
shown = false
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
T.OnItem(GameTooltip, { id = 12345 })
ok(#lines == 0, "OnItem does not AddLine itself (waits for OnShow)", #lines)
T.OnShow(GameTooltip)
ok(#lines == 0, "OnShow schedules the add (C_Timer.After) and does not AddLine immediately", #lines)
-- other addons / AH add their lines after LoreForever's mid-chain Show
lines[#lines + 1] = { "AH (1 h ago)", 1, 0.82, 0 }
fireTimers()
ok(#lines == 2 and lines[2][1] == "Quest: Pieces of the Pest" and lines[1][1] == "AH (1 h ago)",
	"Append adds the quest line last, after an AH line already on the tooltip",
	lines[1] and lines[1][1] .. " / " .. tostring(lines[2] and lines[2][1]))

-- a second OnShow / timer must not add a second line (per-show guard)
local n = #lines
T.OnShow(GameTooltip)
fireTimers()
ok(#lines == n, "per-show guard: a second OnShow does not add another line")

-- recursion: Show() from Append must not re-enter and add twice
lines, timers, shown = {}, {}, false
T.OnItem(GameTooltip, { id = 12345 })
-- fire OnShow which schedules; then Append will call Show(), which fires OnShow again
shown = false
T.OnShow(GameTooltip)
fireTimers()
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest", "Append + Show does not recurse into a second line", #lines)

lines, otherLines, timers = {}, {}, {}
T.OnItem(ItemRefTooltip, { id = 12345 })
T.OnShow(ItemRefTooltip)
fireTimers()
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest", "OnShow path works on ItemRefTooltip")

lines, otherLines, timers = {}, {}, {}
T.OnItem(other, { id = 12345 })
ok(#lines == 0 and #otherLines == 0, "OnItem ignores any tooltip other than GameTooltip and ItemRefTooltip")

bags[4] = { [8] = { isQuestItem = true, questID = 2001, isActive = false } }
titles[2001] = "The Deserter"
completed, log = {}, {}
T.Rebuild()
lines, timers = {}, {}
T.OnItem(GameTooltip, { id = 200, getterName = "GetBagItem", getterArgs = { 4, 8 } })
T.OnShow(GameTooltip)
fireTimers()
ok(#lines == 0, "starter bag item: OnShow adds no Valhalla line")

-- bag/slot from owner, completed leftover
completed[2001] = true
lines, timers = {}, {}
local owner = { GetBagID = function() return 4 end, GetID = function() return 8 end }
GameTooltip.GetOwner = function() return owner end
T.OnItem(GameTooltip, { id = 200 })
T.OnShow(GameTooltip)
fireTimers()
ok(#lines == 1 and lines[1][1] == "Quest finished", "bag/slot from tooltip owner, completed leftover")
GameTooltip.GetOwner = nil
completed[2001] = nil

lines, timers = {}, {}
GameTooltip.GetItem = function() return "Pest Parts", "item:12345:0:0:0" end
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
T.OnItem(GameTooltip)
T.OnShow(GameTooltip)
fireTimers()
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest", "OnItem reads item id from GetItem", lines[1] and lines[1][1])
GameTooltip.GetItem = nil

C_Container.GetContainerItemQuestInfo = function() error("tainted") end
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
text = T.Line(12345, 0, 1)
ok(text == "Quest: Pieces of the Pest", "pcall: bag API error still yields the log line", text)
C_Container.GetContainerItemQuestInfo = function(bag, slot) return bags[bag] and bags[bag][slot] end

-- hook fallback still registers OnTooltipSetItem
T.hooked = nil
TooltipDataProcessor = nil
-- HookTip already set _vhQuestTip; processor fallback should still hook OnTooltipSetItem
local before = #scripts
ok(T.Hook() == "script", "HookScript OnTooltipSetItem fallback when TooltipDataProcessor is missing")
local setItem = 0
for i = before + 1, #scripts do
	if scripts[i][2] == "OnTooltipSetItem" then setItem = setItem + 1 end
end
ok(setItem == 2, "fallback hooks OnTooltipSetItem on both tooltips", setItem)

print("== 6. source: taint-safe, wording, setting, TOC")
local function read(path)
	local f = io.open(root .. path, "r")
	ok(f ~= nil, "can read " .. path)
	if not f then return "" end
	local s = f:read("*a"); f:close(); return s
end
local src = read("Objectives/ItemTooltip.lua")
ok(src:find("TooltipDataProcessor", 1, true) ~= nil and src:find("AddTooltipPostCall", 1, true) ~= nil,
	"source: TooltipDataProcessor post-call")
ok(src:find('HookScript("OnTooltipSetItem"', 1, true) ~= nil, "source: HookScript fallback")
ok(src:find('HookScript("OnShow"', 1, true) ~= nil, "source: HookScript OnShow")
ok(src:find("AddLine", 1, true) ~= nil and src:find("AddDoubleLine", 1, true) == nil,
	"source: AddLine only (no AddDoubleLine)")
ok(src:find("pcall", 1, true) ~= nil, "source: pcall around game reads")
ok(src:find("GetContainerItemQuestInfo", 1, true) ~= nil, "source: GetContainerItemQuestInfo")
ok(src:find("GetQuestLogSpecialItemInfo", 1, true) ~= nil, "source: GetQuestLogSpecialItemInfo")
ok(src:find("GetQuestObjectives", 1, true) ~= nil, "source: GetQuestObjectives")
ok(src:find("IsOnQuest", 1, true) ~= nil and src:find("GetTitleForQuestID", 1, true) ~= nil,
	"source: IsOnQuest / GetTitleForQuestID")
ok(src:find("QUEST_LOG_UPDATE", 1, true) ~= nil, "source: cache rebuilt on QUEST_LOG_UPDATE")
ok(src:find("SetFrameLevel", 1, true) == nil and src:find("layoutIndex", 1, true) == nil
	and src:find("SetPoint", 1, true) == nil, "source: no SetFrameLevel, layoutIndex or SetPoint")
ok(src:find("HookScript(\"OnEnter\"", 1, true) == nil and src:find("bagButton", 1, true) == nil
	and src:find("ContainerFrame", 1, true) == nil, "source: no bag-button hooks")
ok(src:find("C_Secrets", 1, true) == nil, "source: no C_Secrets")
ok(src:find('L["Quest: %s"]', 1, true) ~= nil and src:find('L["Quest finished"]', 1, true) ~= nil
	and src:find('L["No active quest"]', 1, true) ~= nil, "source: approved wording keys")
ok(src:find('L["Starts a quest', 1, true) == nil and src:find("GOLD_R", 1, true) == nil,
	"source: gold Starts a quest line is gone")
ok(src:find("adding", 1, true) ~= nil, "source: recursion guard")

local views = read("Investments/Views.lua")
local ah = views:find('page.ahTooltip = Opt(L["AH price on item tooltips"]', 1, true)
local qi = views:find('page.questItemTooltip', 1, true)
ok(ah and qi and qi > ah and (qi - ah) < 800, "setting Quest on item tooltips sits next to the AH price setting")
ok(views:find('L["Quest on item tooltips"]', 1, true) ~= nil, "setting label is Quest on item tooltips")

local obj = read("Objectives/Objectives.lua")
ok(obj:find("questItemTooltip = true", 1, true) ~= nil, "default questItemTooltip is on")

local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.64", 1, true) ~= nil, "TOC: version 1.2.64")
ok(toc:find("Objectives\\ItemTooltip.lua", 1, true) ~= nil, "TOC loads Objectives/ItemTooltip.lua after Objectives.lua")

print(("done: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
