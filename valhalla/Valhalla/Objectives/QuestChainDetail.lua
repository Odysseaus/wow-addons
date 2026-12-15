--------------------------------------------------------------------------------
-- Quest details (1.2.90): click a quest in the quest chain window (Objectives/QuestChains.lua) and a second window opens
-- to the right of it with that quest's description, objectives, requirements and rewards. A click on another quest
-- switches it; the same quest again does nothing; the X, Escape and closing the chain window close it. Setting
-- "Quest details on click" (QC.IsDetailOn, on at first; the quest log's gear menu and Valhalla's menu). The window is
-- empty until a quest is clicked: nothing is picked for you.
-- Where each fact comes from, first that has it (a field nobody has is left out, never guessed):
--   1. your quest log, for a quest that is in it: the game's own readers for the description, objectives text, reward items,
--      choose-one items, money and XP (GetQuestLogQuestText, GetNumQuestLogRewards / GetQuestLogRewardInfo, GetNumQuestLogChoices /
--      GetQuestLogChoiceInfo, GetQuestLogRewardMoney, GetQuestLogRewardXP: the readers the game's own quest panel uses, Forever's
--      Mainline/QuestInfo.lua), read through the log's selection like the game's own abandon button does (QuestMapFrame.lua,
--      QuestMapQuestOptions_AbandonQuest: C_QuestLog.GetSelectedQuest, SetSelectedQuest(id), reads, SetSelectedQuest(old)); the
--      objectives' progress by C_QuestLog.GetQuestObjectives(questID) (no selection);
--   2. Data/Forever/QuestDetails.lua: Wowhead WoW Forever's quest pages, read on the box (tools/questchains/build_details.py);
--      nothing is fetched while you play;
--   3. the chain data's own order: the quest before it in the chain.
-- In combat nothing is selected (the game's quest panel and tracker follow the selection): the shipped data shows, the log's own
-- text is read when combat ends (CombatQueue's gate, ns.Util.Defer). Nothing here writes to a game frame or calls a protected function.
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

function QD.Count()
	local data = ns.QuestDetailData
	local n = 0
	if type(data) == "table" and type(data.q) == "table" then for _ in pairs(data.q) do n = n + 1 end end
	return n
end

--------------------------------------------------------------------------------
-- The quest log: select, read, put the selection back (never in combat)
--------------------------------------------------------------------------------

local live = {}   -- questID -> what the log said (kept: a quest's text does not change)
QD.live = live

local function Global(name) local f = rawget(_G, name) return type(f) == "function" and f or nil end

local function Reward(infoFn, count)
	local out = {}
	if not infoFn then return out end
	for i = 1, count or 0 do
		local name, _, n, quality, _, itemID = ns.Util.CallAll(infoFn, i)
		if type(itemID) == "number" and itemID > 0 then
			out[#out + 1] = { id = itemID, count = Whole(n) or 1, quality = Whole(quality), name = type(name) == "string" and name ~= "" and name or nil }
		end
	end
	return out
end

-- the quest's own text and rewards: {description, objectives, items, choices, xp, money}; nil when it is not in the log
-- or the log says nothing; false when combat holds it back
function QD.ReadLog(id)
	if not QC.InLog(id) then return nil end
	if live[id] then return live[id] end
	if InCombat() then return false end
	local C = rawget(_G, "C_QuestLog")
	if not (C and C.SetSelectedQuest and C.GetSelectedQuest) then return nil end
	local t = {}
	QD.reading = true
	local prev = Call(C.GetSelectedQuest)
	local ok = pcall(C.SetSelectedQuest, id)
	if ok then
		local desc, obj = Call(Global("GetQuestLogQuestText"))
		if type(desc) == "string" and Trim(desc) ~= "" then t.description = Trim(desc) end
		if type(obj) == "string" and Trim(obj) ~= "" then t.objectives = Trim(obj) end
		t.items = Reward(Global("GetQuestLogRewardInfo"), Whole(Call(Global("GetNumQuestLogRewards"))))
		t.choices = Reward(Global("GetQuestLogChoiceInfo"), Whole(Call(Global("GetNumQuestLogChoices"))))
		local money, xp = Whole(Call(Global("GetQuestLogRewardMoney"))), Whole(Call(Global("GetQuestLogRewardXP")))
		if money and money > 0 then t.money = money end
		if xp and xp > 0 then t.xp = xp end
	end
	pcall(C.SetSelectedQuest, (type(prev) == "number" and prev) or 0)
	QD.reading = false
	if not ok then return nil end
	if #t.items == 0 then t.items = nil end
	if #t.choices == 0 then t.choices = nil end
	if t.description or t.objectives or t.items or t.choices or t.money or t.xp then live[id] = t return t end
	return nil
end

-- the log's objectives with their progress (no selection)
function QD.Progress(id)
	local C = rawget(_G, "C_QuestLog")
	if not (C and C.GetQuestObjectives and QC.InLog(id)) then return nil end
	local list = Call(C.GetQuestObjectives, id)
	if type(list) ~= "table" then return nil end
	local out = {}
	for _, o in ipairs(list) do
		if type(o) == "table" and type(o.text) == "string" and o.text ~= "" then out[#out + 1] = { text = o.text, done = o.finished and true or false } end
	end
	return #out > 0 and out or nil
end

local function LogLevel(id)
	local C = rawget(_G, "C_QuestLog")
	if not (C and C.GetLogIndexForQuestID and C.GetInfo) then return nil end
	local idx = Call(C.GetLogIndexForQuestID, id)
	local info = idx and Call(C.GetInfo, idx)
	return type(info) == "table" and Whole(info.level) or nil
end

--------------------------------------------------------------------------------
-- What the window shows: the log first, then the shipped data
--------------------------------------------------------------------------------

local function Pick(a, b) if a ~= nil then return a end return b end

-- the line of the chain this quest is on (its name, its step, the quest before it)
function QD.ChainInfo(id)
	local entry = QC.Of(id)
	if not entry then return nil end
	local steps = entry.chain.steps
	local step = steps[entry.step]
	local name
	if step and step.id == id then name = step.name
	elseif step then for _, a in ipairs(step.alt or {}) do if a.id == id then name = a.name end end end
	local prev = steps[entry.step - 1]
	return { name = name or "", step = entry.step, steps = #steps, opt = step and step.opt, alt = entry.alt, prev = prev and prev.name or nil, prevID = prev and prev.id or nil }
end

-- every field with its source: { name, level, ..., from = { log = true, wowhead = true }, waiting = true (combat) }
function QD.Gather(id)
	local info = QD.ChainInfo(id)
	local st = QD.Static(id)
	local lv = QD.ReadLog(id)
	local d = { id = id, chain = info, from = {}, inLog = QC.InLog(id), done = QC.Done(id) }
	if lv == false then d.waiting = true lv = nil end
	local function Take(field, a, b)
		local v = Pick(a, b)
		if v ~= nil then d[field] = v end
		if a ~= nil then d.from.log = true elseif b ~= nil then d.from.wowhead = true end
	end
	Take("description", lv and lv.description, st and st.description)
	Take("objectives", lv and lv.objectives, st and st.objectives)
	Take("items", lv and lv.items, st and st.items)
	Take("choices", lv and lv.choices, st and st.choices)
	Take("xp", lv and lv.xp, st and st.xp)
	Take("money", lv and lv.money, st and st.money)
	Take("level", d.inLog and LogLevel(id) or nil, st and st.level)
	for _, k in ipairs({ "lines", "minLevel", "type", "race", "class", "start", "finish", "zone", "rep", "learn" }) do
		if st and st[k] ~= nil then d[k] = st[k] d.from.wowhead = true end
	end
	d.progress = QD.Progress(id)
	d.known = d.from.log or d.from.wowhead or false
	return d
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
	if not d.known and not d.progress then Add("text", L["Not known yet: no details are saved for this quest."]) end
	-- requirements
	local req = {}
	if d.level then req[#req + 1] = L["Level %d"]:format(d.level) end
	if d.minLevel then req[#req + 1] = L["Requires level %d"]:format(d.minLevel) end
	if d.type then req[#req + 1] = L["Type: %s"]:format(d.type) end
	if d.race then req[#req + 1] = L["Race: %s"]:format(d.race) end
	if d.class then req[#req + 1] = L["Class: %s"]:format(d.class) end
	if c and c.opt then req[#req + 1] = L["Optional quest"] end
	if c and c.prev then req[#req + 1] = L["After: %s"]:format(c.prev) end
	if d.start then req[#req + 1] = L["Starts: %s"]:format(Names(d.start)) end
	if d.finish then req[#req + 1] = L["Ends: %s"]:format(Names(d.finish)) end
	if d.zone then req[#req + 1] = d.zone end
	if #req > 0 then
		Add("head", L["Requirements"])
		for _, r in ipairs(req) do Add("text", r) end
	end
	if d.objectives or d.lines or d.progress then
		Add("head", L["Objectives"])
		if d.objectives then Add("text", d.objectives) end
		if d.progress then
			for _, o in ipairs(d.progress) do Add(o.done and "dim" or "text", o.text) end
		elseif d.lines then
			for _, r in ipairs(d.lines) do Add("text", r) end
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
	if d.money then Head() Add("text", L["Money: %s"]:format(QD.Money(d.money))) end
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

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 } }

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
	b:SetScript("OnEnter", function(self)
		local it = self.item
		if not (it and it.id and GameTooltip and GameTooltip.SetOwner) then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetHyperlink then GameTooltip:SetHyperlink("item:" .. it.id) elseif GameTooltip.SetItemByID then GameTooltip:SetItemByID(it.id) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end)
	pools.item[i] = b
	return b
end

local function IconOf(id)
	local C = rawget(_G, "C_Item")
	if not (C and C.GetItemInfoInstant) then return nil end
	local _, _, _, _, icon = Call(C.GetItemInfoInstant, id)
	return icon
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
			local q = QUALITY[it.quality or 1] or QUALITY[1]
			b.name:SetText(Esc(it.name or (L["Item %d"]:format(it.id))) .. ((it.count or 1) > 1 and ("  x" .. it.count) or ""))
			b.name:SetTextColor(q[1], q[2], q[3])
			local icon = IconOf(it.id)
			if icon then b.icon:SetTexture(icon) else b.icon:SetColorTexture(0.2, 0.2, 0.2, 1) end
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
			fs:SetText(Esc(ln.text))
			fs:Show()
			local h = (fs.GetStringHeight and fs:GetStringHeight()) or 14
			if type(h) ~= "number" or h < 12 then h = 14 end
			y = y - h - (ln.kind == "head" and 2 or 4)
		end
	end
	for i = nt + 1, #pools.text do pools.text[i]:Hide() end
	for i = ni + 1, #pools.item do pools.item[i]:Hide() end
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
	for _, ln in ipairs(list or {}) do if ln.id == shownFor then return end end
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
	if QD.reading then return end
	if event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" then
		if type(a1) == "number" then live[a1] = nil end
	end
	if not shownFor then return end
	if event == "PLAYER_REGEN_ENABLED" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" or event == "QUEST_TURNED_IN" or event == "GET_ITEM_INFO_RECEIVED" then
		Defer("questchain:detail", QD.Refresh)
	end
end)
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do pcall(events.RegisterEvent, events, e) end

if ns.Style and ns.Style.OnLook then ns.Style.OnLook(function() QD.Refresh() end) end
