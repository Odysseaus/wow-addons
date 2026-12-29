-- Gold Tracker (1.2.139): a session that counts what you collect from the moment you press Start.
--   looted coin: your own CHAT_MSG_MONEY lines ("You loot ...")
--   looted items: your own CHAT_MSG_LOOT lines ("You receive loot: ..."), valued when looted at the full saved
--     Auction House price (no AH cut, Option B), else the vendor price; soulbound items at the vendor price;
--     an item with no known price is listed and adds nothing.
--   not counted: vendor sales, mail, Auction House income, trades, quest rewards, crafted items.
-- The session is saved per character and keeps running across /reload (timer from GetServerTime).
-- View: GoldFarm/TrackerView.lua

local _, ns = ...
local L = ns.L

local K = {}
ns.GoldTracker = K

local RECENT = 30

local function Safe(v)
	if ns.Safe and ns.Safe.Value then return ns.Safe.Value(v) end
	return v
end

local function Now()
	if type(GetServerTime) == "function" then
		local ok, t = pcall(GetServerTime)
		t = ok and Safe(t) or nil
		if type(t) == "number" then return t end
	end
	return time and time() or 0
end
K.Now = Now

function K.DB()
	local C = ns.GoldFarm
	local c = C and C.DB and C.DB() or nil
	if not c then
		ValhallaCharDB = ValhallaCharDB or {}
		ValhallaCharDB.goldfarm = ValhallaCharDB.goldfarm or {}
		c = ValhallaCharDB.goldfarm
	end
	local t = c.tracker
	if type(t) ~= "table" then t = {} c.tracker = t end
	if type(t.recent) ~= "table" then t.recent = {} end
	t.coin = tonumber(t.coin) or 0
	t.items = tonumber(t.items) or 0
	t.elapsed = tonumber(t.elapsed) or 0
	if type(t.groups) ~= "table" then t.groups = {} end
	for _, g in ipairs({ "herbs", "ore", "skinning", "other" }) do t.groups[g] = tonumber(t.groups[g]) or 0 end
	if t.state ~= "running" and t.state ~= "stopped" then t.state = "idle" end
	return t
end

--------------------------------------------------------------------------------
-- Gathered item lists: the client's own data (Data/Forever/Recipes.lua ns.Recipes.gather, from the
-- Forever DB2 tables): Herbalism = herbs, Mining = ores, stone and gems, Skinning = hides and leather.
--------------------------------------------------------------------------------

local gatherSets
local function GatherSets()
	if gatherSets then return gatherSets end
	local R = ns.Recipes
	if not (R and type(R.gather) == "table") then return nil end
	gatherSets = { herbs = {}, ore = {}, skinning = {} }
	for skill, key in pairs({ [182] = "herbs", [186] = "ore", [393] = "skinning" }) do
		local g = R.gather[skill]
		if g and type(g.ids) == "string" then
			for id in g.ids:gmatch("%d+") do gatherSets[key][tonumber(id)] = true end
		end
	end
	return gatherSets
end

-- "herbs" | "ore" | "skinning" | "other"
-- Item class / subclass (C_Item.GetItemInfoInstant): Trade Goods (7) subclass 9 Herb, 7 Metal & Stone,
-- 6 Leather. These subclass numbers are the ones Valhalla's own recipe bundle builder read from the
-- Forever client data (tools/recipes/build_bundle.py). The gathered lists leave out items a recipe makes
-- (Light Leather, for one), so the subclass is the main rule and the lists add anything they include.
local function ClassOf(id)
	local get = (C_Item and C_Item.GetItemInfoInstant) or _G.GetItemInfoInstant
	if type(get) ~= "function" or not id then return nil end
	local ok, _, _, _, _, _, classID, subID = pcall(get, id)
	if not ok then return nil end
	return tonumber(Safe(classID)), tonumber(Safe(subID))
end

function K.Group(id)
	if not id then return "other" end
	local classID, subID = ClassOf(id)
	if classID == 7 then
		if subID == 9 then return "herbs" end
		if subID == 7 then return "ore" end
		if subID == 6 then return "skinning" end
	elseif classID == 3 then
		return "ore"   -- gems
	end
	local sets = GatherSets()
	if sets then
		if sets.herbs[id] then return "herbs" end
		if sets.ore[id] then return "ore" end
		if sets.skinning[id] then return "skinning" end
	end
	return "other"
end

--------------------------------------------------------------------------------
-- Valuation (Option B)
--------------------------------------------------------------------------------

local function GetInfo(id)
	local get = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
	if type(get) ~= "function" then return nil end
	local ok, name, _, _, _, _, _, _, _, _, _, sell, _, _, bind = pcall(get, id)
	if not ok or name == nil then return nil end
	return { name = Safe(name), sell = tonumber(Safe(sell)), bind = tonumber(Safe(bind)) }
end

local function Icon(id)
	local get = (C_Item and C_Item.GetItemIconByID) or _G.GetItemIcon
	if type(get) ~= "function" then return nil end
	local ok, icon = pcall(get, id)
	return ok and Safe(icon) or nil
end

-- value of one unit, copper. Returns value, from ("ah" | "vendor"), or nil when no price is known.
-- full = true when the item's data is loaded (a missing price is then final, not "not loaded yet").
function K.UnitValue(id)
	local info = GetInfo(id)
	local C = ns.GoldFarm
	local vendor = info and info.sell and info.sell > 0 and info.sell or nil
	if not vendor and C and C.VendorPrice then
		local v = C.VendorPrice(id)
		if type(v) == "number" and v > 0 then vendor = v end
	end
	local soulbound = info and (info.bind == 1 or info.bind == 4) or false
	if not soulbound and C and C.AHPrice then
		local ah = C.AHPrice(id)
		if type(ah) == "number" and ah > 0 then return ah, "ah", info ~= nil, info end
	end
	if vendor then return vendor, "vendor", info ~= nil, info end
	return nil, nil, info ~= nil, info
end

--------------------------------------------------------------------------------
-- Chat line parsing (the client's own localized format strings)
--------------------------------------------------------------------------------

local function Pattern(fmt)
	if type(fmt) ~= "string" then return nil end
	local p = fmt:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
	p = p:gsub("%%%%s", "(.+)"):gsub("%%%%d", "(%%d+)")
	-- positional %1$s / %2$d
	p = p:gsub("%%%%%d%$s", "(.+)"):gsub("%%%%%d%$d", "(%%d+)")
	return "^" .. p .. "$"
end
K.Pattern = Pattern

-- 1.2.141: your own loot lines, solo and in a group. Roll wins and bonus rolls are your loot too.
-- Pushed items ("You receive item") are quest rewards, mail and trades: not counted. Created items
-- (crafting) and refunds are not counted either.
local LOOT_KEYS = {
	"LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_SELF",
	"LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE", "LOOT_ITEM_BONUS_ROLL_SELF",
	"LOOT_ROLL_YOU_WON", "LOOT_ROLL_YOU_WON_NO_SPAM_NEED", "LOOT_ROLL_YOU_WON_NO_SPAM_NEED_OFF_SPEC",
	"LOOT_ROLL_YOU_WON_NO_SPAM_GREED", "LOOT_ROLL_YOU_WON_NO_SPAM_DE", "LOOT_ROLL_YOU_WON_NO_SPAM_TRANSMOG",
}
-- coin lines: solo ("You loot ..."), group / raid share ("Your share of the loot is ..."), and the
-- guild-bank and bonus variants of both. Longest formats first so a plain format never swallows a variant.
local MONEY_KEYS = {
	"YOU_LOOT_MONEY_GUILD", "YOU_LOOT_MONEY_MOD", "YOU_LOOT_MONEY",
	"LOOT_MONEY_SPLIT_GUILD", "LOOT_MONEY_SPLIT_MOD", "LOOT_MONEY_SPLIT",
}
local lootPats, moneyPats
local function Build(keys)
	local out = {}
	for _, k in ipairs(keys) do
		local p = Pattern(_G[k])
		if p then out[#out + 1] = { pat = p, key = k } end
	end
	return out
end
local function LootPatterns()
	if not lootPats then lootPats = Build(LOOT_KEYS) end
	return lootPats
end
local function MoneyPatterns()
	if not moneyPats then moneyPats = Build(MONEY_KEYS) end
	return moneyPats
end
K.ResetPatterns = function() lootPats, moneyPats = nil, nil end

local function Clean(msg)
	if type(msg) ~= "string" then return nil end
	msg = msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	return (msg:match("^%s*(.-)%s*$"))
end

-- returns item link, count for your own loot line
function K.ParseLoot(msg)
	msg = Clean(msg)
	if not msg then return nil end
	for _, e in ipairs(LootPatterns()) do
		local a, b, c = msg:match(e.pat)
		if a then
			for _, v in ipairs({ a, b or false, c or false }) do
				if type(v) == "string" and v:find("|Hitem:", 1, true) then
					local n = 1
					-- roll lines also capture the loot-history id and the roll number: the item count is the
					-- number written right after the item link ("...|h[Name]|hx2"), otherwise 1
					if e.key:find("^LOOT_ROLL_YOU_WON") then
						local q = v:match("|h%w*(%d+)%s*$") or msg:match("|h%w*(%d+)%s*$")
						if q then n = tonumber(q) end
					else
						for _, w in ipairs({ a, b or false, c or false }) do
							if type(w) == "string" and w ~= v and tonumber(w) then n = tonumber(w) end
						end
					end
					return v, n, e.key
				end
			end
		end
	end
	return nil
end

local function CoinAmount(text, word, icon)
	if type(word) == "string" and word ~= "" then
		local n = text:match("(%d+)%s*" .. word:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
		if n then return tonumber(n) end
	end
	local n = text:match("(%d+)|TInterface\\MoneyFrame\\UI%-" .. icon .. "Icon")
	return n and tonumber(n) or nil
end

-- copper in a money text such as "1 Gold, 2 Silver, 3 Copper" (or with coin icons)
function K.ParseCoins(text)
	if type(text) ~= "string" then return nil end
	local g = CoinAmount(text, _G.GOLD, "Gold") or 0
	local s = CoinAmount(text, _G.SILVER, "Silver") or 0
	local c = CoinAmount(text, _G.COPPER, "Copper") or 0
	local total = g * 10000 + s * 100 + c
	if total <= 0 then return nil end
	return total
end

-- returns copper, format key
function K.ParseMoney(msg)
	msg = Clean(msg)
	if not msg then return nil end
	for _, e in ipairs(MoneyPatterns()) do
		local a, b = msg:match(e.pat)
		-- the guild variants capture the share first and the guild deposit second
		local text = (type(a) == "string" and a) or (type(b) == "string" and b) or nil
		if text then
			local copper = K.ParseCoins(text)
			if copper then return copper, e.key end
		end
	end
	return nil
end

--------------------------------------------------------------------------------
-- Session
--------------------------------------------------------------------------------

K.listeners = {}
function K.OnChanged(fn) K.listeners[#K.listeners + 1] = fn end
local function Changed()
	for _, fn in ipairs(K.listeners) do pcall(fn) end
end
K.Changed = Changed

function K.Elapsed()
	local t = K.DB()
	if t.state == "running" and t.startedAt then return t.elapsed + math.max(0, Now() - t.startedAt) end
	return t.elapsed
end

function K.Total()
	local t = K.DB()
	return t.coin + t.items
end

function K.PerHour()
	local e = K.Elapsed()
	if e < 60 then return nil end
	return math.floor(K.Total() * 3600 / e + 0.5)
end

-- Start begins a new count and timer
function K.Start()
	local t = K.DB()
	t.state, t.startedAt, t.elapsed = "running", Now(), 0
	t.coin, t.items, t.recent, t.unpriced = 0, 0, {}, 0
	t.groups = { herbs = 0, ore = 0, skinning = 0, other = 0 }
	t.pending = nil
	Changed()
end

function K.Stop()
	local t = K.DB()
	if t.state ~= "running" then return end
	t.elapsed = K.Elapsed()
	t.startedAt = nil
	t.state = "stopped"
	Changed()
end

function K.Reset()
	local t = K.DB()
	t.state, t.startedAt, t.elapsed = "idle", nil, 0
	t.coin, t.items, t.recent, t.unpriced = 0, 0, {}, 0
	t.groups = { herbs = 0, ore = 0, skinning = 0, other = 0 }
	t.pending = nil
	Changed()
end

local function AddRecent(t, entry)
	table.insert(t.recent, 1, entry)
	while #t.recent > RECENT do table.remove(t.recent) end
end

function K.AddCoin(copper, source)
	local t = K.DB()
	if t.state ~= "running" or not copper or copper <= 0 then return false end
	t.coin = t.coin + copper
	AddRecent(t, { kind = "coin", value = copper, at = Now(), source = source })
	Changed()
	return true
end

local function Price(t, entry)
	local value, from, loaded, info = K.UnitValue(entry.id)
	entry.name = (info and info.name) or entry.name
	entry.icon = entry.icon or Icon(entry.id)
	if value then
		entry.value, entry.from, entry.pending = value * entry.count, from, nil
		t.items = t.items + entry.value
		local g = K.Group(entry.id)
		entry.group = g
		t.groups[g] = (t.groups[g] or 0) + entry.value
		return true
	end
	if not loaded then entry.pending = true return false end
	entry.value, entry.from, entry.pending, entry.unpriced = 0, nil, nil, true
	entry.group = K.Group(entry.id)
	t.unpriced = (t.unpriced or 0) + 1
	return true
end

function K.AddItem(id, count, name)
	local t = K.DB()
	if t.state ~= "running" or not id then return false end
	local entry = { kind = "item", id = id, count = count or 1, name = name, at = Now() }
	AddRecent(t, entry)
	if not Price(t, entry) then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
	end
	Changed()
	return true
end

-- item data arrived: price the entries that were waiting
function K.RetryPending()
	local t = K.DB()
	local any = false
	for _, e in ipairs(t.recent) do
		if e.kind == "item" and e.pending then
			Price(t, e)
			any = true
		end
	end
	if any then Changed() end
end

--------------------------------------------------------------------------------
-- Loot window and the money delta (1.2.141)
-- A coin chat line can be missed (a format we don't know, a secret string). While a loot window is
-- open, and for a few seconds after, a rise in your money (PLAYER_MONEY / GetMoney) that no coin line
-- accounted for is counted as looted coin. Coin lines and the delta share one tally per window, so
-- the same coins are never counted twice, whichever arrives first.
--------------------------------------------------------------------------------

local LW = { open = false, until_ = 0, base = nil, credited = 0, deltaCounted = 0, chatCounted = 0 }
K.lootWindow = LW
local AFTER_CLOSE = 3

local function Money()
	if type(GetMoney) ~= "function" then return nil end
	local ok, m = pcall(GetMoney)
	m = ok and tonumber(Safe(m)) or nil
	return m
end
K.Money = Money

local function WindowActive()
	if LW.open then return true end
	return LW.until_ > 0 and Now() <= LW.until_
end

function K.LootOpened()
	LW.open = true
	LW.base = Money()
	LW.credited, LW.deltaCounted, LW.chatCounted = 0, 0, 0
	LW.until_ = 0
end

function K.LootClosed()
	if not LW.open then return end
	K.CheckMoneyDelta()
	LW.open = false
	LW.until_ = Now() + AFTER_CLOSE
end

-- a rise in money since the window opened, beyond what was already credited
function K.CheckMoneyDelta()
	if not WindowActive() or not LW.base then return 0 end
	local m = Money()
	if not m then return 0 end
	local rise = m - LW.base
	local extra = rise - LW.credited
	if extra > 0 and K.DB().state == "running" then
		LW.credited = LW.credited + extra
		LW.deltaCounted = LW.deltaCounted + extra
		K.AddCoin(extra, "delta")
		return extra
	end
	return 0
end

local function CreditChatCoin(copper)
	if WindowActive() then
		-- coins the delta already counted are not added again
		local already = LW.credited - LW.chatCounted
		LW.chatCounted = LW.chatCounted + copper
		local add = copper - math.max(0, math.min(copper, already))
		LW.credited = LW.credited + math.max(0, add)
		if add > 0 then K.AddCoin(add, "chat") end
		return
	end
	K.AddCoin(copper, "chat")
end

local function LogLine(list, event, msg)
	local t = K.DB()
	if type(t[list]) ~= "table" then t[list] = {} end
	local l = t[list]
	l[#l + 1] = { at = Now(), event = event, msg = type(msg) == "string" and msg:sub(1, 200) or tostring(msg), state = t.state }
	while #l > 20 do table.remove(l, 1) end
end

function K.OnLoot(msg)
	msg = Safe(msg)
	if type(msg) ~= "string" then K.NoteUnreadable("CHAT_MSG_LOOT") return end
	-- a coin line that arrives on the loot channel is still coin
	local coinLine = K.ParseMoney(msg)
	if coinLine then CreditChatCoin(coinLine) return end
	local link, n, key = K.ParseLoot(msg)
	if not link then
		-- your own lines that didn't parse are kept for the diagnostic; other players' lines are not
		if type(msg) == "string" and (msg:find("^You ") or msg:find("You won", 1, true)) then LogLine("unparsedLoot", "CHAT_MSG_LOOT", msg) end
		return
	end
	local id = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) or tonumber(link)
	local name = type(link) == "string" and link:match("%[(.-)%]") or nil
	if not id then return end
	-- a roll win is announced once by the roll and again when the item is received: count it once
	local t = K.DB()
	local isRoll = key and key:find("^LOOT_ROLL_YOU_WON") ~= nil
	local seen = K.lastItem
	if seen and seen.id == id and seen.count == (n or 1) and (seen.roll ~= isRoll) and Now() - seen.at <= 10 then
		K.lastItem = nil
		return
	end
	K.lastItem = { id = id, count = n or 1, roll = isRoll, at = Now() }
	K.AddItem(id, n or 1, name)
end

function K.OnMoney(msg)
	msg = Safe(msg)
	if type(msg) ~= "string" then K.NoteUnreadable("CHAT_MSG_MONEY") return end
	local copper = K.ParseMoney(msg)
	if copper then
		CreditChatCoin(copper)
	else
		LogLine("unparsedMoney", "CHAT_MSG_MONEY", msg)
		K.CheckMoneyDelta()
	end
end

--------------------------------------------------------------------------------
-- Diagnostic (/vgold): saved in ValhallaCharDB.goldfarm.trackerDiag, written on /reload or logout
--------------------------------------------------------------------------------

function K.NoteUnreadable(event)
	local t = K.DB()
	t.unreadable = (t.unreadable or 0) + 1
	t.lastUnreadable = event
end

function K.Diag()
	local c = ns.GoldFarm and ns.GoldFarm.DB and ns.GoldFarm.DB()
	local t = K.DB()
	local d = {
		at = date and date("%Y-%m-%d %H:%M:%S") or nil,
		version = "1.2.142",
		mini = t.mini and true or false,
		state = t.state,
		elapsed = K.Elapsed(),
		coin = t.coin,
		items = t.items,
		total = K.Total(),
		groups = { herbs = t.groups.herbs, ore = t.groups.ore, skinning = t.groups.skinning, other = t.groups.other },
		breakdown = t.breakdown and true or false,
		shown = t.shown and true or false,
		unpriced = t.unpriced or 0,
		unreadable = t.unreadable or 0,
		lastUnreadable = t.lastUnreadable,
		recent = {},
		strings = (function()
			local out = {}
			for _, k in ipairs(LOOT_KEYS) do out[k] = tostring(_G[k]) end
			for _, k in ipairs(MONEY_KEYS) do out[k] = tostring(_G[k]) end
			out.LOOT_ITEM_PUSHED_SELF = tostring(_G.LOOT_ITEM_PUSHED_SELF)
			out.LOOT_ITEM_PUSHED_SELF_MULTIPLE = tostring(_G.LOOT_ITEM_PUSHED_SELF_MULTIPLE)
			return out
		end)(),
		unparsedLoot = t.unparsedLoot or {},
		unparsedMoney = t.unparsedMoney or {},
		lootWindow = { open = LW.open, credited = LW.credited, fromChat = LW.chatCounted, fromDelta = LW.deltaCounted },
		events = K.eventCounts or {},
	}
	if ns.GoldTrackerView and ns.GoldTrackerView.LauncherDiag then
		local ok, ld = pcall(ns.GoldTrackerView.LauncherDiag)
		d.launcher = ok and ld or { error = tostring(ld) }
	end
	for i, e in ipairs(t.recent) do
		if i > 15 then break end
		d.recent[i] = { kind = e.kind, id = e.id, name = e.name, count = e.count, value = e.value, from = e.from, group = e.group,
			unpriced = e.unpriced, pending = e.pending }
	end
	if c then c.trackerDiag = d end
	if ns.Print then ns:Print(L["Gold Tracker diagnostic saved. Type /reload, then it can be read from your saved settings."]) end
	return d
end

function K.RegisterSlash()
	SlashCmdList = SlashCmdList or {}
	SLASH_VALHALLAGOLD1 = "/vgold"
	SlashCmdList.VALHALLAGOLD = function(msg)
		msg = (msg or ""):lower():match("^%s*(.-)%s*$")
		local view = ns.GoldTrackerView
		if msg == "diag" then K.Diag()
		elseif msg == "" and view then view.Toggle()
		elseif msg == "show" and view then view.Show()
		elseif msg == "hide" and view then view.Hide()
		elseif msg ~= "" and ns.Print then ns:Print(L["/vgold opens or hides the Gold Tracker. /vgold diag saves a diagnostic report."])
		end
	end
end
K.RegisterSlash()

K.EVENTS = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "GET_ITEM_INFO_RECEIVED", "LOOT_OPENED", "LOOT_CLOSED", "PLAYER_MONEY" }
function K.Enable()
	if K.events then return end
	local ev = CreateFrame("Frame")
	K.events = ev
	for _, e in ipairs(K.EVENTS) do pcall(ev.RegisterEvent, ev, e) end
	K.eventCounts = {}
	ev:SetScript("OnEvent", function(_, event, a1)
		K.eventCounts[event] = (K.eventCounts[event] or 0) + 1
		if event == "CHAT_MSG_LOOT" then K.OnLoot(a1)
		elseif event == "CHAT_MSG_MONEY" then K.OnMoney(a1)
		elseif event == "GET_ITEM_INFO_RECEIVED" then K.RetryPending()
		elseif event == "LOOT_OPENED" then K.LootOpened()
		elseif event == "LOOT_CLOSED" then K.LootClosed()
		elseif event == "PLAYER_MONEY" then K.CheckMoneyDelta() end
	end)
	K.RegisterSlash()
end
