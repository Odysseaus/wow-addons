--------------------------------------------------------------------------------
-- (1.2.63) On a bag (or item) tooltip: whether this item is for a quest you currently have,
-- and which one. Leftover quest items (abandoned, or finished) are marked as such.
-- Normal items, and items that only start a quest you have not taken, get no line
-- (the game already says a starter starts a quest).
-- (1.2.64) A carried/provided item (the detector for Gahz'ridian, not the counted ornaments)
-- matches when the quest's title is a phrase in the item's name, or the names are the same;
-- those lines have no (n/n) count.
-- (1.2.65) The Valhalla line is added in a late TooltipDataProcessor post-call (T.Flush),
-- after LoreForever and the AH price, in the same fill as the game's Show() — never
-- After(0) or Show() from here (that flickered: bag tooltips rebuild every 0.2 s).
-- LateHook() is called from Investments' tooltip hook, with a PLAYER_ENTERING_WORLD fallback.
-- A small cited Wowhead Forever table covers Advisor Emerson's Instructions (285356 ->
-- 93963 Exploring the Alliance), Wastewander Water Pouch (8483 -> 1707, then 1878),
-- the Mallet of Zul'Farrak and Sacred Mallet (9240/9241 -> 2770 Gahz'rilla), and the
-- Standard Issue Flare Gun (10444 -> 3449 Arcane Runes).
-- Taint-safe: only AddLine; every game read is pcall'd.
-- Setting: "Quest on item tooltips" (questItemTooltip, on by default).
-- (1.2.66) /valhalla questtip: a read-only report (hooks, the setting, recent hovers,
-- Dave's Sack, other tooltip addons), saved in ValhallaDB.objectives.questTip after a /reload.
-- Recording hovers never changes the line that is added.
-- (1.2.67) isQuestItem with no known questID, and no log or cited match, gets no Valhalla
-- line (reason "suppressed: unsure"). "No active quest" was often wrong for provided
-- use items. "Quest finished" still shows when the item's quest is known and complete.
-- (1.2.68) Cited rows for the Mallet of Zul'Farrak, the Sacred Mallet, and the Standard
-- Issue Flare Gun (same in-log / finished / otherwise-nothing behavior as Emerson).
-- Cited matches run before the 1.2.67 leftover suppression, including when isQuestItem is false.
--------------------------------------------------------------------------------
local _, ns = ...
local L = ns.L
local mod = ns:GetModule("objectives")

local T = {}
mod.ItemTooltip = T

local GREEN_R, GREEN_G, GREEN_B = 0.1, 1, 0.1
local GREY_R, GREY_G, GREY_B = 0.5, 0.5, 0.5
local TURN_R, TURN_G, TURN_B = 0.4, 0.8, 1   -- turn-in when the repeatable is not in the log (distinct from quest green / AH gold)

local cache = { byItem = {}, byName = {}, quests = {}, built = false }
local dirty = true
local pending = {}
local hovers = {}
local tracing
T.HOVER_MAX = 10

local function Stamp()
	local d = rawget(_G, "date") or (os and os.date)
	local t = rawget(_G, "GetTime") or (os and os.clock)
	return (type(d) == "function" and d("%Y-%m-%d %H:%M:%S") or nil), (type(t) == "function" and t() or nil)
end

local function Note(key, detail)
	if not tracing then return end
	tracing.tried = tracing.tried or {}
	local s = detail and (key .. ": " .. tostring(detail)) or key
	tracing.tried[#tracing.tried + 1] = s
	tracing.reason = key
end

local function CacheSize()
	local nItem = 0
	if type(cache.byItem) == "table" then
		for _ in pairs(cache.byItem) do nItem = nItem + 1 end
	end
	return { quests = type(cache.quests) == "table" and #cache.quests or 0,
		byName = type(cache.byName) == "table" and #cache.byName or 0,
		byItem = nItem, built = cache.built and true or false }
end

local function TipName(tip)
	if type(tip) ~= "table" or not tip.GetName then return type(tip) == "table" and "unnamed" or tostring(tip) end
	local ok, name = pcall(tip.GetName, tip)
	return (ok and type(name) == "string" and name ~= "" and name) or "unnamed"
end

local function Remember(rec)
	if type(rec) ~= "table" then return end
	hovers[#hovers + 1] = rec
	while #hovers > T.HOVER_MAX do table.remove(hovers, 1) end
end

-- Wowhead Forever, cited (no guessed rows; not Wastewander Justice 1690/1691;
-- not The Altar of Zul 2989):
--   item 285356 Advisor Emerson's Instructions -> quest 93963 Exploring the Alliance
--     https://www.wowhead.com/forever/item=285356/advisor-emersons-instructions
--     https://www.wowhead.com/forever/quest=93963/exploring-the-alliance
--   item 8483 Wastewander Water Pouch -> 1707 Water Pouch Bounty, then repeatable 1878
--     https://www.wowhead.com/forever/item=8483/wastewander-water-pouch
--     https://www.wowhead.com/forever/quest=1707/water-pouch-bounty
--     https://www.wowhead.com/forever/quest=1878/water-pouch-bounty
--   item 9240 Mallet of Zul'Farrak and 9241 Sacred Mallet -> quest 2770 Gahz'rilla
--     https://www.wowhead.com/forever/item=9240/mallet-of-zulfarrak
--     https://www.wowhead.com/forever/item=9241/sacred-mallet
--     https://www.wowhead.com/forever/quest=2770/gahzrilla
--   item 10444 Standard Issue Flare Gun -> quest 3449 Arcane Runes
--     https://www.wowhead.com/forever/item=10444/standard-issue-flare-gun
--     https://www.wowhead.com/forever/quest=3449/arcane-runes
local CITED = {
	[285356] = {
		{ questID = 93963, name = "Exploring the Alliance" },
	},
	[8483] = {
		{ questID = 1707, name = "Water Pouch Bounty" },
		{ questID = 1878, name = "Water Pouch Bounty", repeatable = true },
	},
	[9240] = {
		{ questID = 2770, name = "Gahz'rilla" },
	},
	[9241] = {
		{ questID = 2770, name = "Gahz'rilla" },
	},
	[10444] = {
		{ questID = 3449, name = "Arcane Runes" },
	},
}

local function Call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if ok then return a, b, c, d, e end
end

function T.On()
	return not mod.db or mod.db.questItemTooltip ~= false
end

local function ItemName(id)
	if not id then return nil end
	local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	local name = Call(GetItemInfo, id)
	return type(name) == "string" and name ~= "" and name or nil
end

local function Escape(s)
	return (s:gsub("(%W)", "%%%1"))
end

-- the item's full name as a phrase in the objective text (edges at start/end or a non-letter)
local function NameIn(text, name)
	if type(text) ~= "string" or type(name) ~= "string" or name == "" then return false end
	local a, b = text:lower(), name:lower()
	if a == b then return true end
	local pat = Escape(b)
	local i, j = a:find(pat)
	if not i then return false end
	local before = i == 1 or not a:sub(i - 1, i - 1):find("%a")
	local after = j == #a or not a:sub(j + 1, j + 1):find("%a")
	return before and after
end

-- short titles ("Silk", "The") must not match as a phrase inside a longer item name
local function TitleOK(name)
	if type(name) ~= "string" or name == "" then return false end
	local letters, words = 0, 0
	for w in name:gmatch("%S+") do
		words = words + 1
		for _ in w:gmatch("%a") do letters = letters + 1 end
	end
	return letters >= 8 or words >= 2
end

local function IsItemObjective(o)
	if type(o) ~= "table" then return false end
	local t = o.type
	if type(t) == "string" and t:lower() == "item" then return true end
	local ot = o.objectiveType
	if ot == "item" or ot == 1 then return true end   -- (1 is item on some clients)
	return false
end

local function Title(id, fallback)
	local Q = rawget(_G, "C_QuestLog")
	local name = Q and Call(Q.GetTitleForQuestID, id)
	if type(name) == "string" and name ~= "" then return name end
	if type(fallback) == "string" and fallback ~= "" then return fallback end
	return nil
end

local function OnQuest(id)
	local Q = rawget(_G, "C_QuestLog")
	return Q and Call(Q.IsOnQuest, id) and true or false
end

local function Finished(id)
	local Q = rawget(_G, "C_QuestLog")
	return Q and Call(Q.IsQuestFlaggedCompleted, id) and true or false
end

function T.Rebuild()
	dirty = false
	cache = { byItem = {}, byName = {}, quests = {}, built = true }
	local Q = rawget(_G, "C_QuestLog")
	if not Q then return cache end
	local n = Call(Q.GetNumQuestLogEntries) or 0
	local special = rawget(_G, "GetQuestLogSpecialItemInfo")
	for i = 1, n do
		local info = Call(Q.GetInfo, i)
		local id = info and not info.isHeader and info.questID
		if not id then id = Call(Q.GetQuestIDForLogIndex, i) end
		local header = info and info.isHeader
		if id and not header then
			local name = (info and info.title) or Title(id)
			cache.quests[#cache.quests + 1] = { questID = id, name = name }
			local link = Call(special, i)
			local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
			if itemID then
				cache.byItem[itemID] = { kind = "active", questID = id, name = name }
			end
			local objs = Call(Q.GetQuestObjectives, id)
			if type(objs) == "table" then
				for _, o in ipairs(objs) do
					if type(o) == "table" and (IsItemObjective(o) or (o.numRequired and o.numRequired > 0)) then
						local text = o.text
						local entry = { kind = "active", questID = id, name = name,
							fulfilled = tonumber(o.numFulfilled), required = tonumber(o.numRequired), text = text }
						if text or IsItemObjective(o) then
							cache.byName[#cache.byName + 1] = entry
						end
					end
				end
			end
		end
	end
	return cache
end

local function Ensure()
	if dirty or not cache.built then T.Rebuild() end
end

local function Progress(e)
	local f, r = e and e.fulfilled, e and e.required
	if f and r and r > 0 then return (" (%d/%d)"):format(f, r) end
	return ""
end

local function ActiveLine(e)
	local name = e and e.name
	if type(name) ~= "string" or name == "" then name = Title(e and e.questID) end
	if type(name) ~= "string" or name == "" then return nil end
	return (L["Quest: %s"]):format(name) .. Progress(e), GREEN_R, GREEN_G, GREEN_B
end

local function TurnInLine(name, repeatable)
	if type(name) ~= "string" or name == "" then return nil end
	if repeatable then
		return (L["Turn in: %s (repeatable)"]):format(name), TURN_R, TURN_G, TURN_B
	end
	return (L["Turn in: %s"]):format(name), TURN_R, TURN_G, TURN_B
end

-- prefer an exact special-item id, else an objective whose text contains the item's name;
-- else the item's name is a log quest's title, or a log quest's title is a phrase in the item name
-- (carry/provided items: no (n/n) count — that count belongs to the objective item, not this one)
local function FromLog(id, itemName)
	Ensure()
	local hit = id and cache.byItem[id]
	if hit then
		local iname = itemName or ItemName(id)
		if iname then
			for _, e in ipairs(cache.byName) do
				if e.questID == hit.questID and NameIn(e.text, iname) then
					hit = { kind = "active", questID = hit.questID, name = hit.name,
						fulfilled = e.fulfilled, required = e.required }
					break
				end
			end
		end
		return hit
	end
	local iname = itemName or ItemName(id)
	if not iname then return nil end
	for _, e in ipairs(cache.byName) do
		if NameIn(e.text, iname) then return e end
	end
	local lower = iname:lower()
	for _, q in ipairs(cache.quests) do
		if type(q.name) == "string" and q.name:lower() == lower then
			return { kind = "active", questID = q.questID, name = q.name }
		end
	end
	local best
	for _, q in ipairs(cache.quests) do
		if TitleOK(q.name) and NameIn(iname, q.name) then
			if not best or #q.name > #best.name then best = q end
		end
	end
	if best then return { kind = "active", questID = best.questID, name = best.name } end
	return nil
end

-- cited Wowhead Forever rows only
local function FromCited(id)
	local rows = id and CITED[id]
	if not rows then return end
	local first, repeatable
	for _, row in ipairs(rows) do
		if OnQuest(row.questID) then
			return ActiveLine({ questID = row.questID, name = row.name or Title(row.questID) })
		end
		if row.repeatable then
			repeatable = row
		elseif not first then
			first = row
		end
	end
	if repeatable then
		if first and not Finished(first.questID) then
			return TurnInLine(first.name or Title(first.questID), false)
		end
		return TurnInLine((repeatable.name or (first and first.name)) or Title(repeatable.questID), true)
	end
	if first and Finished(first.questID) then
		local QI = mod.QuestItems
		local still = QI and QI.StillNeeded and QI.StillNeeded(id, first.questID)
		if still then return still.text, still.r, still.g, still.b end
		return (L["Quest done: %s"]):format(first.name or Title(first.questID) or "?"), GREY_R, GREY_G, GREY_B
	end
	return
end

local function QuestInfo(bag, slot)
	if bag == nil or slot == nil then return end
	local C = rawget(_G, "C_Container")
	if C and type(C.GetContainerItemQuestInfo) == "function" then
		local info = Call(C.GetContainerItemQuestInfo, bag, slot)
		if type(info) == "table" then
			return info.isQuestItem and true or false, info.questID, info.isActive and true or false
		end
	end
	local g = rawget(_G, "GetContainerItemQuestInfo")
	if type(g) == "function" then
		local ok, a, b, c = pcall(g, bag, slot)
		if ok then
			if type(a) == "table" then
				return a.isQuestItem and true or false, a.questID, a.isActive and true or false
			end
			return a and true or false, b, c and true or false
		end
	end
end

function T.BagSlot(tip, data)
	if type(data) == "table" then
		if data.bagIndex ~= nil and data.slotIndex ~= nil then return data.bagIndex, data.slotIndex, "data.bagIndex" end
		local args = data.getterArgs
		local getter = data.getterName
		if type(args) == "table" and (getter == "GetBagItem" or getter == "GetBagItemChild") then
			return args[1], args[2], "getter " .. tostring(getter)
		end
	end
	if not tip or not tip.GetOwner then return end
	local owner = Call(tip.GetOwner, tip)
	if type(owner) ~= "table" then return nil, nil, "owner_not_table" end
	local bag = (owner.GetBagID and Call(owner.GetBagID, owner)) or owner.bagID or owner.bagIndex
	local slot = (owner.GetID and Call(owner.GetID, owner)) or owner.slot or owner.slotIndex
	if bag == nil and slot == nil then return nil, nil, "owner_no_ids" end
	local src = (owner.GetBagID and "owner.GetBagID") or (owner.bagID and "owner.bagID") or "owner"
	return bag, slot, src
end

local function BaseLine(id, bag, slot, itemName)
	if not T.On() then Note("setting_off") return end
	id = tonumber(id)
	if tracing then
		tracing.cache = CacheSize()
		if bag == nil and slot == nil then tracing.questInfo = "no bag/slot" end
	end
	local logHit = FromLog(id, itemName)
	if logHit then
		local text, r, g, b = ActiveLine(logHit)
		if text then Note("from_log", (logHit.kind or "active") .. (logHit.name and (" " .. logHit.name) or ""))
		else Note("from_log_no_title") end
		return text, r, g, b
	end
	Note("from_log_miss")

	local isQuestItem, questID, isActive = QuestInfo(bag, slot)
	if tracing then
		if bag == nil and slot == nil then
			tracing.questInfo = "no bag/slot"
		else
			tracing.questInfo = { isQuestItem = isQuestItem, questID = questID, isActive = isActive }
		end
	end
	if (isActive or OnQuest(questID)) and questID then
		local text, r, g, b = ActiveLine({ questID = questID, name = Title(questID) })
		if text then Note("bag_quest_active", tostring(questID)) else Note("bag_quest_active_no_title", tostring(questID)) end
		return text, r, g, b
	end
	if questID and Finished(questID) then
		Note("quest_finished", tostring(questID))
		local QI = mod.QuestItems
		local still = QI and QI.StillNeeded and QI.StillNeeded(id, questID)
		if still then
			Note("still_needed", still.text)
			return still.text, still.r, still.g, still.b
		end
		local qname = Title(questID)
		return qname and (L["Quest done: %s"]):format(qname) or L["Quest done"], GREY_R, GREY_G, GREY_B
	end
	-- a starter (questID, not in the log, not finished): no line — the game already says so
	if questID then
		Note("starter_no_line", tostring(questID))
		return
	end

	local ctext, cr, cg, cb = FromCited(id)
	if ctext then
		Note("cited", ctext)
		return ctext, cr, cg, cb
	end
	if id and CITED[id] then Note("cited_no_line") end

	-- (1.2.85) the bundled table (Data/Forever/QuestItems.lua) checked against the quest log and the completed-quest
	-- flags: Keep / turn-in / Quest done / No quest found. isQuestItem with no table row: "No quest found"
	local QI = mod.QuestItems
	if QI then
		local v = QI.Verdict(id, isQuestItem)
		if v then
			Note("table_" .. tostring(v.key), v.text)
			return v.text, v.r, v.g, v.b
		end
	end
	-- without the table (not loaded): isQuestItem with no questID is still held back
	if isQuestItem then
		Note("suppressed: unsure")
		return
	end
	Note((bag == nil and slot == nil) and "no_match_no_bag" or "no_match")
	return
end

-- (1.2.147) Key quest items take priority over the quest log's early returns.
-- Returns the line and its color, then an optional second line (replacement NPC) and its color.
function T.Line(id, bag, slot, itemName)
	local QI = mod.QuestItems
	local nid = tonumber(id)
	if nid and QI and QI.KeyItem and T.On() and QI.KeyQuestItems[nid] then
		local keep = QI.KeyItem(nid)
		if keep then
			Note("key_quest_item", keep.text)
			if keep.second then
				local c = QI.SOFT
				return keep.text, keep.r, keep.g, keep.b, keep.second, c[1], c[2], c[3]
			end
			return keep.text, keep.r, keep.g, keep.b
		end
		local text, r, g, b = BaseLine(id, bag, slot, itemName)
		if not text or text == L["No quest found"] or text == L["Readable, no quest found"] or text == L["Quest unclear (name shared)"] then
			local v = QI.AdjustUseResult(nid, nil)
			if v then return v.text, v.r, v.g, v.b end
		end
		return text, r, g, b
	end

	local text, r, g, b = BaseLine(id, bag, slot, itemName)
	if nid and QI and QI.AdjustUseResult then
		local grey = r == GREY_R and g == GREY_G and b == GREY_B
		if grey then
			local isQuestItem = QuestInfo(bag, slot)
			local key
			if text == L["No quest found"] or text == L["Readable, no quest found"] or text == L["Quest unclear (name shared)"] then
				key = "none"
			else
				key = "done"
			end
			local v = QI.AdjustUseResult(nid, { key = key, text = text, r = r, g = g, b = b }, isQuestItem)
			if v then return v.text, v.r, v.g, v.b end
		elseif not text then
			-- the bundled table may already have decided; catch a quest item flagged only by its bag slot
			local isQuestItem = bag ~= nil and select(1, QuestInfo(bag, slot)) or false
			if isQuestItem and QI.HasUse(nid) then
				local _, questID = QuestInfo(bag, slot)
				if not questID and not QI.Entry(nid) then
					local v = QI.AdjustUseResult(nid, { key = "none", text = L["No quest found"], r = GREY_R, g = GREY_G, b = GREY_B }, true)
					if v then return v.text, v.r, v.g, v.b end
				end
			end
		end
	end
	return text, r, g, b
end


-- snapshot the log cache and record why each matcher hit or missed (report only; no effect on the line)
local function Explain(rec, id, itemName, bag, slot)
	if type(rec) ~= "table" then return end
	Ensure()
	local specialByQuest = {}
	for itemID, e in pairs(cache.byItem) do
		if type(e) == "table" and e.questID then
			local list = specialByQuest[e.questID]
			if not list then list = {} specialByQuest[e.questID] = list end
			list[#list + 1] = itemID
		end
	end
	local objsByQuest = {}
	for _, e in ipairs(cache.byName) do
		if type(e) == "table" and e.questID then
			local list = objsByQuest[e.questID]
			if not list then list = {} objsByQuest[e.questID] = list end
			list[#list + 1] = { text = e.text, fulfilled = e.fulfilled, required = e.required }
		end
	end
	local quests = {}
	for _, q in ipairs(cache.quests) do
		quests[#quests + 1] = {
			questID = q.questID,
			title = q.name,
			specialItems = specialByQuest[q.questID],
			objectives = objsByQuest[q.questID],
		}
	end
	rec.cacheQuests = quests
	if rec.itemID == nil then rec.itemID = id end
	if rec.name == nil then rec.name = itemName end
	local matchers = {}
	rec.matchers = matchers
	local function add(name, hit, why)
		matchers[#matchers + 1] = { name = name, hit = not not hit, why = why }
	end
	local iname = itemName or (id and ItemName(id))
	if id and cache.byItem[id] then
		local e = cache.byItem[id]
		add("special_item", true, ("item %s is the special-use item for q%d %s"):format(tostring(id), e.questID, tostring(e.name)))
	else
		add("special_item", false, ("item %s is not the special-use item of any quest in the log"):format(tostring(id)))
	end
	if type(iname) ~= "string" or iname == "" then
		add("objective_text", false, "item name unknown, cannot compare to objective text")
		add("exact_title", false, "item name unknown, cannot compare to quest titles")
		add("title_in_item_name", false, "item name unknown, cannot search for a quest title in it")
	else
		if #cache.byName == 0 then
			add("objective_text", false, "no item-like objectives in the log cache")
		else
			for _, e in ipairs(cache.byName) do
				if NameIn(e.text, iname) then
					add("objective_text", true, ("q%d %s objective %q contains item name %q"):format(e.questID, tostring(e.name), tostring(e.text), iname))
				else
					add("objective_text", false, ("q%d %s objective %q does not contain item name %q"):format(e.questID, tostring(e.name), tostring(e.text), iname))
				end
			end
		end
		if #cache.quests == 0 then
			add("exact_title", false, "quest log cache is empty")
			add("title_in_item_name", false, "quest log cache is empty")
		else
			for _, q in ipairs(cache.quests) do
				if type(q.name) == "string" and q.name:lower() == iname:lower() then
					add("exact_title", true, ("item name %q equals quest title (q%d)"):format(iname, q.questID))
				else
					add("exact_title", false, ("item name %q is not the same as quest title %q (q%d)"):format(iname, tostring(q.name), q.questID))
				end
			end
			for _, q in ipairs(cache.quests) do
				if type(q.name) ~= "string" or q.name == "" then
					add("title_in_item_name", false, ("q%d has no title"):format(q.questID))
				elseif not TitleOK(q.name) then
					add("title_in_item_name", false, ("q%d title %q is too short to use as a phrase in the item name"):format(q.questID, q.name))
				elseif NameIn(iname, q.name) then
					add("title_in_item_name", true, ("item name %q contains quest title %q (q%d)"):format(iname, q.name, q.questID))
				else
					add("title_in_item_name", false, ("item name %q does not contain quest title %q (q%d)"):format(iname, q.name, q.questID))
				end
			end
		end
	end
	local isQuestItem, questID, isActive = QuestInfo(bag, slot)
	if bag == nil and slot == nil then
		add("bag_quest_info", false, "no bag/slot on this tooltip")
	elseif (isActive or OnQuest(questID)) and questID then
		add("bag_quest_info", true, ("GetContainerItemQuestInfo questID=%s isActive=%s is on the log"):format(tostring(questID), tostring(isActive)))
	elseif questID and Finished(questID) then
		add("bag_quest_info", false, ("GetContainerItemQuestInfo questID=%s is flagged completed"):format(tostring(questID)))
	elseif questID then
		add("bag_quest_info", false, ("GetContainerItemQuestInfo questID=%s is not in the log (starter or dropped)"):format(tostring(questID)))
	elseif isQuestItem then
		add("bag_quest_info", false, "isQuestItem is true but questID is nil, so the bag API cannot link this item to a log quest")
	else
		add("bag_quest_info", false, "GetContainerItemQuestInfo did not mark this as a quest item")
	end
	local rows = id and CITED[id]
	if type(rows) == "table" then
		local parts = {}
		for _, row in ipairs(rows) do
			parts[#parts + 1] = ("q%d %s onQuest=%s finished=%s"):format(row.questID, tostring(row.name), tostring(OnQuest(row.questID)), tostring(Finished(row.questID)))
		end
		local ctext = FromCited(id)
		if ctext then
			add("cited_table", true, ("cited table produced %q (%s)"):format(ctext, table.concat(parts, "; ")))
		else
			add("cited_table", false, "cited rows exist but none applied: " .. table.concat(parts, "; "))
		end
	else
		add("cited_table", false, "item is not in the cited Wowhead table")
	end
end

-- early post-call: compute only; Flush (registered later) adds the line at the end of the same fill
function T.OnItem(tip, data)
	local rec
	local function Track()
		local at, gt = Stamp()
		rec = { at = at, getTime = gt, frame = TipName(tip), flush = "not_called",
			setting = T.On() and true or false, tried = {} }
		if not tip then rec.reason = "no_tip" Remember(rec) return end
		if tip.IsForbidden and tip:IsForbidden() then rec.reason = "forbidden" Remember(rec) return end
		if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then
			rec.reason = "ignored_frame" Remember(rec) return
		end
		if not T.On() then rec.reason = "setting_off" end
		local id = type(data) == "table" and data.id
		local itemName
		if not id and tip.GetItem then
			local name, link = Call(tip.GetItem, tip)
			itemName = type(name) == "string" and name or nil
			id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
		end
		rec.itemID, rec.name = id, itemName
		local function Hold()
			pending[tip] = { rec = rec, added = false }
		end
		if not id then
			rec.reason = rec.reason or "no_item_id"
			Remember(rec)
			Hold()
			return
		end
		if not rec.name then rec.name = ItemName(id) itemName = rec.name end
		local bag, slot, src = T.BagSlot(tip, data)
		rec.bag, rec.slot, rec.bagSource = bag, slot, src or "none"
		local function TraceWhy()
			pcall(Explain, rec, id, rec.name or itemName, bag, slot)
		end
		if not T.On() then
			TraceWhy()
			Remember(rec)
			Hold()
			return
		end
		-- (1.2.146) the Use line already on this tooltip, in case the spell description is not available
		local QI = mod.QuestItems
		if QI and type(data) == "table" and type(data.lines) == "table" then
			for _, line in ipairs(data.lines) do
				local lt = type(line) == "table" and line.leftText or nil
				if ns.Safe and ns.Safe.Value then lt = ns.Safe.Value(lt) end
				if type(lt) == "string" and lt:find("^Use:%s*") then
					QI.tooltipContext = { id = tonumber(id), use = lt }
					break
				end
			end
		end
		tracing = rec
		local ok, text, r, g, b, second, sr, sg, sb = pcall(T.Line, id, bag, slot, itemName)
		if QI then QI.tooltipContext = nil end
		tracing = nil
		if not ok then
			rec.reason, rec.error = "line_error", tostring(text)
			TraceWhy()
			Remember(rec)
			Hold()
			return
		end
		if not text then
			rec.reason = rec.reason or "no_line"
			TraceWhy()
			Remember(rec)
			Hold()
			return
		end
		rec.line, rec.color = text, { r, g, b }
		rec.reason = rec.reason or "line_ready"
		pending[tip] = { text = text, r = r, g = g, b = b, second = second, sr = sr, sg = sg, sb = sb, added = false, rec = rec }
		TraceWhy()
		Remember(rec)
	end
	local ok, err = pcall(Track)
	if not ok then
		tracing = nil
		pcall(Remember, { reason = "onitem_error", error = tostring(err), frame = TipName(tip), flush = "not_called" })
	end
end

-- late post-call: AddLine only; never Show() (ProcessInfo already shows after all post-calls)
function T.Flush(tip)
	local p = pending[tip]
	local rec = p and p.rec
	local function Mark(why)
		if rec then rec.flush = why end
	end
	if not T.On() then Mark(rec and rec.flush ~= "added" and "setting_off" or (rec and rec.flush)) return end
	if not tip or (tip.IsForbidden and tip:IsForbidden()) then Mark("forbidden") return end
	if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then Mark("ignored_frame") return end
	if not p or not p.text then Mark(p and p.added and "already_added" or "no_pending") return end
	if p.added then Mark("already_added") return end
	p.added = true
	if tip.AddLine then
		if p.r == 1 and p.g == 0.82 and p.b == 0 and #p.text > 60 then
			Call(tip.AddLine, tip, p.text, p.r, p.g, p.b, true)
		else
			Call(tip.AddLine, tip, p.text, p.r, p.g, p.b)
		end
		if p.second then
			Call(tip.AddLine, tip, p.second, p.sr, p.sg, p.sb, #p.second > 60 and true or false)
			if rec then rec.secondLine = p.second end
		end
		Mark("added")
	else
		Mark("no_AddLine")
	end
end

function T.Hook()
	if T.hooked then return T.hooked end
	local TDP = rawget(_G, "TooltipDataProcessor")
	local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
	if TDP and TDP.AddTooltipPostCall and kind then
		TDP.AddTooltipPostCall(kind, T.OnItem)
		T.hooked = "processor"
		T.hookedAt, T.hookedAtTime = Stamp()
	else
		for _, tip in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
			if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", function(t) T.OnItem(t) end) end
		end
		T.hooked = "script"
		T.hookedAt, T.hookedAtTime = Stamp()
	end
	return T.hooked
end

-- called from Investments' tooltip hook (after the AH post-call), and from PLAYER_ENTERING_WORLD if that hasn't run
function T.LateHook()
	if T.flushed then return T.flushed end
	local TDP = rawget(_G, "TooltipDataProcessor")
	local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
	if TDP and TDP.AddTooltipPostCall and kind then
		TDP.AddTooltipPostCall(kind, T.Flush)
		T.flushed = "processor"
		T.flushedAt, T.flushedAtTime = Stamp()
	else
		for _, tip in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
			if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", function(t) T.Flush(t) end) end
		end
		T.flushed = "script"
		T.flushedAt, T.flushedAtTime = Stamp()
	end
	return T.flushed
end

function T.OnQuestLogUpdate()
	dirty = true
end

local function InvestWaiting()
	local invest = ns.GetModule and ns:GetModule("invest")
	if not invest then return false end
	if invest.db and invest.db.enabled == false then return false end
	local hooked = invest.I and invest.I.Tooltip and invest.I.Tooltip.hooked
	return not hooked
end

local function TryLateHook()
	if T.flushed then return end
	if InvestWaiting() then return end
	T.LateHook()
end

function T.HoverLog()
	return hovers
end

local function Meta(addon, key)
	local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or rawget(_G, "GetAddOnMetadata")
	if type(get) ~= "function" then return end
	return Call(get, addon, key)
end

local function Loaded(name)
	local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
	if type(f) ~= "function" then return end
	return Call(f, name) and true or false
end

local function AddOnAPIs()
	local A = rawget(_G, "C_AddOns") or {}
	return A.GetNumAddOns or rawget(_G, "GetNumAddOns"), A.GetAddOnInfo or rawget(_G, "GetAddOnInfo"),
		A.IsAddOnLoaded or rawget(_G, "IsAddOnLoaded")
end

local TIP_WORDS = { "tooltip", "tool-tip", "loreforever", "lore forever", "idtip", "tiptac", "pawn",
	"auctionator", "tradeskillmaster", "itemrack", "elvui", "tukui", "daves_sack", "dave's sack",
	"allthethings" }
local function LooksLikeTooltipAddon(name, title, notes)
	local blob = ((name or "") .. " " .. (title or "") .. " " .. (notes or "")):lower()
	if name and name:lower():find("^tsm") then return true end
	if name and (name:upper() == "ATT" or name:lower() == "allthethings") then return true end
	for _, w in ipairs(TIP_WORDS) do
		if blob:find(w, 1, true) then return true end
	end
end

local function LoadedAddons()
	local num, info, isLoaded = AddOnAPIs()
	local all, tip = {}, {}
	if type(num) ~= "function" or type(info) ~= "function" then return all, tip, "no addon API" end
	local n = Call(num) or 0
	for i = 1, n do
		local loaded = true
		if type(isLoaded) == "function" then
			local ok, v = pcall(isLoaded, i)
			loaded = ok and v and true or false
			if not loaded then
				local name0 = Call(info, i)
				ok, v = pcall(isLoaded, name0)
				loaded = ok and v and true or false
			end
		end
		if loaded then
			local name, title, notes = info(i)
			if type(name) == "string" and name ~= "" then
				local row = { name = name, title = type(title) == "string" and title or nil, version = Meta(name, "Version") }
				all[#all + 1] = row
				if name:lower() ~= "valhalla" and LooksLikeTooltipAddon(name, title, notes) then
					tip[#tip + 1] = row
				end
			end
		end
	end
	return all, tip
end

local function Scalar(v)
	local t = type(v)
	if t == "string" or t == "number" or t == "boolean" then return v end
end

local AH_WORDS = { "auction", "tooltip", "scan", "market", "price", "commodity", "replicate" }
local function IsAHKey(path)
	local low = path:lower()
	if low:find("ah", 1, true) then
		-- ah as a word-ish token: .ah. or _ah or starts/ends with ah
		if low:find("%.ah%.") or low:find("%.ah$") or low:find("^ah%.") or low:find("_ah") or low:find("ah_") then
			return true
		end
	end
	for _, w in ipairs(AH_WORDS) do
		if low:find(w, 1, true) then return true end
	end
end

local function WalkSackDB(t, prefix, depth, out, n)
	if type(t) ~= "table" or depth > 3 or n[1] > 80 then return end
	for k, v in pairs(t) do
		if n[1] > 80 then return end
		local key = tostring(k)
		if not key:match("^_") then
			local path = prefix and (prefix .. "." .. key) or key
			if type(v) ~= "table" then
				if IsAHKey(path) then
					n[1] = n[1] + 1
					out[#out + 1] = path .. " = " .. tostring(Scalar(v))
				end
			else
				WalkSackDB(v, path, depth + 1, out, n)
			end
		end
	end
end

local function TooltipHooks()
	local out = {}
	local TDP = rawget(_G, "TooltipDataProcessor")
	out.tdp = TDP and true or false
	out.addPostCall = TDP and type(TDP.AddTooltipPostCall) == "function" or false
	if type(TDP) == "table" then
		local keys = {}
		for k, v in pairs(TDP) do keys[#keys + 1] = tostring(k) .. "=" .. type(v) end
		table.sort(keys)
		out.tdpKeys = keys
	end
	local tip = rawget(_G, "GameTooltip")
	if type(tip) == "table" then
		out.setBagItem = type(tip.SetBagItem)
		out.setItem = type(tip.SetItem)
		local ok, has = pcall(function() return tip.HasScript and tip:HasScript("OnTooltipSetItem") end)
		out.hasOnTooltipSetItem = ok and has and true or false
		ok, has = pcall(function() return tip.GetScript and tip:GetScript("OnTooltipSetItem") end)
		out.onTooltipSetItemScript = ok and type(has) == "function" or false
	else
		out.gameTooltip = "missing"
	end
	out.enumItem = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item or nil
	return out
end

local function DavesSackReport()
	local r = { loaded = Loaded("daves_sack") and true or false, version = Meta("daves_sack", "Version") }
	r.title = Meta("daves_sack", "Title")
	local invest = ns.GetModule and ns:GetModule("invest")
	local I = invest and invest.I
	if I and I.S then
		r.quietDavesSack = I.S.quietDavesSack ~= false
		r.quietDavesSackRaw = I.S.quietDavesSack
	else
		r.quietDavesSack = "invest settings not ready"
	end
	if I and I.DavesSack then
		r.sackState = I.DavesSack.state
		local f, why
		if I.DavesSack.Find then
			local ok, a, b = pcall(I.DavesSack.Find)
			if ok then f, why = a, b else r.findError = tostring(a) end
		end
		if f and f.IsEventRegistered then
			local ev = {}
			for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED" }) do
				local ok, on = pcall(f.IsEventRegistered, f, e)
				ev[e] = ok and on and true or false
			end
			r.scanEvents = ev
			r.scansLive = ev.AUCTION_HOUSE_SHOW and true or false
		elseif r.loaded then
			r.scanFrame = why or "not found"
		end
	end
	local db = rawget(_G, "DavesSackDB")
	if type(db) == "table" then
		local keys = {}
		WalkSackDB(db, "DavesSackDB", 0, keys, { 0 })
		table.sort(keys)
		r.auctionSettings = keys
		r.hasSavedVars = true
	else
		r.hasSavedVars = false
	end
	local g = {}
	for _, name in ipairs({ "DavesSack", "Daves_Sack", "daves_sack", "DavesSackAH", "DavesSackTooltip" }) do
		local v = rawget(_G, name)
		if v ~= nil then g[#g + 1] = name .. " (" .. type(v) .. ")" end
	end
	r.globals = g
	return r
end

local function InvestReport()
	local invest = ns.GetModule and ns:GetModule("invest")
	local r = { module = invest and true or false }
	if not invest then r.enabled, r.tooltipHooked, r.waiting = false, nil, false return r end
	r.dbEnabled = invest.db and invest.db.enabled
	r.enabled = invest.enabled
	local I = invest.I
	r.tooltipHooked = I and I.Tooltip and I.Tooltip.hooked
	r.ahTooltip = I and I.S and I.S.ahTooltip
	r.realm = I and I.realm and true or false
	r.waiting = InvestWaiting() and true or false
	r.startRan = r.tooltipHooked and true or false
	return r
end

local function ClientInfo()
	local r = { version = ns.version, tocVersion = Meta("Valhalla", "Version"), tocInterface = Meta("Valhalla", "Interface") }
	local gb = rawget(_G, "GetBuildInfo")
	if type(gb) == "function" then
		local ok, a, b, c, d = pcall(gb)
		if ok then r.buildVersion, r.buildNumber, r.buildDate, r.buildInterface = a, b, c, d end
	end
	return r
end

function T.BuildReport()
	local lines = {}
	local function Add(s) lines[#lines + 1] = s end
	local client = ClientInfo()
	Add(("Valhalla %s  TOC %s  Interface %s"):format(tostring(client.version), tostring(client.tocVersion), tostring(client.tocInterface)))
	if client.buildVersion then
		Add(("Client %s build %s (%s) interface %s"):format(tostring(client.buildVersion), tostring(client.buildNumber), tostring(client.buildDate), tostring(client.buildInterface)))
	end
	local setting = T.On()
	local raw = mod.db and mod.db.questItemTooltip
	Add(("questItemTooltip: %s (raw=%s, default on unless false)"):format(setting and "on" or "off", tostring(raw)))
	Add(("T.hooked: %s at %s (GetTime %s)"):format(tostring(T.hooked), tostring(T.hookedAt), tostring(T.hookedAtTime)))
	Add(("T.flushed / LateHook: %s at %s (GetTime %s)"):format(tostring(T.flushed), tostring(T.flushedAt), tostring(T.flushedAtTime)))
	local inv = InvestReport()
	Add(("Investments: module=%s enabled=%s db.enabled=%s I.Start/P.Hook hooked=%s realm=%s InvestWaiting=%s ahTooltip=%s"):format(
		tostring(inv.module), tostring(inv.enabled), tostring(inv.dbEnabled), tostring(inv.tooltipHooked),
		tostring(inv.realm), tostring(inv.waiting), tostring(inv.ahTooltip)))
	local hooks = TooltipHooks()
	Add(("Tooltip hooks: TDP=%s AddTooltipPostCall=%s Enum.Item=%s GameTooltip.SetBagItem=%s OnTooltipSetItem script=%s hasScript=%s"):format(
		tostring(hooks.tdp), tostring(hooks.addPostCall), tostring(hooks.enumItem), tostring(hooks.setBagItem),
		tostring(hooks.onTooltipSetItemScript), tostring(hooks.hasOnTooltipSetItem)))
	if hooks.tdpKeys and #hooks.tdpKeys > 0 then Add("  TDP keys: " .. table.concat(hooks.tdpKeys, ", ")) end
	local sack = DavesSackReport()
	Add(("Dave's Sack: loaded=%s version=%s quietDavesSack=%s (Valhalla setting, default on) sackState=%s scansLive=%s savedVars=%s"):format(
		tostring(sack.loaded), tostring(sack.version), tostring(sack.quietDavesSack), tostring(sack.sackState),
		tostring(sack.scansLive), tostring(sack.hasSavedVars)))
	if sack.scanEvents then
		local ev = {}
		for k, v in pairs(sack.scanEvents) do ev[#ev + 1] = k .. "=" .. tostring(v) end
		table.sort(ev)
		Add("  scan events: " .. table.concat(ev, ", "))
	elseif sack.scanFrame then
		Add("  scan frame: " .. tostring(sack.scanFrame))
	end
	if sack.auctionSettings and #sack.auctionSettings > 0 then
		Add("  Sack auction/tooltip settings:")
		for _, row in ipairs(sack.auctionSettings) do Add("    " .. row) end
	elseif sack.loaded then
		Add("  no auction/tooltip keys found in DavesSackDB (or no saved file yet)")
	end
	if sack.globals and #sack.globals > 0 then Add("  Sack globals: " .. table.concat(sack.globals, ", ")) end
	local all, tipAddons, why = LoadedAddons()
	if why then Add("Other addons: " .. why) end
	Add(("Loaded addons: %d; likely tooltip-related: %d"):format(#all, #tipAddons))
	if #tipAddons == 0 then
		Add("  (none matched the tooltip-addon name list)")
	else
		for _, a in ipairs(tipAddons) do
			Add(("  %s%s%s"):format(a.name, a.version and (" v" .. a.version) or "", a.title and ("  " .. a.title) or ""))
		end
	end
	local names = {}
	for _, a in ipairs(all) do names[#names + 1] = a.name .. (a.version and (" " .. a.version) or "") end
	if #names > 0 then Add("All loaded: " .. table.concat(names, ", ")) end
	Add(("Hover log (%d, last %d):"):format(#hovers, T.HOVER_MAX))
	if #hovers == 0 then
		Add("  none this session — hover the item first, then run /valhalla questtip again")
	else
		for i, h in ipairs(hovers) do
			Add(("  #%d %s item=%s %s frame=%s bag=%s/%s src=%s flush=%s"):format(
				i, tostring(h.at), tostring(h.itemID), tostring(h.name), tostring(h.frame),
				tostring(h.bag), tostring(h.slot), tostring(h.bagSource), tostring(h.flush)))
			local qi = h.questInfo
			if type(qi) == "table" then
				Add(("      QuestInfo isQuestItem=%s questID=%s isActive=%s"):format(
					tostring(qi.isQuestItem), tostring(qi.questID), tostring(qi.isActive)))
			elseif qi then
				Add("      QuestInfo " .. tostring(qi))
			end
			if h.cache then
				Add(("      quest-log cache sizes quests=%s byName=%s byItem=%s built=%s"):format(
					tostring(h.cache.quests), tostring(h.cache.byName), tostring(h.cache.byItem), tostring(h.cache.built)))
			end
			if type(h.cacheQuests) == "table" then
				if #h.cacheQuests == 0 then
					Add("      compared against: (empty quest log cache)")
				else
					Add(("      compared against %d log quest(s):"):format(#h.cacheQuests))
					for _, q in ipairs(h.cacheQuests) do
						local special = "none"
						if type(q.specialItems) == "table" and #q.specialItems > 0 then
							local ids = {}
							for _, sid in ipairs(q.specialItems) do ids[#ids + 1] = tostring(sid) end
							special = table.concat(ids, ",")
						end
						Add(("        q%d %s specialItem=%s"):format(q.questID or 0, tostring(q.title), special))
						if type(q.objectives) == "table" and #q.objectives > 0 then
							for _, o in ipairs(q.objectives) do
								Add(("          objective %q %s/%s"):format(tostring(o.text), tostring(o.fulfilled), tostring(o.required)))
							end
						else
							Add("          (no item-like objectives cached)")
						end
					end
				end
			end
			if type(h.matchers) == "table" and #h.matchers > 0 then
				Add("      matchers:")
				for _, m in ipairs(h.matchers) do
					Add(("        %s %s — %s"):format(tostring(m.name), m.hit and "HIT" or "miss", tostring(m.why)))
				end
			end
			if h.tried and #h.tried > 0 then Add("      tried: " .. table.concat(h.tried, "; ")) end
			if h.line then Add("      line: " .. tostring(h.line))
			else Add("      no line (" .. tostring(h.reason) .. ")") end
			if h.error then Add("      error: " .. tostring(h.error)) end
		end
	end
	return {
		at = select(1, Stamp()),
		version = client.version,
		client = client,
		setting = setting,
		settingRaw = raw,
		hooked = T.hooked, hookedAt = T.hookedAt, hookedAtTime = T.hookedAtTime,
		flushed = T.flushed, flushedAt = T.flushedAt, flushedAtTime = T.flushedAtTime,
		invest = inv,
		hooks = hooks,
		davesSack = sack,
		loadedAddons = all,
		tooltipAddons = tipAddons,
		hovers = hovers,
		lines = lines,
	}
end

function T.SaveReport(rep)
	if not (mod.db and type(mod.db) == "table") then return "objectives db not ready" end
	mod.db.questTip = {
		at = rep.at, version = rep.version, lines = rep.lines,
		setting = rep.setting, hooked = rep.hooked, flushed = rep.flushed,
		hookedAt = rep.hookedAt, flushedAt = rep.flushedAt,
		invest = rep.invest, hooks = rep.hooks, davesSack = rep.davesSack,
		tooltipAddons = rep.tooltipAddons, loadedAddons = rep.loadedAddons,
		hovers = rep.hovers, client = rep.client,
	}
	return "ok"
end

local function Summary(rep)
	local last = rep.hovers and rep.hovers[#rep.hovers]
	local hover
	if not last then
		hover = "no hovers this session (hover the item, then run this again)"
	elseif last.line then
		hover = ("last hover %s %s → %s (flush=%s)"):format(tostring(last.itemID), tostring(last.name), tostring(last.line), tostring(last.flush))
	else
		hover = ("last hover %s %s → no line (%s, flush=%s)"):format(tostring(last.itemID), tostring(last.name), tostring(last.reason), tostring(last.flush))
	end
	local sack = rep.davesSack or {}
	return ("questtip %s: setting %s, hooked=%s, flush=%s, Investments hooked=%s, Dave's Sack v%s quietDavesSack=%s scansLive=%s. %s"):format(
		tostring(rep.version), (rep.setting and "on" or "off"), tostring(rep.hooked), tostring(rep.flushed),
		tostring(rep.invest and rep.invest.tooltipHooked), tostring(sack.version), tostring(sack.quietDavesSack),
		tostring(sack.scansLive), hover)
end

-- print a short chat summary and save the full report (ValhallaDB.objectives.questTip after /reload)
function T.Report()
	local ok, rep = pcall(T.BuildReport)
	if not ok then
		if ns.Print then ns:Print("questtip report failed: %s", tostring(rep):sub(1, 240)) end
		return nil, rep
	end
	local saved, result = pcall(T.SaveReport, rep)
	if ns.Print then
		ns:Print("%s", Summary(rep))
		if saved and result == "ok" then
			ns:Print("%s", "(saved in ValhallaDB.objectives.questTip once you /reload or log out; send SavedVariables/Valhalla.lua)")
		elseif not saved then
			ns:Print("could not save the report: %s", tostring(result):sub(1, 200))
		else
			ns:Print("could not save the report: %s", tostring(result))
		end
	end
	return rep
end

T.Hook()
if ns.RegisterEvent then
	ns.RegisterEvent(T, "QUEST_LOG_UPDATE", function() T.OnQuestLogUpdate() end)
	ns.RegisterEvent(T, "PLAYER_LOGIN", function() T.Hook() dirty = true end)
	ns.RegisterEvent(T, "PLAYER_ENTERING_WORLD", function()
		TryLateHook()
		local Timer = rawget(_G, "C_Timer")
		if Timer and type(Timer.After) == "function" then
			Timer.After(1, TryLateHook)
			Timer.After(12, function() if not T.flushed then T.LateHook() end end)
		elseif not T.flushed then
			T.LateHook()
		end
	end)
end
