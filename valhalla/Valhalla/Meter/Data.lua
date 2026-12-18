-- Valhalla 1.2.88: the Threat & DPS Meter's data (Meter/). No frames here: the box's tests drive it.
-- Threat: UnitDetailedThreatSituation(unit, mob) for each group member and your pet, on your target (or, when that is
-- not a hostile, your focus, then your mouseover). DPS: the game's own C_DamageMeter sessions (Current / Overall).
-- The combat log is not used (C_CombatLog.IsCombatLogRestricted is true on WoW Forever).
-- Secret values (issecretvalue): never compared or added; they go straight to SetValue / SetText.
local _, ns = ...

local D = {}
ns.MeterData = D

-- 1.2.103: pets/minions as their own rows (ValhallaDB.meter.petRows, set by Core before collecting). Off: folded, as in 1.2.98.
D.petRows = false

local function IsSecret(v)
	return type(issecretvalue) == "function" and issecretvalue(v) and true or false
end
D.IsSecret = IsSecret

D.MELEE_PULL, D.RANGED_PULL = 110, 130
-- classes that fight at range (pull at 130%); every other class pulls at 110% (melee) when the game gives no ratio
D.RANGED = { MAGE = true, WARLOCK = true, PRIEST = true, HUNTER = true }

--------------------------------------------------------------------------------
-- threat scale: on WoW Forever rawThreat is already in threat points (a tank on a fresh pull shows about 1,700), so
-- it is shown as is. (1.2.88's first build divided it by 100 - once - as the retail docs describe, which showed 17.)
--------------------------------------------------------------------------------
D.THREAT_DIVISOR = 1
function D.ThreatDivisor() return D.THREAT_DIVISOR end

function D.Reset() end

-- which mob the Threat tab reads: target, else focus, else mouseover (a living hostile only)
local MOB_UNITS = { "target", "focus", "mouseover" }
function D.ThreatMob()
	for i = 1, #MOB_UNITS do
		local u = MOB_UNITS[i]
		if UnitExists(u) and UnitCanAttack("player", u) and not (UnitIsDead and UnitIsDead(u)) then return u end
	end
	return nil
end

--------------------------------------------------------------------------------
-- the group's unit tokens, in one reused list (raid: raid1..N; party: player, party1..N; solo: player) plus your pet
--------------------------------------------------------------------------------
local units = {}
local RAID, PARTY = {}, {}
for i = 1, 40 do RAID[i] = "raid" .. i end
for i = 1, 4 do PARTY[i] = "party" .. i end

function D.GroupUnits()
	local n = 0
	local members = (GetNumGroupMembers and GetNumGroupMembers()) or 0
	if IsInRaid and IsInRaid() then
		for i = 1, math.min(members, 40) do n = n + 1 units[n] = RAID[i] end
	else
		n = n + 1 units[n] = "player"
		if IsInGroup and IsInGroup() then
			for i = 1, math.min(math.max(members - 1, 0), 4) do n = n + 1 units[n] = PARTY[i] end
		end
	end
	n = n + 1 units[n] = "pet"
	for i = n + 1, #units do units[i] = nil end
	return units, n
end

-- anyone in the group (or you) in combat
function D.GroupInCombat()
	if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
	local list, n = D.GroupUnits()
	for i = 1, n do
		local u = list[i]
		-- 1.2.118: your pet counts too (it was skipped since 1.2.88), so a pet or minion fighting alone keeps the meter up
		if UnitExists(u) and UnitAffectingCombat(u) then return true end
	end
	-- 1.2.118: and every group member's pet (partyNpet, raidNpet)
	for _, x in ipairs(D.PetUnits()) do
		if UnitExists(x.pet) and UnitAffectingCombat(x.pet) then return true end
	end
	return false
end

--------------------------------------------------------------------------------
-- entries: pooled tables, refilled in place (no new tables while the meter runs)
--------------------------------------------------------------------------------
local function Pool()
	return { list = {}, spare = {}, n = 0 }
end

local function Take(p, i)
	local e = p.spare[i]
	if not e then e = {} p.spare[i] = e end
	for k in pairs(e) do e[k] = nil end
	p.list[i] = e
	return e
end

local function Trim(p, n)
	for i = n + 1, #p.list do p.list[i] = nil end
	p.n = n
end

D.threat = Pool()
D.dps = Pool()

--------------------------------------------------------------------------------
-- 1.2.98: only the current group. The game's Overall session keeps everyone who fought since its last reset, past
-- group members included. DPS rows are kept only for you, your current party or raid, and their pets (a pet row
-- matches its owner's pet by GUID or name; pet damage the game adds to the owner stays with the owner). Match by
-- GUID, else by name. A hidden ("secret") GUID or name is never compared: that row stays. The session is only read.
--------------------------------------------------------------------------------
local groupGuids, groupNames = {}, {}
local function AddUnit(u)
	if not UnitExists(u) then return end
	local g = UnitGUID and UnitGUID(u)
	if g ~= nil and not IsSecret(g) then groupGuids[g] = true end
	local nm = UnitName and UnitName(u)
	if nm ~= nil and not IsSecret(nm) and nm ~= "" then groupNames[nm] = true end
end
-- true: in the group; false: not; nil: can't tell (hidden values), keep the row
function D.InGroup(s)
	if s.isLocalPlayer then return true end
	local g, nm = s.sourceGUID, s.name
	local gSecret, nSecret = IsSecret(g), IsSecret(nm)
	if g ~= nil and not gSecret and groupGuids[g] then return true end
	if nm ~= nil and not nSecret then
		if groupNames[nm] then return true end
		local short = type(nm) == "string" and nm:match("^([^%-]+)%-")
		if short and groupNames[short] then return true end
	end
	if (g == nil or gSecret) and (nm == nil or nSecret) then return nil end
	return false
end
-- 1.2.98: the current group's pets, each with its owner: pet GUID / pet name -> { owner, class }
local petByGuid, petByName = {}, {}
local petSources = {}
D.petByGuid, D.petByName = petByGuid, petByName
local function AddPet(owner, pu)
	if not UnitExists(pu) then return end
	local oname = UnitName(owner)
	if oname ~= nil and IsSecret(oname) then oname = nil end
	local _, oclass = UnitClass(owner)
	local info = { owner = oname, class = oclass or "WARRIOR", unit = pu, ownerUnit = owner }
	local g = UnitGUID and UnitGUID(pu)
	if g ~= nil and not IsSecret(g) then petByGuid[g] = info end
	local nm = UnitName(pu)
	if nm ~= nil and not IsSecret(nm) and nm ~= "" and petByName[nm] == nil then petByName[nm] = info end
end
function D.PetUnits()
	local out = {}
	local list, count = D.GroupUnits()
	for i = 1, count do
		local u = list[i]
		if u ~= "pet" and UnitExists(u) then out[#out + 1] = { owner = u, pet = (u == "player") and "pet" or (u .. "pet") } end
	end
	return out
end
function D.GroupSets()
	for k in pairs(groupGuids) do groupGuids[k] = nil end
	for k in pairs(groupNames) do groupNames[k] = nil end
	for k in pairs(petByGuid) do petByGuid[k] = nil end
	for k in pairs(petByName) do petByName[k] = nil end
	local list, count = D.GroupUnits()
	for i = 1, count do
		local u = list[i]
		AddUnit(u)
		if u ~= "pet" then AddUnit(u .. "pet") end
	end
	AddUnit("pet")
	for _, x in ipairs(D.PetUnits()) do AddPet(x.owner, x.pet) end
	return groupGuids, groupNames
end
-- the owner info if this source is a current group pet (by GUID, else by name), else nil
function D.PetOwner(s)
	local g, nm = s.sourceGUID, s.name
	if g ~= nil and not IsSecret(g) and petByGuid[g] then return petByGuid[g] end
	if nm ~= nil and not IsSecret(nm) then
		if petByName[nm] then return petByName[nm] end
		local short = type(nm) == "string" and nm:match("^([^%-]+)%-")
		if short and petByName[short] then return petByName[short] end
	end
	return nil
end


-- highest first; secret rows (no number to compare) go last in roster order; ties by name
local function ByValue(a, b)
	if a.secret ~= b.secret then return not a.secret end
	if not a.secret and a.value ~= b.value then return a.value > b.value end
	if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) < (b.order or 0) end
	return (a.name or "") < (b.name or "")
end
D.ByValue = ByValue

-- threat order: the scaled threat % (the tank = 100%, whoever reaches 100% pulls), the tank first on a tie, then the
-- raw threat; secret rows go last in roster order
local function ByThreat(a, b)
	if a.secret ~= b.secret then return not a.secret end
	if not a.secret then
		if a.pct ~= b.pct then return a.pct > b.pct end
		if (a.isTanking and true or false) ~= (b.isTanking and true or false) then return a.isTanking and true or false end
		if a.value ~= b.value then return a.value > b.value end
	end
	if (a.order or 0) ~= (b.order or 0) then return (a.order or 0) < (b.order or 0) end
	return (a.name or "") < (b.name or "")
end
D.ByThreat = ByThreat

local seen = {}
function D.CollectThreat()
	local p = D.threat
	local mob = D.ThreatMob()
	p.mob = mob
	p.folded = nil   -- 1.2.118
	p.pull = nil
	if not mob then Trim(p, 0) return p end
	for k in pairs(seen) do seen[k] = nil end
	local list, count = D.GroupUnits()
	local petOf = nil
	-- 1.2.98: players only on Threat: no pet rows (your pet and group pets are left out; pets are folded into their owner, 1.2.118)
	local tUnits, tCount = {}, 0
	for i = 1, count do
		if list[i] ~= "pet" then tCount = tCount + 1 tUnits[tCount] = list[i] end
	end
	-- 1.2.103: pet rows on: every current group member's pet (pet, partyNpet, raidNpet) that exists gets its own row,
	-- "Wolf (Vaelan)", with the pet's own threat from UnitDetailedThreatSituation. Nothing is added to the owner.
	if D.petRows then
		D.GroupSets()
		petOf = {}
		for _, x in ipairs(D.PetUnits()) do
			local pu = x.pet
			if UnitExists(pu) then
				tCount = tCount + 1 tUnits[tCount] = pu
				local oname = UnitName(x.owner)
				if oname ~= nil and IsSecret(oname) then oname = nil end
				local _, oclass = UnitClass(x.owner)
				petOf[pu] = { owner = oname, class = oclass or "WARRIOR" }
			end
		end
	end
	list, count = tUnits, tCount
	local n = 0
	for i = 1, count do
		local u = list[i]
		if UnitExists(u) then
			local guid = UnitGUID(u)
			if IsSecret(guid) then guid = nil end
			if not (guid and seen[guid]) then
				if guid then seen[guid] = true end
				local isTanking, status, scaled, rawPct, rawThreat = UnitDetailedThreatSituation(u, mob)
				if isTanking ~= nil or rawThreat ~= nil or rawPct ~= nil then
					n = n + 1
					local e = Take(p, n)
					e.unit, e.order, e.name = u, i, UnitName(u)
					local _, class = UnitClass(u)
					local po = petOf and petOf[u]
					if po then
						e.isPet = true
						e.class = po.class
						local pn = UnitName(u)
						if pn ~= nil and IsSecret(pn) then pn = nil end
						e.name = (pn or "?") .. " (" .. (po.owner or "?") .. ")"
					else
						e.isPet = false
						e.class = class or "WARRIOR"
					end
					local me = (u == "player")
					if not me and not po and u ~= "pet" and UnitIsUnit then
						local same = UnitIsUnit(u, "player")
						me = (not IsSecret(same)) and same and true or false
					end
					e.isPlayer = me
					if IsSecret(rawThreat) or IsSecret(scaled) or IsSecret(isTanking) then
						-- passed through untouched to the bar and the text
						e.secret, e.value, e.pct = true, 0, 0
						e.rawSecret, e.pctSecret = rawThreat, scaled
					else
						e.secret = false
						e.isTanking = isTanking and true or false
						e.status = status or 0
						e.value = (type(rawThreat) == "number") and rawThreat / D.ThreatDivisor() or 0
						-- shown and sorted by the scaled %: the tank is 100%, and 100% is where anyone pulls aggro
						-- (rawPercentage is against the tank and, for the tank, against the next one: 255% and the like)
						e.pct = (type(scaled) == "number") and scaled or 0
						e.rawPct = (not IsSecret(rawPct) and type(rawPct) == "number") and rawPct or nil
						if e.isPlayer and type(scaled) == "number" and scaled > 0 and e.rawPct and e.rawPct > 0 and not e.isTanking then
							-- scaledPercentage is rawPercentage against what pulls aggro at your range: 110% melee, 130% range
							local ratio = e.rawPct / scaled * 100
							p.pull = (ratio >= 120) and D.RANGED_PULL or D.MELEE_PULL
						end
					end
				end
			end
		end
	end
	-- 1.2.118: pet rows off: each group pet's or minion's threat counts in its owner's row, as pet damage does on the DPS
	-- tab. If the owner has no row yet (the pet attacked before its owner), a row under the owner's name is made with the
	-- pet's threat. Hidden numbers can't be added: a hidden pet is left out, and a hidden owner row stays as it is; if the
	-- owner has no row and the pet's numbers are hidden, the owner's row gets them untouched.
	if not D.petRows then
		for _, x in ipairs(D.PetUnits()) do
			local pu, ou = x.pet, x.owner
			if UnitExists(pu) then
				local isTanking, status, scaled, rawPct, rawThreat = UnitDetailedThreatSituation(pu, mob)
				if isTanking ~= nil or rawThreat ~= nil or rawPct ~= nil then
					local owner
					for k = 1, n do if p.list[k].unit == ou then owner = p.list[k] break end end
					local petSecret = IsSecret(rawThreat) or IsSecret(scaled) or IsSecret(isTanking) or IsSecret(rawPct)
					if owner then
						if not owner.secret and not petSecret and type(rawThreat) == "number" and type(owner.value) == "number" then
							owner.value = owner.value + rawThreat / D.ThreatDivisor()
							owner.petFolded = true
							p.folded = true
						end
					else
						n = n + 1
						local e = Take(p, n)
						e.unit, e.order, e.name = ou, count + n, UnitName(ou)
						if e.name ~= nil and IsSecret(e.name) then e.name = nil end
						local _, class = UnitClass(ou)
						e.isPet = false
						e.class = class or "WARRIOR"
						local me = (ou == "player")
						if not me and UnitIsUnit then
							local same = UnitIsUnit(ou, "player")
							me = (not IsSecret(same)) and same and true or false
						end
						e.isPlayer = me
						if petSecret then
							e.secret, e.value, e.pct = true, 0, 0
							e.rawSecret, e.pctSecret = rawThreat, scaled
						else
							e.secret = false
							e.isTanking = isTanking and true or false
							e.status = status or 0
							e.value = (type(rawThreat) == "number") and rawThreat / D.ThreatDivisor() or 0
							e.pct = (type(scaled) == "number") and scaled or 0
							e.rawPct = (type(rawPct) == "number") and rawPct or nil
							e.fromPet = true
						end
					end
				end
			end
		end
	end
	-- 1.2.119: pet rows on: a player whose pet or minion has a threat row, but who has no threat row of their own (the
	-- game gave no threat for them), still gets their own row, at 0, beside the pet's row. Nothing from the pet is added.
	if D.petRows and petOf then
		for _, x in ipairs(D.PetUnits()) do
			local ou, pu = x.owner, x.pet
			local hasOwner, petShown = false, false
			for k = 1, n do
				if p.list[k].unit == ou then hasOwner = true end
				if p.list[k].unit == pu and p.list[k].isPet then petShown = true end
			end
			if not hasOwner and petShown and UnitExists(ou) then
				n = n + 1
				local e = Take(p, n)
				e.unit, e.order, e.name = ou, count + n, UnitName(ou)
				local _, class = UnitClass(ou)
				e.isPet = false
				e.class = class or "WARRIOR"
				local me = (ou == "player")
				if not me and UnitIsUnit then
					local same = UnitIsUnit(ou, "player")
					me = (not IsSecret(same)) and same and true or false
				end
				e.isPlayer = me
				e.secret = false
				e.isTanking, e.status, e.value, e.pct = false, 0, 0, 0
				e.zeroRow = true
			end
		end
	end
	Trim(p, n)
	-- 1.2.118: a row that now holds its pet's threat no longer matches the game's scaled %: every plain row's % is
	-- recalculated from the raw threat, the highest counts as 100% (the existing method below)
	if p.folded then
		local top = 0
		for i = 1, n do local e = p.list[i] if not e.secret and e.value > top then top = e.value end end
		if top > 0 then
			for i = 1, n do local e = p.list[i] if not e.secret then e.pct = e.value / top * 100 end end
		end
		p.folded = nil
	end
	if n > 1 then table.sort(p.list, ByThreat) end
	-- no scaled % from the game (nobody tanked yet, all 0): the highest raw threat counts as 100%, the rest against it
	if n > 0 and not p.list[1].secret and p.list[1].pct <= 0 then
		local top = 0
		for i = 1, n do local e = p.list[i] if not e.secret and e.value > top then top = e.value end end
		if top > 0 then
			for i = 1, n do local e = p.list[i] if not e.secret then e.pct = e.value / top * 100 end end
			table.sort(p.list, ByThreat)
		end
	end
	if not p.pull then
		local _, myClass = UnitClass("player")
		p.pull = D.RANGED[myClass or ""] and D.RANGED_PULL or D.MELEE_PULL
	end
	return p
end

--------------------------------------------------------------------------------
-- DPS from C_DamageMeter (Enum values fall back to the documented numbers)
--------------------------------------------------------------------------------
local function TypeEnum(name, fallback)
	local e = Enum and Enum.DamageMeterType
	return (e and e[name]) or fallback
end
local function SessionEnum(name, fallback)
	local e = Enum and Enum.DamageMeterSessionType
	return (e and e[name]) or fallback
end
function D.SessionType(which)
	if which == "overall" then return SessionEnum("Overall", 0) end
	return SessionEnum("Current", 1)
end

function D.DamageMeterReady()
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return false end
	if C_DamageMeter.IsDamageMeterAvailable then
		local ok, yes = pcall(C_DamageMeter.IsDamageMeterAvailable)
		return ok and yes and true or false
	end
	return true
end

function D.CollectDPS(which)
	local p = D.dps
	p.total, p.max, p.duration, p.groupDps, p.myRank = nil, nil, nil, nil, nil
	p.session = which
	if not D.DamageMeterReady() then Trim(p, 0) p.unavailable = true return p end
	p.unavailable = nil
	local st = D.SessionType(which)
	local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, st, TypeEnum("DamageDone", 0))
	if not ok or type(session) ~= "table" then Trim(p, 0) return p end
	p.total, p.max = session.totalAmount, session.maxAmount
	local okD, dur = pcall(C_DamageMeter.GetSessionDurationSeconds, st)
	if okD then p.duration = dur end
	if p.duration == nil then p.duration = session.durationSeconds end
	local n, dropped = 0, 0
	local sources = session.combatSources or {}
	for k = #petSources, 1, -1 do petSources[k] = nil end
	D.GroupSets()
	for i = 1, #sources do
		local s = sources[i]
		local pet = (not s.isLocalPlayer) and D.PetOwner(s) or nil
		if pet then
			petSources[#petSources + 1] = { s = s, pet = pet }
		elseif D.InGroup(s) == false then
			dropped = dropped + 1
		else
			n = n + 1
			local e = Take(p, n)
			e.order, e.rank = i, i
			e.name, e.class = s.name, s.classFilename or "WARRIOR"
			e.guid = (s.sourceGUID ~= nil and not IsSecret(s.sourceGUID)) and s.sourceGUID or nil
			e.isPlayer = s.isLocalPlayer and true or false
			e.amount, e.perSec = s.totalAmount, s.amountPerSecond
			if IsSecret(s.totalAmount) then
				e.secret, e.value = true, 0
			else
				e.value = s.totalAmount or 0
			end
			if e.isPlayer then p.myRank = i end
		end
	end
	Trim(p, n)
	p.dropped = dropped
	-- the game hands sources in its own order (highest first); sort only when every amount is a plain number
	local plain = not IsSecret(p.total)
	for i = 1, n do if p.list[i].secret then plain = false end end
	-- 1.2.98: pets fold into their owner. Pet damage the game lists inside the owner's breakdown (isPet spells) is
	-- already in the owner's row. A pet the game lists as its own source is added to its owner's row (a new owner row
	-- if the owner has none), so it counts once. Hidden numbers can't be added: such a pet source is left out.
	-- 1.2.120: pet rows on also while the numbers are hidden (in combat): a pet the game lists as its own source gets
	-- its own row with its hidden numbers passed through, instead of being folded and possibly dropped
	if D.petRows then
		-- 1.2.103: pet rows on, numbers readable: separate pet sources become their own rows, and pet/minion damage the
		-- game folded into an owner is split out of the owner's breakdown. Anything that can't be split stays with the owner.
		n = D.PetRows(p, n, st)
		n = D.EnsureOwnerRows(p, n)
	else
		n = D.MergePets(p, n)
	end
	plain = not IsSecret(p.total)
	for i = 1, n do if p.list[i].secret then plain = false end end
	if plain and n > 1 then table.sort(p.list, ByValue) for i = 1, n do p.list[i].rank = i if p.list[i].isPlayer then p.myRank = i end end end
	-- 1.2.98: the footer follows the selected view (Current: this fight; Overall: the Overall session): the group total
	-- is the sum of ALL current-group rows, pets included, not just the 8 the meter can show. Hidden numbers (combat)
	-- can't be added: the session total stays.
	if plain then
		local sum, top = 0, 0
		for i = 1, n do
			local v = p.list[i].value or 0
			sum = sum + v
			if v > top then top = v end
		end
		p.total, p.max = sum, top
	end
	-- group DPS: total / time when both are plain numbers, else the game's own Dps session total (passed through)
	if plain and type(p.total) == "number" and type(p.duration) == "number" and not IsSecret(p.duration) and p.duration > 0 then
		p.groupDps = p.total / p.duration
	elseif dropped > 0 and not plain then
		p.groupDps = nil   -- (the session's DPS counts the players left out; the footer shows the total only)
	else
		local okP, ps = pcall(C_DamageMeter.GetCombatSessionFromType, st, TypeEnum("Dps", 1))
		if okP and type(ps) == "table" then p.groupDps = ps.totalAmount end
	end
	p.plain = plain
	return p
end


-- pet sources folded into their owners (see CollectDPS). Returns the new row count.
function D.MergePets(p, n)
	for _, ps in ipairs(petSources) do
		local s, pet = ps.s, ps.pet
		local ownerGuid = UnitGUID and UnitGUID(pet.ownerUnit)
		if ownerGuid ~= nil and IsSecret(ownerGuid) then ownerGuid = nil end
		local owner
		for k = 1, n do
			local e = p.list[k]
			if not owner and ownerGuid and e.guid == ownerGuid then owner = e end
			if not owner and pet.ownerUnit == "player" and e.isPlayer then owner = e end
			if not owner and pet.owner and e.name ~= nil and not IsSecret(e.name) and (e.name == pet.owner or e.name:match("^([^%-]+)%-") == pet.owner) then owner = e end
		end
		local amt, rate = s.totalAmount, s.amountPerSecond
		if owner then
			if not owner.secret and not IsSecret(amt) and type(amt) == "number" and type(owner.value) == "number" then
				owner.value = owner.value + amt
				owner.amount = owner.value
				if type(owner.perSec) == "number" and type(rate) == "number" and not IsSecret(rate) then owner.perSec = owner.perSec + rate end
			end
		elseif not IsSecret(amt) then
			n = n + 1
			local e = Take(p, n)
			e.order, e.rank = 100 + n, n
			e.guid = ownerGuid
			e.name = pet.owner or "?"
			e.class = pet.class or "WARRIOR"
			e.isPlayer = pet.ownerUnit == "player"
			e.amount, e.perSec = amt, rate
			e.value = type(amt) == "number" and amt or 0
		end
	end
	Trim(p, n)
	return n
end

--------------------------------------------------------------------------------
-- 1.2.103: pet rows. Returns the new row count.
--------------------------------------------------------------------------------
local function PlainName(v) return v ~= nil and not IsSecret(v) and type(v) == "string" and v ~= "" end
local function Short(v) return type(v) == "string" and (v:match("^([^%-]+)%-") or v) or v end

-- the owner row of a group pet: by GUID, your own by isLocalPlayer, else by owner name
local function FindOwnerRow(p, n, pet)
	local ownerGuid = UnitGUID and UnitGUID(pet.ownerUnit)
	if ownerGuid ~= nil and IsSecret(ownerGuid) then ownerGuid = nil end
	for k = 1, n do
		local e = p.list[k]
		if not e.isPet then
			if ownerGuid and e.guid == ownerGuid then return e end
			if pet.ownerUnit == "player" and e.isPlayer then return e end
			if pet.owner and PlainName(e.name) and (e.name == pet.owner or Short(e.name) == pet.owner) then return e end
		end
	end
	return nil
end

-- a pet/minion part of an owner's breakdown: { name = creatureName, amount, perSec } list, or nil when it can't be read
function D.BreakdownPets(st, e, src)
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionSourceFromType) then return nil end
	local guid = (src and src.sourceGUID) or e.guid
	if guid ~= nil and IsSecret(guid) then guid = nil end
	local cid = src and src.sourceCreatureID
	if cid ~= nil and IsSecret(cid) then cid = nil end
	if guid == nil and cid == nil then return nil end
	local ok, ss = pcall(C_DamageMeter.GetCombatSessionSourceFromType, st, TypeEnum("DamageDone", 0), guid, cid)
	if not ok or type(ss) ~= "table" or type(ss.combatSpells) ~= "table" then return nil end
	local byName, order = {}, {}
	for _, sp in ipairs(ss.combatSpells) do
		local det = type(sp) == "table" and sp.combatSpellDetails or nil
		local cn = sp.creatureName
		local isPet = type(det) == "table" and det.isPet
		if isPet ~= nil and IsSecret(isPet) then isPet = nil end
		if (isPet == true or PlainName(cn)) then
			if not PlainName(cn) then return nil end           -- a pet without a readable name: don't split this owner
			local amt, rate = sp.totalAmount, sp.amountPerSecond
			if IsSecret(amt) or type(amt) ~= "number" then return nil end
			local b = byName[cn]
			if not b then b = { name = cn, amount = 0, perSec = 0 } byName[cn] = b order[#order + 1] = b end
			b.amount = b.amount + amt
			if type(rate) == "number" and not IsSecret(rate) then b.perSec = b.perSec + rate else b.perSec = nil end
		end
	end
	return order
end

-- 1.2.120: pet rows on: a pet listed as its own source whose owner has no row of their own (the game lists no source
-- for the owner, e.g. the pet did all the damage so far) gets the owner a row of their own, at 0, so the owner shows
-- beside the pet during combat. Nothing from the pet is added to it. If that pet could not get its own row (its name
-- unreadable), the owner row takes the pet's damage, as the folded view does. Returns the new row count.
function D.EnsureOwnerRows(p, n)
	for _, ps in ipairs(petSources) do
		local s, pet = ps.s, ps.pet
		if not FindOwnerRow(p, n, pet) then
			local ownerGuid = UnitGUID and UnitGUID(pet.ownerUnit)
			if ownerGuid ~= nil and IsSecret(ownerGuid) then ownerGuid = nil end
			local amt, rate = s.totalAmount, s.amountPerSecond
			local shown = false
			for k = 1, n do
				local e = p.list[k]
				if e.isPet and e.petName and PlainName(s.name) and e.petName == Short(s.name) then shown = true break end
			end
			n = n + 1
			local e = Take(p, n)
			e.order, e.rank = 100 + n, n
			e.guid = ownerGuid
			e.name = pet.owner or "?"
			e.class = pet.class or "WARRIOR"
			e.isPlayer = pet.ownerUnit == "player"
			if shown then
				e.amount, e.perSec, e.value = 0, 0, 0   -- (secret left unset, like the other DPS rows)
			elseif IsSecret(amt) then
				e.amount, e.perSec, e.value, e.secret = amt, rate, 0, true
			else
				e.amount, e.perSec, e.value = amt, rate, type(amt) == "number" and amt or 0
			end
		end
	end
	Trim(p, n)
	return n
end

function D.PetRows(p, n, st)
	-- owner rows by GUID (for the breakdown lookup we need each row's source)
	-- 1) separate pet sources -> own rows
	local separate = {}   -- owner row -> { [pet name] = true }
	for _, ps in ipairs(petSources) do
		local s, pet = ps.s, ps.pet
		local amt, rate = s.totalAmount, s.amountPerSecond
		if PlainName(s.name) and (IsSecret(amt) or type(amt) == "number") then
			local owner = FindOwnerRow(p, n, pet)
			n = n + 1
			local e = Take(p, n)
			e.order, e.rank = 100 + n, n
			e.guid = (s.sourceGUID ~= nil and not IsSecret(s.sourceGUID)) and s.sourceGUID or nil
			e.isPet = true
			e.petName = Short(s.name)
			e.name = Short(s.name) .. " (" .. (pet.owner or "?") .. ")"
			e.class = pet.class or "WARRIOR"
			e.isPlayer = false
			e.amount, e.perSec = amt, rate
			if IsSecret(amt) then
				e.secret, e.value = true, 0
			else
				e.value = amt
			end
			if owner and not IsSecret(amt) then separate[owner] = separate[owner] or {} separate[owner][Short(s.name)] = true end
		else
			-- unreadable pet name or amount: fold it as before, never guess
			local owner = FindOwnerRow(p, n, pet)
			if IsSecret(amt) then
				-- hidden amount: left out, as in 1.2.98
			elseif owner and not owner.secret and not IsSecret(amt) and type(amt) == "number" and type(owner.value) == "number" then
				owner.value = owner.value + amt owner.amount = owner.value
				if type(owner.perSec) == "number" and type(rate) == "number" and not IsSecret(rate) then owner.perSec = owner.perSec + rate end
			elseif not owner then
				n = n + 1
				local e = Take(p, n)
				e.order, e.rank = 100 + n, n
				e.name, e.class = pet.owner or "?", pet.class or "WARRIOR"
				e.isPlayer = pet.ownerUnit == "player"
				e.amount, e.perSec, e.value = amt, rate, type(amt) == "number" and amt or 0
			end
		end
	end
	-- 2) pet/minion damage folded into an owner: split from the owner's breakdown
	local owners = n
	local add = {}
	for k = 1, owners do
		local e = p.list[k]
		if not e.isPet and not e.secret and type(e.value) == "number" then
			local parts = D.BreakdownPets(st, e)
			if parts and #parts > 0 then
				local sum, okAll = 0, true
				for _, b in ipairs(parts) do
					if separate[e] and separate[e][Short(b.name)] then okAll = false end   -- already its own source: don't count twice
					sum = sum + b.amount
				end
				if okAll and sum > 0 and sum <= e.value then
					local oname = PlainName(e.name) and Short(e.name) or "?"
					for _, b in ipairs(parts) do
						add[#add + 1] = { owner = e, name = Short(b.name), oname = oname, amount = b.amount, perSec = b.perSec }
					end
					e.value = e.value - sum
					e.amount = e.value
					local rs = 0
					for _, b in ipairs(parts) do if b.perSec then rs = rs + b.perSec else rs = nil break end end
					if rs and type(e.perSec) == "number" and not IsSecret(e.perSec) then e.perSec = e.perSec - rs end
				end
			end
		end
	end
	for _, a in ipairs(add) do
		n = n + 1
		local e = Take(p, n)
		e.order, e.rank = 100 + n, n
		e.isPet = true
		e.petName = a.name
		e.name = a.name .. " (" .. a.oname .. ")"
		e.class = a.owner.class or "WARRIOR"
		e.isPlayer = false
		e.amount, e.value = a.amount, a.amount
		e.perSec = a.perSec or (type(a.owner.perSec) == "number" and 0) or nil
	end
	Trim(p, n)
	return n
end

--------------------------------------------------------------------------------
-- example bars (test mode, unlocked): a fixed roster that drifts slowly
--------------------------------------------------------------------------------
D.SAMPLE = {
	{ "Thargan", "WARRIOR", 1.00, 1820 }, { "You", "MAGE", 0.86, 1610, true }, { "Vexxin", "ROGUE", 0.78, 1207 },
	{ "Malzerek", "WARLOCK", 0.64, 982 }, { "Korrash", "HUNTER", 0.51, 885 }, { "Seliora", "PRIEST", 0.32, 630 },
}
function D.CollectSample(mode, now)
	local p = (mode == "dps") and D.dps or D.threat
	now = now or (GetTime and GetTime()) or 0
	local n = #D.SAMPLE
	local t = now % 60
	for i = 1, n do
		local s = D.SAMPLE[i]
		local e = Take(p, i)
		e.order, e.name, e.class, e.isPlayer = i, s[1], s[2], s[5] and true or false
		local wobble = 1 + 0.06 * math.sin(now * 0.7 + i)
		if mode == "dps" then
			e.perSec = math.floor(s[4] * wobble)
			e.amount = math.floor(e.perSec * (t + 1))
			e.value = e.amount
		else
			e.pct = (i == 1) and 100 or math.min(99, math.floor(s[3] * 100 * wobble))
			e.value = math.floor(1742 * e.pct / 100)
			e.isTanking = (i == 1)
			e.secret = false
		end
	end
	Trim(p, n)
	table.sort(p.list, (mode == "dps") and ByValue or ByThreat)
	if mode == "dps" then
		local total = 0
		for i = 1, n do total = total + p.list[i].value p.list[i].rank = i if p.list[i].isPlayer then p.myRank = i end end
		p.total, p.max, p.duration, p.plain, p.unavailable = total, p.list[1].value, t + 1, true, nil
		p.groupDps = total / (t + 1)
	else
		p.mob, p.pull = "target", D.MELEE_PULL
	end
	return p
end

--------------------------------------------------------------------------------
-- text: 142k / 1.4M; secret numbers through the game's own AbbreviateLargeNumbers (or untouched)
--------------------------------------------------------------------------------
function D.Short(v)
	if v == nil then return "" end
	if IsSecret(v) then
		if type(AbbreviateLargeNumbers) == "function" then return AbbreviateLargeNumbers(v) end
		return v
	end
	if type(v) ~= "number" then return tostring(v) end
	local a = math.abs(v)
	if a >= 1e6 then return string.format("%.1fM", v / 1e6) end
	if a >= 1e5 then return string.format("%.0fk", v / 1e3) end
	if a >= 1e3 then return string.format("%.1fk", v / 1e3) end
	return string.format("%d", math.floor(v + 0.5))
end

function D.Commas(v)
	if IsSecret(v) then return D.Short(v) end
	if type(v) ~= "number" then return "" end
	local s = tostring(math.floor(v + 0.5))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function D.Clock(sec)
	if IsSecret(sec) or type(sec) ~= "number" then return "" end
	sec = math.max(0, math.floor(sec))
	return string.format("%d:%02d", math.floor(sec / 60), sec % 60)
end

--------------------------------------------------------------------------------
-- 1.2.98: does the Overall session hold anyone outside the current group? true / false; nil when it can't be told
-- (hidden values) or the Damage Meter isn't there
--------------------------------------------------------------------------------
function D.OverallHasOutsiders()
	if not D.DamageMeterReady() then return nil end
	local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, SessionEnum("Overall", 0), TypeEnum("DamageDone", 0))
	if not ok or type(session) ~= "table" then return nil end
	D.GroupSets()
	local unsure = false
	for _, s in ipairs(session.combatSources or {}) do
		local ing = D.InGroup(s)
		if ing == false then return true end
		if ing == nil then unsure = true end
	end
	if unsure then return nil end
	return false
end

-- the current group's members (GUIDs, else names), sorted: the same set means the same roster, online or offline
function D.RosterKey()
	local keys = {}
	local list, count = D.GroupUnits()
	for i = 1, count do
		local u = list[i]
		if u ~= "pet" and UnitExists(u) then
			local g = UnitGUID and UnitGUID(u)
			if g == nil or IsSecret(g) then g = UnitName and UnitName(u) end
			if g ~= nil and not IsSecret(g) then keys[#keys + 1] = tostring(g) end
		end
	end
	table.sort(keys)
	-- the same player can be listed twice (raid tokens): unique
	local out, last = {}, nil
	for _, k in ipairs(keys) do if k ~= last then out[#out + 1] = k end last = k end
	return table.concat(out, "|")
end
