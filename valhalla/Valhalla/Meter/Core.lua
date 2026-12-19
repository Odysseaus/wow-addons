-- Valhalla 1.2.88: the Threat & DPS Meter (Meter/). Settings: ValhallaDB.meter (Settings tab > Threat & DPS Meter, or
-- /vmeter). Off by default; while off it registers no events and does no work.
-- Show only in combat (on by default): it comes up when you (or anyone in your group) enter combat and fades out about
-- 4 s after the group leaves combat. Turned off, it stays on screen with the last fight (or its empty state).
-- Test mode and an unlocked meter (to move it) show it out of combat with example bars.
-- Locked, it lets clicks through except its tabs and its lock button; unlocked, drag it by its header.
-- 1.2.98: Current and Overall list only the current group (Meter/Data.lua). A reset button at the top left of the
-- header (and /vmeter cleardata) clears the game's Damage Meter data, out of combat. When you leave a dungeon or raid,
-- a popup asks "You left the dungeon. Reset the Overall meter?" (Yes/No), as a reminder.
-- Plain frames only (no secure templates), so showing and hiding it in combat never taints anything.
local _, ns = ...
local L = ns.L
local D = ns.MeterData

local THEMES = { valhalla = true, dungeonfire = true, emberforge = true }
-- (Arcane Ring was removed; a saved "arcanering" moves to the Valhalla theme)
-- (Norse: the Valhalla theme's other name; it is saved as "valhalla")
local ALIAS = { norse = "valhalla" }
local function ThemeKey(k) k = ALIAS[k] or k return THEMES[k] and k or nil end

local mod = ns:NewModule("meter", { defaults = {
	enabled = false,            -- 1.2.88: off until turned on
	theme = "valhalla",         -- valhalla (alias norse) | dungeonfire | emberforge
	locked = true,              -- unlocked: drag it by its header (shown out of combat with example bars)
	combatOnly = true,          -- show only in combat; off: always on screen (last fight, or the empty state)
	scale = 1,                  -- 0.6 - 1.6
	test = false,               -- example bars out of combat
	tab = "threat",             -- threat | dps
	session = "current",        -- current | overall (DPS)
	petRows = false,            -- 1.2.103: pets/minions as their own rows; off: folded into the owner (as in 1.2.98)
	pos = { point = "CENTER", relPoint = "CENTER", x = 360, y = 0 },
} })

local M = {}
mod.M = M
M.LINGER = 4                    -- seconds the final numbers stay after combat
M.FADE = 0.6                    -- then the fade
M.POLL = 0.2                    -- refresh at most this often when something changed
M.SAFETY = 0.5                  -- and at least this often while shown
M.GROUP_CHECK = 0.5             -- how often a shown meter checks whether the group is still fighting

M.EVENTS = {
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED",
	"UNIT_THREAT_LIST_UPDATE", "UNIT_THREAT_SITUATION_UPDATE", "GROUP_ROSTER_UPDATE", "UNIT_PET", "UNIT_FLAGS",
	"DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED", "DAMAGE_METER_RESET",
	"ZONE_CHANGED_NEW_AREA",
}

-- visibility: hidden -> shown (combat) -> linger (4 s) -> fading -> hidden; forced (test / unlocked) stays shown
M.state = "hidden"
M.alpha = 0
M.dirty = true
local timer, poll, groupPoll = 0, 0, 0

local function DB() return mod.db or {} end

-- 1.2.120: the pets button is saved per character (ValhallaCharDB.meter.petRows). A character with no saved value yet
-- takes the account-wide value (ValhallaDB.meter.petRows) once, so nobody's setting flips on upgrade. Seeded only after
-- the saved settings are loaded (mod.db set by InitDB at ADDON_LOADED).
local function CharDB()
	if not mod.db then return nil end
	if type(mod.char) ~= "table" then mod.char = {} end
	local c = mod.char
	if type(c.petRows) ~= "boolean" then c.petRows = (mod.db.petRows == true) end
	return c
end
function M.PetRowsOn()
	local c = CharDB()
	if c then return c.petRows == true end
	return DB().petRows == true
end

-- old or hand-edited saves: anything out of range goes back to its default
function M.Sanitize(db)
	db = db or DB()
	db.theme = ThemeKey(db.theme) or "valhalla"
	if type(db.scale) ~= "number" or db.scale ~= db.scale then db.scale = 1 end
	db.scale = math.max(0.6, math.min(1.6, db.scale))
	if db.tab ~= "dps" then db.tab = "threat" end
	if db.session ~= "overall" then db.session = "current" end
	if type(db.pos) ~= "table" then db.pos = {} end
	local p = db.pos
	if type(p.point) ~= "string" then p.point = "CENTER" end
	if type(p.relPoint) ~= "string" then p.relPoint = p.point end
	if type(p.x) ~= "number" or p.x ~= p.x then p.x = 360 end
	if type(p.y) ~= "number" or p.y ~= p.y then p.y = 0 end
	db.enabled = db.enabled == true
	db.locked = db.locked ~= false
	db.combatOnly = db.combatOnly ~= false
	db.test = db.test == true
	db.petRows = db.petRows == true
	return db
end

-- shown regardless of combat: test mode, an unlocked meter, or Show only in combat turned off
function M.Forced()
	local db = DB()
	return db.test == true or db.locked == false or db.combatOnly == false
end

function M.IsRunning() return M.running == true end

--------------------------------------------------------------------------------
-- events
--------------------------------------------------------------------------------
local ev
local GROUP_UNIT = { player = true }
for i = 1, 4 do GROUP_UNIT["party" .. i] = true end
for i = 1, 40 do GROUP_UNIT["raid" .. i] = true end
-- 1.2.118: pets and minions too (pet, partyNpet, raidNpet): a pet fighting before its owner brings the meter up
GROUP_UNIT.pet = true
for i = 1, 4 do GROUP_UNIT["party" .. i .. "pet"] = true end
for i = 1, 40 do GROUP_UNIT["raid" .. i .. "pet"] = true end

function M.OnEvent(_, event, unit)
	if event == "PLAYER_REGEN_DISABLED" then
		M.EnterCombat()
		M.HidePrompt()
		if ns.MeterView and ns.MeterView.ApplyReset then ns.MeterView.ApplyReset() end
	elseif event == "PLAYER_REGEN_ENABLED" then
		M.dirty = true
		M.CheckCombatEnd()
		if M.resetAfterCombat then M.resetAfterCombat = nil M.ResetData(true) end
		M.ShowPendingPrompt()
		if ns.MeterView and ns.MeterView.ApplyReset then ns.MeterView.ApplyReset() end
	elseif event == "UNIT_FLAGS" then
		-- a group member entering combat brings the meter up (only checked while it is down)
		if M.state ~= "shown" and GROUP_UNIT[unit or ""] and UnitAffectingCombat(unit) then M.EnterCombat() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		D.Reset()
		M.CheckInstance()
		if D.GroupInCombat() then M.EnterCombat() elseif M.state ~= "hidden" then M.state, M.alpha = "hidden", 0 M.UpdateShown() end
	elseif event == "ZONE_CHANGED_NEW_AREA" then
		M.dirty = true
		M.CheckInstance()
	elseif event == "DAMAGE_METER_RESET" then
		M.dirty = true
		M.pendingPrompt = nil
		M.HidePrompt()
	else
		M.dirty = true
	end
end

function M.Start()
	if M.running then return end
	M.Sanitize()
	M.running = true
	M.instance = M.InstanceKind()
	if not ev then ev = CreateFrame("Frame") end
	ev:SetScript("OnEvent", M.OnEvent)
	for _, e in ipairs(M.EVENTS) do pcall(ev.RegisterEvent, ev, e) end
	if ns.MeterView then ns.MeterView.Build() ns.MeterView.ApplyAll() end
	if D.GroupInCombat() then M.EnterCombat() else M.state = "hidden" M.alpha = 0 end
	M.UpdateShown()
end

function M.Stop()
	if not M.running then return end
	M.running = false
	if ev then ev:UnregisterAllEvents() ev:SetScript("OnEvent", nil) end
	M.state, M.alpha = "hidden", 0
	if ns.MeterView then ns.MeterView.Hide() end
end

function M.Frame() return ev end

function mod:OnEnable() M.Start() end
function mod:OnDisable() M.Stop() end

function M.SetEnabled(v)
	local db = DB()
	db.enabled = v and true or false
	mod.enabled = db.enabled
	if db.enabled then M.Start() else M.Stop() end
end

--------------------------------------------------------------------------------
-- visibility
--------------------------------------------------------------------------------
function M.EnterCombat()
	if not M.running then return end
	M.state, M.alpha, timer = "shown", 1, 0
	M.dirty = true
	M.UpdateShown()
end

-- out of combat (and nobody in the group fighting): keep the final numbers up M.LINGER s, then fade
function M.CheckCombatEnd()
	if not M.running or M.state ~= "shown" then return end
	if D.GroupInCombat() then return end
	M.state, timer = "linger", M.LINGER
	M.UpdateShown()
end

-- 1.2.123: defined before M.Tick, which calls it (a local defined later would be read as the nil global InCombat)
local function InCombat()
	local locked = (InCombatLockdown and InCombatLockdown()) and true or false
	local fighting = (UnitAffectingCombat and UnitAffectingCombat("player")) and true or false
	return locked or fighting
end
M.InCombat = InCombat

-- one tick of the meter's clock (its OnUpdate while shown); returns true when it should refresh
function M.Tick(dt)
	dt = dt or 0
	-- 1.2.98: a reset or a prompt that waited for combat, once nobody in the group is fighting
	if (M.resetAfterCombat or M.pendingPrompt) and not InCombat() and not D.GroupInCombat() then
		if M.resetAfterCombat then M.resetAfterCombat = nil M.ResetData(true) end
		M.ShowPendingPrompt()
	end
	if M.Forced() then
		M.alpha = 1
	elseif M.state == "shown" then
		M.alpha = 1
		groupPoll = groupPoll + dt
		if groupPoll >= M.GROUP_CHECK then groupPoll = 0 M.CheckCombatEnd() end
	elseif M.state == "linger" then
		timer = timer - dt
		if timer <= 0 then M.state, timer = "fading", M.FADE end
	elseif M.state == "fading" then
		timer = timer - dt
		M.alpha = math.max(0, timer / M.FADE)
		if timer <= 0 then M.state, M.alpha = "hidden", 0 end
	end
	M.UpdateShown()
	poll = poll + dt
	if (M.dirty and poll >= M.POLL) or poll >= M.SAFETY or (M.Forced() and poll >= M.POLL) then
		poll = 0
		return true
	end
	return false
end

function M.ShouldShow()
	if not M.running then return false end
	if M.Forced() then return true end
	return M.state ~= "hidden"
end

function M.UpdateShown()
	local V = ns.MeterView
	if not V then return end
	if M.ShouldShow() then
		V.Show(M.Forced() and 1 or M.alpha)
	else
		V.Hide()
	end
end

--------------------------------------------------------------------------------
-- the data the view draws
--------------------------------------------------------------------------------
-- example bars: test mode or an unlocked meter, out of combat (Show only in combat off shows the real last fight)
function M.UseSample()
	local db = DB()
	return (db.test == true or db.locked == false) and not (UnitAffectingCombat and UnitAffectingCombat("player"))
end

function M.Collect()
	local db = DB()
	M.dirty = false
	D.petRows = M.PetRowsOn()
	if M.UseSample() then return D.CollectSample(db.tab, GetTime and GetTime() or 0), db.tab end
	if db.tab == "dps" then return D.CollectDPS(db.session), "dps" end
	return D.CollectThreat(), "threat"
end


--------------------------------------------------------------------------------
-- 1.2.98: reset
--------------------------------------------------------------------------------
function M.CanReset()
	return C_DamageMeter ~= nil and type(C_DamageMeter.ResetAllCombatSessions) == "function"
end

-- usable now: the call exists and we're out of combat
function M.ResetAllowed()
	return M.CanReset() and not InCombat()
end

-- after = true: the delayed reset asked for in combat
function M.ResetData(after)
	if not M.CanReset() then
		if ns.Print then ns:Print(L["meter: the game's Damage Meter can't be reset here."]) end
		return false
	end
	if InCombat() then
		M.resetAfterCombat = true
		if ns.Print then ns:Print(L["meter: the Overall meter will be reset when combat ends."]) end
		return false
	end
	local ok = pcall(C_DamageMeter.ResetAllCombatSessions)
	M.pendingPrompt = nil
	M.dirty = true
	if ns.Print and not after then ns:Print(ok and L["meter: Overall data reset."] or L["meter: the game's Damage Meter can't be reset here."]) end
	return ok
end

--------------------------------------------------------------------------------
-- 1.2.98: the "You left the dungeon. Reset the Overall meter?" reminder when you leave a dungeon or raid
--------------------------------------------------------------------------------
local POPUP = "VALHALLA_METER_RESET"
local function SetupPopup()
	if not StaticPopupDialogs or StaticPopupDialogs[POPUP] then return end
	StaticPopupDialogs[POPUP] = {
		text = L["You left the dungeon. Reset the Overall meter?"],
		button1 = YES or "Yes",
		button2 = NO or "No",
		OnAccept = function() M.ResetData() end,
		timeout = 0,
		whileDead = true,
		hideOnEscape = true,
		preferredIndex = 3,
	}
end

function M.HidePrompt()
	if StaticPopup_Hide then pcall(StaticPopup_Hide, POPUP) end
end

local function Prompt()
	SetupPopup()
	if StaticPopup_Show then pcall(StaticPopup_Show, POPUP) end
	M.prompts = (M.prompts or 0) + 1
end

-- "party" or "raid" while inside a dungeon or raid; nil otherwise (outside, battleground, arena, scenario)
function M.InstanceKind()
	if not (IsInInstance and GetInstanceInfo) then return nil end
	local ok, inside, kind = pcall(IsInInstance)
	if not ok or not inside then return nil end
	if kind ~= "party" and kind ~= "raid" then
		local ok2, _, k2 = pcall(GetInstanceInfo)
		kind = ok2 and k2 or kind
	end
	return (kind == "party" or kind == "raid") and kind or nil
end

-- is there meter data to reset? (Overall has sources, or Current has sources)
function M.HasData()
	if not D.DamageMeterReady() then return false end
	for _, which in ipairs({ "overall", "current" }) do
		local ok, session = pcall(C_DamageMeter.GetCombatSessionFromType, D.SessionType(which), 0)
		if ok and type(session) == "table" and type(session.combatSources) == "table" and #session.combatSources > 0 then return true end
	end
	return false
end

-- called on PLAYER_ENTERING_WORLD and ZONE_CHANGED_NEW_AREA: one reminder per exit from a dungeon or raid
function M.CheckInstance()
	local now = M.InstanceKind()
	local was = M.instance
	M.instance = now
	if was and not now then
		if not M.HasData() then return end
		if InCombat() or D.GroupInCombat() then M.pendingPrompt = true else Prompt() end
	elseif now then
		M.pendingPrompt = nil   -- (went back in: nothing to remind)
	end
end

function M.ShowPendingPrompt()
	if not M.pendingPrompt then return end
	if InCombat() then return end
	M.pendingPrompt = nil
	if M.instance then return end
	if not M.HasData() then return end
	Prompt()
end


--------------------------------------------------------------------------------
-- 1.2.99: /vmeter diag. Read-only look at why a Damage Meter source is kept or dropped: for every Overall and Current
-- source, its name and GUID (and whether each is hidden), the group unit it matched, and the keep / drop reason; plus
-- the group roster. Saved in ValhallaDB.meterDiag (the last 5 runs); /reload writes it to disk.
--------------------------------------------------------------------------------
local function Sec(v) return D.IsSecret(v) end
local function Txt(v)
	if v == nil then return "nil" end
	if D.IsSecret(v) then return "<secret>" end
	local ok, s = pcall(tostring, v)
	return ok and s or "?"
end
local function Call(f, ...)
	if type(f) ~= "function" then return nil end
	local ok, a, b, c = pcall(f, ...)
	if not ok then return nil end
	return a, b, c
end
-- the group units with their GUIDs and names, and each one's pet
local function Roster()
	local out = {}
	local list, count = D.GroupUnits()
	for i = 1, count do
		local u = list[i]
		local units = (u == "pet") and {} or { u }
		if u ~= "pet" then units[#units + 1] = (u == "player") and "pet" or (u .. "pet") end
		for _, x in ipairs(units) do
			local e = { unit = x, exists = UnitExists(x) and true or false }
			if e.exists then
				e.guid, e.name = Call(UnitGUID, x), Call(UnitName, x)
				local full = Call(GetUnitName, x, true)
				e.fullName = full
			end
			out[#out + 1] = e
		end
	end
	return out
end
local function MatchUnit(roster, s)
	local g, nm = s.sourceGUID, s.name
	if g ~= nil and not Sec(g) then
		for _, e in ipairs(roster) do if e.exists and e.guid ~= nil and not Sec(e.guid) and e.guid == g then return e.unit, "GUID" end end
	end
	if nm ~= nil and not Sec(nm) then
		local short = type(nm) == "string" and nm:match("^([^%-]+)%-") or nil
		for _, e in ipairs(roster) do
			if e.exists and e.name ~= nil and not Sec(e.name) then
				if e.name == nm then return e.unit, "name" end
				if short and e.name == short then return e.unit, "name (realm stripped)" end
				if e.fullName ~= nil and not Sec(e.fullName) and e.fullName == nm then return e.unit, "name with realm" end
			end
		end
	end
	return nil
end
local function SourceLine(i, s, roster, which)
	local unit, how = MatchUnit(roster, s)
	local pet = (not s.isLocalPlayer) and D.PetOwner(s) or nil
	local ing = D.InGroup(s)
	local verdict
	if pet then verdict = "FOLD into owner " .. Txt(pet.owner) .. " (" .. Txt(pet.ownerUnit) .. ")"
	elseif ing == false then verdict = "DROP (not in the current group)"
	elseif ing == nil then verdict = "KEEP (can't tell: name and GUID missing or hidden)"
	elseif s.isLocalPlayer then verdict = "KEEP (you)"
	else verdict = "KEEP (in the current group)" end
	return string.format("  #%d name=%s%s guid=%s%s localPlayer=%s class=%s creatureID=%s display=%s classEmpty=%s | matched=%s%s | inGroup=%s | %s",
		i, Txt(s.name), Sec(s.name) and " (secret)" or "", Txt(s.sourceGUID), Sec(s.sourceGUID) and " (secret)" or "",
		Txt(s.isLocalPlayer), Txt(s.classFilename), Txt(s.sourceCreatureID), Txt(s.sourceDisplayType),
		(not Sec(s.classFilename) and s.classFilename == "") and "empty" or "-",
		unit or "none", how and (" by " .. how) or "", tostring(ing), verdict)
end
-- 1.2.103: one source's breakdown spells (read only), marking pet/minion entries
local function BreakdownLines(st, s)
	local out = {}
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionSourceFromType) then return out end
	local guid = s.sourceGUID
	if guid ~= nil and Sec(guid) then guid = nil end
	local cid = s.sourceCreatureID
	if cid ~= nil and Sec(cid) then cid = nil end
	if guid == nil and cid == nil then out[1] = "      breakdown: no readable GUID or creature ID" return out end
	local ok, ss = pcall(C_DamageMeter.GetCombatSessionSourceFromType, st, (Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone) or 0, guid, cid)
	if not ok or type(ss) ~= "table" then out[1] = "      breakdown: not available" return out end
	local spells = type(ss.combatSpells) == "table" and ss.combatSpells or {}
	out[#out + 1] = string.format("      breakdown: %d spells, total=%s", #spells, Txt(ss.totalAmount))
	for j, sp in ipairs(spells) do
		local det = type(sp.combatSpellDetails) == "table" and sp.combatSpellDetails or {}
		out[#out + 1] = string.format("      .%d spell=%s amount=%s perSec=%s creatureName=%s | isPet=%s isMob=%s unitName=%s class=%s classification=%s",
			j, Txt(sp.spellID), Txt(sp.totalAmount), Txt(sp.amountPerSecond), Txt(sp.creatureName), Txt(det.isPet), Txt(det.isMob),
			Txt(det.unitName), Txt(det.unitClassFilename), Txt(det.classification))
	end
	return out
end

-- 1.2.121: diagnostic only. In combat the DPS source GUID can be hidden, so the breakdown above is not asked for.
-- Ask again for the local player's breakdown with the readable UnitGUID("player"), the same API. Records only whether
-- the call worked, whether the result is empty, and for each spell whether its values are hidden (never compared or added).
local function HiddenGuidBreakdownLines(st, s)
	local out = {}
	local tag = "      1.2.121 breakdown by UnitGUID(player): "
	if not s.isLocalPlayer then return out end
	if not (s.sourceGUID ~= nil and Sec(s.sourceGUID)) then return out end
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionSourceFromType) then out[1] = tag .. "breakdown API not available" return out end
	local okG, pg = pcall(UnitGUID, "player")
	if not okG or pg == nil or Sec(pg) then out[1] = tag .. "UnitGUID(player) not readable (" .. Txt(pg) .. ")" return out end
	local ok, ss = pcall(C_DamageMeter.GetCombatSessionSourceFromType, st, (Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone) or 0, pg, nil)
	if not ok then out[1] = tag .. "call failed: " .. Txt(ss) return out end
	if ss == nil then out[1] = tag .. "call ok, result nil" return out end
	if type(ss) ~= "table" then out[1] = tag .. "call ok, result is " .. type(ss) return out end
	if type(issecrettable) == "function" then
		local okS, isSec = pcall(issecrettable, ss)
		if okS and isSec then out[1] = tag .. "call ok, result is a hidden table" return out end
	end
	local spells = ss.combatSpells
	if spells == nil then out[1] = tag .. "call ok, result has no spell list (nil)" return out end
	if type(spells) ~= "table" then out[1] = tag .. "call ok, spell list is " .. type(spells) return out end
	if type(issecrettable) == "function" then
		local okS, isSec = pcall(issecrettable, spells)
		if okS and isSec then out[1] = tag .. "call ok, spell list is a hidden table" return out end
	end
	local count = #spells
	out[1] = tag .. "call ok, " .. count .. " spells" .. (count == 0 and " (empty)" or "") .. ", total=" .. Txt(ss.totalAmount)
	for j, sp in ipairs(spells) do
		if type(sp) ~= "table" then
			out[#out + 1] = string.format("      .%d not a table (%s)", j, type(sp))
		else
			local cn = sp.creatureName
			local readable = cn ~= nil and not Sec(cn) and type(cn) == "string"
			local det = type(sp.combatSpellDetails) == "table" and sp.combatSpellDetails or {}
			out[#out + 1] = string.format("      .%d spell=%s amount hidden=%s creatureName readable=%s%s | isPet=%s",
				j, Txt(sp.spellID), tostring(Sec(sp.totalAmount)), tostring(readable),
				readable and (" (" .. (cn == "" and "empty" or cn) .. ")") or (cn ~= nil and (" (" .. Txt(cn) .. ")") or " (nil)"),
				Txt(det.isPet))
		end
	end
	return out
end

function M.Diag()
	local db = DB()
	local out = {}
	local function add(line) out[#out + 1] = line end
	add("Valhalla meter diag 1.2.103  " .. (date and date("%Y-%m-%d %H:%M:%S") or ""))
	add(string.format("settings: enabled=%s locked=%s test=%s combatOnly=%s tab=%s session=%s | example bars showing=%s | in combat=%s",
		Txt(db.enabled), Txt(db.locked), Txt(db.test), Txt(db.combatOnly), Txt(db.tab), Txt(db.session), Txt(M.UseSample()),
		Txt(UnitAffectingCombat and UnitAffectingCombat("player"))))
	add("pet rows toggle: petRows=" .. Txt(M.PetRowsOn()) .. " (per character, 1.2.121)")
	add(string.format("group: IsInGroup=%s IsInRaid=%s GetNumGroupMembers=%s | issecretvalue present=%s",
		Txt(Call(IsInGroup)), Txt(Call(IsInRaid)), Txt(Call(GetNumGroupMembers)), Txt(type(issecretvalue) == "function")))
	local roster = Roster()
	D.GroupSets()
	for _, e in ipairs(roster) do
		if e.exists then
			add(string.format("  unit %s: name=%s%s full=%s guid=%s%s", e.unit, Txt(e.name), Sec(e.name) and " (secret)" or "",
				Txt(e.fullName), Txt(e.guid), Sec(e.guid) and " (secret)" or ""))
		else
			add(string.format("  unit %s: (not present)", e.unit))
		end
	end
	for _, which in ipairs({ "overall", "current" }) do
		local st = D.SessionType(which)
		local ok, session = pcall(C_DamageMeter and C_DamageMeter.GetCombatSessionFromType or function() end, st, (Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone) or 0)
		add(string.format("%s (session type %s): %s", which, Txt(st), (ok and type(session) == "table") and (#(session.combatSources or {}) .. " sources, total=" .. Txt(session.totalAmount)) or "not available"))
		if ok and type(session) == "table" then
			for i, s in ipairs(session.combatSources or {}) do
				local okL, line = pcall(SourceLine, i, s, roster, which)
				add(okL and line or ("  #" .. i .. " could not be read: " .. Txt(line)))
				-- 1.2.103: the source's spell breakdown: which spells the game marks as a pet/minion (creatureName, isPet)
				local okB, bl = pcall(BreakdownLines, st, s)
				if okB then for _, b in ipairs(bl) do add(b) end else add("      breakdown could not be read: " .. Txt(bl)) end
				-- 1.2.121: diagnostic only: the local player's breakdown by UnitGUID("player") when the source GUID is hidden
				local okH, hl = pcall(HiddenGuidBreakdownLines, st, s)
				if okH then for _, b in ipairs(hl) do add(b) end else add("      1.2.121 breakdown by UnitGUID(player): could not be read: " .. Txt(hl)) end
			end
		end
		local p = D.CollectDPS(which)
		local names = {}
		for i = 1, p.n do
			local e = p.list[i]
			-- 1.2.121: flags per row: isPlayer, isPet, secret
			names[#names + 1] = string.format("%s {isPlayer=%s isPet=%s secret=%s}", Txt(e.name), tostring(e.isPlayer == true), tostring(e.isPet == true), tostring(e.secret == true))
		end
		add(string.format("  rows shown for %s: %d [%s] dropped=%s total=%s", which, p.n, table.concat(names, ", "), Txt(p.dropped), Txt(p.total)))
	end
	-- 1.2.103: threat of each group pet unit on the Threat tab's mob
	do
		local mob = D.ThreatMob()
		add("threat pets: mob=" .. Txt(mob))
		for _, x in ipairs(D.PetUnits()) do
			if UnitExists(x.pet) then
				local okT, isTanking, status, scaled, rawPct, rawThreat = pcall(UnitDetailedThreatSituation, x.pet, mob)
				if okT then
					add(string.format("  unit %s (owner %s): name=%s guid=%s | tanking=%s status=%s scaled=%s rawPct=%s rawThreat=%s",
						x.pet, x.owner, Txt(Call(UnitName, x.pet)), Txt(Call(UnitGUID, x.pet)), Txt(isTanking), Txt(status), Txt(scaled), Txt(rawPct), Txt(rawThreat)))
				else
					add(string.format("  unit %s (owner %s): threat could not be read", x.pet, x.owner))
				end
			else
				add(string.format("  unit %s (owner %s): (not present)", x.pet, x.owner))
			end
		end
	end
	local gdb = rawget(_G, "ValhallaDB")
	if type(gdb) ~= "table" then gdb = {} _G.ValhallaDB = gdb end
	if type(gdb.meterDiag) ~= "table" then gdb.meterDiag = {} end
	local log = gdb.meterDiag
	log[#log + 1] = out
	while #log > 5 do table.remove(log, 1) end
	if ns.Print then
		ns:Print(L["meter: diagnostic saved in ValhallaDB.meterDiag. /reload (or log out) to write it to disk."])
	end
	return out
end

--------------------------------------------------------------------------------
-- settings (Settings tab and /vmeter)
--------------------------------------------------------------------------------
-- the Settings tab sets M.OnChange to refresh its checkboxes when the meter (lock button, /vmeter) changes something
local function Apply()
	if M.running and ns.MeterView then ns.MeterView.ApplyAll() end
	M.dirty = true
	M.UpdateShown()
	if M.OnChange then pcall(M.OnChange) end
end

function M.SetTheme(key) key = ThemeKey(key) if key then DB().theme = key Apply() end end
M.ThemeKey = ThemeKey
function M.SetLocked(v) DB().locked = v and true or false Apply() end
function M.SetTest(v) DB().test = v and true or false Apply() end
function M.SetCombatOnly(v) DB().combatOnly = v and true or false Apply() end
function M.SetScale(v)
	v = tonumber(v) or 1
	v = math.floor(v / 0.05 + 0.5) * 0.05
	DB().scale = math.max(0.6, math.min(1.6, v))
	Apply()
end
function M.SetTab(tab) DB().tab = (tab == "dps") and "dps" or "threat" Apply() end
function M.SetPetRows(v)
	local c = CharDB()
	if c then c.petRows = v and true or false else DB().petRows = v and true or false end
	if ns.MeterView and ns.MeterView.ApplyPets then ns.MeterView.ApplyPets() end
	Apply()
end
function M.SetSession(s) DB().session = (s == "overall") and "overall" or "current" Apply() end
function M.SavePos(point, relPoint, x, y)
	local p = DB().pos
	p.point, p.relPoint, p.x, p.y = point or "CENTER", relPoint or point or "CENTER", math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5)
end
function M.ResetPos() local p = DB().pos p.point, p.relPoint, p.x, p.y = "CENTER", "CENTER", 360, 0 Apply() end
function M.Themes()
	return { { "valhalla", L["Valhalla"] }, { "dungeonfire", L["Dungeon Fire"] }, { "emberforge", L["Ember Forge"] } }
end

-- /vmeter on | off | lock | unlock | combat | test | theme <valhalla|norse|dungeonfire|emberforge> | scale <0.6-1.6> | reset
function M.Slash(msg)
	msg = (msg or ""):lower()
	local cmd, arg = msg:match("^(%S*)%s*(.-)$")
	local db = DB()
	if cmd == "on" then M.SetEnabled(true)
	elseif cmd == "off" then M.SetEnabled(false)
	elseif cmd == "lock" then M.SetLocked(true)
	elseif cmd == "unlock" then M.SetLocked(false)
	elseif cmd == "test" then M.SetTest(not db.test)
	elseif cmd == "combat" then M.SetCombatOnly(db.combatOnly == false)
	elseif cmd == "theme" and arg == "arcanering" then
		if ns.Print then ns:Print(L["meter: the Arcane Ring theme was removed."]) end
		return
	elseif cmd == "theme" and ThemeKey(arg) then M.SetTheme(arg)
	elseif cmd == "scale" and tonumber(arg) then M.SetScale(arg)
	elseif cmd == "reset" then M.ResetPos()
	elseif cmd == "cleardata" then M.ResetData() return
	elseif cmd == "diag" then M.Diag() return
	elseif cmd == "pets" then
		M.SetPetRows(not M.PetRowsOn())
		if ns.Print then ns:Print(M.PetRowsOn() and L["meter: pets and minions show as their own rows on the Threat tab."] or L["meter: pets count in their owner's row on the Threat tab."]) end
		return
	elseif cmd == "" then M.SetEnabled(not db.enabled)
	else
		if ns.Print then ns:Print(L["meter: /vmeter on | off | lock | unlock | combat (show only in combat on/off) | test | theme valhalla (or norse)|dungeonfire|emberforge | scale 0.6-1.6 | reset"]) end
		return
	end
	if ns.Print then
		ns:Print(L["meter: %s, %s, %s, %s%s"]:format(db.enabled and L["on"] or L["off"], db.theme, db.locked and L["locked"] or L["unlocked"],
			db.combatOnly == false and L["always shown"] or L["only in combat"], db.test and L[", test mode"] or ""))
	end
end

if SlashCmdList then
	SLASH_VALHALLAMETER1 = "/vmeter"
	SlashCmdList.VALHALLAMETER = M.Slash
end
