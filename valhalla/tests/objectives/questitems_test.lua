-- Box tests for 1.2.85: quest item verdicts (Objectives/QuestItems.lua), the bundled table (Data/Forever/QuestItems.lua),
-- the line in T.Line and the bags-and-bank list.
-- Lua 5.1. Run: lua5.1 valhalla/tests/objectives/questitems_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(rel) local f = assert(io.open(root .. rel, "rb")) local s = f:read("*a") f:close() return s end

-- game stubs
local log, completed, repeatable, titles, classIDs = {}, {}, {}, {}, {}
C_QuestLog = {
	GetNumQuestLogEntries = function() return #log end,
	GetInfo = function(i) return log[i] end,
	GetTitleForQuestID = function(id) return titles[id] end,
	IsOnQuest = function(id) for _, q in ipairs(log) do if q.questID == id then return true end end return false end,
	IsQuestFlaggedCompleted = function(id) return completed[id] and true or false end,
	IsRepeatableQuest = function(id) return repeatable[id] and true or false end,
	GetQuestObjectives = function() return {} end,
}
C_Item = {
	GetItemInfoInstant = function(id) return id, "x", "y", "z", 1, classIDs[id] end,
	GetItemInfo = function(id) return "Item " .. id end,
}
Enum = { TooltipDataType = { Item = 0 }, ItemClass = { Questitem = 12 } }
TooltipDataProcessor = { AddTooltipPostCall = function() end }
GameTooltip = { AddLine = function() end, IsForbidden = function() return false end, HookScript = function() end,
	IsShown = function() return true end, Show = function() end, NumLines = function() return 0 end, GetName = function() return "GameTooltip" end }
ItemRefTooltip = GameTooltip
C_Timer = { After = function() end }
C_Container = {}

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
local mod = { defaults = { questItemTooltip = true }, db = { questItemTooltip = true } }
function ns:GetModule() return mod end
function ns.RegisterEvent() end

ns.QuestItemData = {
	version = 1,
	items = {
		[1] = "n||100o", [2] = "r|Argent Dawn|", [3] = "k|Dungeon or raid key|", [4] = "d||", [5] = "x||", [6] = "l||",
		[7] = "n||200s", [8] = "b|Library book|", [9] = "n||300m", [10] = "c|Class quest|400o", [11] = "e|Winter Veil|",
		[12] = "n||500o,501o", [13] = "u||", [14] = "p|Profession quest|600p", [15] = "n||700o,701s",
	},
	quests = { [100] = "Alpha", [200] = "Beta Starter", [300] = "Gamma Mention", [400] = "Delta Class", [500] = "Epsilon One",
		[501] = "Epsilon Two", [600] = "Zeta Craft", [700] = "Eta", [701] = "Eta Begins", [900] = "Book Quest" },
}
ns.FindsData = { books = { { item = 8, quest = 900 } } }

local chunk, err = loadfile(root .. "Objectives/QuestItems.lua")
ok(type(chunk) == "function", "QuestItems.lua loads", err)
chunk("Valhalla", ns)
local Q = mod.QuestItems
ok(type(Q) == "table" and type(Q.Verdict) == "function" and type(Q.List) == "function" and type(Q.Window) == "function",
	"module exposes Verdict, List, Window")

local function V(id, isq) return Q.Verdict(id, isq) end
local function Col(v, c) return v and v.r == c[1] and v.g == c[2] and v.b == c[3] end

print("== 1. the table row")
local e = Q.Entry(12)
ok(e and e.kind == "n" and #e.quests == 2 and e.quests[2].id == 501 and e.quests[2].role == "o", "entry parses kind and quests")
ok(Q.Entry(2).label == "Argent Dawn" and #Q.Entry(2).quests == 0, "entry parses a label and no quests")
ok(Q.Entry(999) == nil and Q.Entry("x") == nil, "unknown id has no entry")

print("== 2. a quest item with one quest")
local v = V(1)
ok(v and v.text == "Keep: Alpha (not done)" and Col(v, Q.GREEN) and v.key == "keep", "quest not done: green Keep: name (not done)", v and v.text)
log = { { questID = 100, title = "Alpha" } }
v = V(1)
ok(v and v.text == "Quest: Alpha" and v.key == "need" and Col(v, Q.GREEN), "quest in the log: green Quest: name", v and v.text)
log = {}
completed[100] = true
v = V(1)
ok(v and v.text == "Quest done: Alpha" and v.key == "done" and Col(v, Q.GREY), "quest completed: grey Quest done: name", v and v.text)
completed[100] = nil
repeatable[100] = true
v = V(1)
ok(v and v.text == "Turn in: Alpha (repeatable)" and v.key == "turnin" and Col(v, Q.BLUE), "the game says the quest is repeatable: blue turn-in", v and v.text)
repeatable[100] = nil
titles[100] = "Alpha (live)"
ok(V(1).text == "Keep: Alpha (live) (not done)", "the game's quest title is used when it has one", V(1).text)
titles[100] = nil

print("== 3. two quests, starters, mentions")
v = V(12)
ok(v and v.text == "Keep: Epsilon One (not done)", "two quests, none done: the first one", v and v.text)
completed[500] = true
v = V(12)
ok(v and v.text == "Keep: Epsilon Two (not done)", "one of two done: Keep for the other", v and v.text)
completed[501] = true
v = V(12)
ok(v and v.text == "Quest done: Epsilon One" and v.key == "done", "all quests completed: Quest done", v and v.text)
completed[500], completed[501] = nil, nil
ok(V(7) == nil, "an item that only begins a quest not done gets no line (the game says it)")
completed[200] = true
v = V(7)
ok(v and v.text == "Quest done: Beta Starter", "a starter whose quest is done: Quest done: name", v and v.text)
completed[200] = nil
v = V(15)
ok(v and v.text == "Keep: Eta (not done)", "objective + starter: Keep for the objective quest", v and v.text)
completed[700] = true
v = V(15)
ok(v and v.key == "still" and v.text == "Still needed: starts Eta Begins" and Col(v, Q.GOLD), "objective done, only the starter quest left: gold Still needed", v and v.text)
completed[700] = nil
v = V(9)
ok(v and v.text == "Keep: Gamma Mention (not done)", "a quest that only names the item is used when it is the only one", v and v.text)
log = { { questID = 700, title = "Eta" } }
v = V(15)
ok(v and v.text == "Quest: Eta", "an item in the log via the table", v and v.text)
log = {}

print("== 4. kinds")
v = V(2)
ok(v and v.text == "Turn in: Argent Dawn" and v.key == "turnin" and Col(v, Q.BLUE), "faction token: blue Turn in: faction", v and v.text)
completed[1] = true
ok(V(2).text == "Turn in: Argent Dawn", "a faction token stays a turn-in")
v = V(3)
ok(v and v.text == "Keep: dungeon or raid key" and Col(v, Q.GREEN), "key: green Keep", v and v.text)
v = V(4)
ok(v and v.text == "Deprecated item" and Col(v, Q.GREY), "deprecated: grey", v and v.text)
v = V(5)
ok(v and v.text == "No quest found" and v.key == "none" and Col(v, Q.GREY), "no quest found: grey", v and v.text)
v = V(6)
ok(v and v.text == "Readable, no quest found" and v.key == "lore", "readable lore: grey Readable, no quest found", v and v.text)
v = V(13)
ok(v and v.text == "Quest unclear (name shared)" and v.key == "unclear" and Col(v, Q.GREY), "an item whose name several items share: grey Quest unclear", v and v.text)
v = V(8)
ok(v and v.text == "Keep: library book" and Col(v, Q.GREEN), "library book not turned in: green Keep", v and v.text)
completed[900] = true
v = V(8)
ok(v and v.text == "Quest done: Book Quest" and Col(v, Q.GREY), "library book turned in: grey Quest done", v and v.text)
completed[900] = nil
v = V(10)
ok(v and v.text == "Keep: class quest, Delta Class (not done)" and Col(v, Q.GREEN), "class quest item: green Keep", v and v.text)
completed[400] = true
ok(V(10).text == "Quest done: Delta Class", "class quest item, quest done")
completed[400] = nil
v = V(14)
ok(v and v.text == "Keep: profession quest, Zeta Craft (not done)", "profession quest item", v and v.text)
v = V(11)
ok(v and v.text == "Event item: Winter Veil" and Col(v, Q.BLUE), "event item: blue", v and v.text)
log = { { questID = 400, title = "Delta Class" } }
ok(V(10).text == "Quest: Delta Class", "a class quest in the log is the green Quest line")
log = {}

print("== 5. items the table does not know")
ok(V(5000) == nil, "ordinary item: no line")
classIDs[5000] = 12
v = V(5000)
ok(v and v.text == "No quest found" and Col(v, Q.GREY), "quest-class item not in the table: grey No quest found", v and v.text)
classIDs[5000] = nil
v = V(5001, true)
ok(v and v.text == "No quest found", "the bag says quest item: No quest found")
ok(V(5001, false) == nil, "the bag says not a quest item: no line")
for _, bad in ipairs({ "SafeToDelete", "safe to delete", "Safe to delete" }) do
	ok(not read("Objectives/QuestItems.lua"):find(bad, 1, true), "QuestItems.lua never says " .. bad)
end

print("== 6. the list")
classIDs[5000] = 12
local rows, src = Q.List({ bags = { [1] = 3, [2] = 1, [4] = 1, [5] = 7, [5000] = 1, [77] = 4 }, bank = { [1] = 2, [8] = 1 }, bankSeen = 1700000000 })
local ids = {}
for _, r in ipairs(rows) do ids[#ids + 1] = r.id end
ok(#rows == 6 and not table.concat(ids, ","):find("77"), "list: table items and quest-class items only (ordinary item 77 left out)", table.concat(ids, ","))
ok(rows[1].verdict.key == "keep" and rows[#rows].verdict.key == "none", "list: keep first, no quest found last", rows[1].verdict.key .. "/" .. rows[#rows].verdict.key)
local one
for _, r in ipairs(rows) do if r.id == 1 then one = r end end
ok(one and one.bags == 3 and one.bank == 2, "list: bag and bank counts", one and (one.bags .. "/" .. one.bank))
ok(Q.BankNote(src):find("last bank visit", 1, true), "list: the bank note says the bank is as of the last visit", Q.BankNote(src))
ok(Q.BankNote({}):find("not visited", 1, true), "list: no bank visit yet is said")

print("== 7. T.Line uses the table after the old matchers")
local tchunk = assert(loadfile(root .. "Objectives/ItemTooltip.lua"))
tchunk("Valhalla", ns)
local T = mod.ItemTooltip
completed = {}
local text, r = T.Line(1)
ok(text == "Keep: Alpha (not done)" and r == 0.1, "T.Line: table verdict for an item the log does not name", text)
completed[100] = true
text, r = T.Line(1)
ok(text == "Quest done: Alpha" and r == 0.5, "T.Line: Quest done from the table", text)
ok(T.Line(2) == "Turn in: Argent Dawn", "T.Line: faction token")
ok(T.Line(60000) == nil, "T.Line: an ordinary item gets no line")
text = T.Line(60000, nil, nil, nil)
C_Container.GetContainerItemQuestInfo = function() return { isQuestItem = true } end
text, r = T.Line(60001, 1, 1)
ok(text == "No quest found" and r == 0.5, "T.Line: bag quest item with no row: grey No quest found", text)
C_Container.GetContainerItemQuestInfo = nil
mod.db.questItemTooltip = false
ok(T.Line(1) == nil, "T.Line: setting off, no line")
mod.db.questItemTooltip = true

print("== 8. the bundled table")
local dns = { L = ns.L }
local dchunk, derr = loadfile(root .. "Data/Forever/QuestItems.lua")
ok(type(dchunk) == "function", "QuestItems data loads", derr)
dchunk("Valhalla", dns)
local D = dns.QuestItemData
ok(type(D) == "table" and type(D.items) == "table" and type(D.quests) == "table", "data has items and quests")
local n, bad, nokind, kinds, byKind = 0, 0, 0, { d = 1, b = 1, r = 1, e = 1, k = 1, c = 1, p = 1, n = 1, u = 1, l = 1, x = 1 }, {}
local missingTitle, quest_on_none = 0, 0
for id, raw in pairs(D.items) do
	n = n + 1
	local kind, label, qs = raw:match("^(%a)|([^|]*)|(.*)$")
	if not kind then bad = bad + 1
	else
		if not kinds[kind] then nokind = nokind + 1 end
		byKind[kind] = (byKind[kind] or 0) + 1
		for qid in qs:gmatch("(%d+)%a") do if not D.quests[tonumber(qid)] then missingTitle = missingTitle + 1 end end
		if (kind == "x" or kind == "l" or kind == "u") and qs ~= "" then quest_on_none = quest_on_none + 1 end
		if kind == "n" and qs == "" then quest_on_none = quest_on_none + 1 end
	end
end
ok(n > 2000 and bad == 0 and nokind == 0, "data: every row parses to a known kind", n .. " rows, bad " .. bad .. ", kinds " .. nokind)
ok(missingTitle == 0, "data: every quest id has a title", missingTitle)
ok(quest_on_none == 0, "data: no-quest kinds have no quest, quest kind always has one", quest_on_none)
local function Kind(id) local raw = D.items[id] return raw and raw:match("^(%a)|") end
local function Label(id) local raw = D.items[id] return raw and raw:match("^%a|([^|]*)|") end
ok(Kind(12840) == "r" and Label(12840) == "Argent Dawn", "data: Minion's Scourgestone is an Argent Dawn turn-in")
ok(Kind(12841) == "r" and Kind(12843) == "r" and Kind(12844) == "r", "data: the other Scourgestones and the Valor Token")
ok(Kind(18945) == "r" and Label(18945) == "Thorium Brotherhood", "data: Dark Iron Residue is a Thorium Brotherhood turn-in")
ok(Kind(20858) == "r" and Label(20858) == "Ahn'Qiraj", "data: Stone Scarab is an Ahn'Qiraj turn-in")
ok(Kind(19698) == "r" and Label(19698) == "Zandalar Tribe", "data: Zulian Coin is a Zandalar turn-in")
ok(Kind(21377) == "r" and Label(21377) == "Timbermaw Hold", "data: Deadwood Headdress Feather is a Timbermaw turn-in")
ok(Kind(20558) == "r" and Label(20558) == "Battleground", "data: Warsong Gulch Mark of Honor is a battleground turn-in")
ok(Kind(12323) == "k" and Kind(12324) == "k" and Kind(13704) == "k", "data: the Seal of Ascension and the Skeleton Key are keys")
ok(Kind(209845) == "b" or D.items[209845] == nil, "data: a library book is a book")
ok(Kind(8483) == "r" and Label(8483) == "Water Pouch Bounty" and D.items[8483]:find("1878o", 1, true), "data: the Wastewander Water Pouch is the cited Water Pouch Bounty turn-in")
-- the items in the owner's bags and bank on Dec 12 (read from Valhalla's saved snapshot) classify as checked against Wowhead
local mine = { [12840] = "r", [12841] = "r", [18945] = "r", [12219] = "k", [9240] = "n", [10444] = "n", [10445] = "n", [2187] = "n",
	[3713] = "n", [7646] = "n", [12366] = "n", [12444] = "n", [12712] = "n", [12721] = "n", [13188] = "n", [15042] = "n", [15736] = "n",
	[16662] = "n", [17355] = "n", [254553] = "n", [10455] = "n", [12262] = "n", [273799] = "n", [2997] = "n" }
local wrong = {}
for id, kind in pairs(mine) do if Kind(id) ~= kind then wrong[#wrong + 1] = id .. "=" .. tostring(Kind(id)) end end
ok(#wrong == 0, "data: the owner's quest items classify as checked", table.concat(wrong, ","))
for _, id in ipairs({ 117, 2589, 12359, 13463, 8846, 6948, 12846, 12534, 7746 }) do
	ok(D.items[id] == nil, "data: ordinary item " .. id .. " (food, cloth, bar, herb, hearthstone, trinket) has no row")
end
ok(byKind.r > 100 and byKind.d > 30 and byKind.k >= 3 and byKind.n > 1000, "data: kind counts", string.format("r %d d %d k %d n %d", byKind.r or 0, byKind.d or 0, byKind.k or 0, byKind.n or 0))

print("== 9. wiring")
local toc = read("Valhalla.toc")
local a, b, c = toc:find("Data\\Forever\\QuestItems.lua", 1, true), toc:find("Objectives\\QuestItems.lua", 1, true), toc:find("Objectives\\ItemTooltip.lua", 1, true)
ok(a and b and c and b < c, "TOC: the data file and QuestItems.lua load, QuestItems before ItemTooltip")
ok(toc:find("## Version: 1.2.147", 1, true), "TOC: version 1.2.85")
local init = read("Init.lua")
ok(init:find('objWord == "questitems"', 1, true) and init:find("QI.Toggle", 1, true), "Init: /valhalla questitems toggles the list")
local views = read("Investments/Views.lua")
ok(views:find('L["Quest items in bags, bank and keyring..."]', 1, true) and views:find("QuestItems.Toggle", 1, true), "Investments: the button under Quest on item tooltips opens the list")
local cl = read("Data/Forever/Changelog.lua")
ok(cl:find('version = "1.2.85"', 1, true) and cl:find("/valhalla questitems", 1, true), "changelog has 1.2.85")
ok(not cl:find("safe to delete", 1, true) and not read("Data/Forever/QuestItems.lua"):find("safe to delete", 1, true), "no 'safe to delete' wording in the changelog or data")
local qsrc = read("Objectives/QuestItems.lua")
ok(qsrc:find("pcall", 1, true) and not qsrc:find("AddLine", 1, true), "QuestItems.lua: game reads in pcall, no tooltip writes")
for _, api in ipairs({ "IsOnQuest", "IsQuestFlaggedCompleted", "IsRepeatableQuest", "GetTitleForQuestID", "GetItemInfoInstant" }) do
	ok(qsrc:find(api, 1, true), "uses " .. api)
end


print("== (1.2.146) gold Still needed, with Valhalla's bundled quest and chain data")
do
	local rns = { L = ns.L }
	local rmod = { db = { questItemTooltip = true } }
	function rns:GetModule() return rmod end
	function rns.RegisterEvent() end
	for _, f in ipairs({ "Data/Forever/QuestItems.lua", "Data/Forever/QuestChains.lua", "Data/Forever/QuestDetails.lua", "Objectives/QuestItems.lua", "Objectives/ItemTooltip.lua" }) do
		assert(loadfile(root .. f))("Valhalla", rns)
	end
	local R, RT = rmod.QuestItems, rmod.ItemTooltip
	local done, inlog = {}, {}
	local recomb = "Recombines the left, right and top pieces of Lord Valthalak's Amulet into one whole."
	-- Wowhead WoW Forever names and Use lines
	local data = {
		[21984] = { "Left Piece of Lord Valthalak's Amulet", recomb },
		[22046] = { "Right Piece of Lord Valthalak's Amulet", recomb },
		[22047] = { "Top Piece of Lord Valthalak's Amulet", recomb },
		[22048] = { "Lord Valthalak's Amulet", "Target Lord Valthalak's corpse to instill his spirit from the amulet." },
		[11147] = { "Samophlange Manual Cover", "Join the cover and 5 pages to create the Samophlange Manual." },
		[11148] = { "Samophlange Manual Page", "Join the cover and 5 pages to create the Samophlange Manual." },
		[12722] = { "Good Luck Other-Half-Charm", "Combine the Good Luck Half-Charm with the Good Luck Other-Half-Charm." },
		[12886] = { "Pamela's Doll's Head", "Attach the pieces into a whole." },
		[12887] = { "Pamela's Doll's Left Side", "Attach the pieces into a whole." },
		[12888] = { "Pamela's Doll's Right Side", "Attach the pieces into a whole." },
		[15883] = { "Half Pendant of Aquatic Agility", "Combine with the Half Pendant of Aquatic Endurance to form the Pendant of the Sea Lion." },
		[221256] = { "Right Arm of the Obliterator", "Combine with 4 other pieces to rebuild Iodax." },
		[21987] = { "Incendicite of Incendius" },
		[9240] = { "Mallet of Zul'Farrak" },
	}
	local oldLog, oldItem, oldSpell, oldContainer = C_QuestLog, C_Item, C_Spell, C_Container
	C_QuestLog = {
		GetNumQuestLogEntries = function() return 0 end,
		GetInfo = function() end,
		GetTitleForQuestID = function() return nil end,
		IsOnQuest = function(id) return inlog[id] and true or false end,
		IsQuestFlaggedCompleted = function(id) return done[id] and true or false end,
		IsRepeatableQuest = function() return false end,
		GetQuestObjectives = function() return {} end,
	}
	local noDesc = false
	C_Item = {
		GetItemInfoInstant = function(id) return id, "x", "y", "z", 1, 12 end,
		GetItemInfo = function(id) return data[id] and data[id][1] or nil end,
		GetItemSpell = function(id) if data[id] and data[id][2] then return "Use " .. id, id end end,
	}
	C_Spell = { GetSpellDescription = function(id) if noDesc then return nil end return data[id] and data[id][2] or nil end }
	local bagQuest
	C_Container = { GetContainerItemQuestInfo = function() return { isQuestItem = true, questID = bagQuest, isActive = false } end }

	local function Complete(id)
		local e = R.Entry(id)
		for _, q in ipairs(e and e.quests or {}) do done[q.id] = true end
	end
	local function Gold(v)
		return v and v.key == "still" and v.r == 1 and v.g == 0.82 and v.b == 0
	end
	local function Check(id, expected, label)
		local v = R.Verdict(id)
		ok(Gold(v) and v.text == expected, label .. ": " .. expected, v and v.text)
	end

	-- Left piece: only Isalien's variant (8967) completed, as a bag item whose quest is finished
	done = { [8967] = true }
	bagQuest = 8967
	local t, tr, tg, tb = RT.Line(21984, 0, 1)
	ok(t == "Still needed: combine with the right and top pieces" and tr == 1 and tg == 0.82 and tb == 0,
		"Left Piece 21984, bag quest 8967 done: gold combine line", t)
	done = {}
	Complete(21984)
	Check(21984, "Still needed: combine with the right and top pieces", "Left Piece 21984, all variants done")
	t = RT.Line(21984)
	ok(t == "Still needed: combine with the right and top pieces", "Left Piece 21984: tooltip from the table", t)

	Complete(22046)
	Check(22046, "Still needed: combine with the left and top pieces", "Right Piece 22046")
	Complete(22047)
	Check(22047, "Still needed: combine with the left and right pieces", "Top Piece 22047")
	bagQuest = 8989
	t, tr, tg, tb = RT.Line(22048, 0, 1)
	ok(t == "Still needed for: Mea Culpa, Lord Valthalak" and tr == 1 and tg == 0.82 and tb == 0,
		"Lord Valthalak's Amulet 22048, right-piece quest done: still needed for Mea Culpa", t)

	done = {}
	-- item table verdict with another open quest keeps its existing green Keep line
	done[8989] = true
	local v = R.Verdict(22048)
	ok(v and v.key == "keep" and v.r == 0.1, "Lord Valthalak's Amulet with an open quest: green Keep", v and v.text)

	done = {}
	Complete(22048)
	Check(22048, "Still needed: target Lord Valthalak's corpse to instill his spirit from the amulet", "Lord Valthalak's Amulet after all its quests, Use effect remains")
	local saved = data[22048][2]
	data[22048][2] = nil
	v = R.Verdict(22048)
	ok(v and v.key == "done" and v.text == "Quest done: The Right Piece of Lord Valthalak's Amulet" and v.r == 0.5,
		"recombined amulet with no remaining quest or Use: grey Quest done", v and v.text)
	data[22048][2] = saved

	noDesc = true
	done = {}
	Complete(21984)
	local st = R.StillNeeded(21984)
	ok(Gold(st) and st.text == "Still needed: this item has a Use effect", "Use effect whose description is not loaded: generic gold line", st and st.text)
	st = R.StillNeeded(21984, 8967, "Use: " .. recomb)
	ok(Gold(st) and st.text == "Still needed: combine with the right and top pieces", "Use text read from the tooltip is used when supplied", st and st.text)
	noDesc = false

	local others = {
		{ 11147, "Still needed: join the cover and 5 pages to create the Samophlange Manual" },
		{ 11148, "Still needed: join the cover and 5 pages to create the Samophlange Manual" },
		{ 12722, "Still needed: combine the Good Luck Half-Charm with the Good Luck Other-Half-Charm" },
		{ 12886, "Still needed: attach the pieces into a whole" },
		{ 12887, "Still needed: attach the pieces into a whole" },
		{ 12888, "Still needed: attach the pieces into a whole" },
		{ 15883, "Still needed: combine with the Half Pendant of Aquatic Endurance to form the Pendant of the Sea Lion" },
		{ 221256, "Still needed: combine with 4 other pieces to rebuild Iodax" },
	}
	for _, o in ipairs(others) do
		done = {}
		Complete(o[1])
		Check(o[1], o[2], data[o[1]][1] .. " " .. o[1])
	end

	done = {}
	Complete(21987)
	bagQuest = nil
	v = R.Verdict(21987)
	ok(v and v.key == "done" and v.r == 0.5 and v.text == "Quest done: Three Kings of Flame",
		"Incendicite of Incendius: no further use, grey Quest done", v and v.text)

	-- every bundled item: with all its recorded quests completed, a grey line never hides a Use effect
	local all = true
	C_QuestLog.IsQuestFlaggedCompleted = function(id) if all then return not inlog[id] end return done[id] and true or false end
	local starts = 0
	for id, e in pairs(rns.QuestItemData.items) do
		local q = e:match("(%d+)s")
		if q and starts < 5 and e:match("^n||") then
			done = {}
			all = false
			local entry = R.Entry(id)
			local onlyStarter = true
			for _, x in ipairs(entry.quests) do if x.role ~= "s" and x.role ~= "m" then onlyStarter = false end end
			if onlyStarter then
				local sq = tonumber(q)
				local r = R.StillNeeded(id, 1)
				starts = starts + 1
				ok(Gold(r) and r.reason == "start" and r.text == "Still needed: starts " .. R.QuestName(r.questID),
					"item " .. id .. " starts an unfinished quest: " .. tostring(r and r.text), r and r.text)
			end
		end
	end
	ok(starts > 0, "real quest-starting items checked", starts)

	C_QuestLog, C_Item, C_Spell, C_Container = oldLog, oldItem, oldSpell, oldContainer
end


print("== (1.2.147) key quest items needed for later quests")
do
	local rns = { L = ns.L }
	local rmod = { db = { questItemTooltip = true } }
	function rns:GetModule() return rmod end
	function rns.RegisterEvent() end
	local oldTip, oldLog, oldItem, oldSpell, oldContainer = GameTooltip, C_QuestLog, C_Item, C_Spell, C_Container
	local oldFaction, oldClass = UnitFactionGroup, UnitClass
	local lines = {}
	local tip = {
		AddLine = function(_, text, r, g, b) lines[#lines + 1] = { text = text, r = r, g = g, b = b } end,
		IsForbidden = function() return false end,
		HookScript = function() end,
		IsShown = function() return true end,
		Show = function() end,
		NumLines = function() return #lines end,
		GetName = function() return "GameTooltip" end,
	}
	GameTooltip = tip
	for _, f in ipairs({ "Data/Forever/QuestItems.lua", "Data/Forever/QuestChains.lua", "Data/Forever/QuestDetails.lua", "Objectives/QuestItems.lua", "Objectives/ItemTooltip.lua" }) do
		assert(loadfile(root .. f))("Valhalla", rns)
	end
	local R, RT = rmod.QuestItems, rmod.ItemTooltip
	local done, inlog, log = {}, {}, {}
	local faction, class, itemClass, bagInfo = "Alliance", "MAGE", 12, nil
	local uses = {}
	UnitFactionGroup = function() return faction end
	UnitClass = function() return class, class end
	C_QuestLog = {
		GetNumQuestLogEntries = function() return #log end,
		GetInfo = function(i) return log[i] end,
		GetTitleForQuestID = function() return nil end,
		IsOnQuest = function(id) return inlog[id] and true or false end,
		IsQuestFlaggedCompleted = function(id) return done[id] and true or false end,
		IsRepeatableQuest = function() return false end,
		GetQuestObjectives = function() return {} end,
	}
	local unknown = 987654321
	local function Name(id)
		local k = R.KeyQuestItems[id]
		if k then return k.name end
		if id == unknown then return "Zyxwv Unknown Testing Item" end
		return nil
	end
	C_Item = {
		GetItemInfoInstant = function(id) return id, "x", "y", "z", 1, itemClass end,
		GetItemInfo = function(id) return Name(id) end,
		GetItemSpell = function(id) if uses[id] then return "Use", id end end,
	}
	C_Spell = { GetSpellDescription = function(id) return uses[id] end }
	C_Container = { GetContainerItemQuestInfo = function() return bagInfo end }
	uses[22115] = "Allows wielder to see ghosts of the recently deceased."
	local replacement = "If lost: ask Mux Manascrambler (Tanaris) for a replacement"

	local function IsGold(text, r, g, b, expected)
		return text == expected and r == 1 and g == 0.82 and b == 0
	end
	local function Grey(r, g, b) return r == 0.5 and g == 0.5 and b == 0.5 end
	local function Refresh()
		if RT.Rebuild then RT.Rebuild() end
		if RT.OnQuestLogUpdate then RT.OnQuestLogUpdate() end
	end

	local k = R.KeyQuestItems[22115]
	ok(k and k.name == "Extra-Dimensional Ghost Revealer", "147: Ghost Revealer 22115 is in the key item table")
	local t, r, g, b, second, sr, sg, sb = RT.Line(22115)
	ok(IsGold(t, r, g, b, "Keep: needed for later quests"), "147: Ghost Revealer shows gold Keep for later quests", t)
	ok(second == replacement and sr == 0.75 and sg == 0.82 and sb == 0.9, "147: Ghost Revealer shows its replacement NPC in soft blue-grey", second)

	-- the screenshot case: a quest item in the bags with no recorded quest
	bagInfo = { isQuestItem = true, isActive = false }
	t, r, g, b = RT.Line(22115, 0, 1)
	ok(IsGold(t, r, g, b, "Keep: needed for later quests"), "147: Ghost Revealer in bags is not grey No quest found", t)

	lines = {}
	RT.OnItem(tip, { id = 22115, lines = { { leftText = "Extra-Dimensional Ghost Revealer" }, { leftText = "Use: Allows wielder to see ghosts of the recently deceased." } } })
	RT.Flush(tip)
	ok(#lines == 2 and IsGold(lines[1].text, lines[1].r, lines[1].g, lines[1].b, "Keep: needed for later quests"),
		"147: rendered Ghost Revealer tooltip has two lines, the first gold", #lines .. " " .. tostring(lines[1] and lines[1].text))
	ok(lines[2] and lines[2].text == replacement and lines[2].r == 0.75 and lines[2].g == 0.82 and lines[2].b == 0.9,
		"147: rendered second line names Mux Manascrambler", lines[2] and lines[2].text)
	RT.Flush(tip)
	ok(#lines == 2, "147: flushing twice does not duplicate the lines", #lines)

	-- an earlier quest finished, as reported by the bag slot
	done = { [8977] = true, [8929] = true }
	bagInfo = { isQuestItem = true, questID = 8929, isActive = false }
	t, r, g, b = RT.Line(22115, 0, 1)
	ok(IsGold(t, r, g, b, "Keep: needed for later quests"), "147: Ghost Revealer stays gold after In Search of Anthion", t)

	-- active quest still shows the keep line and the replacement
	inlog = { [8960] = true }
	log = { { questID = 8960, title = "Bodley's Unfortunate Fate" } }
	Refresh()
	bagInfo = { isQuestItem = true, questID = 8960, isActive = true }
	t, r, g, b, second = RT.Line(22115, 0, 1)
	ok(IsGold(t, r, g, b, "Keep: needed for later quests") and second == replacement, "147: Ghost Revealer with an active quest keeps both lines", t)
	inlog, log, bagInfo = {}, {}, nil
	Refresh()

	-- only the last step remains
	done = {}
	for i, group in ipairs(k.quests) do
		if group[1].id ~= 8996 then done[group[1].id] = true end
	end
	t, r, g, b = RT.Line(22115)
	ok(IsGold(t, r, g, b, "Keep: needed for Return to Bodley"), "147: one remaining quest is named", t)

	-- Horde alternative versions complete the same steps
	faction = "Horde"
	done = { [8996] = true }
	t, r, g, b, second = RT.Line(22115)
	ok(R.KeyItem(22115) == nil and second == nil, "147: Ghost Revealer stops showing Keep after the last ghost quest", t)
	done = { [8978] = true, [8930] = true }
	t, r, g, b = RT.Line(22115)
	ok(IsGold(t, r, g, b, "Keep: needed for later quests"), "147: Horde Ghost Revealer stays gold while later quests remain", t)

	-- every table row is sourced; before completion no path returns grey
	faction, class = "Alliance", "SHAMAN"
	local ids = {}
	for id in pairs(R.KeyQuestItems) do ids[#ids + 1] = id end
	table.sort(ids)
	ok(#ids >= 10, "147: key item table has the other reusable quest tools", #ids)
	for _, id in ipairs(ids) do
		local row = R.KeyQuestItems[id]
		local sourced = type(row.source) == "string" and row.source:find("^https://www%.wowhead%.com/forever/") ~= nil and #row.quests > 0
		for _, rp in ipairs(row.replacements or {}) do
			if not (rp.npc and rp.zone and rp.source and rp.source:find("^https://www%.wowhead%.com/forever/")) then sourced = false end
		end
		ok(sourced, "147: " .. id .. " " .. tostring(row.name) .. " has Wowhead Forever sources")
		for _, f in ipairs({ "Alliance", "Horde" }) do
			for _, c in ipairs({ "SHAMAN", "PALADIN" }) do
				faction, class = f, c
				done = {}
				local applicable = 0
				for _, group in ipairs(row.quests) do
					for _, q in ipairs(group) do
						if (not q.side or q.side == (f == "Alliance" and "A" or "H")) and (not q.class or q.class == c) then
							applicable = applicable + 1
							break
						end
					end
				end
				if applicable > 0 then
					local bad
					for step = 0, #row.quests - 1 do
						if step > 0 then
							for _, q in ipairs(row.quests[step]) do done[q.id] = true end
						end
						local keep = R.KeyItem(id)
						if keep then
							bagInfo = { isQuestItem = true, isActive = false }
							local bt, br, bg, bb = RT.Line(id, 0, 1)
							local v = R.Verdict(id, true)
							if not bt or Grey(br, bg, bb) or not v or v.r ~= 1 or v.g ~= 0.82 or v.b ~= 0 then bad = tostring(bt) end
							if step > 0 then
								bagInfo = { isQuestItem = true, questID = row.quests[step][1].id, isActive = false }
								bt, br, bg, bb = RT.Line(id, 0, 1)
								if not bt or Grey(br, bg, bb) then bad = tostring(bt) end
							end
						end
					end
					ok(not bad, "147: " .. row.name .. " never grey before its quests are done (" .. f .. " " .. c .. ")", bad)
					for _, group in ipairs(row.quests) do for _, q in ipairs(group) do done[q.id] = true end end
					ok(R.KeyItem(id) == nil, "147: " .. row.name .. " no longer pending when every quest is done (" .. f .. " " .. c .. ")")
				end
			end
		end
	end
	bagInfo = nil

	-- replacement lines are limited to the faction and class that can use them
	done = {}
	faction, class = "Horde", "SHAMAN"
	t, r, g, b, second = RT.Line(6635)
	ok(IsGold(t, r, g, b, "Keep: needed for Call of Earth") and second == "If lost: ask Canaga Earthcaller (Durotar) for a replacement",
		"147: Earth Sapta names Call of Earth and Canaga Earthcaller", tostring(t) .. " / " .. tostring(second))
	faction = "Alliance"
	t, r, g, b, second = RT.Line(6635)
	ok(IsGold(t, r, g, b, "Keep: needed for Call of Earth") and second == nil, "147: no unverified replacement line for Alliance Earth Sapta", tostring(t) .. " / " .. tostring(second))
	t, r, g, b, second = RT.Line(7667)
	ok(second == "If lost: ask Talvash del Kissel (Ironforge) for a replacement", "147: Talvash's Phial replacement quest NPC", second)

	-- completed key item without a Use effect: Quest done, not No quest found
	faction, class = "Alliance", "MAGE"
	done = { [8924] = true }
	t, r, g, b, second = RT.Line(21946)
	ok(t == "Quest done: Hunting for Ectoplasm" and Grey(r, g, b) and second == nil, "147: completed key item without another use shows Quest done", t)
	uses[21946] = "Places Ectoplasmic Distiller on the ground."
	t = RT.Line(21946)
	ok(t == "Still needed: places Ectoplasmic Distiller on the ground", "147: completed usable key item keeps the Still needed line", t)

	-- generic items with a Use effect
	done = {}
	uses[unknown] = "Does something unusual."
	bagInfo = { isQuestItem = true, isActive = false }
	t, r, g, b, second = RT.Line(unknown, 0, 1)
	ok(t == "Usable item: no linked quest recorded" and r == 1 and g == 1 and b == 1 and second == nil,
		"147: unknown usable quest item gets neutral white wording", t)
	itemClass = 15
	bagInfo = nil
	t = RT.Line(unknown)
	ok(t == nil, "147: ordinary usable items still get no quest line", t)

	-- Use text only on the tooltip itself
	uses[unknown] = nil
	itemClass = 12
	lines = {}
	RT.OnItem(tip, { id = unknown, lines = { { leftText = "Use: Does something unusual." } } })
	RT.Flush(tip)
	ok(#lines == 1 and lines[1].text == "Usable item: no linked quest recorded" and lines[1].r == 1 and lines[1].g == 1 and lines[1].b == 1,
		"147: Use text read from the tooltip is enough for the neutral line", lines[1] and lines[1].text)
	t, r, g, b = RT.Line(unknown)
	ok(t == "No quest found" and Grey(r, g, b), "147: unknown quest item without a Use effect is unchanged", t)

	-- generic quest item: its bag quest is done, but another known quest needs it
	local generic = 11522
	local saved = R.KeyQuestItems[generic]
	R.KeyQuestItems[generic] = nil
	uses[generic] = "Dispels Blazerunner's Aura."
	done = { [4005] = true }
	bagInfo = { isQuestItem = true, questID = 4005, isActive = false }
	-- use the item's real name for the requirement-name lookup
	local originalName = C_Item.GetItemInfo
	C_Item.GetItemInfo = function(id) if id == generic then return "Silver Totem of Aquementas" end return originalName(id) end
	t, r, g, b = RT.Line(generic, 0, 1)
	ok(t and not Grey(r, g, b) and t:find("Quest done", 1, true) == nil, "147: generic usable quest item with a later quest is not grey", t)
	done = { [3961] = true, [3962] = true, [4005] = true }
	uses[generic] = nil
	t, r, g, b = RT.Line(generic, 0, 1)
	ok(t and t:find("Quest done", 1, true) and Grey(r, g, b), "147: generic item becomes grey Quest done after every quest is done", t)
	R.KeyQuestItems[generic] = saved

	-- setting off hides both lines
	rmod.db.questItemTooltip = false
	t, r, g, b, second = RT.Line(22115)
	ok(t == nil and second == nil, "147: tooltip setting off hides key item lines", t)
	rmod.db.questItemTooltip = true

	GameTooltip, C_QuestLog, C_Item, C_Spell, C_Container = oldTip, oldLog, oldItem, oldSpell, oldContainer
	UnitFactionGroup, UnitClass = oldFaction, oldClass
end

print(("questitems_test: %d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
