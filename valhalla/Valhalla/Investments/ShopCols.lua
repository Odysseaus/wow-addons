--------------------------------------------------------------------------------
-- Shopping List columns (1.2.96; 1.2.97: Cost to Make is Cost/Single, plus Cost/Stack = 20 x Cost/Single): Single, Stack, Cost/Single, Cost/Stack, on the item lines of every saved list on
-- Investments > Shopping List (Views.lua). The AH side window and the builder's draft rows are unchanged.
--
-- Single: the price of 1: the AH's lowest buyout per unit from your scans (Scan.Lowest, the house shown in
--   AH Market, the same as the item tooltip's AH line). "-" when no scan saw it listed.
-- Stack: 20 x Single (as Craft's Per stack counts 20 items).
-- Cost to Make: only for an item a recipe makes. Every recipe in the data (bundled IDs, or a profession's
--   list as its window gave it), known or not: each reagent at the cheaper of the AH's lowest and a vendor
--   you've visited (Craft's C.Unit), all counted as bought (bags and bank ignored), no breakdown of crafted
--   reagents; one craft's reagents over how many it makes. Of the recipes whose reagents are all priced, the
--   cheapest. "-" when no recipe makes it, or none has every reagent priced.
-- The recipe index (output item -> recipes) is built once per session, a little each frame, from
-- C_TradeSkillUI.GetRecipeSchematic through Craft's C.Resolve (cached there). Craft.lua is only read.
--------------------------------------------------------------------------------

local _, ns = ...
local mod = ns:GetModule("invest")
local I = mod and mod.I
if not I then return end
local L = ns.L
local K = {}
I.ShopCols = K

K.STACK = 20
K.BUDGET = 8          -- ms a frame while the index builds
K.EVERY = 20          -- recipes between looks at the clock

local function S() return I.Scan end
local function C() return I.Craft end
local function House() return I.Market and I.Market.House() or "Alliance" end
local MS = ns.Util and ns.Util.MS or function() return 0 end

local function Money(c)
	if S() and S().Money then return S().Money(c) end
	return tostring(c)
end

--------------------------------------------------------------------------------
-- Recipe index
--------------------------------------------------------------------------------

K.index, K.building = nil, nil

local function Signature()
	local parts = {}
	for _, p in ipairs(C() and C().Professions() or {}) do parts[#parts + 1] = tostring(p.key) .. ":" .. #p.ids end
	return table.concat(parts, ",")
end

local function Finish(job)
	K.index, K.indexSig = job.map, job.sig
	K.building = nil
	if K.driver then K.driver:SetScript("OnUpdate", nil) end
	I.Changed()
end

local function Step(job)
	local start = MS()
	while job.pi <= #job.profs do
		local ids = job.profs[job.pi].ids
		while job.ri <= #ids do
			local sch = C().Resolve(ids[job.ri])
			if sch and sch.out and not sch.skip then
				local list = job.map[sch.out]
				if not list then list = {} job.map[sch.out] = list end
				local dup = false
				for _, s in ipairs(list) do if s.id == sch.id then dup = true break end end
				if not dup then list[#list + 1] = sch end
			end
			job.ri = job.ri + 1
			job.n = job.n + 1
			if job.n % K.EVERY == 0 and MS() - start > K.BUDGET then return false end
		end
		job.pi, job.ri = job.pi + 1, 1
	end
	return true
end

-- starts the index (or keeps the one built); true when it's ready
function K.Ensure()
	if not C() then return false end
	local sig = Signature()
	if K.index and K.indexSig == sig then return true end
	if K.building and K.building.sig == sig then return false end
	local job = { map = {}, sig = sig, profs = C().Professions(), pi = 1, ri = 1, n = 0 }
	K.building = job
	if CreateFrame and C_Timer then
		if not K.driver then K.driver = CreateFrame("Frame") end
		K.driver:SetScript("OnUpdate", function()
			if K.building ~= job then K.driver:SetScript("OnUpdate", nil) return end
			if Step(job) then Finish(job) end
		end)
		return false
	end
	while not Step(job) do end   -- (no frames: all at once)
	K.index, K.indexSig, K.building = job.map, job.sig, nil
	return true
end

-- finishes a build still running (tests)
function K.Finish()
	local job = K.building
	if not job then return K.index ~= nil end
	while not Step(job) do end
	K.index, K.indexSig, K.building = job.map, job.sig, nil
	if K.driver then K.driver:SetScript("OnUpdate", nil) end
	return true
end

function K.Ready() return K.index ~= nil and K.building == nil and K.indexSig == Signature() end

--------------------------------------------------------------------------------
-- Values
--------------------------------------------------------------------------------

-- { single, singleWhy, stack, make, makeWhy, recipe, recipes } (copper; nil = unknown, shown "-")
function K.Values(id)
	local v = { id = id }
	local house = House()
	local low, c = S().Lowest(house, id)
	if low then v.single = low
	elseif c then v.singleWhy = L["none listed at your last scan of the %s Auction House"]:format(house)
	else v.singleWhy = L["not seen in your scans of the %s Auction House"]:format(house) end
	if v.single then v.stack = K.STACK * v.single end

	if not K.Ensure() and not K.index then
		v.makeWhy = L["still reading the recipes"]
		return v
	end
	local recipes = K.index[id]
	if not recipes or #recipes == 0 then
		v.makeWhy = L["not crafted by any recipe Valhalla knows"]
		return v
	end
	v.recipes = #recipes
	local best, missingAny = nil, {}
	for _, sch in ipairs(recipes) do
		local cost, missing, parts = 0, {}, {}
		for _, r in ipairs(sch.reagents) do
			local unit, src = C().Unit(house, r.id)
			if unit then cost = cost + r.n * unit else missing[#missing + 1] = r.id end
			parts[#parts + 1] = { id = r.id, n = r.n, unit = unit, src = src }
		end
		if #missing == 0 then
			local q = tonumber(sch.qty) or 1
			if q <= 0 then q = 1 end
			local each = cost / q
			if not best or each < best.each then best = { each = each, sch = sch, parts = parts } end
		else
			for _, m in ipairs(missing) do missingAny[#missingAny + 1] = m end
		end
	end
	if best then
		v.make, v.recipe, v.parts = best.each, best.sch, best.parts
		v.makeStack = K.STACK * v.make   -- (1.2.97) Cost/Stack
	else
		local names, seen = {}, {}
		for _, m in ipairs(missingAny) do
			if not seen[m] then seen[m] = true names[#names + 1] = I.ItemName and I.ItemName(m) or ("Item #" .. m) end
		end
		v.makeWhy = L["no AH or vendor price for %s"]:format(table.concat(names, ", "))
	end
	return v
end

function K.Text(c) return c and Money(c) or "-" end

-- the row tooltip's lines
function K.Lines(id)
	local v = K.Values(id)
	local house = House()
	local out = {}
	if v.single then
		local _, c = S().Lowest(house, id)
		out[#out + 1] = L["Single: %s (AH lowest, %s)"]:format(Money(v.single), house) .. (c and S().Age and (", " .. S().Age(c.t)) or "")
		out[#out + 1] = L["Stack: 20 x Single = %s"]:format(Money(v.stack))
	else
		out[#out + 1] = L["Single: - (%s)"]:format(v.singleWhy or "?")
		out[#out + 1] = L["Stack: - (no Single price)"]
	end
	if v.make then
		local sch = v.recipe
		local s = L["Cost/Single: %s"]:format(Money(v.make))
		if v.recipes and v.recipes > 1 then s = s .. " " .. L["(the cheapest of %d recipes)"]:format(v.recipes) end
		out[#out + 1] = s
		out[#out + 1] = L["Cost/Stack: 20 x Cost/Single = %s"]:format(Money(v.makeStack))
		for _, p in ipairs(v.parts or {}) do
			local nm = I.ItemName and I.ItemName(p.id) or ("Item #" .. p.id)
			out[#out + 1] = ("  %d x %s: %s %s"):format(p.n, nm, Money(p.unit), p.src == "vendor" and L["(vendor)"] or L["(AH)"])
		end
		if sch and (tonumber(sch.qty) or 1) ~= 1 then
			out[#out + 1] = L["  one craft makes %s: per item"]:format(tostring(sch.qty))
		end
		out[#out + 1] = L["  all reagents as bought (bags and bank ignored)"]
	else
		out[#out + 1] = L["Cost/Single: - (%s)"]:format(v.makeWhy or "?")
	end
	if not v.make then out[#out + 1] = L["Cost/Stack: - (no Cost/Single)"] end
	return out
end

-- (1.2.97) the column titles' hover text
K.HEAD_TIP = {
	single = L["The lowest Auction House price for 1, from your scans."],
	stack = L["20 x Single."],
	make = L["What it costs to craft 1 when every reagent is bought, at the cheaper of the Auction House and a vendor you've visited. Bags and bank are ignored. '-' when no recipe makes it or a reagent has no price."],
	makeStack = L["20 x Cost/Single."],
}

return K
