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

local lootPats, moneyPats
local function LootPatterns()
	if lootPats then return lootPats end
	lootPats = {}
	-- multiple first: "You receive loot: %sx%d." also fits the single pattern otherwise
	-- pushed / created items (quest rewards, crafting) are not counted
	for _, f in ipairs({ _G.LOOT_ITEM_SELF_MULTIPLE, _G.LOOT_ITEM_SELF }) do
		local p = Pattern(f)
		if p then lootPats[#lootPats + 1] = p end
	end
	return lootPats
end
local function MoneyPatterns()
	if moneyPats then return moneyPats end
	moneyPats = {}
	for _, f in ipairs({ _G.YOU_LOOT_MONEY, _G.LOOT_MONEY_SPLIT }) do
		local p = Pattern(f)
		if p then moneyPats[#moneyPats + 1] = p end
	end
	return moneyPats
end

-- returns item link, count for your own loot line
function K.ParseLoot(msg)
	if type(msg) ~= "string" then return nil end
	for _, p in ipairs(LootPatterns()) do
		local a, b = msg:match(p)
		if a then
			if type(a) == "string" and a:find("|H", 1, true) then return a, tonumber(b) or 1 end
			if type(b) == "string" and b:find("|H", 1, true) then return b, tonumber(a) or 1 end
			return a, tonumber(b) or 1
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

function K.ParseMoney(msg)
	if type(msg) ~= "string" then return nil end
	for _, p in ipairs(MoneyPatterns()) do
		local a, b = msg:match(p)
		local text = (type(a) == "string" and a) or (type(b) == "string" and b) or nil
		if text then return K.ParseCoins(text) end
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

function K.AddCoin(copper)
	local t = K.DB()
	if t.state ~= "running" or not copper or copper <= 0 then return false end
	t.coin = t.coin + copper
	AddRecent(t, { kind = "coin", value = copper, at = Now() })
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

function K.OnLoot(msg)
	msg = Safe(msg)
	if type(msg) ~= "string" then K.NoteUnreadable("CHAT_MSG_LOOT") return end
	local link, n = K.ParseLoot(msg)
	if not link then return end
	local id = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) or tonumber(link)
	local name = type(link) == "string" and link:match("%[(.-)%]") or nil
	if not id then return end
	K.AddItem(id, n or 1, name)
end

function K.OnMoney(msg)
	msg = Safe(msg)
	if type(msg) ~= "string" then K.NoteUnreadable("CHAT_MSG_MONEY") return end
	local copper = K.ParseMoney(msg)
	if copper then K.AddCoin(copper) end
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
		version = "1.2.140",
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
		strings = {
			LOOT_ITEM_SELF = tostring(_G.LOOT_ITEM_SELF), LOOT_ITEM_SELF_MULTIPLE = tostring(_G.LOOT_ITEM_SELF_MULTIPLE),
			LOOT_ITEM_PUSHED_SELF = tostring(_G.LOOT_ITEM_PUSHED_SELF), LOOT_ITEM_PUSHED_SELF_MULTIPLE = tostring(_G.LOOT_ITEM_PUSHED_SELF_MULTIPLE),
			YOU_LOOT_MONEY = tostring(_G.YOU_LOOT_MONEY), LOOT_MONEY_SPLIT = tostring(_G.LOOT_MONEY_SPLIT),
		},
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

K.EVENTS = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "GET_ITEM_INFO_RECEIVED" }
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
		elseif event == "GET_ITEM_INFO_RECEIVED" then K.RetryPending() end
	end)
	K.RegisterSlash()
end
