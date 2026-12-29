-- Gold Farm core (1.2.131): your character (level, class, faction, professions and skill ranks),
-- the farm list filtered and sorted for it, live vendor / Auction House prices for target drops,
-- Shift-click drop links into chat, Pin on Map, and favorites.
-- Data: Data/Forever/GoldFarms.lua. View: GoldFarm/View.lua.

local _, ns = ...
local L = ns.L

local spec = {
	defaults = { enabled = true },
	charDefaults = { favorites = {} },
}
local mod = ns:NewModule("goldfarm", spec)

local C = {}
ns.GoldFarm = C
C.mod = mod

local function G() return ns.GoldFarms end
C.Data = G

function C.DB()
	if not mod.char then
		ValhallaCharDB = ValhallaCharDB or {}
		ValhallaCharDB.goldfarm = ValhallaCharDB.goldfarm or {}
		mod.char = ValhallaCharDB.goldfarm
	end
	local c = mod.char
	if type(c.favorites) ~= "table" then c.favorites = {} end
	return c
end

local function Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if not ok then return nil end
	return a, b, c, d, e
end

--------------------------------------------------------------------------------
-- Your character
--------------------------------------------------------------------------------

-- professions: { [key] = rank } from WoW Forever's skill list. C_SkillInfo.GetSkillLineInfoByID
-- (by skill line ID) first, then GetNumSkillLines / GetSkillLineInfo by name (GetProfessions is not
-- in Forever 1.60.1's API list).
function C.Professions()
	local out = {}
	local data = G()
	if not data then return out end
	local byID = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
	if type(byID) == "function" then
		for _, p in ipairs(data.PROFESSIONS) do
			local ok, info = pcall(byID, p.id)
			if ok and type(info) == "table" and type(info.rank) == "number" and info.rank > 0 then
				out[p.key] = info.rank
			end
		end
	end
	if not next(out) and type(GetNumSkillLines) == "function" and type(GetSkillLineInfo) == "function" then
		local byName = {}
		for _, p in ipairs(data.PROFESSIONS) do byName[p.name:lower()] = p.key end
		for i = 1, (Call(GetNumSkillLines) or 0) do
			local a, header, _, rank = GetSkillLineInfo(i)
			if type(a) == "table" then   -- (a client that answers with the skill line's table)
				header, rank = a.isHeader, a.skillLevel or a.rank
				a = a.name
			end
			local key = a and not header and byName[tostring(a):lower()]
			if key then out[key] = tonumber(rank) or 1 end
		end
	end
	return out
end

function C.ProfessionInfo(key)
	local data = G()
	for _, p in ipairs(data and data.PROFESSIONS or {}) do if p.key == key then return p end end
end

-- { level, class, classFile, faction, profs = { [key] = rank } }
function C.Player()
	local level = tonumber(Call(UnitLevel, "player")) or 1
	local class, classFile = Call(UnitClass, "player")
	local faction = Call(UnitFactionGroup, "player")
	return { level = level, class = class or "", classFile = classFile, faction = faction, profs = C.Professions() }
end

-- the bracket key for a player level
function C.BracketFor(level)
	local data = G()
	level = tonumber(level) or 1
	for _, b in ipairs(data.BRACKETS) do
		if level >= b.min and level <= b.max then return b.key end
	end
	return "60"
end

--------------------------------------------------------------------------------
-- Filtering and sorting
--------------------------------------------------------------------------------

C.SORTS = {
	{ key = "best", label = "Best for my level" },
	{ key = "value", label = "Value" },
	{ key = "name", label = "Name" },
	{ key = "level", label = "Level" },
}
C.KINDS = { open = "Open World", dungeon = "Dungeon", profession = "Profession", weekly = "Weekly" }
local TIER_RANK = { high = 1, medium = 2, varies = 3, low = 4, ah = 5 }

function C.Farm(key)
	for _, f in ipairs(G().FARMS) do if f.key == key then return f end end
end

local function HasProf(player, key)
	return player and player.profs and player.profs[key] ~= nil
end

-- can this character do the farm now? level in range (or any-level profession farm), faction ok,
-- and a needed profession known (and its skill reached, when the farm names one)
function C.CanDo(f, player)
	if f.faction and player.faction and f.faction ~= player.faction then return false end
	if f.profReq and not HasProf(player, f.profReq) then return false end
	if f.skill and f.profReq and (player.profs[f.profReq] or 0) < f.skill then return false end
	if f.pmin and player.level < f.pmin then return false end
	if f.pmax and player.level > f.pmax and not f.profReq then return false end
	return true
end

-- does the farm suit the player's level bracket? (profession farms with no level range: yes)
function C.ForMyLevel(f, player)
	if f.faction and player.faction and f.faction ~= player.faction then return false end
	if f.pmin and player.level < f.pmin then return false end
	if f.pmax and player.level > f.pmax then return false end
	-- a profession farm only when you have that profession (and its skill, when the farm names one)
	if f.profReq and not HasProf(player, f.profReq) then return false end
	if f.skill and f.profReq and (player.profs[f.profReq] or 0) < f.skill then return false end
	return true
end

local function MatchesProfession(f, key)
	if not key then return true end
	if f.profReq == key then return true end
	for _, p in ipairs(f.profs or {}) do if p == key then return true end end
	if f.gathering and (key == "herbalism" or key == "mining" or key == "skinning") then return true end
	return false
end
C.MatchesProfession = MatchesProfession

local function MatchesSearch(f, q)
	if not q or q == "" then return true end
	q = q:lower()
	local parts = { f.name, f.zone, f.place, f.mobs, C.KINDS[f.kind] }
	for _, d in ipairs(f.drops or {}) do
		local it = G().ITEMS[d[1]]
		if it then parts[#parts + 1] = it.n end
	end
	for _, p in ipairs(f.profs or {}) do parts[#parts + 1] = p end
	for _, s in ipairs(parts) do
		if s and tostring(s):lower():find(q, 1, true) then return true end
	end
	return false
end

-- filter = { mode = "mine" | "profs" | "all", kind = nil | "open" | "dungeon" | "profession" | "weekly",
--            bracket = nil | bracket key, profession = nil | profession key, search = "", favorites = bool }
function C.List(filter, player, sort)
	filter = filter or {}
	player = player or C.Player()
	local out = {}
	for _, f in ipairs(G().FARMS) do
		local keep = true
		local mode = filter.mode or "mine"
		-- (1.2.133) For my level always applies when lit; a chosen bracket narrows it further
		if mode == "mine" then
			keep = C.ForMyLevel(f, player)
		elseif mode == "profs" then
			keep = false
			for key in pairs(player.profs or {}) do if MatchesProfession(f, key) then keep = true break end end
			if keep and f.faction and player.faction and f.faction ~= player.faction then keep = false end
		end
		if keep and filter.bracket and filter.bracket ~= "all" then
			-- a chosen bracket: farms of that bracket, plus any-level profession farms
			if f.bracket ~= filter.bracket and f.bracket ~= "all" then keep = false end
			if f.faction and player.faction and f.faction ~= player.faction then keep = false end
		end
		if keep and f.faction and player.faction and f.faction ~= player.faction then keep = false end
		if keep and filter.kind and f.kind ~= filter.kind then keep = false end
		if keep and filter.profession and not MatchesProfession(f, filter.profession) then keep = false end
		if keep and filter.favorites and not C.IsFavorite(f.key) then keep = false end
		if keep and not MatchesSearch(f, filter.search) then keep = false end
		if keep then out[#out + 1] = f end
	end
	sort = sort or "best"
	local order = {}
	for i, f in ipairs(G().FARMS) do order[f.key] = i end
	table.sort(out, function(a, b)
		if sort == "name" then
			if a.name ~= b.name then return a.name < b.name end
		elseif sort == "level" then
			local la, lb = a.pmin or 0, b.pmin or 0
			if la ~= lb then return la < lb end
		elseif sort == "value" then
			local ta, tb = TIER_RANK[a.tier] or 9, TIER_RANK[b.tier] or 9
			if ta ~= tb then return ta < tb end
		else -- best: what you can do now first, then value, then the data order
			local ca, cb = C.CanDo(a, player) and 0 or 1, C.CanDo(b, player) and 0 or 1
			if ca ~= cb then return ca < cb end
			local ta, tb = TIER_RANK[a.tier] or 9, TIER_RANK[b.tier] or 9
			if ta ~= tb then return ta < tb end
		end
		return order[a.key] < order[b.key]
	end)
	return out
end

--------------------------------------------------------------------------------
-- Favorites
--------------------------------------------------------------------------------

function C.IsFavorite(key) return C.DB().favorites[key] == true end
function C.ToggleFavorite(key)
	local fav = C.DB().favorites
	fav[key] = not fav[key] or nil
	return fav[key] == true
end

--------------------------------------------------------------------------------
-- Prices: vendor sell price (the game's, else the bundled Wowhead Forever price) and the lowest
-- price from your own Valhalla Auction House scans
--------------------------------------------------------------------------------

function C.VendorPrice(id)
	local get = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
	if type(get) == "function" then
		local ok, name, _, _, _, _, _, _, _, _, _, sell = pcall(get, id)
		if ok and name ~= nil and type(sell) == "number" and sell > 0 then return sell, "game" end
	end
	local it = G().ITEMS[id]
	if it and it.sell then return it.sell, "bundled" end
	return nil
end

-- (1.2.136) the auction house Investments' AH Market shows: the house picked with its buttons, else the last one
-- visited or scanned, else Alliance (Market.House, the one shared accessor). Gold Farm reads that same house's
-- stored lowest price, so an item's AH price and its age match Investments.
function C.AHHouse()
	local inv = ns.Invest
	local M = inv and inv.Market
	if M and type(M.House) == "function" then
		local ok, h = pcall(M.House)
		if ok and type(h) == "string" and h ~= "" then return h end
	end
	return (inv and inv.S and inv.S.marketHouse) or "Alliance"
end

function C.AHPrice(id)
	local inv = ns.Invest
	local S = inv and inv.Scan
	if not S or type(S.Lowest) ~= "function" then return nil end
	local house = C.AHHouse()
	local ok, low = pcall(S.Lowest, house, id)
	if ok and type(low) == "number" and low > 0 then return low, house end
	return nil
end

-- every item Gold Farm shows or prices: G.ITEMS, the farms' drop rows, and the estimate drops, craft
-- materials, craft outputs and tools. Used by quick scans (Investments/Scan.lua S.Interest).
function C.ItemIDs()
	local g = G()
	local seen, out = {}, {}
	local function Add(id)
		id = tonumber(id)
		if id and id > 0 and not seen[id] then seen[id] = true out[#out + 1] = id end
	end
	for id in pairs(g and g.ITEMS or {}) do Add(id) end
	for _, f in ipairs(g and g.FARMS or {}) do
		for _, d in ipairs(f.drops or {}) do if type(d) == "table" then Add(d[1]) end end
	end
	for _, e in pairs(g and g.EST or {}) do
		if type(e) == "table" then
			for _, m in ipairs(e.mobs or {}) do
				for _, d in ipairs(m.drops or {}) do if type(d) == "table" then Add(d[1]) end end
			end
			if type(e.out) == "table" then Add(e.out[1]) end
			for _, m in ipairs(e.mats or {}) do if type(m) == "table" then Add(m[1]) end end
			Add(e.tool)
		end
	end
	table.sort(out)
	return out
end

-- copper as text: "1g 23s 45c" (zero coins left out)
function C.Money(c)
	if type(c) ~= "number" then return "-" end
	c = math.floor(c + 0.5)
	local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = "|cffffd700" .. g .. "g|r" end
	if s > 0 then parts[#parts + 1] = "|cffc7c7cf" .. s .. "s|r" end
	if k > 0 or #parts == 0 then parts[#parts + 1] = "|cffeda55f" .. k .. "c|r" end
	return table.concat(parts, " ")
end

-- 1.2.138: a target drop's price with the game's coin icons (the textures GetCoinTextureString uses).
-- Same rounding, colours and zero rules as C.Money; gold/hr and the other estimates keep C.Money's text.
function C.MoneyCoins(c)
	if type(c) ~= "number" then return "-" end
	c = math.floor(c + 0.5)
	local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
	local parts = {}
	if g > 0 then parts[#parts + 1] = "|cffffd700" .. g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:11:11:1:0|t|r" end
	if s > 0 then parts[#parts + 1] = "|cffc7c7cf" .. s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:11:11:1:0|t|r" end
	if k > 0 or #parts == 0 then parts[#parts + 1] = "|cffeda55f" .. k .. "|TInterface\\MoneyFrame\\UI-CopperIcon:11:11:1:0|t|r" end
	return table.concat(parts, " ")
end

--------------------------------------------------------------------------------
-- Shift-click a drop into chat (the Gear Tracker 1.2.129 way)
--------------------------------------------------------------------------------

local QUALITY_HEX = { [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" }

local function IsItemLink(link)
	return type(link) == "string" and link:find("|Hitem:", 1, true) ~= nil
end

function C.ItemLink(id)
	local CI = rawget(_G, "C_Item")
	local link
	if CI and CI.GetItemInfo then local ok, _, l = pcall(CI.GetItemInfo, id) if ok then link = l end end
	if not IsItemLink(link) and rawget(_G, "GetItemInfo") then local ok, _, l = pcall(GetItemInfo, id) if ok then link = l end end
	if IsItemLink(link) then return link end
	local it = G().ITEMS[id]
	if not it then return nil end
	return "|c" .. (QUALITY_HEX[it.q or 1] or QUALITY_HEX[1]) .. "|Hitem:" .. tostring(id) .. "::::::::|h[" .. it.n .. "]|h|r"
end

function C.ShiftHeld()
	local imc = rawget(_G, "IsModifiedClick")
	if type(imc) == "function" then local ok, v = pcall(imc, "CHATLINK") if ok and v then return true end end
	local sk = rawget(_G, "IsShiftKeyDown")
	if type(sk) == "function" then local ok, v = pcall(sk) if ok and v then return true end end
	return false
end

-- true when Shift was held (the click is a chat link and does nothing else)
function C.HandleShiftClick(id)
	if not C.ShiftHeld() then return false end
	local link = id and C.ItemLink(id)
	if not link then return true end
	local insert = (rawget(_G, "ChatFrameUtil") and ChatFrameUtil.InsertLink) or rawget(_G, "ChatEdit_InsertLink")
	if type(insert) == "function" then
		local ok, took = pcall(insert, link)
		if ok and took then return true end
	end
	local hmi = rawget(_G, "HandleModifiedItemClick")
	if type(hmi) == "function" then pcall(hmi, link) end
	return true
end

--------------------------------------------------------------------------------
-- Pin on Map: a listed /way point becomes Valhalla's waypoint (Blizzard's + TomTom's) and the map
-- goes there; a farm without a listed point opens its zone's map; a farm with no zone says so.
--------------------------------------------------------------------------------

function C.Pin(f, which)
	if not f then return false, "nofarm" end
	local wm = ns:GetModule("worldmap")
	local tabs = ns.Invest and ns.Invest.Tabs
	local x, y = f.x, f.y
	if which and f.pins and f.pins[which] then x, y = f.pins[which][1], f.pins[which][2] end
	if not f.map then return false, "nomap" end
	if tabs and tabs.Select then tabs.Select("map") end
	if x and y then
		if wm and wm.TrackPoint then
			wm.TrackPoint(f.map, x, y, f.name)
			if wm.ShowNow and wm.ToWorld then
				local S = ns.MapStitch
				local u, v
				if S and S.Rect and S.Rect(f.map) then
					local ok
					ok, u, v = pcall(wm.ToWorld, f.map, x, y)
				end
				if u then pcall(wm.ShowNow, u, v, 6) end
			end
			return true, "waypoint"
		end
		return false, "nomap"
	end
	local S = ns.MapStitch
	if wm and wm.ShowNow and S and S.Rect then
		local l, r, t, b = S.Rect(f.map)
		if l then pcall(wm.ShowNow, (l + r) / 2, (t + b) / 2, 3) return true, "zone" end
	end
	return true, "zone"
end

--------------------------------------------------------------------------------
-- (1.2.134) Gold per hour estimates. Inputs: G.EST in Data/Forever/GoldFarms.lua.
--   live: kills/hr x (coin per kill + sum of chance x average stack x value(item)), per timed mob;
--         the farm's range is the lowest to highest mob value.
--   value(item) = the higher of the vendor price and the lowest AH buyout from your scans x (1 - cut)
--         of the house that price is on. No scan price: vendor price. Neither: left out and counted.
--------------------------------------------------------------------------------

local function Scan()
	local inv = ns.Invest
	return inv and inv.Scan or nil
end

-- price of one unit, copper. Returns copper, from ("ah" | "vendor"), t (scan time), missing (true)
function C.ItemValue(id, vendorHint)
	local vendor = C.VendorPrice(id)
	if not vendor and type(vendorHint) == "number" and vendorHint > 0 then vendor = vendorHint end
	local ah, house = C.AHPrice(id)
	local net, t
	if ah then
		local S = Scan()
		local cut = (S and S.Cut and S.Cut(house)) or (house == "Neutral" and 0.15 or 0.05)
		net = ah * (1 - cut)
		local c = S and S.Cur and S.Cur(house, id)
		t = c and c.t or nil
	end
	if net and net > (vendor or 0) then return net, "ah", t, false end
	if vendor then return vendor, "vendor", nil, false end
	if net then return net, "ah", t, false end
	return nil, nil, nil, true
end

-- what a unit costs to buy for a craft: the lowest AH buyout from your scans (a vendor sell price is not a buy price)
local function BuyCost(id)
	local ah, house = C.AHPrice(id)
	if ah then
		local S = Scan()
		local c = S and S.Cur and S.Cur(house, id)
		return ah, "ah", c and c.t or nil
	end
	return nil
end

local function MobCopperPerHour(m, acc)
	local per = m.coin or 0
	for _, d in ipairs(m.drops or {}) do
		local v, from, t, missing = C.ItemValue(d[1], d[4])
		if missing then acc.missing[d[1]] = true
		else
			per = per + (d[2] / 100) * (d[3] or 1) * v
			if from == "ah" then acc.ah = true if t and (not acc.oldest or t < acc.oldest) then acc.oldest = t end end
		end
	end
	return (m.kph or 0) * per
end

-- estimate for a farm key. Always returns a table: kind, plus the numbers for display.
function C.Estimate(key)
	local G = G()
	local e = G.EST and G.EST[key]
	if not e then return { kind = "none", key = key, missing = "no estimate data for this farm" } end
	local r = { kind = e.kind, key = key, source = e.source, note = e.note, reported = e.reported, basis = e.basis }
	if e.kind == "live" then
		local acc = { missing = {}, ah = false }
		local lo, hi, n = nil, nil, 0
		local mobs = {}
		for _, m in ipairs(e.mobs or {}) do
			local v = MobCopperPerHour(m, acc)
			n = n + 1
			mobs[#mobs + 1] = { name = m.name, copper = v }
			if not lo or v < lo then lo = v end
			if not hi or v > hi then hi = v end
		end
		r.min, r.max, r.mobCount, r.mobs = lo or 0, hi or 0, n, mobs
		local miss = 0
		for _ in pairs(acc.missing) do miss = miss + 1 end
		r.missingCount = miss
		r.usedAH = acc.ah
		r.vendorOnly = not acc.ah
		r.oldest = acc.oldest
		local S = Scan()
		r.ageText = (acc.oldest and S and S.Age) and S.Age(acc.oldest) or nil
	elseif e.kind == "fixed" then
		r.min, r.max = e.min * 10000, e.max * 10000
	elseif e.kind == "week" then
		r.gold = e.gold
	elseif e.kind == "craft" then
		local acc = { ah = false }
		local outV, from, t, missOut = C.ItemValue(e.out[1])
		local cost, miss = 0, {}
		for _, mt in ipairs(e.mats) do
			local c, cf, ct = BuyCost(mt[1])
			if not c then miss[#miss + 1] = mt[1] else
				cost = cost + c * mt[2]
				acc.ah = true if ct and (not acc.oldest or ct < acc.oldest) then acc.oldest = ct end
			end
		end
		if missOut then miss[#miss + 1] = e.out[1] end
		if from == "ah" then acc.ah = true if t and (not acc.oldest or t < acc.oldest) then acc.oldest = t end end
		r.missingCount = #miss
		if #miss == 0 then r.profit = outV * e.out[2] - cost end
		r.usedAH = acc.ah
		r.vendorOnly = not acc.ah
		local S = Scan()
		r.ageText = (acc.oldest and S and S.Age) and S.Age(acc.oldest) or nil
		r.out, r.mats = e.out, e.mats
	elseif e.kind == "none" then
		r.missing = e.missing
	end
	return r
end

local function Whole(c) return math.floor(c / 10000 + 0.5) end

-- one copper amount as display text: whole gold from 1g up, silver under 1g (copper under 1s), never 0 for a nonzero value
function C.EstAmount(c)
	c = math.abs(c or 0)
	if c >= 10000 then return tostring(Whole(c)) .. " gold" end
	if c >= 100 then
		local s = math.floor(c / 100 + 0.5)
		if s < 1 then s = 1 end
		return tostring(s) .. " silver"
	end
	if c > 0 then return tostring(math.max(1, math.floor(c + 0.5))) .. " copper" end
	return "0"
end

local function RangeAmount(lo, hi)
	if lo < 10000 and hi >= 10000 then return C.EstAmount(lo) .. "-" .. C.EstAmount(hi) end
	if lo >= 10000 and hi >= 10000 then
		local a, b = Whole(lo), Whole(hi)
		if a < 1 then a = 1 end
		if b < 1 then b = 1 end
		if a == b then return a .. " gold" end
		return a .. "-" .. b .. " gold"
	end
	if hi < 10000 then
		local a, b = C.EstAmount(lo), C.EstAmount(hi)
		if a == b then return a end
		-- same unit: "40-60 silver"
		local ua, na = a:match("^(%d+) (%a+)$")
		local ub, nb = b:match("^(%d+) (%a+)$")
		if nb and na == nb then return ua .. "-" .. ub .. " " .. na end
		return a .. "-" .. b
	end
	return C.EstAmount(lo) .. "-" .. C.EstAmount(hi)
end

-- display strings: main (detail badge), short (list row), lines (small text under the badge)
function C.EstimateText(key)
	local r = C.Estimate(key)
	local out = { kind = r.kind, est = r }
	local lines = {}
	if r.kind == "live" or r.kind == "fixed" then
		local amt = RangeAmount(r.min, r.max)
		local tag = "(est.)"
		out.main = "~" .. amt .. "/hr " .. tag
		local shortAmt
		if r.min >= 10000 or r.max >= 10000 then
			local a, b = math.max(1, Whole(r.min)), math.max(1, Whole(r.max))
			shortAmt = (a == b) and (a .. "g") or (a .. "-" .. b .. "g")
			if r.max < 10000 then shortAmt = a .. "g" end
			if r.min < 10000 then shortAmt = C.EstAmount(r.min):gsub(" silver", "s"):gsub(" copper", "c") .. "-" .. b .. "g" end
		else
			shortAmt = amt:gsub(" silver", "s"):gsub(" copper", "c")
		end
		out.short = "~" .. shortAmt .. "/hr est."
		if r.kind == "fixed" and r.basis == "reported" then out.short = "~" .. shortAmt .. "/hr reported" end
		if r.kind == "live" then
			if r.vendorOnly then lines[#lines + 1] = "vendor prices only (no scan price for these drops)"
			elseif r.ageText then lines[#lines + 1] = "scan prices from " .. r.ageText end
			if r.missingCount and r.missingCount > 0 then
				lines[#lines + 1] = r.missingCount .. (r.missingCount == 1 and " drop" or " drops") .. " with no known price left out"
			end
			if r.mobCount and r.mobCount > 1 and Whole(r.min) ~= Whole(r.max) then
				lines[#lines + 1] = "range across " .. r.mobCount .. " timed mobs"
			end
		else
			if r.basis == "reported" then lines[#lines + 1] = "player reported" end
			if r.note then lines[#lines + 1] = r.note end
		end
	elseif r.kind == "week" then
		out.main = "~" .. r.gold .. " gold per week (est.)"
		out.short = "~" .. r.gold .. "g/week est."
		lines[#lines + 1] = "weekly reward, average"
	elseif r.kind == "craft" then
		if r.profit then
			local sign = r.profit < 0 and "-" or ""
			out.main = sign .. C.EstAmount(r.profit) .. " profit per craft (est.)"
			local a
			if math.abs(r.profit) >= 10000 then a = Whole(math.abs(r.profit)) .. "g" else a = C.EstAmount(r.profit):gsub(" silver", "s"):gsub(" copper", "c") end
			out.short = sign .. a .. "/craft est."
		else
			out.main = "Per craft: needs scan prices"
			out.short = "per craft: scan needed"
		end
		if r.profit then
			if r.ageText then lines[#lines + 1] = "scan prices from " .. r.ageText end
		else
			lines[#lines + 1] = "needs your Auction House scan price for the materials" .. (r.usedAH and "" or " and the crafted item")
		end
		lines[#lines + 1] = "material cost against the sale price after the Auction House cut"
	elseif r.kind == "none" then
		out.main = "No reliable estimate yet"
		out.short = "no est. yet"
		if r.missing then lines[#lines + 1] = "Missing: " .. r.missing end
	end
	if r.reported then lines[#lines + 1] = r.reported.text end
	out.lines = lines
	return out
end

--------------------------------------------------------------------------------
-- Live refresh: level up, profession skill changes
--------------------------------------------------------------------------------

C.listeners = {}
function C.OnChanged(fn) C.listeners[#C.listeners + 1] = fn end
function C.Notify(event)
	C.lastEvent = event
	for _, fn in ipairs(C.listeners) do pcall(fn, event) end
end

C.EVENTS = { "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED", "PLAYER_ENTERING_WORLD", "GET_ITEM_INFO_RECEIVED" }
function C.Enable()
	if C.events then return end
	local ev = CreateFrame("Frame")
	C.events = ev
	for _, e in ipairs(C.EVENTS) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", function(_, event) C.Notify(event) end)
end

function mod:OnEnable()
	C.DB()
	C.Enable()
	if ns.GoldTrackerView and ns.GoldTrackerView.Init then ns.GoldTrackerView.Init() end   -- (1.2.139)
end
