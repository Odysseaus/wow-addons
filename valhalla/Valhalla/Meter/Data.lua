-- Valhalla 1.2.88: the Threat & DPS Meter's data (Meter/). No frames here: the box's tests drive it.
-- Threat: UnitDetailedThreatSituation(unit, mob) for each group member and your pet, on your target (or, when that is
-- not a hostile, your focus, then your mouseover). DPS: the game's own C_DamageMeter sessions (Current / Overall).
-- The combat log is not used (C_CombatLog.IsCombatLogRestricted is true on WoW Forever).
-- Secret values (issecretvalue): never compared or added; they go straight to SetValue / SetText.
local _, ns = ...

local D = {}
ns.MeterData = D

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
		if u ~= "pet" and UnitExists(u) and UnitAffectingCombat(u) then return true end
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
	p.pull = nil
	if not mob then Trim(p, 0) return p end
	for k in pairs(seen) do seen[k] = nil end
	local list, count = D.GroupUnits()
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
					e.isPet = (u == "pet")
					e.class = e.isPet and "PET" or class or "WARRIOR"
					local me = (u == "player")
					if not me and u ~= "pet" and UnitIsUnit then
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
	Trim(p, n)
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
	local n = 0
	local sources = session.combatSources or {}
	for i = 1, #sources do
		local s = sources[i]
		n = n + 1
		local e = Take(p, n)
		e.order, e.rank = i, i
		e.name, e.class = s.name, s.classFilename or "WARRIOR"
		e.isPlayer = s.isLocalPlayer and true or false
		e.amount, e.perSec = s.totalAmount, s.amountPerSecond
		if IsSecret(s.totalAmount) then
			e.secret, e.value = true, 0
		else
			e.value = s.totalAmount or 0
		end
		if e.isPlayer then p.myRank = i end
	end
	Trim(p, n)
	-- the game hands sources in its own order (highest first); sort only when every amount is a plain number
	local plain = not IsSecret(p.total)
	for i = 1, n do if p.list[i].secret then plain = false end end
	if plain and n > 1 then table.sort(p.list, ByValue) for i = 1, n do p.list[i].rank = i if p.list[i].isPlayer then p.myRank = i end end end
	-- group DPS: total / time when both are plain numbers, else the game's own Dps session total (passed through)
	if plain and type(p.total) == "number" and type(p.duration) == "number" and not IsSecret(p.duration) and p.duration > 0 then
		p.groupDps = p.total / p.duration
	else
		local okP, ps = pcall(C_DamageMeter.GetCombatSessionFromType, st, TypeEnum("Dps", 1))
		if okP and type(ps) == "table" then p.groupDps = ps.totalAmount end
	end
	p.plain = plain
	return p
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
