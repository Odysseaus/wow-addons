--------------------------------------------------------------------------------
-- Quest details (1.2.90): click a quest in the quest chain window (Objectives/QuestChains.lua) and a second window opens
-- to the right of it with that quest's description, objectives, requirements and rewards. A click on another quest
-- switches it; the same quest again does nothing; the X, Escape and closing the chain window close it. Setting
-- "Quest details on click" (QC.IsDetailOn, on at first; the quest log's gear menu and Valhalla's menu). The window is
-- empty until a quest is clicked: nothing is picked for you.
-- Where each fact comes from, first that has it (a field nobody has is left out, never guessed):
--   1. the game's own readers, for a quest it has data of: the description and objectives text of a quest in your log
--      (GetQuestLogQuestText(logIndex)), reward items, choose-one items, money and XP by quest id (GetNumQuestLogRewards(questID) /
--      GetQuestLogRewardInfo(i, questID), GetNumQuestLogChoices / GetQuestLogChoiceInfo, GetQuestLogRewardMoney(questID),
--      GetQuestLogRewardXP(questID)); the objectives' progress by C_QuestLog.GetQuestObjectives(questID). READ ONLY: this file never
--      selects a quest log entry or changes any state the game's own quest buttons and tracker rely on (1.2.92: 1.2.90 and 1.2.91
--      selected the quest to read it, and using a tracker quest item was then blocked as an addon action);
--   2. Data/Forever/QuestDetails.lua: Wowhead WoW Forever's quest pages, read on the box (tools/questchains/build_details.py);
--      nothing is fetched while you play;
--   3. the chain data's own order: the quest before it in the chain.
-- In combat nothing is read (the shipped data shows; the log's own text is read when combat ends: CombatQueue's gate, ns.Util.Defer).
-- Nothing here writes to a game frame, selects a quest or calls a protected function.
--------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local mod = ns:GetModule("chains")
local QC = mod.QC
local QD = {}
mod.QD = QD
ns.QuestChainDetail = QD

local Call = ns.Util.Call
local InCombat, Defer = ns.Util.InCombat, ns.Util.Defer

QD.WIDTH = 360
QD.HEIGHT = 520
QD.PAD = 14
QD.ICON = 24
QD.GAP = 8
local RS, US, GS = "\30", "\31", "\29"
QD.RS, QD.US, QD.GS = RS, US, GS

local function Trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local function Esc(s) return (tostring(s or ""):gsub("|", "||")) end   -- (a "|" in a FontString is an escape)
QD.Esc = Esc

--------------------------------------------------------------------------------
-- The shipped data: one string per quest (see tools/questchains/build_details.py)
--------------------------------------------------------------------------------

local function Split(s, sep)
	local out, from = {}, 1
	while true do
		local i = s:find(sep, from, true)
		if not i then out[#out + 1] = s:sub(from) break end
		out[#out + 1] = s:sub(from, i - 1)
		from = i + #sep
	end
	return out
end

local function Whole(v)
	local n = tonumber(v)
	if n and n >= 0 and n == math.floor(n) then return n end
end

local function Items(s)
	local out = {}
	for _, e in ipairs(Split(s, US)) do
		local f = Split(e, GS)
		local id, count = Whole(f[1]), Whole(f[2])
		if id then out[#out + 1] = { id = id, count = count or 1, quality = Whole(f[3]), name = f[4] ~= "" and f[4] or nil } end
	end
	return out
end

-- one record string -> { description, objectives, lines, level, minLevel, type, race, class, start, finish, zone, items, choices,
-- xp, money, rep, learn }; only the fields it has (whole numbers; a malformed number is dropped)
function QD.Decode(rec)
	if type(rec) ~= "string" or rec == "" then return nil end
	local t = {}
	for _, f in ipairs(Split(rec, RS)) do
		local k, v = f:sub(1, 1), f:sub(2)
		if v ~= "" then
			if k == "d" then t.description = v
			elseif k == "o" then t.objectives = v
			elseif k == "r" then t.lines = Split(v, US)
			elseif k == "l" then t.level = Whole(v)
			elseif k == "m" then t.minLevel = Whole(v)
			elseif k == "t" then t.type = v
			elseif k == "a" then t.race = v
			elseif k == "c" then t.class = v
			elseif k == "z" then t.zone = v
			elseif k == "s" or k == "e" then
				local list = {}
				for _, e in ipairs(Split(v, US)) do
					local p = Split(e, GS)
					if p[3] and p[3] ~= "" then list[#list + 1] = { kind = p[1], id = Whole(p[2]), name = p[3] } end
				end
				if #list > 0 then t[k == "s" and "start" or "finish"] = list end
			elseif k == "i" then t.items = Items(v)
			elseif k == "h" then t.choices = Items(v)
			elseif k == "x" then t.xp = Whole(v)
			elseif k == "g" then t.money = Whole(v)
			elseif k == "p" then
				local list = {}
				for _, e in ipairs(Split(v, US)) do
					local p = Split(e, GS)
					local amount = tonumber(p[2])
					if amount and amount == math.floor(amount) and amount ~= 0 then list[#list + 1] = { faction = Whole(p[1]), amount = amount, name = p[3] ~= "" and p[3] or nil } end
				end
				if #list > 0 then t.rep = list end
			elseif k == "n" then t.learn = Split(v, US) end
		end
	end
	return t
end

local cache = {}
function QD.Static(id)
	local data = ns.QuestDetailData
	local rec = type(data) == "table" and type(data.q) == "table" and data.q[id]
	if not rec then return nil end
	local d = cache[id]
	if not d then d = QD.Decode(rec) or false cache[id] = d end
	return d or nil
end

function QD.ForgetStatic() for k in pairs(cache) do cache[k] = nil end end   -- (1.2.93: tests change the data)

function QD.Count()
	local data = ns.QuestDetailData
	local n = 0
	if type(data) == "table" and type(data.q) == "table" then for _ in pairs(data.q) do n = n + 1 end end
	return n
end

--------------------------------------------------------------------------------
-- The game's readers: by quest id or log index, read only (never in combat)
--------------------------------------------------------------------------------

local live = {}   -- questID -> what the log said (kept: a quest's text does not change)
QD.live = live

local function Global(name) local f = rawget(_G, name) return type(f) == "function" and f or nil end

-- where the quest is in the log (its index), else nil: the quest log's own lookup first, then the walk the tracker makes
-- (Objectives.lua ReadLog: C_QuestLog.GetNumQuestLogEntries / GetInfo) in case a client answers the lookup with nothing
function QD.LogIndex(id)
	local C = rawget(_G, "C_QuestLog")
	if not C then return nil end
	local i = C.GetLogIndexForQuestID and Call(C.GetLogIndexForQuestID, id)
	if type(i) == "number" and i > 0 then return i end
	if C.GetNumQuestLogEntries and C.GetInfo then
		local n = Call(C.GetNumQuestLogEntries)
		for k = 1, (type(n) == "number" and n or 0) do
			local info = Call(C.GetInfo, k)
			if type(info) == "table" and not info.isHeader and info.questID == id then return k end
		end
	end
	return nil
end

-- the game's reward data for a quest is loaded (or this client can't be asked)
local function RewardDataReady(id)
	local have = Global("HaveQuestRewardData")
	if not have then return true end
	return Call(have, id) and true or false
end

-- ask the game for a quest's data once in a while (Objectives.lua's way: C_QuestLog.RequestLoadQuestByID); QUEST_DATA_LOAD_RESULT
-- repaints the window
local asked = {}
local function RequestData(id)
	local C = rawget(_G, "C_QuestLog")
	if not (C and C.RequestLoadQuestByID) or InCombat() then return end
	local now = (rawget(_G, "GetTime") and GetTime()) or 0
	if asked[id] and now - asked[id] < 30 then return end
	asked[id] = now
	pcall(C.RequestLoadQuestByID, id)
end

-- the quest's reward items (fixed or choose-one) by quest id, the way the game's own panels and ForeverDungeonJournal read them:
-- GetNumQuestLogRewards(questID) / GetQuestLogRewardInfo(i, questID)
local function RewardList(countFn, infoFn, id)
	local out = {}
	if not (countFn and infoFn) then return out end
	for i = 1, Whole(Call(countFn, id)) or 0 do
		local name, texture, n, quality, _, itemID = ns.Util.CallAll(infoFn, i, id)
		if type(itemID) == "number" and itemID > 0 then
			-- (1.2.94) the game's own icon for the reward is kept (GetQuestLogRewardInfo's second answer)
			out[#out + 1] = { id = itemID, count = Whole(n) or 1, quality = Whole(quality), name = type(name) == "string" and name ~= "" and name or nil,
				icon = (type(texture) == "number" or (type(texture) == "string" and texture ~= "")) and texture or nil }
		end
	end
	return out
end

-- GetQuestLogQuestText(logIndex) names the quest by its place in the log (ForeverDungeonJournal reads every entry that way). If a
-- client ignored the index it would give every entry the selected quest's text; so the text is used only when two different entries
-- give different text (decided once, from the first two quests in the log), and with a one-quest log there is nothing to confuse.
local indexText
local function TextAt(i)
	local d, o = Call(Global("GetQuestLogQuestText"), i)
	return type(d) == "string" and Trim(d) or "", type(o) == "string" and Trim(o) or ""
end
local function IndexTextTrusted(idx)
	if indexText ~= nil then return indexText end
	local C = rawget(_G, "C_QuestLog")
	if not (C and C.GetNumQuestLogEntries and C.GetInfo) then return false end
	local other
	for k = 1, Call(C.GetNumQuestLogEntries) or 0 do
		local info = Call(C.GetInfo, k)
		if k ~= idx and type(info) == "table" and not info.isHeader and info.questID then other = k break end
	end
	if not other then return true end   -- (one quest in the log: its own text, whichever way it is asked; not remembered)
	local d1, o1 = TextAt(idx)
	local d2, o2 = TextAt(other)
	indexText = not ((d1 ~= "" or o1 ~= "") and d1 == d2 and o1 == o2)
	return indexText
end
QD.IndexTextTrusted = IndexTextTrusted
function QD.ForgetIndexTrust() indexText = nil end

-- the quest's own text and rewards: {description, objectives, items, choices, xp, money, inLog}; nil when the game says nothing;
-- false when combat holds it back.
--   text (a quest in the log): GetQuestLogQuestText(logIndex), nothing selected;
--   rewards (any quest the game has the data of): the readers asked by quest id (GetQuestLogRewardXP(questID) ...); the data is
--     asked for first (RequestLoadQuestByID) when the game has not got it.
function QD.ReadLive(id)
	if live[id] then return live[id] end
	if InCombat() then return false end
	local idx = QD.LogIndex(id)
	local t = { inLog = idx ~= nil }
	if idx and IndexTextTrusted(idx) then
		local desc, obj = TextAt(idx)
		if desc ~= "" then t.description = desc end
		if obj ~= "" then t.objectives = obj end
	end
	local ready = RewardDataReady(id)
	if ready or idx then
		t.rewards = true   -- (1.2.93: the game answered the reward readers: a money of 0 is then known, not missing)
		t.items = RewardList(Global("GetNumQuestLogRewards"), Global("GetQuestLogRewardInfo"), id)
		t.choices = RewardList(Global("GetNumQuestLogChoices"), Global("GetQuestLogChoiceInfo"), id)
		local money, xp = Whole(Call(Global("GetQuestLogRewardMoney"), id)), Whole(Call(Global("GetQuestLogRewardXP"), id))
		if money and money > 0 then t.money = money end
		if xp and xp > 0 then t.xp = xp end
	end
	if t.items and #t.items == 0 then t.items = nil end
	if t.choices and #t.choices == 0 then t.choices = nil end
	if not ready then RequestData(id) end
	t.found = (t.description or t.objectives or t.items or t.choices or t.money or t.xp) and true or false
	-- (kept once whole: the text when it is in the log, the rewards when the game has them; else asked again next time)
	if ready and (t.description or not idx) and t.found then live[id] = t end
	return t.found and t or nil
end
QD.ReadLog = QD.ReadLive

-- the log's objectives with their progress (no selection)
function QD.Progress(id)
	local C = rawget(_G, "C_QuestLog")
	if not (C and C.GetQuestObjectives and QD.LogIndex(id)) then return nil end
	local list = Call(C.GetQuestObjectives, id)
	if type(list) ~= "table" then return nil end
	local out = {}
	for _, o in ipairs(list) do
		if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then out[#out + 1] = { text = o.text, done = o.finished and true or false } end
	end
	return #out > 0 and out or nil
end

-- the quest's level from its log entry (the tracker's reading: difficultyLevel, else level)
local function LogLevel(idx)
	local C = rawget(_G, "C_QuestLog")
	local info = idx and C and C.GetInfo and Call(C.GetInfo, idx)
	if type(info) ~= "table" then return nil end
	local lv = Whole(info.level)
	if not lv or lv == 0 then lv = Whole(info.difficultyLevel) end
	return lv and lv > 0 and lv or nil
end

--------------------------------------------------------------------------------
-- What the window shows: the log first, then the shipped data
--------------------------------------------------------------------------------

local function Pick(a, b) if a ~= nil then return a end return b end

-- the line of the chain this quest is on (its name, its step, the quests next to it): all from the chain data itself
function QD.ChainInfo(id)
	local entry = QC.Of(id)
	if not entry then return nil end
	local chain = entry.chain
	local steps = chain.steps
	local step = steps[entry.step]
	local name, own, group
	local others = {}
	if step then
		-- (1.2.95) the entries of the step are named once: versions of a quest that share a name are one entry, and "Or:" never lists them
		local entries = { step }
		for _, a in ipairs(step.alt or {}) do entries[#entries + 1] = a end
		for _, g in ipairs(entries) do
			for _, q in ipairs(g.versions or { g }) do if q.id == id then name, own, group = g.name, q, g end end
		end
		-- the quests that can stand in this step instead of it: other names only
		for _, g in ipairs(entries) do
			if g ~= group and g.name ~= name then others[#others + 1] = g.name end
		end
	end
	local prev, nxt = steps[entry.step - 1], steps[entry.step + 1]
	return { name = name or "", step = entry.step, steps = #steps, opt = own and own.opt or (step and step.opt), alt = entry.alt, others = #others > 0 and others or nil,
		prev = prev and prev.name or nil, prevID = prev and prev.id or nil, prevStep = prev, next = nxt and nxt.name or nil,
		side = (own and own.side) or chain.side, class = (own and own.class) or chain.class }
end

-- (1.2.95) does Wowhead's page for this version name this character's class or race (the quest is for it)? false when the page names
-- neither, or another class / race
function QD.Matches(id)
	local st = QD.Static(id)
	if not (st and (st.class or st.race)) then return false end
	local function Has(list, name)
		if type(list) ~= "string" or type(name) ~= "string" or name == "" then return false end
		return list:lower():find(name:lower(), 1, true) ~= nil
	end
	local className = Call(rawget(_G, "UnitClass"), "player")
	local raceName = Call(rawget(_G, "UnitRace"), "player")
	if st.class and not Has(st.class, className) then return false end
	if st.race and not Has(st.race, raceName) then return false end
	return true
end

-- every field with its source: { name, level, ..., from = { log = true, wowhead = true }, waiting = true (combat) }
function QD.Gather(id)
	local info = QD.ChainInfo(id)
	local st = QD.Static(id)
	local lv = QD.ReadLive(id)
	local idx = QD.LogIndex(id)
	local d = { id = id, chain = info, from = {}, inLog = idx ~= nil, done = QC.Done(id) }
	if lv == false then d.waiting = true lv = nil end
	local function Take(field, a, b)
		local v = Pick(a, b)
		if v ~= nil then d[field] = v end
		if a ~= nil then d.from[(lv and lv.inLog) and "log" or "game"] = true elseif b ~= nil then d.from.wowhead = true end
	end
	Take("description", lv and lv.description, st and st.description)
	Take("objectives", lv and lv.objectives, st and st.objectives)
	Take("items", lv and lv.items, st and st.items)
	Take("choices", lv and lv.choices, st and st.choices)
	Take("xp", lv and lv.xp, st and st.xp)
	Take("money", lv and lv.money, st and st.money)
	local lvl = idx and LogLevel(idx)
	if lvl then d.level, d.from.log = lvl, true elseif st and st.level then d.level, d.from.wowhead = st.level, true end
	for _, k in ipairs({ "lines", "minLevel", "type", "race", "class", "start", "finish", "zone", "rep", "learn" }) do
		if st and st[k] ~= nil then d[k] = st[k] d.from.wowhead = true end
	end
	d.progress = QD.Progress(id)
	d.known = d.from.log or d.from.game or d.from.wowhead or false
	return d
end

--------------------------------------------------------------------------------
-- (1.2.93) The money of a quest, in copper, for the chain's total: the game's own answer for a quest in your log (read by quest
-- id, as the detail window does), else the saved Wowhead page (Data/Forever/QuestDetails.lua); the log's number wins over the
-- file's when it has one. 0 is a known "no money" (the game answered the reward readers, or the saved page has the quest's data and
-- no money); nil is not known (no page saved, the game has not loaded it, in combat for a log quest with no page).
--------------------------------------------------------------------------------
function QD.MoneyOf(id)
	local st = QD.Static(id)
	local lv = (not InCombat()) and QD.LogIndex(id) and QD.ReadLive(id) or nil
	if type(lv) ~= "table" then lv = nil end
	local v = Pick(lv and lv.money, st and st.money)
	if v ~= nil then return v end
	if lv and lv.rewards then return 0 end
	if st and st.level ~= nil then return 0 end   -- (the page's data was read: its level is there; a quest with money has it in the file)
	return nil
end

-- the quests that make up a chain for this player and their money: one quest per step (a step's other quests, 'or' paths and the
-- other faction's copy, are not added up too: the step's quest that is done or in your log, else its first; the versions of a quest
-- that share a name are one quest, the one the window shows), an optional step
-- only when you did it or have it, a quest id once. Returns { copper, known, unknown, counted, optional (left out) }
function QD.ChainMoney(chain)
	local out = { copper = 0, known = 0, unknown = 0, counted = 0, optional = 0 }
	if type(chain) ~= "table" or type(chain.steps) ~= "table" then return out end
	local seen = {}
	for _, s in ipairs(chain.steps) do
		-- (1.2.95) an entry is a quest with all its same-name versions: it counts once, by the version the window shows (QC.Rep)
		local group = s
		local function Mine(g) return QC.AnyDone(g) or QC.AnyInLog(g) end
		if not Mine(group) then
			for _, a in ipairs(s.alt or {}) do if Mine(a) then group = a break end end
		end
		local pick = QC.Rep(group)
		if (pick.opt or group.opt) and not Mine(group) then
			out.optional = out.optional + 1
		elseif not seen[pick.id] then
			seen[pick.id] = true
			out.counted = out.counted + 1
			local m = QD.MoneyOf(pick.id)
			if m then out.copper, out.known = out.copper + m, out.known + 1 else out.unknown = out.unknown + 1 end
		end
	end
	return out
end

-- the line under the chain window's title: "Total Gold Reward: <coins>  (3 quests not known yet)"
function QD.MoneyLine(m)
	local body, note
	if m.unknown == 0 then
		body = m.copper > 0 and QD.Coins(m.copper) or L["none"]
	elseif m.known == 0 then
		body = L["not known yet"]   -- (nothing known: the count in the note would only repeat it)
	else
		body = m.copper > 0 and QD.Coins(m.copper) or L["none so far"]
		note = m.unknown == 1 and L["(1 quest not known yet)"] or L["(%d quests not known yet)"]:format(m.unknown)
	end
	return L["Total Gold Reward: %s"]:format(body) .. (note and ("  " .. note) or "")
end

--------------------------------------------------------------------------------
-- Words
--------------------------------------------------------------------------------

local function Thousands(n)
	local s = tostring(n)
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end
QD.Thousands = Thousands

function QD.Money(copper)
	local g, s, c = math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100
	local out = {}
	if g > 0 then out[#out + 1] = Thousands(g) .. "g" end
	if s > 0 then out[#out + 1] = s .. "s" end
	if c > 0 then out[#out + 1] = c .. "c" end
	return table.concat(out, " ")
end

-- (1.2.93) money as the game shows it: the coin textures its own coin strings use (GetCoinTextureString: Interface\MoneyFrame\UI-GoldIcon,
-- UI-SilverIcon, UI-CopperIcon), a coin left out when it is zero, thousands in the gold. Text only: no game function is called
QD.COIN_ICONS = { "Interface\\MoneyFrame\\UI-GoldIcon", "Interface\\MoneyFrame\\UI-SilverIcon", "Interface\\MoneyFrame\\UI-CopperIcon" }
function QD.Coins(copper)
	copper = Whole(copper)
	if not copper then return "" end
	local parts = {}
	for i, n in ipairs({ math.floor(copper / 10000), math.floor(copper % 10000 / 100), copper % 100 }) do
		if n > 0 then parts[#parts + 1] = ("%s|T%s:0:0:2:0|t"):format(i == 1 and Thousands(n) or tostring(n), QD.COIN_ICONS[i]) end
	end
	if #parts == 0 then parts[1] = ("0|T%s:0:0:2:0|t"):format(QD.COIN_ICONS[3]) end
	return table.concat(parts, " ")
end

function QD.ClassNames(cl)
	local names = rawget(_G, "LOCALIZED_CLASS_NAMES_MALE")
	local function One(t) return (type(names) == "table" and names[t]) or (t:sub(1, 1) .. t:sub(2):lower()) end
	if type(cl) == "string" then return One(cl) end
	local out = {}
	for _, t in ipairs(cl) do out[#out + 1] = One(t) end
	return table.concat(out, ", ")
end

local function Names(list)
	local out = {}
	for _, e in ipairs(list or {}) do out[#out + 1] = e.name end
	return table.concat(out, ", ")
end

-- the lines of the window, in order: { kind = "title" | "head" | "text" | "dim" | "item" | "gap", ... }
function QD.Lines(d)
	local out = {}
	local function Add(kind, text, extra) local e = extra or {} e.kind, e.text = kind, text out[#out + 1] = e end
	local c = d.chain
	Add("title", (c and c.name ~= "" and c.name) or L["Quest"])
	local state = d.done and L["Done"] or (d.inLog and L["In your log"]) or L["Not done"]
	Add("dim", c and (L["Step %d of %d"]:format(c.step, c.steps) .. "    " .. state) or state)
	if d.waiting then Add("dim", L["In combat: your quest log's own text shows when combat ends."]) end
	if not (d.description or d.items or d.choices or d.xp or d.money or d.rep or d.learn) then
		Add("text", L["Not known yet: no description or rewards are saved for this quest."])
	end
	-- requirements: always shown, whatever the player's progress; the chain data's own facts, then what the data and the log add
	local req = {}
	if d.level then req[#req + 1] = L["Level %d"]:format(d.level) end
	if d.minLevel then req[#req + 1] = L["Requires level %d"]:format(d.minLevel) end
	if d.type then req[#req + 1] = L["Type: %s"]:format(d.type) end
	if d.race then req[#req + 1] = L["Race: %s"]:format(d.race) end
	if d.class then req[#req + 1] = L["Class: %s"]:format(d.class) end
	if c then
		if not d.race and c.side then req[#req + 1] = L["Faction: %s"]:format(c.side == "H" and L["Horde"] or L["Alliance"]) end
		if not d.class and c.class then req[#req + 1] = L["Class: %s"]:format(QD.ClassNames(c.class)) end
		if c.opt then req[#req + 1] = L["Optional quest"] end
		if c.prev then
			local done = c.prevStep and QC.AnyDone(c.prevStep) or (c.prevID and QC.Done(c.prevID))
			req[#req + 1] = L["After: %s"]:format(c.prev) .. (done and ("  (" .. L["done"] .. ")") or "")
		else
			req[#req + 1] = L["First quest of this chain"]
		end
		if c.others then req[#req + 1] = L["Or: %s"]:format(table.concat(c.others, ", ")) end
	end
	if d.start then req[#req + 1] = L["Starts: %s"]:format(Names(d.start)) end
	if d.finish then req[#req + 1] = L["Ends: %s"]:format(Names(d.finish)) end
	if d.zone then req[#req + 1] = d.zone end
	if #req > 0 then
		Add("head", L["Requirements"])
		for _, r in ipairs(req) do Add("text", r) end
	end
	if c and c.next then Add("dim", L["Next in the chain: %s"]:format(c.next)) end
	if d.objectives or d.lines or d.progress then
		Add("head", L["Objectives"])
		if d.objectives then Add("text", d.objectives) end
		if d.progress then
			for _, o in ipairs(d.progress) do Add(o.done and "dim" or "text", o.text) end
		elseif d.lines then
			for _, r in ipairs(d.lines) do
				-- (1.2.94) "Required money: @400000" (the saved page's coins): the coin icons, no "(1)" quantity
				local copper = r:match("^Required money: @(%d+)$")
				if copper then Add("text", L["Required money: %s"]:format(QD.Coins(tonumber(copper))), { raw = true }) else Add("text", r) end
			end
		end
	end
	if d.description then
		Add("head", L["Description"])
		Add("text", d.description)
	end
	local rewards = false
	local function Head() if not rewards then Add("head", L["Rewards"]) rewards = true end end
	if d.choices then
		Head() Add("dim", L["Choose one of these:"])
		for _, it in ipairs(d.choices) do Add("item", it.name or "", { item = it }) end
	end
	if d.items then
		Head() Add("dim", L["You will receive:"])
		for _, it in ipairs(d.items) do Add("item", it.name or "", { item = it }) end
	end
	if d.xp then Head() Add("text", L["%s experience"]:format(Thousands(d.xp))) end
	if d.money then Head() Add("text", QD.Coins(d.money), { raw = true }) end   -- (1.2.93: the coin icons, no "Money:" label)
	if d.rep then
		Head()
		for _, r in ipairs(d.rep) do
			Add("text", (r.amount > 0 and L["%s reputation with %s"] or L["%s reputation lost with %s"]):format(Thousands(math.abs(r.amount)), r.name or ("#" .. tostring(r.faction))))
		end
	end
	if d.learn then
		Head() Add("dim", L["You will learn:"])
		for _, n in ipairs(d.learn) do Add("text", n) end
	end
	-- the source, said once
	local src = {}
	if d.from.log then src[#src + 1] = L["your quest log"] end
	if d.from.game then src[#src + 1] = L["the game's quest data"] end
	if d.from.wowhead then src[#src + 1] = L["Wowhead (WoW Forever)"] end
	if #src > 0 then Add("dim", L["Source: %s"]:format(table.concat(src, ", ")), { gap = true }) end
	return out
end

--------------------------------------------------------------------------------
-- The window
--------------------------------------------------------------------------------

local win, shownFor
local pools = { text = {}, item = {} }
QD.pools = pools

local function Theme()
	local St = ns.Style
	return St and St.Theme and St.Theme() or { text = { 1, 0.82, 0 }, selected = { 1, 1, 1 }, dim = { 0.72, 0.63, 0.45 }, highlight = { 1, 0.85, 0.45, 0.16 } }
end

function QD.Window() return win end
function QD.ShownFor() return win and win:IsShown() and shownFor or nil end

local function Make()
	if win then return win end
	win = CreateFrame("Frame", "ValhallaQuestChainDetail", UIParent)
	win:SetFrameStrata("DIALOG")
	win:SetClampedToScreen(true)
	win:EnableMouse(true)
	win:SetSize(QD.WIDTH, QD.HEIGHT)
	local top = 0
	if ns.Look and ns.Look.Window then top = ns.Look:Window(win, L["Quest details"], function() QD.Close() end) or 0 end
	win.top = top
	win.scroll = ns.Style and ns.Style.UIScroll and ns.Style.UIScroll(win) or CreateFrame("ScrollFrame", nil, win)
	win.scroll:SetPoint("TOPLEFT", win, "TOPLEFT", QD.PAD, -top - 8)
	win.scroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -QD.PAD - 18, 10)
	win.child = CreateFrame("Frame", nil, win.scroll)
	win.child:SetSize(QD.WIDTH - 2 * QD.PAD - 18, 10)
	win.scroll:SetScrollChild(win.child)
	win:Hide()
	if type(rawget(_G, "UISpecialFrames")) == "table" then tinsert(UISpecialFrames, "ValhallaQuestChainDetail") end   -- (Escape closes it)
	return win
end

local function TextLine(i)
	local fs = pools.text[i]
	if fs then return fs end
	fs = win.child:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetJustifyH("LEFT")
	fs:SetJustifyV("TOP")
	pools.text[i] = fs
	return fs
end

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 },
	[6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 }, [8] = { 0, 0.8, 1 } }
QD.UNKNOWN_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

-- (1.2.94) an item's quality colour: the game's (C_Item.GetItemQualityColor) when it answers, else the table above; white when the quality is not known
function QD.QualityColor(q)
	local C = rawget(_G, "C_Item")
	if type(q) == "number" and C and C.GetItemQualityColor then
		local r, g, b = Call(C.GetItemQualityColor, q)
		if type(r) == "number" and type(g) == "number" and type(b) == "number" then return { r, g, b } end
	end
	return QUALITY[q or 1] or QUALITY[1]
end

-- (1.2.94) an item's name, icon and quality: what the row already has (the game's reward answer or the saved page), the rest from the
-- game's item readers by item id (client data; nil until the item is loaded). { name, icon, quality, complete }
function QD.ItemInfo(id, given)
	given = given or {}
	local C = rawget(_G, "C_Item")
	local name, icon, quality = given.name, given.icon, given.quality
	if C then
		if not name and C.GetItemNameByID then name = Call(C.GetItemNameByID, id) end
		if not icon and C.GetItemIconByID then icon = Call(C.GetItemIconByID, id) end
		if not icon and C.GetItemInfoInstant then icon = select(5, ns.Util.CallAll(C.GetItemInfoInstant, id)) end   -- (the fifth answer: itemID, type, subtype, equip slot, ICON)
		if quality == nil and C.GetItemQualityByID then quality = Whole(Call(C.GetItemQualityByID, id)) end
	end
	if not icon then icon = Call(rawget(_G, "GetItemIcon"), id) end
	if type(name) ~= "string" or name == "" then name = nil end
	if not (type(icon) == "number" or (type(icon) == "string" and icon ~= "")) then icon = nil end
	-- loaded in the client? (a name from the saved page does not make the game's tooltip data appear)
	local cached = true
	if C then
		if C.IsItemDataCachedByID then cached = Call(C.IsItemDataCachedByID, id) and true or false
		elseif C.GetItemNameByID then cached = Call(C.GetItemNameByID, id) ~= nil end
	end
	return { name = name, icon = icon, quality = quality, cached = cached, complete = (name and icon and quality ~= nil and cached) and true or false }
end

-- ask the game to load an item (C_Item.RequestLoadItemDataByID, else Item:ContinueOnItemLoad); ITEM_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED
-- repaints. Once in 30 seconds per item
local askedItem = {}
function QD.RequestItem(id)
	local now = (rawget(_G, "GetTime") and GetTime()) or 0
	if askedItem[id] and now - askedItem[id] < 30 then return false end
	askedItem[id] = now
	local C = rawget(_G, "C_Item")
	if C and C.RequestLoadItemDataByID then pcall(C.RequestLoadItemDataByID, id) return true end
	local Item = rawget(_G, "Item")
	if type(Item) == "table" and Item.CreateFromItemID then
		local ok, it = pcall(Item.CreateFromItemID, Item, id)
		if ok and type(it) == "table" and it.ContinueOnItemLoad then pcall(it.ContinueOnItemLoad, it, function() Defer("questchain:detail", QD.Refresh) end) return true end
	end
	return false
end

-- (1.2.94) the game's own item tooltip by item id (the hyperlink when this client has no SetItemByID); an item not loaded yet is asked
-- for, and the tooltip is set again when it arrives (QD.Fill, below)
function QD.ShowTip(row)
	local it = row.item
	if not (it and it.id and GameTooltip and GameTooltip.SetOwner) then return false end
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	if GameTooltip.SetItemByID then GameTooltip:SetItemByID(it.id) elseif GameTooltip.SetHyperlink then GameTooltip:SetHyperlink("item:" .. it.id) end
	if not (row.info and row.info.complete) then QD.RequestItem(it.id) end
	GameTooltip:Show()
	return true
end

local function ItemRow(i)
	local b = pools.item[i]
	if b then return b end
	b = CreateFrame("Button", nil, win.child)
	b:SetHeight(QD.ICON + 4)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetSize(QD.ICON, QD.ICON)
	b.icon:SetPoint("LEFT", 0, 0)
	b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	b.name:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
	b.name:SetPoint("RIGHT", b, "RIGHT", 0, 0)
	b.name:SetJustifyH("LEFT")
	b.name:SetWordWrap(false)
	b.hl = b:CreateTexture(nil, "HIGHLIGHT")
	b.hl:SetAllPoints()
	b.hl:SetColorTexture(1, 0.82, 0.3, 0.12)
	b:SetScript("OnEnter", function(self) QD.ShowTip(self) end)
	b:SetScript("OnLeave", function() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end)
	pools.item[i] = b
	return b
end

-- the window painted for quest id (also after a turn-in, an accept, a Look change, combat ending)
function QD.Fill()
	if not (win and shownFor) then return end
	local th = Theme()
	local d = QD.Gather(shownFor)
	local lines = QD.Lines(d)
	QD.lastData, QD.lastLines = d, lines
	local W = QD.WIDTH - 2 * QD.PAD - 18
	local y, nt, ni = 0, 0, 0
	local dim, head, text = th.dim or { 0.72, 0.63, 0.45 }, th.text or { 1, 0.82, 0 }, th.selected or { 1, 1, 1 }
	for _, ln in ipairs(lines) do
		if ln.gap then y = y - 6 end
		if ln.kind == "item" then
			ni = ni + 1
			local b = ItemRow(ni)
			b.item = ln.item
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", win.child, "TOPLEFT", 0, y)
			b:SetWidth(W)
			local it = ln.item
			-- (1.2.94) icon, name and quality colour whole: what the row has, the rest by item id; an item not loaded yet is asked for and shows
			-- the game's question mark and "Item <id>" until it arrives (repainted by ITEM_DATA_LOAD_RESULT / GET_ITEM_INFO_RECEIVED)
			local info = QD.ItemInfo(it.id, it)
			b.info = info
			if not info.complete then QD.RequestItem(it.id) end
			local q = QD.QualityColor(info.quality)
			b.name:SetText(Esc(info.name or (L["Item %d"]:format(it.id))) .. ((it.count or 1) > 1 and ("  x" .. it.count) or ""))
			b.name:SetTextColor(q[1], q[2], q[3])
			b.icon:SetTexture(info.icon or QD.UNKNOWN_ICON)
			b:Show()
			y = y - (QD.ICON + 6)
		else
			nt = nt + 1
			local fs = TextLine(nt)
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", win.child, "TOPLEFT", 0, y)
			fs:SetWidth(W)
			if ln.kind == "title" then fs:SetFontObject(GameFontNormalLarge) fs:SetTextColor(head[1], head[2], head[3])
			elseif ln.kind == "head" then fs:SetFontObject(GameFontNormal) fs:SetTextColor(head[1], head[2], head[3]) y = y - 4 fs:SetPoint("TOPLEFT", win.child, "TOPLEFT", 0, y)
			elseif ln.kind == "dim" then fs:SetFontObject(GameFontHighlightSmall) fs:SetTextColor(dim[1], dim[2], dim[3])
			else fs:SetFontObject(GameFontHighlight) fs:SetTextColor(text[1], text[2], text[3]) end
			fs:SetText(ln.raw and ln.text or Esc(ln.text))
			fs:Show()
			local h = (fs.GetStringHeight and fs:GetStringHeight()) or 14
			if type(h) ~= "number" or h < 12 then h = 14 end
			y = y - h - (ln.kind == "head" and 2 or 4)
		end
	end
	for i = nt + 1, #pools.text do pools.text[i]:Hide() end
	for i = ni + 1, #pools.item do pools.item[i]:Hide() end
	-- (1.2.94) the pointer is on an item whose data just arrived: its tooltip is set again
	local tip = rawget(_G, "GameTooltip")
	if tip and tip.GetOwner then
		local owner = Call(tip.GetOwner, tip)
		for i = 1, ni do if pools.item[i] == owner then QD.ShowTip(owner) break end end
	end
	win.child:SetHeight(-y + 8)
	QD.shownHeight = -y + 8
end

-- to the right of the chain window, its top level with the chain window's
function QD.Place()
	local chain = QC.Window()
	win:ClearAllPoints()
	if chain then win:SetPoint("TOPLEFT", chain, "TOPRIGHT", 4, 0) else win:SetPoint("CENTER") end
end

function QD.Open(questID)
	if not (QC.IsDetailOn() and QC.ShownFor() and questID) then return false end
	if QD.ShownFor() == questID then return true end   -- (the same quest again: nothing)
	Make()
	shownFor = questID
	QD.Place()
	win:Show()
	if win.scroll and win.scroll.SetVerticalScroll then win.scroll:SetVerticalScroll(0) end
	QD.Fill()
	if QC.Fill then QC.MarkPicked(questID) end
	return true
end

function QD.Close()
	shownFor = nil
	if win then win:Hide() end
	if QC.MarkPicked then QC.MarkPicked(nil) end
end
QC.CloseDetail = QD.Close

-- the chain window changed (another chain, or closed): a quest not in it closes the detail window
function QD.AfterFill(list)
	if not shownFor then return end
	for _, ln in ipairs(list or {}) do
		if ln.id == shownFor or (ln.entry and QC.HasQuest(ln.entry, shownFor)) then return end   -- (1.2.95: any version of a row's quest)
	end
	QD.Close()
end
QC.AfterFill = QD.AfterFill

function QD.Refresh()
	if shownFor and win and win:IsShown() then QD.Fill() end
end

--------------------------------------------------------------------------------
-- Events: a quest taken, done or abandoned changes its row; combat ending reads the log's own text
--------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, a1)
	if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
		if type(a1) == "number" then live[a1] = nil end
	end
	-- (1.2.93) the chain window's money total follows what the game has loaded
	if (event == "QUEST_DATA_LOAD_RESULT" or event == "PLAYER_REGEN_ENABLED") and QC.ShownFor() then Defer("questchain:money", QC.Fill) end
	if event == "QUEST_DATA_LOAD_RESULT" then
		if type(a1) == "number" then live[a1] = nil end
		if shownFor and a1 == shownFor then Defer("questchain:detail", QD.Refresh) end
		return
	end
	if event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
		if shownFor and type(a1) == "number" then
			for _, ln in ipairs(QD.lastLines or {}) do
				if ln.item and ln.item.id == a1 then Defer("questchain:detail", QD.Refresh) break end
			end
		end
		return
	end
	if not shownFor then return end
	if event == "PLAYER_REGEN_ENABLED" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" or event == "GET_ITEM_INFO_RECEIVED" then
		Defer("questchain:detail", QD.Refresh)
	end
end)
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN", "QUEST_DATA_LOAD_RESULT", "ITEM_DATA_LOAD_RESULT", "GET_ITEM_INFO_RECEIVED" }) do pcall(events.RegisterEvent, events, e) end

if ns.Style and ns.Style.OnLook then ns.Style.OnLook(function() QD.Refresh() end) end
