-- Box tests for 1.2.63: quest lines on bag/item tooltips (Objectives/ItemTooltip.lua).
-- Taint-safe post-call (or HookScript fallback); log cache; wording; setting. Lua 5.1.
-- Run: lua5.1 valhalla/tests/objectives/itemtooltip_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

-- --- stubs before load (Hook runs at file end) ---
local posted = {}
Enum = { TooltipDataType = { Item = 0 } }
TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) posted[#posted + 1] = { kind, fn } end }
local lines, otherLines = {}, {}
GameTooltip = {
	AddLine = function(_, text, r, g, b) lines[#lines + 1] = { text, r, g, b } end,
	IsForbidden = function() return false end,
}
ItemRefTooltip = {
	AddLine = function(_, text, r, g, b) lines[#lines + 1] = { text, r, g, b } end,
	IsForbidden = function() return false end,
}
local other = { AddLine = function(_, text, r, g, b) otherLines[#otherLines + 1] = { text, r, g, b } end }

local items = { [12345] = "Pest Parts", [99] = "Pest Parts", [200] = "Deserter Badge", [7] = "Linen Cloth", [8] = "Silk" }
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

print("== 1. hook and setting")
ok(T.hooked == "processor", "hooked through TooltipDataProcessor at load")
ok(#posted == 1 and posted[1][1] == 0 and posted[1][2] == T.OnItem, "post-call is OnItem for items")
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

-- same quest, collect item matched by name only (no special link)
log = { { questID = 100, title = "Pieces of the Pest" } }
T.Rebuild()
text, r, g, b = T.Line(99)
ok(text == "Quest: Pieces of the Pest (3/8)" and r == 0.1, "objective name match with 3/8", text)

-- special item, no progress in the objective list
log = { { questID = 47, title = "Noxious Lair Investigation", special = "item:555:0" } }
objs = {}
T.Rebuild()
items[555] = "Investigation Notes"
text, r = T.Line(555)
ok(text == "Quest: Noxious Lair Investigation" and r == 0.1, "special item with no count", text)

-- starter
log, objs, completed = {}, {}, {}
titles[2001] = "The Deserter"
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
T.Rebuild()
text, r, g, b = T.Line(200, 1, 2)
ok(text == "Starts a quest: The Deserter" and r == 1 and g == 0.82 and b == 0,
	"starter is gold Starts a quest: name", text)

-- finished leftover
titles[2001] = "The Deserter"
completed[2001] = true
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
text, r, g, b = T.Line(200, 1, 2)
ok(text == "Quest finished" and r == 0.5 and g == 0.5 and b == 0.5, "completed leftover is grey Quest finished", text)
completed[2001] = nil

-- leftover, never taken / abandoned, no questID
bags[1] = { [3] = { isQuestItem = true } }
text, r, g, b = T.Line(200, 1, 3)
ok(text == "No active quest" and r == 0.5, "isQuestItem with no log and no questID is grey No active quest", text)

-- ordinary item
bags[0] = { [1] = { isQuestItem = false } }
text = T.Line(7, 0, 1)
ok(text == nil, "ordinary item gets no line")
text = T.Line(7)
ok(text == nil, "ordinary item with no bag slot gets no line")

-- starter without a title
titles[2001] = nil
bags[1] = { [2] = { isQuestItem = true, questID = 2001, isActive = false } }
text, r = T.Line(200, 1, 2)
ok(text == "Starts a quest" and r == 1, "starter with no title omits the name", text)

print("== 3. bag API, chat links, cache refresh, setting")
-- isActive + in log, no special item / name match
log = { { questID = 300, title = "Tanaris Field Duty" } }
objs, titles, bags = {}, {}, {}
bags[0] = { [5] = { isQuestItem = true, questID = 300, isActive = true } }
T.Rebuild()
text, r = T.Line(888, 0, 5)
ok(text == "Quest: Tanaris Field Duty" and r == 0.1, "bag isActive + in log, even without item-name match", text)

-- chat link (no bag/slot): still matches a special item by id
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
text = T.Line(12345)
ok(text == "Quest: Pieces of the Pest", "chat-link tooltip matches log by item id", text)

-- QUEST_LOG_UPDATE dirties; next Line rebuilds
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
log = { { questID = 47, title = "Noxious Lair Investigation", special = "item:12345:0" } }
ok(select(1, T.Line(12345)) == "Quest: Pieces of the Pest", "cache holds until QUEST_LOG_UPDATE")
T.OnQuestLogUpdate()
ok(select(1, T.Line(12345)) == "Quest: Noxious Lair Investigation", "QUEST_LOG_UPDATE rebuilds the cache")
ok(type(events.QUEST_LOG_UPDATE) == "function", "registered QUEST_LOG_UPDATE")
events.QUEST_LOG_UPDATE()
ok(true, "event handler is OnQuestLogUpdate")   -- (doesn't throw)

-- setting off: no line, including leftovers
mod.db.questItemTooltip = false
bags[1] = { [3] = { isQuestItem = true } }
ok(T.Line(200, 1, 3) == nil, "setting off: no leftover line")
ok(T.Line(12345) == nil, "setting off: no active-quest line")
mod.db.questItemTooltip = true

print("== 4. OnItem, bag/slot, taint-safety, name match")
lines, otherLines = {}, {}
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
T.OnItem(GameTooltip, { id = 12345 })
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest", "OnItem AddLine on GameTooltip", lines[1] and lines[1][1])
lines = {}
T.OnItem(ItemRefTooltip, { id = 12345 })
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest", "OnItem AddLine on ItemRefTooltip")
lines = {}
T.OnItem(other, { id = 12345 })
ok(#lines == 0 and #otherLines == 0, "OnItem ignores any tooltip other than GameTooltip and ItemRefTooltip")

-- bag/slot from getterArgs
bags[4] = { [8] = { isQuestItem = true, questID = 2001, isActive = false } }
titles[2001] = "The Deserter"
completed = {}
log = {}
T.Rebuild()
lines = {}
T.OnItem(GameTooltip, { id = 200, getterName = "GetBagItem", getterArgs = { 4, 8 } })
ok(#lines == 1 and lines[1][1] == "Starts a quest: The Deserter", "bag/slot from GetBagItem getterArgs", lines[1] and lines[1][1])

-- bag/slot from owner
lines = {}
local owner = { GetBagID = function() return 4 end, GetID = function() return 8 end }
GameTooltip.GetOwner = function() return owner end
T.OnItem(GameTooltip, { id = 200 })
ok(#lines == 1 and lines[1][1] == "Starts a quest: The Deserter", "bag/slot from tooltip owner")
GameTooltip.GetOwner = nil

-- GetItem fallback when data has no id
lines = {}
GameTooltip.GetItem = function() return "Pest Parts", "item:12345:0:0:0" end
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
T.OnItem(GameTooltip)
ok(#lines == 1 and lines[1][1] == "Quest: Pieces of the Pest", "OnItem reads item id from GetItem", lines[1] and lines[1][1])
GameTooltip.GetItem = nil

-- word-boundary: "Silk" is not a phrase in "Silken Thread"; the full name matches
log = { { questID = 9, title = "Cloth Run", } }
objs = { [9] = { { text = "Silken Thread: 2/10", type = "item", numFulfilled = 2, numRequired = 10 } } }
T.Rebuild()
items[8] = "Silk"
ok(T.Line(8) == nil, "short name Silk does not match Silken Thread")
items[8] = "Silken Thread"
ok(select(1, T.Line(8)) == "Quest: Cloth Run (2/10)", "full name Silken Thread matches")

-- a throwing bag API must not hide a log match
C_Container.GetContainerItemQuestInfo = function() error("tainted") end
log = { { questID = 100, title = "Pieces of the Pest", special = "item:12345:0" } }
T.Rebuild()
text = T.Line(12345, 0, 1)
ok(text == "Quest: Pieces of the Pest", "pcall: bag API error still yields the log line", text)
C_Container.GetContainerItemQuestInfo = function(bag, slot) return bags[bag] and bags[bag][slot] end

-- hook fallback
T.hooked = nil
TooltipDataProcessor = nil
local hookedScripts = {}
GameTooltip.HookScript = function(_, ev, fn) hookedScripts[#hookedScripts + 1] = { "GameTooltip", ev, fn } end
ItemRefTooltip.HookScript = function(_, ev, fn) hookedScripts[#hookedScripts + 1] = { "ItemRefTooltip", ev, fn } end
ok(T.Hook() == "script" and #hookedScripts == 2
	and hookedScripts[1][2] == "OnTooltipSetItem" and hookedScripts[2][2] == "OnTooltipSetItem",
	"HookScript OnTooltipSetItem fallback when TooltipDataProcessor is missing")

print("== 5. source: taint-safe, wording, setting, TOC")
local function read(path)
	local f = io.open(root .. path, "r")
	ok(f ~= nil, "can read " .. path)
	if not f then return "" end
	local s = f:read("*a"); f:close(); return s
end
local src = read("Objectives/ItemTooltip.lua")
ok(src:find("TooltipDataProcessor", 1, true) ~= nil and src:find("AddTooltipPostCall", 1, true) ~= nil, "source: TooltipDataProcessor post-call")
ok(src:find('HookScript("OnTooltipSetItem"', 1, true) ~= nil, "source: HookScript fallback")
ok(src:find("AddLine", 1, true) ~= nil and src:find("AddDoubleLine", 1, true) == nil, "source: AddLine only (no AddDoubleLine)")
ok(src:find("pcall", 1, true) ~= nil, "source: pcall around game reads")
ok(src:find("GetContainerItemQuestInfo", 1, true) ~= nil, "source: GetContainerItemQuestInfo")
ok(src:find("GetQuestLogSpecialItemInfo", 1, true) ~= nil, "source: GetQuestLogSpecialItemInfo")
ok(src:find("GetQuestObjectives", 1, true) ~= nil, "source: GetQuestObjectives")
ok(src:find("IsOnQuest", 1, true) ~= nil and src:find("GetTitleForQuestID", 1, true) ~= nil, "source: IsOnQuest / GetTitleForQuestID")
ok(src:find("QUEST_LOG_UPDATE", 1, true) ~= nil, "source: cache rebuilt on QUEST_LOG_UPDATE")
ok(src:find("SetFrameLevel", 1, true) == nil and src:find("layoutIndex", 1, true) == nil
	and src:find("SetPoint", 1, true) == nil, "source: no SetFrameLevel, layoutIndex or SetPoint")
ok(src:find("HookScript(\"OnEnter\"", 1, true) == nil and src:find("bagButton", 1, true) == nil
	and src:find("ContainerFrame", 1, true) == nil, "source: no bag-button hooks")
ok(src:find("C_Secrets", 1, true) == nil, "source: no C_Secrets")
ok(src:find('L["Quest: %s"]', 1, true) ~= nil and src:find('L["Starts a quest: %s"]', 1, true) ~= nil
	and src:find('L["Quest finished"]', 1, true) ~= nil and src:find('L["No active quest"]', 1, true) ~= nil,
	"source: approved wording keys")

local views = read("Investments/Views.lua")
local ah = views:find('page.ahTooltip = Opt(L["AH price on item tooltips"]', 1, true)
local qi = views:find('page.questItemTooltip', 1, true)
ok(ah and qi and qi > ah and (qi - ah) < 800, "setting Quest on item tooltips sits next to the AH price setting")
ok(views:find('L["Quest on item tooltips"]', 1, true) ~= nil, "setting label is Quest on item tooltips")

local obj = read("Objectives/Objectives.lua")
ok(obj:find("questItemTooltip = true", 1, true) ~= nil, "default questItemTooltip is on")

local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.63", 1, true) ~= nil, "TOC: version 1.2.63")
ok(toc:find("Objectives\\ItemTooltip.lua", 1, true) ~= nil, "TOC loads Objectives/ItemTooltip.lua after Objectives.lua")

print(("done: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
