--------------------------------------------------------------------------------
-- (1.2.86) Keys: every key (item class 13) shows a green "Keep" line. Data/Forever/QuestItems.lua labels the known ones:
-- "Keep: dungeon or raid key" (an instance key), "Keep: attunement" (an attunement item such as Seal of Ascension), "Keep: key"
-- (any other key, e.g. a quest key). A class 13 item the table does not know shows "Keep: key", read from the game's own item class.
-- The list also reads the keyring (Enum.BagIndex.Keyring, -1) and gives its items their own "keyring" count. Role "q" in the
-- table: Wowhead's search data names that quest as the item's source.
-- (1.2.147) Q.KeyQuestItems: gold "Keep: needed for <quest>" or "Keep: needed for later quests", with a second
-- line naming a confirmed replacement NPC. Other items with a Use effect and no known quest: white
-- "Usable item: no linked quest recorded".
-- (1.2.85) What a quest item is for, and whether a lingering one still matters.
-- Data/Forever/QuestItems.lua (generated from Wowhead WoW Forever tooltips) says, per item id, which quest(s) it is
-- for and its kind. Q.Line(id) turns that, the quest log and the completed-quest flags into one tooltip line:
--   green  "Quest: <name>"                   the quest is in your log (as before)
--   green  "Keep: ..."                       a quest not done yet, a dungeon/raid key, a library book, a class or
--                                            profession quest item
--   blue   "Turn in: <faction> ..."          a faction turn-in token; "Event item: ..." for holiday items
--   gold   "Still needed: ..." | "Still needed for: <name>"   its quest is done, but the item has a Use effect or another quest needs it
--   grey   "Quest done: <name>"              every quest that uses the item is flagged completed on this character, and no later use exists
--   grey   "Deprecated item" | "Readable, no quest found" | "Quest unclear (name shared)" | "No quest found"
-- The line says only what the data and the game's own flags prove; it never tells you to discard anything. An item that only begins a
-- quest you have not done gets no line (the game already says it). The list in bags and bank: Q.List, Q.Window
-- (/valhalla questitems, and the button under "Quest on item tooltips" in Investments).
-- Game reads (all pcall'd; each is in the WoW Forever API docs): C_QuestLog.IsOnQuest, IsQuestFlaggedCompleted,
-- IsRepeatableQuest, GetTitleForQuestID; C_Item.GetItemInfoInstant (classID 12 = quest item), C_Item.GetItemInfo;
-- C_Container.GetContainerNumSlots / GetContainerItemInfo are only read through Investments' own bag reader (bags 0-5, and
-- the keyring, container -1 = Enum.BagIndex.Keyring).
--------------------------------------------------------------------------------
local _, ns = ...
local L = ns.L
local mod = ns:GetModule("objectives")

local Q = {}
mod.QuestItems = Q

local GREEN = { 0.1, 1, 0.1 }
local BLUE = { 0.4, 0.8, 1 }
local GREY = { 0.5, 0.5, 0.5 }
Q.GREEN, Q.BLUE, Q.GREY = GREEN, BLUE, GREY

local function Call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, a, b, c, d = pcall(fn, ...)
	if ok then return a, b, c, d end
end

local function Data()
	return ns.QuestItemData
end

local parsed = {}
-- { kind, label, quests = { { id, role } ... } } for an item id, or nil when the table does not know it
function Q.Entry(id)
	id = tonumber(id)
	if not id then return nil end
	local hit = parsed[id]
	if hit ~= nil then return hit or nil end
	local d = Data()
	local raw = d and d.items and d.items[id]
	if not raw then parsed[id] = false return nil end
	local kind, label, qs = raw:match("^(%a)|([^|]*)|(.*)$")
	if not kind then parsed[id] = false return nil end
	local e = { kind = kind, label = label ~= "" and label or nil, quests = {} }
	for qid, role in qs:gmatch("(%d+)(%a)") do
		e.quests[#e.quests + 1] = { id = tonumber(qid), role = role }
	end
	parsed[id] = e
	return e
end

-- the quests an item is for: the ones the data is sure of (a quest page, a Requirements entry, the item's own
-- "begins a quest" link); only when there are none, the quests whose text names the item
function Q.Quests(e)
	local sure, named = {}, {}
	for _, q in ipairs(e.quests) do
		if q.role == "m" then named[#named + 1] = q else sure[#sure + 1] = q end
	end
	if #sure > 0 then return sure end
	return named
end

function Q.QuestName(id)
	local API = rawget(_G, "C_QuestLog")
	local t = API and Call(API.GetTitleForQuestID, id)
	if type(t) == "string" and t ~= "" then return t end
	local d = Data()
	t = d and d.quests and d.quests[id]
	if type(t) == "string" and t ~= "" then return t end
	return (L["quest %d"]):format(id)
end

local function OnQuest(id)
	local API = rawget(_G, "C_QuestLog")
	return API and Call(API.IsOnQuest, id) and true or false
end
local function Done(id)
	local API = rawget(_G, "C_QuestLog")
	return API and Call(API.IsQuestFlaggedCompleted, id) and true or false
end
local function Repeatable(id)
	local API = rawget(_G, "C_QuestLog")
	return API and Call(API.IsRepeatableQuest, id) and true or false
end

-- quest-class item (classID 12) without a bag slot
function Q.IsQuestClass(id)
	local I = rawget(_G, "C_Item")
	local get = I and I.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
	if type(get) ~= "function" then return false end
	local ok, _, _, _, _, _, classID = pcall(get, id)
	if not ok then return false end
	local want = (rawget(_G, "Enum") and Enum.ItemClass and Enum.ItemClass.Questitem) or 12
	return classID == want
end

-- key (classID 13) without a table row
function Q.IsKeyClass(id)
	local I = rawget(_G, "C_Item")
	local get = I and I.GetItemInfoInstant or rawget(_G, "GetItemInfoInstant")
	if type(get) ~= "function" then return false end
	local ok, _, _, _, _, _, classID = pcall(get, id)
	if not ok then return false end
	local want = (rawget(_G, "Enum") and Enum.ItemClass and Enum.ItemClass.Key) or 13
	return classID == want
end

local function Result(key, text, col, extra)
	local r = { key = key, text = text, r = col[1], g = col[2], b = col[3] }
	if extra then for k, v in pairs(extra) do r[k] = v end end
	return r
end

--------------------------------------------------------------------------------
-- (1.2.146) A completed quest does not always mean the item is finished with.
-- Gold "Still needed..." when the item has a Use effect, or any quest not completed yet uses it
-- (objective, required item, provided item) or is started by it. Grey "Quest done" only otherwise.
--------------------------------------------------------------------------------
Q.GOLD = { 1, 0.82, 0 }

local stillIndex
local function SafeV(v)
	if ns.Safe and ns.Safe.Value then return ns.Safe.Value(v) end
	return v
end
local function SplitText(s, sep)
	local out, i = {}, 1
	while true do
		local j = s:find(sep, i, true)
		if not j then out[#out + 1] = s:sub(i) break end
		out[#out + 1] = s:sub(i, j - 1)
		i = j + #sep
	end
	return out
end
local function NormName(s)
	if type(s) ~= "string" then return nil end
	s = s:gsub("’", "'"):lower():gsub("%s+", " ")
	s = s:gsub("^ ", ""):gsub(" $", "")
	return s
end
local function CleanUse(s)
	s = SafeV(s)
	if type(s) ~= "string" then return nil end
	s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("[\r\n]+", " ")
	s = s:gsub("^%s*", ""):gsub("%s*$", ""):gsub("^Use:%s*", "")
	if s == "" then return nil end
	return s
end

local function StillIndex()
	local cd, dd = ns.QuestChainData, ns.QuestDetailData
	if stillIndex and stillIndex.cd == cd and stillIndex.dd == dd then return stillIndex end
	local x = { cd = cd, dd = dd, req = {}, starts = {}, quests = {}, chains = {} }
	local function Add(t, k, v)
		if k == nil then return end
		t[k] = t[k] or {}
		t[k][#t[k] + 1] = v
	end
	if type(cd) == "table" and type(cd.chains) == "table" then
		for _, c in ipairs(cd.chains) do
			for step, s in ipairs(c) do
				local group = { s }
				for _, a in ipairs(s.alt or {}) do group[#group + 1] = a end
				for _, q in ipairs(group) do
					if type(q) == "table" and type(q[1]) == "number" then
						local same = {}
						for _, a in ipairs(group) do
							if type(a) == "table" and a[2] == q[2] then same[#same + 1] = a[1] end
						end
						Add(x.quests, q[1], { name = q[2], chain = c, step = step, same = same,
							side = q.side or s.side or c.side, class = q.class or s.class or c.class })
					end
				end
			end
		end
	end
	if type(dd) == "table" and type(dd.q) == "table" then
		for qid, raw in pairs(dd.q) do
			if type(raw) == "string" then
				for _, f in ipairs(SplitText(raw, "\30")) do
					local k, v = f:sub(1, 1), f:sub(2)
					if k == "r" then
						for _, line in ipairs(SplitText(v, "\31")) do
							line = line:gsub("^Provided:%s*", "")
							line = line:gsub("%s*%(%d+%)%s*$", "")
							line = line:gsub("%s*%(Provided%)%s*$", "")
							if line ~= "" then Add(x.req, NormName(line), qid) end
						end
					elseif k == "s" then
						for _, line in ipairs(SplitText(v, "\31")) do
							local p = SplitText(line, "\29")
							if p[1] == "item" and tonumber(p[2]) then Add(x.starts, tonumber(p[2]), qid) end
						end
					end
				end
			end
		end
	end
	stillIndex = x
	return x
end
function Q.ResetStillIndex() stillIndex = nil end

local function ForPlayer(info, side, class)
	if info.side and side and info.side ~= side then return false end
	local cl = info.class
	if cl and class then
		if type(cl) == "string" then return cl == class end
		if type(cl) == "table" then
			for _, c in ipairs(cl) do if c == class then return true end end
			return false
		end
	end
	return true
end

local function RealTitle(x, qid)
	local API = rawget(_G, "C_QuestLog")
	local t = SafeV(API and Call(API.GetTitleForQuestID, qid))
	if type(t) == "string" and t ~= "" then return t end
	local d = Data()
	t = d and d.quests and d.quests[qid]
	if type(t) == "string" and t ~= "" then return t end
	for _, info in ipairs(x.quests[qid] or {}) do
		if type(info.name) == "string" and info.name ~= "" then return info.name end
	end
	return nil
end

local function ItemUse(id, tooltipUse)
	local I = rawget(_G, "C_Item")
	local spell, spellID = Call((I and I.GetItemSpell) or rawget(_G, "GetItemSpell"), id)
	spell, spellID = SafeV(spell), SafeV(spellID)
	local desc = CleanUse(tooltipUse)
	if not desc and type(spellID) == "number" then
		local S = rawget(_G, "C_Spell")
		desc = CleanUse(Call((S and S.GetSpellDescription) or rawget(_G, "GetSpellDescription"), spellID))
	end
	local has = desc ~= nil or (type(spell) == "string" and spell ~= "") or type(spellID) == "number"
	return has, desc
end

local function LowerFirst(s)
	local a, b = s:sub(1, 1), s:sub(2, 2)
	if a:match("%u") and b:match("%l") then return a:lower() .. s:sub(2) end
	return s
end

-- wording taken only from the item's own Use text
local function CombineText(desc, name)
	if not desc then return nil end
	local low = desc:lower()
	local list, whole = low:match("^recombines? the (.+) pieces of (.+) into one whole")
	if not list then list, whole = low:match("^combines? the (.+) pieces of (.+) into one whole") end
	if list and name then
		local parts = {}
		local tmp = list:gsub(",%s*and%s+", ","):gsub("%s+and%s+", ",")
		for p in tmp:gmatch("[^,]+") do
			p = p:gsub("^%s+", ""):gsub("%s+$", "")
			if p ~= "" then parts[#parts + 1] = p end
		end
		local n = " " .. NormName(name):gsub("[^%w]", " ") .. " "
		local current, rest = nil, {}
		for _, p in ipairs(parts) do
			if not current and n:find(" " .. p .. " ", 1, true) then current = p
			else rest[#rest + 1] = p end
		end
		if current and #rest == 1 then
			return (L["Still needed: combine with the %s piece"]):format(rest[1])
		elseif current and #rest > 1 then
			local last = table.remove(rest)
			return (L["Still needed: combine with the %s and %s pieces"]):format(table.concat(rest, ", "), last)
		end
	end
	local verb = low:match("^(%a+)")
	if verb and (verb:match("^recombin") or verb:match("^combin") or verb:match("^assembl")) then
		local s = desc:gsub("%.%s*$", "")
		s = s:gsub("^[Cc]ombines ", "Combine "):gsub("^[Rr]ecombines ", "Recombine "):gsub("^[Aa]ssembles ", "Assemble ")
		return (L["Still needed: %s"]):format(LowerFirst(s))
	elseif verb == "join" or (verb == "attach" and (low:find("pieces", 1, true) or low:find("create", 1, true))) then
		return (L["Still needed: %s"]):format(LowerFirst((desc:gsub("%.%s*$", ""))))
	end
	return nil
end

-- returns a gold result, or nil when the item has no remaining use
function Q.StillNeeded(id, doneQuest, tooltipUse)
	id = tonumber(id)
	if not id then return nil end
	local e = Q.Entry(id)
	if e and e.kind == "d" then return nil end
	local x = StillIndex()
	local I = rawget(_G, "C_Item")
	local name = SafeV(Call((I and I.GetItemInfo) or rawget(_G, "GetItemInfo"), id))
	if type(name) ~= "string" or name == "" then name = nil end
	if not tooltipUse and Q.tooltipContext and Q.tooltipContext.id == id then tooltipUse = Q.tooltipContext.use end
	local hasUse, desc = ItemUse(id, tooltipUse)
	local combined = CombineText(desc, name)
	if combined then return Result("still", combined, Q.GOLD, { reason = "combine" }) end

	local candidates, seen = {}, {}
	local function AddCandidate(qid, role)
		qid = tonumber(qid)
		if not qid or seen[qid] then return end
		seen[qid] = true
		candidates[#candidates + 1] = { id = qid, role = role }
	end
	local known = {}
	if doneQuest then known[#known + 1] = tonumber(doneQuest) end
	if e then
		for _, q in ipairs(e.quests) do
			if q.role ~= "m" then AddCandidate(q.id, q.role) known[#known + 1] = q.id end
		end
	end
	for _, qid in ipairs(x.starts[id] or {}) do AddCandidate(qid, "s") end
	if name and not (e and e.kind == "u") then
		local matching = {}
		for _, qid in ipairs(x.req[NormName(name)] or {}) do matching[#matching + 1] = qid end
		table.sort(matching)
		for _, qid in ipairs(matching) do AddCandidate(qid, "o") end
	end
	-- a quest whose text names the item counts when it comes later in the same chain
	if e then
		for _, q in ipairs(e.quests) do
			if q.role == "m" then
				local later = false
				for _, k in ipairs(known) do
					for _, a in ipairs(x.quests[k] or {}) do
						for _, b in ipairs(x.quests[q.id] or {}) do
							if a.chain == b.chain and b.step > a.step then later = true end
						end
					end
				end
				if later then AddCandidate(q.id, "m") end
			end
		end
	end

	local side = SafeV(Call(rawget(_G, "UnitFactionGroup"), "player"))
	if side == "Alliance" then side = "A" elseif side == "Horde" then side = "H" else side = nil end
	local _, class = Call(rawget(_G, "UnitClass"), "player")
	class = SafeV(class)
	local open = {}
	local function Resolved(qid)
		if OnQuest(qid) then return false end
		if Done(qid) then return true end
		-- versions of the same quest in one chain step (one per class, race or location)
		for _, info in ipairs(x.quests[qid] or {}) do
			for _, other in ipairs(info.same) do
				if other ~= qid and (Done(other) or other == tonumber(doneQuest)) then return true end
			end
		end
		return false
	end
	for _, c in ipairs(candidates) do
		if not Resolved(c.id) then
			local available = true
			local infos = x.quests[c.id]
			if infos and not OnQuest(c.id) then
				available = false
				for _, info in ipairs(infos) do if ForPlayer(info, side, class) then available = true end end
			end
			if available then open[#open + 1] = c end
		end
	end
	local pick
	for _, c in ipairs(open) do if OnQuest(c.id) then pick = c break end end
	-- prefer a later step of the completed quest's chain
	if not pick then
		for _, c in ipairs(open) do
			for _, k in ipairs(known) do
				if Done(k) or k == tonumber(doneQuest) then
					for _, a in ipairs(x.quests[k] or {}) do
						for _, b in ipairs(x.quests[c.id] or {}) do
							if a.chain == b.chain and b.step > a.step then pick = pick or c end
						end
					end
				end
			end
		end
	end
	pick = pick or open[1]
	if pick then
		local title = RealTitle(x, pick.id)
		if title and pick.role == "s" then
			return Result("still", (L["Still needed: starts %s"]):format(title), Q.GOLD, { questID = pick.id, reason = "start" })
		elseif title then
			return Result("still", (L["Still needed for: %s"]):format(title), Q.GOLD, { questID = pick.id, reason = "quest" })
		end
		return Result("still", L["Still needed: a quest that is not completed"], Q.GOLD, { questID = pick.id, reason = "quest" })
	end
	if hasUse then
		if desc then
			local s = desc:gsub("%.%s*$", "")
			return Result("still", (L["Still needed: %s"]):format(LowerFirst(s)), Q.GOLD, { reason = "use" })
		end
		return Result("still", L["Still needed: this item has a Use effect"], Q.GOLD, { reason = "use" })
	end
	return nil
end

--------------------------------------------------------------------------------
-- (1.2.147) Key quest tools that the generated quest item data does not fully link.
-- Verified on Wowhead WoW Forever. Each inner group is one step; its variants are alternatives
-- (faction, class or race versions). Replacement NPCs are listed only when Wowhead confirms them.
--------------------------------------------------------------------------------
Q.KeyQuestItems = {
	[22115] = {
		name = "Extra-Dimensional Ghost Revealer",
		source = "https://www.wowhead.com/forever/item=22115",
		sequential = true,
		finishedBy = { 8997, 8998 }, -- Back to the Beginning, given by Bodley
		quests = {
			{ { id = 8977, name = "Return to Deliana", side = "A" }, { id = 8978, name = "Return to Mokvar", side = "H" } },
			{ { id = 8929, name = "In Search of Anthion", side = "A" }, { id = 8930, name = "In Search of Anthion", side = "H" } },
			{ { id = 8946, name = "Proof of Life" } },
			{ { id = 8947, name = "Anthion's Strange Request" } },
			{ { id = 8948, name = "Anthion's Old Friend" } },
			{ { id = 9015, name = "The Challenge" } },
			{
				{ id = 8951, name = "Anthion's Parting Words" },
				{ id = 8952, name = "Anthion's Parting Words" },
				{ id = 8953, name = "Anthion's Parting Words" },
				{ id = 8954, name = "Anthion's Parting Words" },
				{ id = 8955, name = "Anthion's Parting Words" },
				{ id = 8956, name = "Anthion's Parting Words" },
				{ id = 8957, name = "Anthion's Parting Words" },
				{ id = 8958, name = "Anthion's Parting Words" },
				{ id = 8959, name = "Anthion's Parting Words" },
				{ id = 9016, name = "Anthion's Parting Words" },
				{ id = 9017, name = "Anthion's Parting Words" },
				{ id = 9018, name = "Anthion's Parting Words" },
				{ id = 9019, name = "Anthion's Parting Words" },
				{ id = 9020, name = "Anthion's Parting Words" },
				{ id = 9021, name = "Anthion's Parting Words" },
				{ id = 9022, name = "Anthion's Parting Words" },
				{ id = 84179, name = "Anthion's Parting Words" },
				{ id = 84180, name = "Anthion's Parting Words" },
				{ id = 84181, name = "Anthion's Parting Words" },
				{ id = 84182, name = "Anthion's Parting Words" },
				{ id = 84183, name = "Anthion's Parting Words" },
				{ id = 84184, name = "Anthion's Parting Words" },
				{ id = 84186, name = "Anthion's Parting Words" },
				{ id = 84187, name = "Anthion's Parting Words" },
				{ id = 84188, name = "Anthion's Parting Words" },
				{ id = 84189, name = "Anthion's Parting Words" },
				{ id = 84190, name = "Anthion's Parting Words" },
				{ id = 84191, name = "Anthion's Parting Words" },
				{ id = 84192, name = "Anthion's Parting Words" },
				{ id = 84193, name = "Anthion's Parting Words" },
				{ id = 84194, name = "Anthion's Parting Words" },
				{ id = 97413, name = "Anthion's Parting Words" },
				{ id = 97449, name = "Anthion's Parting Words" },
			},
			{ { id = 8960, name = "Bodley's Unfortunate Fate" }, { id = 9032, name = "Bodley's Unfortunate Fate" } },
			{ { id = 8961, name = "Three Kings of Flame" } },
			{ { id = 8962, name = "Components of Importance" }, { id = 8963, name = "Components of Importance" }, { id = 8964, name = "Components of Importance" }, { id = 8965, name = "Components of Importance" } },
			{ { id = 8966, name = "The Left Piece of Lord Valthalak's Amulet" }, { id = 8967, name = "The Left Piece of Lord Valthalak's Amulet" }, { id = 8968, name = "The Left Piece of Lord Valthalak's Amulet" }, { id = 8969, name = "The Left Piece of Lord Valthalak's Amulet" } },
			{ { id = 8970, name = "I See Alcaz Island In Your Future..." } },
			{ { id = 8985, name = "More Components of Importance" }, { id = 8986, name = "More Components of Importance" }, { id = 8987, name = "More Components of Importance" }, { id = 8988, name = "More Components of Importance" } },
			{ { id = 8989, name = "The Right Piece of Lord Valthalak's Amulet" }, { id = 8990, name = "The Right Piece of Lord Valthalak's Amulet" }, { id = 8991, name = "The Right Piece of Lord Valthalak's Amulet" }, { id = 8992, name = "The Right Piece of Lord Valthalak's Amulet" } },
			{ { id = 8994, name = "Final Preparations" } },
			{ { id = 8995, name = "Mea Culpa, Lord Valthalak" } },
			{ { id = 8996, name = "Return to Bodley" } },
		},
		replacements = {
			{ npc = "Mux Manascrambler", zone = "Tanaris", source = "https://www.wowhead.com/forever/item=22115/extra-dimensional-ghost-revealer#comments" },
		},
	},
	[21946] = {
		name = "Ectoplasmic Distiller",
		source = "https://www.wowhead.com/forever/item=21946",
		quests = {
			{ { id = 8924, name = "Hunting for Ectoplasm" } },
		},
	},
	[5251] = {
		name = "Phial of Scrying",
		source = "https://www.wowhead.com/forever/item=5251",
		quests = {
			{ { id = 944, name = "The Master's Glaive" } },
			{ { id = 950, name = "Return to Onu" } },
		},
		replacements = {
			{ npc = "Onu", zone = "Darkshore", source = "https://www.wowhead.com/forever/quest=960" },
		},
	},
	[7667] = {
		name = "Talvash's Phial of Scrying",
		source = "https://www.wowhead.com/forever/item=7667",
		quests = {
			{ { id = 2200, name = "Back to Uldaman" } },
			{ { id = 2201, name = "Find the Gems" } },
		},
		replacements = {
			{ npc = "Talvash del Kissel", zone = "Ironforge", source = "https://www.wowhead.com/forever/quest=3375" },
		},
	},
	[6635] = {
		name = "Earth Sapta",
		source = "https://www.wowhead.com/forever/item=6635",
		quests = {
			{ { id = 1517, name = "Call of Earth", side = "H", class = "SHAMAN" }, { id = 1520, name = "Call of Earth", side = "H", class = "SHAMAN" }, { id = 92467, name = "Call of Earth", side = "H", class = "SHAMAN" }, { id = 94374, name = "Call of Earth", side = "A", class = "SHAMAN" } },
		},
		replacements = {
			{ npc = "Canaga Earthcaller", zone = "Durotar", side = "H", source = "https://www.wowhead.com/forever/quest=1463" },
		},
	},
	[6636] = {
		name = "Fire Sapta",
		source = "https://www.wowhead.com/forever/item=6636",
		quests = {
			{ { id = 1526, name = "Call of Fire", side = "H", class = "SHAMAN" }, { id = 94467, name = "Call of Fire", side = "A", class = "SHAMAN" } },
		},
		replacements = {
			{ npc = "Telf Joolam", zone = "Durotar", side = "H", source = "https://www.wowhead.com/forever/quest=1464" },
		},
	},
	[18746] = {
		name = "Divination Scryer",
		source = "https://www.wowhead.com/forever/item=18746",
		quests = {
			{
				{ id = 7647, name = "Judgment and Redemption", side = "A", class = "PALADIN" },
				{ id = 97185, name = "Justice and Retribution", side = "H", class = "PALADIN" },
				{ id = 7668, name = "The Darkreaver Menace", side = "H", class = "SHAMAN" },
				{ id = 8258, name = "The Darkreaver Menace", side = "H", class = "SHAMAN" },
				{ id = 97169, name = "The Darkreaver Menace", side = "A", class = "SHAMAN" },
			},
		},
		replacements = {
			{ npc = "Lord Grayson Shadowbreaker", zone = "Stormwind City", side = "A", class = "PALADIN", source = "https://www.wowhead.com/forever/quest=7666" },
			{ npc = "Sagorne Creststrider", zone = "Orgrimmar", side = "H", class = "SHAMAN", source = "https://www.wowhead.com/forever/quest=7669" },
		},
	},
	[7297] = {
		name = "Morbent's Bane",
		source = "https://www.wowhead.com/forever/item=7297",
		quests = {
			{ { id = 325, name = "Armed and Ready" } },
			{ { id = 55, name = "Morbent Fel" } },
		},
	},
	[10445] = {
		name = "Drawing Kit",
		source = "https://www.wowhead.com/forever/item=10445",
		quests = {
			{ { id = 3449, name = "Arcane Runes" } },
			{ { id = 3461, name = "Return to Tymor" } },
		},
	},
	[10515] = {
		name = "Torch of Retribution",
		source = "https://www.wowhead.com/forever/item=10515",
		quests = {
			{ { id = 3463, name = "Set Them Ablaze!" } },
		},
	},
	[11522] = {
		name = "Silver Totem of Aquementas",
		source = "https://www.wowhead.com/forever/item=11522",
		quests = {
			{ { id = 3961, name = "Linken's Adventure" } },
			{ { id = 3962, name = "It's Dangerous to Go Alone" } },
		},
	},
	[13752] = {
		name = "Soulbound Keepsake",
		source = "https://www.wowhead.com/forever/item=13752",
		quests = {
			{ { id = 5464, name = "Menethil's Gift" } },
			{ { id = 5465, name = "Soulbound Keepsake" } },
			{ { id = 5466, name = "The Lich, Ras Frostwhisper" } },
		},
	},
	[14547] = {
		name = "Hand of Iruxos",
		source = "https://www.wowhead.com/forever/item=14547",
		quests = {
			{ { id = 5581, name = "Portals of the Legion", side = "H" } },
		},
	},
	[18752] = {
		name = "Exorcism Censer",
		source = "https://www.wowhead.com/forever/item=18752",
		quests = {
			{ { id = 7640, name = "Exorcising Terrordale", side = "A", class = "PALADIN" } },
			{ { id = 7646, name = "The Divination Scryer", side = "A", class = "PALADIN" } },
		},
	},
	[21986] = {
		name = "Banner of Provocation",
		source = "https://www.wowhead.com/forever/item=21986",
		quests = {
			{ { id = 9015, name = "The Challenge" } },
		},
	},
	[267079] = {
		name = "Staff of the Mountain",
		source = "https://www.wowhead.com/forever/item=267079",
		quests = {
			{ { id = 90647, name = "The Staff of the Mountain" } },
			{ { id = 92169, name = "Paying Back the Pact" } },
			{ { id = 92833, name = "Ve'han's Fall" } },
		},
	},
	[274795] = {
		name = "Embroidered Scabbard",
		source = "https://www.wowhead.com/forever/item=274795",
		quests = {
			{ { id = 92102, name = "Praise" }, { id = 93551, name = "Praise" } },
			{ { id = 93567, name = "Ends Meet" } },
		},
	},
}

Q.NEUTRAL = { 1, 1, 1 }
Q.SOFT = { 0.75, 0.82, 0.9 }

do
	local function Player()
		local side = SafeV(Call(rawget(_G, "UnitFactionGroup"), "player"))
		if side == "Alliance" then side = "A" elseif side == "Horde" then side = "H" else side = nil end
		local _, class = Call(rawget(_G, "UnitClass"), "player")
		class = SafeV(class)
		return side, class
	end
	local function Applies(row, side, class)
		if row.side and side and row.side ~= side then return false end
		if row.class and type(class) == "string" and row.class ~= class then return false end
		return true
	end
	local function Replacement(k)
		local side, class = Player()
		for _, r in ipairs(k.replacements or {}) do
			if Applies(r, side, class) then
				return (L["If lost: ask %s (%s) for a replacement"]):format(r.npc, r.zone)
			end
		end
		return nil
	end
	Q.KeyReplacement = function(id)
		local k = Q.KeyQuestItems[tonumber(id) or -1]
		return k and Replacement(k) or nil
	end

	-- gold result while any quest that needs this key item is unfinished; nil once all are done.
	-- Second value: the last completed quest of the item.
	function Q.KeyItem(id)
		id = tonumber(id)
		local k = id and Q.KeyQuestItems[id]
		if not k then return nil end
		local side, class = Player()
		local groups = {}
		for i, g in ipairs(k.quests) do
			local chosen, active, completed, fallback
			for _, q in ipairs(g) do
				if Done(q.id) then completed = true end
			end
			for _, q in ipairs(g) do
				if OnQuest(q.id) then active = q break end
			end
			for _, q in ipairs(g) do
				if Applies(q, side, class) then chosen = chosen or q end
			end
			local q = active or chosen
			if q then
				groups[#groups + 1] = { q = q, active = active ~= nil, done = not active and completed or false }
			end
		end
		if k.sequential then
			local later = false
			for i = #groups, 1, -1 do
				local g = groups[i]
				if g.done then later = true
				elseif later and not g.active then g.done = true end
			end
			-- follow-up quests obtained from the last ghost also mean the player has finished with it
			for _, qid in ipairs(k.finishedBy or {}) do
				if Done(qid) then
					for _, g in ipairs(groups) do if not g.active then g.done = true end end
				end
			end
		end

		local open, names, count, last = {}, {}, 0, nil
		for _, g in ipairs(groups) do
			if g.done then last = g.q
			else
				open[#open + 1] = g
				if not names[g.q.name] then names[g.q.name] = true count = count + 1 end
			end
		end
		if #open == 0 then return nil, last end

		local pick = open[1]
		for _, g in ipairs(open) do if g.active then pick = g break end end
		local title = RealTitle(StillIndex(), pick.q.id) or pick.q.name
		local text
		if count == 1 then text = (L["Keep: needed for %s"]):format(title)
		else text = L["Keep: needed for later quests"] end
		return Result("still", text, Q.GOLD, {
			questID = pick.q.id, reason = "keyquest",
			second = Replacement(k),
		}), last
	end

	function Q.HasUse(id, tooltipUse)
		if not tooltipUse and Q.tooltipContext and Q.tooltipContext.id == tonumber(id) then tooltipUse = Q.tooltipContext.use end
		return ItemUse(id, tooltipUse)
	end
end

local function DoneResult(id, qid)
	return Q.StillNeeded(id, qid) or Result("done", (L["Quest done: %s"]):format(Q.QuestName(qid)), GREY, { questID = qid })
end

-- the verdict for an item id: { key, text, r, g, b, quests } or nil (no line).
-- isQuestItem: the bag slot says it is a quest item (nil when unknown)
local function BaseVerdict(id, isQuestItem)
	id = tonumber(id)
	if not id then return nil end
	local e = Q.Entry(id)
	if not e then
		if isQuestItem or Q.IsQuestClass(id) then
			return Result("none", L["No quest found"], GREY)
		end
		if Q.IsKeyClass(id) then return Result("keep", L["Keep: key"], GREEN) end
		return nil
	end
	local kind = e.kind
	local qs = Q.Quests(e)
	-- a quest in your log: the green quest line, as for any other quest item
	for _, q in ipairs(qs) do
		if OnQuest(q.id) then
			return Result("need", (L["Quest: %s"]):format(Q.QuestName(q.id)), GREEN, { questID = q.id })
		end
	end
	if kind == "d" then return Result("deprecated", L["Deprecated item"], GREY) end
	if kind == "r" then
		for _, q in ipairs(qs) do
			if Repeatable(q.id) then
				return Result("turnin", (L["Turn in: %s (repeatable)"]):format(Q.QuestName(q.id)), BLUE, { questID = q.id })
			end
		end
		return Result("turnin", (L["Turn in: %s"]):format(e.label or L["faction quest"]), BLUE)
	end
	if kind == "e" then return Result("event", (L["Event item: %s"]):format(e.label or L["holiday"]), BLUE) end
	if kind == "b" then
		local q = qs[1]
		local book = Q.BookQuest(id)
		local qid = (q and q.id) or book
		if qid and Done(qid) then return DoneResult(id, qid) end
		return Result("keep", L["Keep: library book"], GREEN, { questID = qid })
	end
	if kind == "k" then
		if e.label == "Attunement" then return Result("keep", L["Keep: attunement"], GREEN) end
		if e.label == "Key" then return Result("keep", L["Keep: key"], GREEN) end
		return Result("keep", L["Keep: dungeon or raid key"], GREEN)
	end
	if #qs > 0 then
		for _, q in ipairs(qs) do
			if Repeatable(q.id) then
				return Result("turnin", (L["Turn in: %s (repeatable)"]):format(Q.QuestName(q.id)), BLUE, { questID = q.id })
			end
		end
		local open
		for _, q in ipairs(qs) do
			if not Done(q.id) then open = open or q end
		end
		if not open then
			local first = qs[1]
			return DoneResult(id, first.id)
		end
		-- only a quest the item begins, not done: the game already says it begins a quest
		local needs, anyDone = false, false
		for _, q in ipairs(qs) do
			if not Done(q.id) and q.role ~= "s" then needs = true end
			if Done(q.id) then anyDone = true end
		end
		if not needs then
			-- (1.2.146) another quest of this item is done, and the item still starts a quest
			if anyDone then
				local still = Q.StillNeeded(id)
				if still then return still end
			end
			return nil
		end
		local name = Q.QuestName(open.id)
		if kind == "c" then return Result("keep", (L["Keep: class quest, %s (not done)"]):format(name), GREEN, { questID = open.id }) end
		if kind == "p" then return Result("keep", (L["Keep: profession quest, %s (not done)"]):format(name), GREEN, { questID = open.id }) end
		return Result("keep", (L["Keep: %s (not done)"]):format(name), GREEN, { questID = open.id })
	end
	if kind == "l" then return Result("lore", L["Readable, no quest found"], GREY) end
	if kind == "u" then return Result("unclear", L["Quest unclear (name shared)"], GREY) end
	return Result("none", L["No quest found"], GREY)
end

-- (1.2.147) Final adjustment shared by the bundled verdict and the tooltip's early paths.
function Q.AdjustUseResult(id, v, isQuestItem)
	id = tonumber(id)
	if not id then return v end
	local k = Q.KeyQuestItems[id]
	local hasUse, desc = Q.HasUse(id)
	if k then
		local keep, last = Q.KeyItem(id)
		if keep then return keep end
		if last and (not v or v.key == "none" or v.key == "lore" or v.key == "unclear") then
			local still = Q.StillNeeded(id, last.id)
			if still then return still end
			local title = RealTitle(StillIndex(), last.id) or last.name
			return Result("done", (L["Quest done: %s"]):format(title), GREY, { questID = last.id })
		end
		return v
	end
	if not v then return v end
	local quest = isQuestItem or Q.IsQuestClass(id)
	local e = Q.Entry(id)
	if e and (e.kind == "n" or e.kind == "c" or e.kind == "p") then quest = true end
	if v.key == "none" or v.key == "lore" or v.key == "unclear" then
		-- an item missing from the table may still be named in a quest's requirements or start a quest
		if hasUse or quest then
			local still = Q.StillNeeded(id)
			if still and (still.reason == "quest" or still.reason == "start" or still.reason == "combine") and (hasUse or not e) then
				if still.reason == "combine" and hasUse then return still end
				if still.questID then
					local title = RealTitle(StillIndex(), still.questID)
					if title then
						return Result("still", (L["Keep: needed for %s"]):format(title), Q.GOLD, { questID = still.questID, reason = still.reason })
					end
				end
			end
		end
		if hasUse then
			return Result("usable", L["Usable item: no linked quest recorded"], Q.NEUTRAL, { reason = "use" })
		end
	elseif v.key == "done" and hasUse then
		return Q.StillNeeded(id, v.questID) or v
	end
	return v
end

function Q.Verdict(id, isQuestItem)
	id = tonumber(id)
	if not id then return nil end
	local keep = Q.KeyItem(id)
	if keep then return keep end
	return Q.AdjustUseResult(id, BaseVerdict(id, isQuestItem), isQuestItem)
end

function Q.Line(id, isQuestItem)
	local v = Q.Verdict(id, isQuestItem)
	if not v then return nil end
	return v.text, v.r, v.g, v.b
end

-- the library book's quest, from Finds.lua's data
local bookQuest
function Q.BookQuest(itemID)
	if not bookQuest then
		bookQuest = {}
		local f = ns.FindsData
		for _, b in ipairs(f and f.books or {}) do
			if b.item and b.quest then bookQuest[b.item] = b.quest end
		end
	end
	return bookQuest[itemID]
end

--------------------------------------------------------------------------------
-- The list: quest items (and faction/event/key tokens) in this character's bags, bank and keyring
--------------------------------------------------------------------------------
Q.RANK = { need = 1, still = 2, keep = 2, usable = 3, turnin = 3, event = 3, done = 4, deprecated = 5, lore = 6, unclear = 7, none = 8 }

local function ItemName(id)
	local I = rawget(_G, "C_Item")
	local name = Call(I and I.GetItemInfo or rawget(_G, "GetItemInfo"), id)
	if type(name) == "string" and name ~= "" then return name end
	return (L["item %d"]):format(id)
end

-- the keyring is container -1 (Enum.BagIndex.Keyring); it is read live, like the bags
function Q.KeyringBag()
	local E = rawget(_G, "Enum")
	return (E and E.BagIndex and E.BagIndex.Keyring) or -1
end

-- src = { bags = { [id] = n }, bank = { [id] = n }, keyring = { [id] = n }, bankSeen = time }; default: Investments' saved
-- snapshots (bags are re-read first) and the keyring read live. Returns rows { id, name, bags, bank, keyring, verdict }
-- sorted by verdict, then name
function Q.List(src)
	if not src then
		local inv = ns:GetModule("invest")
		local I = inv and inv.I
		if I and I.CountBags then Call(I.CountBags) end
		local c = I and I.char
		local ring = I and I.ReadBags and Call(I.ReadBags, { Q.KeyringBag() })
		src = { bags = c and c.bags or {}, bank = c and c.bank or {}, keyring = type(ring) == "table" and ring or {}, bankSeen = c and c.bankSeen }
	end
	local ids = {}
	for id in pairs(src.bags or {}) do ids[id] = true end
	for id in pairs(src.bank or {}) do ids[id] = true end
	for id in pairs(src.keyring or {}) do ids[id] = true end
	local rows = {}
	for id in pairs(ids) do
		local v = Q.Verdict(id)
		if v then
			rows[#rows + 1] = { id = id, name = ItemName(id), bags = (src.bags or {})[id] or 0, bank = (src.bank or {})[id] or 0, keyring = (src.keyring or {})[id] or 0, verdict = v }
		end
	end
	table.sort(rows, function(a, b)
		local ra, rb = Q.RANK[a.verdict.key] or 9, Q.RANK[b.verdict.key] or 9
		if ra ~= rb then return ra < rb end
		if a.name ~= b.name then return a.name < b.name end
		return a.id < b.id
	end)
	return rows, src
end

function Q.BankNote(src)
	local seen = src and tonumber(src.bankSeen)
	if not seen or seen <= 0 then return L["Bank: not visited yet, so no bank items are listed."] end
	local d = rawget(_G, "date") or (os and os.date)
	local when = type(d) == "function" and d("%b %d, %H:%M", seen) or tostring(seen)
	return (L["Bank items are as of your last bank visit (%s)."]):format(when)
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------
Q.PAGE = 14
Q.ROW_H = 22
local win

local function InvestViews()
	local inv = ns:GetModule("invest")
	return inv and inv.I and inv.I.Views
end

local function Text(parent, size, col)
	local V = InvestViews()
	if V and V.Text then
		local fs = V.Text(parent, size, col)
		return fs
	end
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	if col then fs:SetTextColor(col[1], col[2], col[3]) end
	return fs
end

local function Button(parent, label, w, h, fn)
	local V = InvestViews()
	if V and V.Button then return V.Button(parent, label, w, h, fn) end
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(w, h)
	b:SetText(label)
	b:SetScript("OnClick", fn)
	return b
end

-- "bags 2, bank 1, keyring 1": only the places the item is in
function Q.CountText(row)
	local parts = {}
	if (row.bags or 0) > 0 then parts[#parts + 1] = (L["bags %d"]):format(row.bags) end
	if (row.bank or 0) > 0 then parts[#parts + 1] = (L["bank %d"]):format(row.bank) end
	if (row.keyring or 0) > 0 then parts[#parts + 1] = (L["keyring %d"]):format(row.keyring) end
	if #parts == 0 then return (L["bags %d"]):format(0) end
	return table.concat(parts, ", ")
end

function Q.Refresh()
	if not win then return end
	local rows, src = Q.List()
	win.rows = rows
	local pages = math.max(1, math.ceil(#rows / Q.PAGE))
	if win.page > pages then win.page = pages end
	for i = 1, Q.PAGE do
		local r, row = win.lines[i], rows[(win.page - 1) * Q.PAGE + i]
		if row then
			r.id = row.id
			r.name:SetText(row.name)
			r.count:SetText(Q.CountText(row))
			r.verdict:SetText(row.verdict.text)
			r.verdict:SetTextColor(row.verdict.r, row.verdict.g, row.verdict.b)
			r:Show()
		else
			r.id = nil
			r:Hide()
		end
	end
	win.empty:SetText(#rows == 0 and L["No quest items found in your bags, bank or keyring."] or "")
	win.pager:SetText((L["Page %d of %d - %d items"]):format(win.page, pages, #rows))
	win.note:SetText(Q.BankNote(src))
end

function Q.Window()
	if win then return win end
	local f = CreateFrame("Frame", "ValhallaQuestItems", UIParent)
	f:SetSize(560, 70 + Q.PAGE * Q.ROW_H + 40)
	f:SetFrameStrata("DIALOG")
	if f.SetClampedToScreen then f:SetClampedToScreen(true) end
	f:SetMovable(true)
	f:EnableMouse(true)
	if f.RegisterForDrag then f:RegisterForDrag("LeftButton") end
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", 12, -10)
	f.title:SetText(L["Quest items in your bags, bank and keyring"])
	if ns.Style and ns.Style.Title then ns.Style.Title(f.title, 13) end
	f.close = Button(f, "x", 20, 20, function() f:Hide() end)
	f.close:SetPoint("TOPRIGHT", -8, -6)
	f.note = Text(f, 11, GREY)
	f.note:SetPoint("TOPLEFT", 12, -30)
	f.note:SetWidth(536)
	f.note:SetJustifyH("LEFT")
	f.lines = {}
	for i = 1, Q.PAGE do
		local r = CreateFrame("Button", nil, f)
		r:SetSize(536, Q.ROW_H - 2)
		r:SetPoint("TOPLEFT", 12, -50 - (i - 1) * Q.ROW_H)
		r.name = Text(r, 12)
		r.name:SetPoint("LEFT", 0, 0)
		r.name:SetWidth(170)
		r.name:SetJustifyH("LEFT")
		if r.name.SetWordWrap then r.name:SetWordWrap(false) end
		r.count = Text(r, 11, GREY)
		r.count:SetPoint("LEFT", 174, 0)
		r.count:SetWidth(120)
		r.count:SetJustifyH("LEFT")
		r.verdict = Text(r, 12)
		r.verdict:SetPoint("LEFT", 298, 0)
		r.verdict:SetWidth(238)
		r.verdict:SetJustifyH("LEFT")
		if r.verdict.SetWordWrap then r.verdict:SetWordWrap(false) end
		r:SetScript("OnEnter", function(self)
			if self.id and GameTooltip then
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetItemByID(self.id)
				GameTooltip:Show()
			end
		end)
		r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		r:Hide()
		f.lines[i] = r
	end
	f.empty = Text(f, 12, GREY)
	f.empty:SetPoint("TOPLEFT", 12, -60)
	f.pager = Text(f, 11, GREY)
	f.pager:SetPoint("BOTTOMLEFT", 12, 14)
	f.prev = Button(f, "<", 24, 20, function() if f.page > 1 then f.page = f.page - 1 Q.Refresh() end end)
	f.prev:SetPoint("BOTTOMRIGHT", -82, 10)
	f.next = Button(f, ">", 24, 20, function() f.page = f.page + 1 Q.Refresh() end)
	f.next:SetPoint("BOTTOMRIGHT", -52, 10)
	f.reload = Button(f, L["Refresh"], 40, 20, function() Q.Refresh() end)
	f.reload:SetPoint("BOTTOMRIGHT", -8, 10)
	f.page = 1
	if ns.Style and ns.Style.Popup then ns.Style.Popup(f) end
	f:Hide()
	win = f
	return f
end

function Q.Toggle()
	local f = Q.Window()
	if f:IsShown() then f:Hide() return end
	f.page = 1
	Q.Refresh()
	f:Show()
end

function Q.ResetCache()
	parsed = {}
	Q.ResetStillIndex()
	bookQuest = nil
end
