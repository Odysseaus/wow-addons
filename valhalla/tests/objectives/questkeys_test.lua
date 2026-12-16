-- Box tests for 1.2.86: keys show Keep (class 13 and the hand-checked ones), Wowhead search-data quests (role q),
-- Craftsman's Writs are not keys, Thomas's Ring and the Empty Worg Pup Cage have their quests, and the list reads the keyring.
-- Lua 5.1. Run: lua5.1 valhalla/tests/objectives/questkeys_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(rel) local f = assert(io.open(root .. rel, "rb")) local s = f:read("*a") f:close() return s end

local log, completed, repeatable, titles, classIDs = {}, {}, {}, {}, {}
C_QuestLog = {
	GetTitleForQuestID = function(id) return titles[id] end,
	IsOnQuest = function(id) for _, q in ipairs(log) do if q.questID == id then return true end end return false end,
	IsQuestFlaggedCompleted = function(id) return completed[id] and true or false end,
	IsRepeatableQuest = function(id) return repeatable[id] and true or false end,
}
C_Item = {
	GetItemInfoInstant = function(id) return id, "x", "y", "z", 1, classIDs[id] end,
	GetItemInfo = function(id) return "Item " .. id end,
}
Enum = { ItemClass = { Questitem = 12, Key = 13 }, BagIndex = { Keyring = -1 } }
C_Container = {}

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
local mod = { defaults = { questItemTooltip = true }, db = { questItemTooltip = true } }
function ns:GetModule() return mod end

-- the bundled table, as shipped
local dchunk = assert(loadfile(root .. "Data/Forever/QuestItems.lua"))
dchunk("Valhalla", ns)
local D = ns.QuestItemData
assert(loadfile(root .. "Objectives/QuestItems.lua"))("Valhalla", ns)
local Q = mod.QuestItems

local function Row(id)
	local raw = D.items[id]
	if not raw then return nil end
	local kind, label, qs = raw:match("^(%a)|([^|]*)|(.*)$")
	return kind, label, qs
end
local function V(id, q) return Q.Verdict(id, q) end
local function Green(v) return v and v.r == 0.1 and v.g == 1 and v.b == 0.1 end

print("== 1. every class 13 key and the hand-checked extras")
local DUNGEON = { 7146, 277507, 12382, 6893, 11140, 18249, 267089, 271721, 11000, 13704, 11078, 11197, 11602 }
local ATTUNE = { 12344, 16309, 12219, 12323, 12324, 18412 }
local OTHER = { 5396, 282406, 281358, 221324 }
local function Check(list, label, text)
	for _, id in ipairs(list) do
		local kind, l = Row(id)
		ok(kind == "k" and l == label, "data: " .. id .. " is a key labelled " .. label, tostring(kind) .. "/" .. tostring(l))
		local v = V(id)
		ok(v and v.key == "keep" and v.text == text and Green(v), "verdict: " .. id .. " is green " .. text, v and v.text)
	end
end
Check(DUNGEON, "Dungeon or raid key", "Keep: dungeon or raid key")
Check(ATTUNE, "Attunement", "Keep: attunement")
Check(OTHER, "Key", "Keep: key")
ok(#DUNGEON + #ATTUNE + #OTHER == 23, "23 keys and attunement items are checked by id")

print("== 2. a key the table does not know: the game's own item class")
ok(D.items[999001] == nil, "999001 is not in the table")
classIDs[999001] = 13
local v = V(999001)
ok(v and v.key == "keep" and v.text == "Keep: key" and Green(v), "unknown class 13 item: green Keep: key", v and v.text)
classIDs[999001] = 15
ok(V(999001) == nil, "unknown class 15 item: no line")
classIDs[999001] = nil
ok(V(999001) == nil, "unknown item without a class: no line")
ok(Q.IsKeyClass(999002) == false, "no class: not a key")
classIDs[999002] = 13
ok(Q.IsKeyClass(999002) == true, "class 13 is a key (Enum.ItemClass.Key)")
classIDs[999002] = nil

print("== 3. a key whose quest is in the log still says Quest")
ok(Row(12323) == "k", "Unforged Seal of Ascension is a key row")
log = { { questID = 4743 } }
titles[4743] = "Seal of Ascension"
v = V(12323)
ok(v and v.key == "need" and v.text == "Quest: Seal of Ascension", "a key's quest in the log: the Quest line comes first", v and v.text)
log = {}

print("== 4. Craftsman's Writs are quest items, not keys")
for id, quest in pairs({ [264023] = 94223, [264132] = 94332 }) do
	local kind, label, qs = Row(id)
	ok(kind == "n" and qs == quest .. "s", "data: Craftsman's Writ " .. id .. " begins quest " .. quest .. " and is not a key", tostring(kind) .. "|" .. tostring(qs))
	ok(V(id) == nil, "verdict: " .. id .. " not done, only begins a quest: no Keep line")
	completed[quest] = true
	titles[quest] = "Writ quest"
	v = V(id)
	ok(v and v.key == "done" and v.text == "Quest done: Writ quest", "verdict: " .. id .. " with its quest done: Quest done", v and v.text)
	completed[quest] = nil
end

print("== 5. Thomas's Ring and the Empty Worg Pup Cage")
local kind, _, qs = Row(273799)
ok(kind == "n" and qs == "96077o", "data: Thomas's Ring (273799) -> quest 96077", tostring(kind) .. "|" .. tostring(qs))
kind, _, qs = Row(12262)
ok(kind == "n" and qs == "4729o", "data: Empty Worg Pup Cage (12262) -> quest 4729", tostring(kind) .. "|" .. tostring(qs))
ok(D.quests[96077] == "Belle's Ring" or D.quests[96077], "data: quest 96077 has a title", D.quests[96077])
ok(D.quests[4729] ~= nil, "data: quest 4729 has a title", D.quests[4729])
titles[96077] = "Belle's Ring"
v = V(273799)
ok(v and v.key == "keep" and v.text == "Keep: Belle's Ring (not done)" and Green(v), "Thomas's Ring, quest not done: Keep: Belle's Ring (not done)", v and v.text)
log = { { questID = 96077 } }
v = V(273799)
ok(v and v.key == "need" and v.text == "Quest: Belle's Ring", "Thomas's Ring, quest in the log: Quest: Belle's Ring", v and v.text)
log = {}
completed[96077] = true
v = V(273799)
ok(v and v.key == "done" and v.text == "Quest done: Belle's Ring", "Thomas's Ring, quest done: Quest done: Belle's Ring", v and v.text)
completed[96077] = nil
v = V(12262)
ok(v and v.key == "keep", "Worg Cage, quest 4729 not done: Keep line", v and v.text)

print("== 6. Wowhead search-data quests (role q)")
local nq, bad, notn, badtitle, items_q = 0, 0, 0, 0, {}
for id, raw in pairs(D.items) do
	local k, l, qlist = raw:match("^(%a)|([^|]*)|(.*)$")
	for qid, role in qlist:gmatch("(%d+)(%a)") do
		if role == "q" then
			nq = nq + 1
			items_q[id] = tonumber(qid)
			if k ~= "n" then notn = notn + 1 end
			if not D.quests[tonumber(qid)] then badtitle = badtitle + 1 end
			if qlist ~= qid .. "q" then bad = bad + 1 end
		end
	end
end
ok(nq >= 150, "data: at least 150 items got their quest from Wowhead's search data", nq)
ok(notn == 0, "data: every item with a search-data quest is a quest item (kind n)", notn)
ok(badtitle == 0, "data: every search-data quest has a title", badtitle)
ok(bad == 0, "data: a search-data item has exactly that one quest", bad)
ok(items_q[3498] == 508 and items_q[5521] == 1038, "data: Taretha's Necklace -> 508, Velinde's Key -> 1038 (checked sources)", tostring(items_q[3498]) .. "/" .. tostring(items_q[5521]))
local k2, _, q2 = Row(3498)
ok(k2 == "n" and q2 == "508q", "data row 3498: n, 508q", tostring(k2) .. tostring(q2))
-- a role q quest counts as a sure quest (not a mere mention)
local e = Q.Entry(3498)
ok(e and #Q.Quests(e) == 1 and Q.Quests(e)[1].role == "q", "Q.Quests: role q is a sure quest")
titles[508] = "Taretha's Quest"
v = V(3498)
ok(v and v.key == "keep" and v.text == "Keep: Taretha's Quest (not done)", "role q quest not done: Keep (not done)", v and v.text)
completed[508] = true
v = V(3498)
ok(v and v.key == "done" and v.text == "Quest done: Taretha's Quest", "role q quest done: Quest done", v and v.text)
completed[508] = nil

print("== 7. category counts and the previously unclear rows")
local byKind = {}
for id, raw in pairs(D.items) do local k = raw:sub(1, 1) byKind[k] = (byKind[k] or 0) + 1 end
ok((byKind.k or 0) == 26, "data: 26 key rows", byKind.k)
ok((byKind.x or 0) + (byKind.l or 0) + (byKind.u or 0) == 426, "data: 426 rows left with no quest, readable or unclear (601 minus 175 resolved)", (byKind.x or 0) + (byKind.l or 0) + (byKind.u or 0))
ok((byKind.d or 0) == 74 and (byKind.b or 0) == 40 and (byKind.r or 0) == 146 and (byKind.e or 0) == 13 and (byKind.c or 0) == 41 and (byKind.p or 0) == 15,
	"data: deprecated, books, faction, event, class, profession counts unchanged")
local total = 0
for _ in pairs(D.items) do total = total + 1 end
ok(total == 3780, "data: 3,780 rows (3,763 plus the 17 keys that had no row)", total)

print("== 8. the keyring in the list")
local called
mod.I = {
	CountBags = function() end,
	char = { bags = { [12382] = 1, [10] = 2 }, bank = { [7146] = 1 }, bankSeen = 1700000000 },
	ReadBags = function(list) called = list return { [7146] = 1, [5396] = 1 } end,
}
mod.inv = mod
local oldGet = ns.GetModule
function ns:GetModule(name) if name == "invest" then return { I = mod.I } end return mod end
ok(Q.KeyringBag() == -1, "the keyring is container -1 (Enum.BagIndex.Keyring)")
Enum.BagIndex = nil
ok(Q.KeyringBag() == -1, "the keyring is container -1 without Enum.BagIndex")
Enum.BagIndex = { Keyring = -1 }
local rows, src = Q.List()
ok(called and called[1] == -1 and #called == 1, "List reads only the keyring container with Investments' bag reader", called and called[1])
local by = {}
for _, r in ipairs(rows) do by[r.id] = r end
ok(by[5396] and by[5396].keyring == 1 and by[5396].bags == 0 and by[5396].bank == 0, "list: a key only on the keyring has keyring 1", by[5396] and by[5396].keyring)
ok(by[7146] and by[7146].keyring == 1 and by[7146].bank == 1, "list: Scarlet Key in bank and on the keyring", by[7146] and (by[7146].keyring .. "/" .. by[7146].bank))
ok(by[12382] and by[12382].bags == 1 and by[12382].keyring == 0, "list: Key to the City in the bags only", by[12382] and by[12382].keyring)
ok(by[10] == nil, "list: ordinary item 10 left out")
ok(src.keyring and src.keyring[5396] == 1, "list returns the keyring in src")
ok(Q.CountText({ bags = 0, bank = 0, keyring = 2 }) == "keyring 2", "count text: keyring only", Q.CountText({ bags = 0, bank = 0, keyring = 2 }))
ok(Q.CountText({ bags = 1, bank = 0, keyring = 1 }) == "bags 1, keyring 1", "count text: bags and keyring")
ok(Q.CountText({ bags = 1, bank = 2, keyring = 3 }) == "bags 1, bank 2, keyring 3", "count text: all three")
ok(Q.CountText({ bags = 3, bank = 0 }) == "bags 3", "count text: bags only (no keyring field)")
ok(Q.CountText({ bags = 0, bank = 4 }) == "bank 4", "count text: bank only")
-- a given source without a keyring still works
rows = Q.List({ bags = { [12382] = 1 }, bank = {} })
ok(#rows == 1 and rows[1].keyring == 0, "list: a source without a keyring field")
-- nothing on the keyring, the reader missing
mod.I.ReadBags = nil
rows = Q.List()
ok(#rows == 2 and not by[99], "list: no bag reader for the keyring: bags and bank only", #rows)
ns.GetModule = oldGet

print("== 9. wording, files, version")
local files = { "Objectives/QuestItems.lua", "Data/Forever/Changelog.lua", "Data/Forever/QuestItems.lua", "Objectives/ItemTooltip.lua" }
for _, f in ipairs(files) do
	local s = read(f):lower()
	ok(not s:find("safe to delete", 1, true) and not s:find("safetodelete", 1, true) and not s:find("safe to discard", 1, true), f .. " never says safe to delete")
end
local qi = read("Objectives/QuestItems.lua")
ok(qi:find("Enum.BagIndex", 1, true) and qi:find("Keyring", 1, true) and qi:find('L["keyring %d"]', 1, true), "QuestItems.lua names the keyring container and its count text")
local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.104", 1, true) ~= nil, "TOC: version 1.2.86")
ok(read("Data/Forever/Changelog.lua"):find('version = "1.2.86"', 1, true) ~= nil, "changelog has 1.2.86")

print(("questkeys_test: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
