-- Valhalla 1.2.88: the Threat & DPS Meter (Meter/). Settings: ValhallaDB.meter (Settings tab > Threat & DPS Meter, or
-- /vmeter). Off by default; while off it registers no events and does no work.
-- Show only in combat (on by default): it comes up when you (or anyone in your group) enter combat and fades out about
-- 4 s after the group leaves combat. Turned off, it stays on screen with the last fight (or its empty state).
-- Test mode and an unlocked meter (to move it) show it out of combat with example bars.
-- Locked, it lets clicks through except its tabs and its lock button; unlocked, drag it by its header.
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
}

-- visibility: hidden -> shown (combat) -> linger (4 s) -> fading -> hidden; forced (test / unlocked) stays shown
M.state = "hidden"
M.alpha = 0
M.dirty = true
local timer, poll, groupPoll = 0, 0, 0

local function DB() return mod.db or {} end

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

function M.OnEvent(_, event, unit)
	if event == "PLAYER_REGEN_DISABLED" then
		M.EnterCombat()
	elseif event == "PLAYER_REGEN_ENABLED" then
		M.CheckCombatEnd()
	elseif event == "UNIT_FLAGS" then
		-- a group member entering combat brings the meter up (only checked while it is down)
		if M.state ~= "shown" and GROUP_UNIT[unit or ""] and UnitAffectingCombat(unit) then M.EnterCombat() end
	elseif event == "PLAYER_ENTERING_WORLD" then
		D.Reset()
		if D.GroupInCombat() then M.EnterCombat() elseif M.state ~= "hidden" then M.state, M.alpha = "hidden", 0 M.UpdateShown() end
	else
		M.dirty = true
	end
end

function M.Start()
	if M.running then return end
	M.Sanitize()
	M.running = true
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

-- one tick of the meter's clock (its OnUpdate while shown); returns true when it should refresh
function M.Tick(dt)
	dt = dt or 0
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
	if M.UseSample() then return D.CollectSample(db.tab, GetTime and GetTime() or 0), db.tab end
	if db.tab == "dps" then return D.CollectDPS(db.session), "dps" end
	return D.CollectThreat(), "threat"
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
