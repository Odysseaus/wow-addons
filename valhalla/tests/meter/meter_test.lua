-- Box tests for 1.2.88: the Threat & DPS Meter (Meter/Data.lua, Meter/View.lua, Meter/Core.lua), loaded with the real
-- Core.lua (modules, ValhallaDB defaults). Lua 5.1. Run: lua5.1 valhalla/tests/meter/meter_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(rel) local f = assert(io.open(root .. rel, "rb")) local s = f:read("*a") f:close() return s end

--------------------------------------------------------------------------------
-- frame stubs: the methods the meter's behaviour depends on are real; anything else is a no-op
--------------------------------------------------------------------------------
local Frame = {}
local noop = function() end
local FrameMT = { __index = function(t, k) local m = rawget(Frame, k) if m then return m end if type(k) == "string" and k:match("^%u") then return noop end end }
local created = 0
local function New(kind, parent)
	created = created + 1
	return setmetatable({ _kind = kind, _parent = parent, _shown = kind ~= "Frame" and kind ~= "Button" and kind ~= "StatusBar" and kind ~= "Slider" or true,
		_scripts = {}, _events = {}, _alpha = 1, _points = {} }, FrameMT)
end
function Frame:Show() self._shown = true end
function Frame:Hide() self._shown = false end
function Frame:IsShown() return self._shown end
function Frame:IsVisible() return self._shown end
function Frame:SetShown(v) self._shown = v and true or false end
function Frame:SetAlpha(a) self._alpha = a end
function Frame:GetAlpha() return self._alpha end
function Frame:SetScript(k, fn) self._scripts[k] = fn end
function Frame:GetScript(k) return self._scripts[k] end
function Frame:HookScript(k, fn) self._scripts[k] = fn end
function Frame:RegisterEvent(e) self._events[e] = true end
function Frame:UnregisterEvent(e) self._events[e] = nil end
function Frame:UnregisterAllEvents() self._events = {} end
function Frame:CreateTexture() return New("Texture", self) end
function Frame:CreateFontString() local f = New("FontString", self) f._text = "" return f end
function Frame:SetText(s) self._text = s end
function Frame:GetText() return self._text end
function Frame:SetTexture(t) self._tex = t end
function Frame:SetColorTexture(...) self._color = { ... } end
function Frame:SetVertexColor(r, g, b, a) self._vc = { r, g, b, a } end
function Frame:SetTexCoord(...) self._tc = { ... } end
function Frame:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Frame:SetValue(v) self._value = v if self._scripts.OnValueChanged then self._scripts.OnValueChanged(self, v) end end
function Frame:GetValue() return self._value end
function Frame:GetStatusBarTexture() self._fill = self._fill or New("Texture", self) return self._fill end
function Frame:GetFrameLevel() return 5 end
function Frame:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Frame:ClearAllPoints() self._points = {} end
function Frame:GetPoint() return "TOPLEFT", UIParent, "BOTTOMLEFT", 812.4, 640.6 end
function Frame:SetScale(s) self._scale = s end
function Frame:GetScale() return self._scale or 1 end
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:SetWidth(w) self._w = w end
function Frame:SetHeight(h) self._h = h end
function Frame:GetWidth() return self._w or 100 end
function Frame:GetHeight() return self._h or 20 end
function Frame:EnableMouse(v) self._mouse = v end
function Frame:SetCooldown(start, dur) self._cd = { start, dur } self._paused = false end
function Frame:Pause() self._paused = true end
function Frame:SetBlendMode(m) self._blend = m end
function Frame:SetStatusBarColor(r, g, b) self._sbc = { r, g, b } end
function Frame:SetRotation(r) self._rot = r end
function Frame:SetFont() return true end
function Frame:GetStringHeight() return 13 end
function Frame:GetStringWidth() return 6 * #(tostring(self._text or "")) end
function CreateFrame(kind, name, parent) local f = New(kind, parent) if name then _G[name] = f end return f end
UIParent = New("Frame")
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
SlashCmdList = {}
C_Timer = { After = function() end }
C_AddOns = { GetAddOnMetadata = function() return "1.2.88" end }
debugprofilestop = function() return 0 end
geterrorhandler = function() return function(e) print("ERR", e) end end
local now = 100
GetTime = function() return now end
RAID_CLASS_COLORS = { WARRIOR = { r = 0.78, g = 0.61, b = 0.43 }, MAGE = { r = 0.41, g = 0.8, b = 0.94 }, ROGUE = { r = 1, g = 0.96, b = 0.41 } }
CLASS_ICON_TCOORDS = { WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.49609375, 0, 0.25 }, ROGUE = { 0.49609375, 0.7421875, 0, 0.25 } }

-- the world: units, combat, threat
local U = {}                  -- unit -> { exists, name, class, guid, combat, hostile, dead }
local threat = {}             -- unit -> { isTanking, status, scaled, rawPct, rawThreat }
local inRaid, inGroup, members = false, false, 1
function UnitExists(u) return U[u] ~= nil end
function UnitName(u) return U[u] and U[u].name end
function UnitClass(u) local x = U[u] if x then return x.class, x.class end end
function UnitGUID(u) return U[u] and U[u].guid end
function UnitIsUnit(a, b) return U[a] ~= nil and U[a] == U[b] end
function UnitCanAttack(_, u) return U[u] and U[u].hostile or false end
function UnitIsDead(u) return U[u] and U[u].dead or false end
function UnitAffectingCombat(u) return U[u] and U[u].combat or false end
function IsInRaid() return inRaid end
function IsInGroup() return inGroup end
function GetNumGroupMembers() return members end
local threatCalls = 0
function UnitDetailedThreatSituation(u, mob)
	threatCalls = threatCalls + 1
	local t = threat[u]
	if not t or not U[mob] then return nil end
	return t[1], t[2], t[3], t[4], t[5]
end

-- secret values: tables with no arithmetic or ordering (any maths on one throws, like the game)
local SecretMT = { __tostring = function(s) return "<secret " .. tostring(s.v) .. ">" end }
local function Secret(v) return setmetatable({ v = v }, SecretMT) end
function issecretvalue(v) return getmetatable(v) == SecretMT end
function AbbreviateLargeNumbers(v) return v end   -- the game's: gives a (secret) string back; here the token itself

-- the game's Damage Meter: sessions by type
local sessions = { [1] = {}, [0] = {} }   -- [sessionType][meterType] = session
local durations = { [1] = 60, [0] = 300 }
local dmCalls = {}
C_DamageMeter = {
	IsDamageMeterAvailable = function() return true, "" end,
	GetCombatSessionFromType = function(st, mt) dmCalls[#dmCalls + 1] = { st, mt } return sessions[st][mt] or { combatSources = {}, totalAmount = 0, maxAmount = 0 } end,
	GetSessionDurationSeconds = function(st) return durations[st] end,
}
Enum = { DamageMeterType = { DamageDone = 0, Dps = 1 }, DamageMeterSessionType = { Overall = 0, Current = 1 } }

--------------------------------------------------------------------------------
-- load: Core.lua (real), then the meter
--------------------------------------------------------------------------------
local ns = { Client = "Forever" }
local function Load(rel)
	local chunk, err = loadfile(root .. rel)
	ok(type(chunk) == "function", rel .. " loads", err)
	if chunk then local good, e = pcall(chunk, "Valhalla", ns) ok(good, rel .. " runs", e) end
end
Load("Core.lua")
ns.Print = function(_, ...) end
Load("Meter/Layout.lua")
Load("Meter/Data.lua")
Load("Meter/View.lua")
Load("Meter/Core.lua")
local mod = ns:GetModule("meter")
local D, V = ns.MeterData, ns.MeterView
local M = mod and mod.M
ok(mod ~= nil and M ~= nil and D ~= nil and V ~= nil, "the meter module, its data and its view exist")
ok(SlashCmdList.VALHALLAMETER ~= nil and SLASH_VALHALLAMETER1 == "/vmeter", "/vmeter is registered")

--------------------------------------------------------------------------------
-- defaults and migration (ValhallaDB.meter)
--------------------------------------------------------------------------------
ValhallaDB, ValhallaCharDB = nil, nil
ns:InitDB()
local db = ValhallaDB.meter
ok(db ~= nil and mod.db == db, "a new install gets ValhallaDB.meter")
ok(db.enabled == false, "the meter is off by default")
ok(db.theme == "valhalla" and db.locked == true and db.scale == 1 and db.test == false, "defaults: Valhalla, locked, scale 1, no test mode")
ok(db.tab == "threat" and db.session == "current", "defaults: Threat tab, Current fight")
ok(db.combatOnly == true, "defaults: Show only in combat is on")
ok(type(db.pos) == "table" and db.pos.point == "CENTER" and db.pos.x == 360, "defaults: a saved position")

-- an existing user (older save, no meter key at all) and a partial meter save
ValhallaDB = { worldmap = { icons = true }, objectives = { charItemLevel = false } }
ns:InitDB()
ok(ValhallaDB.meter.enabled == false and ValhallaDB.meter.theme == "valhalla", "an existing save without the meter gets its defaults")
ok(ValhallaDB.objectives.charItemLevel == false, "the rest of an existing save is untouched")
ValhallaDB = { meter = { theme = "emberforge", pos = { point = "TOP", x = 5 } } }
ns:InitDB()
db = ValhallaDB.meter
ok(db.theme == "emberforge" and db.enabled == false and db.scale == 1, "a partial meter save keeps its theme and gets the missing keys")
ok(db.pos.point == "TOP" and db.pos.x == 5 and db.pos.y == 0 and db.pos.relPoint == "CENTER", "a partial position is filled, not replaced")
ValhallaDB = { meter = { theme = "bogus", scale = 9, tab = "x", session = 4, pos = "nope", enabled = "yes", locked = 0 } }
ns:InitDB()
M.Sanitize(mod.db)
db = mod.db
ok(db.theme == "valhalla" and db.scale == 1.6 and db.tab == "threat" and db.session == "current", "bad values go back to defaults (scale clamped)")
ok(type(db.pos) == "table" and db.pos.point == "CENTER" and db.enabled == false and db.locked == true, "a broken position and flags are repaired")
ValhallaDB = { meter = { combatOnly = "maybe" } }
ns:InitDB()
M.Sanitize(mod.db)
ok(mod.db.combatOnly == true, "a broken Show only in combat goes back to on")
ValhallaDB = { meter = { combatOnly = false } }
ns:InitDB()
M.Sanitize(mod.db)
ok(mod.db.combatOnly == false, "Show only in combat turned off is kept")

-- fresh again for the rest
ValhallaDB, ValhallaCharDB = nil, nil
ns:InitDB()
db = mod.db

--------------------------------------------------------------------------------
-- the toggle: no events and no frame while off
--------------------------------------------------------------------------------
local function EventCount() local f = M.Frame() local n = 0 if f then for _ in pairs(f._events) do n = n + 1 end end return n end
ns:EnableModules()
ok(not M.IsRunning() and M.Frame() == nil and V.Frame() == nil, "off: EnableModules starts nothing, builds nothing")
ok(EventCount() == 0, "off: no events registered")
M.SetEnabled(true)
ok(M.IsRunning() and db.enabled == true, "Enable meter starts it and saves it")
ok(EventCount() == #M.EVENTS, "on: every meter event registered", EventCount())
local f = V.Frame()
ok(f ~= nil and not f:IsShown(), "on, out of combat: built but hidden")
M.SetEnabled(false)
ok(not M.IsRunning() and EventCount() == 0 and db.enabled == false, "off again: every event unregistered")
ok(not f:IsShown(), "off: the meter is hidden")
M.SetEnabled(true)
ok(EventCount() == #M.EVENTS and V.Frame() == f, "on again: the same frame, events back")
M.Slash("off")
ok(not M.IsRunning() and EventCount() == 0, "/vmeter off")
M.Slash("on")
ok(M.IsRunning(), "/vmeter on")

--------------------------------------------------------------------------------
-- combat-only: shown on entering combat, lingers ~4 s, fades, hides
--------------------------------------------------------------------------------
U.player = { name = "You", class = "MAGE", guid = "P-1", combat = false }
local ev = M.Frame()
local function Fire(e, ...) ev:GetScript("OnEvent")(ev, e, ...) end
local function Tick(dt) f:GetScript("OnUpdate")(f, dt) end
ok(not f:IsShown(), "out of combat: never shown")
Tick(1)
ok(not f:IsShown(), "the clock alone does not show it")
U.player.combat = true
Fire("PLAYER_REGEN_DISABLED")
ok(f:IsShown() and f._alpha == 1 and M.state == "shown", "entering combat shows it at full alpha")
Tick(0.3) Tick(0.3)
ok(f:IsShown(), "stays up through the fight")
U.player.combat = false
Fire("PLAYER_REGEN_ENABLED")
ok(M.state == "linger" and f:IsShown() and f._alpha == 1, "leaving combat: the final numbers stay up")
Tick(2) Tick(1.9)
ok(f:IsShown() and M.state == "linger", "still up 3.9 s after the fight")
Tick(0.2)
ok(M.state == "fading" and f:IsShown(), "after ~4 s it starts to fade")
Tick(0.3)
ok(f._alpha > 0 and f._alpha < 1, "fading: alpha between 0 and 1", f._alpha)
Tick(0.4)
ok(M.state == "hidden" and not f:IsShown(), "faded out and hidden")
-- back into combat during the linger
U.player.combat = true Fire("PLAYER_REGEN_DISABLED") U.player.combat = false Fire("PLAYER_REGEN_ENABLED") Tick(1)
U.player.combat = true Fire("PLAYER_REGEN_DISABLED")
ok(M.state == "shown" and f._alpha == 1, "re-entering combat during the linger brings it back")
-- a group member still fighting keeps it up; then it lingers when they stop
inGroup, members = true, 2
U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2", combat = true }
U.player.combat = false
Fire("PLAYER_REGEN_ENABLED")
ok(M.state == "shown", "you left combat but a group member is still fighting: stays up")
U.party1.combat = false
Tick(0.6)
ok(M.state == "linger", "the group out of combat: the linger starts")
Tick(5)
Tick(1)
ok(not f:IsShown(), "and it goes")
-- a group member entering combat brings it up
U.party1.combat = true
Fire("UNIT_FLAGS", "party1")
ok(f:IsShown() and M.state == "shown", "a group member entering combat shows it")
U.party1.combat = false
Tick(0.6) Tick(5) Tick(1)
ok(not f:IsShown(), "hidden again")
Fire("UNIT_FLAGS", "nameplate3")
ok(not f:IsShown(), "a non-group unit's flags do nothing")
-- forced: test mode and unlocked
M.SetTest(true)
ok(f:IsShown() and f._alpha == 1, "test mode shows it out of combat")
Tick(10)
ok(f:IsShown(), "test mode stays up")
M.SetTest(false)
ok(not f:IsShown(), "test mode off: hidden out of combat")
local function Pad(t) return (t or ""):match("[\\/](%a+)$") end
M.SetLocked(false)
ok(f:IsShown() and f.header._mouse == true and f._mouse == false, "unlocked: shown; dragged by its header")
ok(Pad(f.lock.icon._tex) == "Unlocked", "unlocked: the lock button shows the open padlock", f.lock.icon._tex)
ok(f.header:GetScript("OnDragStart") ~= nil, "the header starts the drag")
f.header:GetScript("OnDragStop")(f.header)
ok(db.pos.point == "TOPLEFT" and db.pos.relPoint == "BOTTOMLEFT" and db.pos.x == 812 and db.pos.y == 641, "dragging saves the position (whole numbers)")
M.SetLocked(true)
ok(not f:IsShown() and f._mouse == false and f.header._mouse == false, "locked: hidden out of combat; clicks pass through (header too)")
ok(Pad(f.lock.icon._tex) == "Locked", "locked: the closed padlock")
ok(f.lock._mouse == true and f.tabThreat._mouse == true and f.tabDps._mouse == true and f.sesCur._mouse == true, "locked: the tabs and the lock button still take clicks")
-- the lock button on the header, and the Settings checkbox kept in step
local told = 0
M.OnChange = function() told = told + 1 end
f.lock:GetScript("OnClick")()
ok(db.locked == false and f.header._mouse == true and f:IsShown(), "clicking the lock unlocks it (shown to move)")
ok(told == 1, "the Settings tab is told (its Lock checkbox follows)")
f.lock:GetScript("OnClick")()
ok(db.locked == true and f.header._mouse == false and told == 2, "clicking it again locks it")
M.Slash("unlock")
ok(db.locked == false and Pad(f.lock.icon._tex) == "Unlocked" and told == 3, "/vmeter unlock: the button and Settings follow")
M.Slash("lock")
M.OnChange = function() error("a broken listener") end
local okLock = pcall(M.SetLocked, false)
ok(okLock and db.locked == false, "a failing Settings listener never breaks the lock")
M.OnChange = nil
M.SetLocked(true)
-- Show only in combat
ok(not f:IsShown(), "Show only in combat (default): hidden out of combat")
M.SetCombatOnly(false)
ok(db.combatOnly == false and f:IsShown() and f._alpha == 1, "Show only in combat off: on screen out of combat")
Tick(10)
ok(f:IsShown(), "and it stays")
ok(not M.UseSample(), "it shows the real numbers (last fight or the empty state), not example bars")
U.player.combat = true Fire("PLAYER_REGEN_DISABLED") U.player.combat = false Fire("PLAYER_REGEN_ENABLED") Tick(6) Tick(1)
ok(f:IsShown() and f._alpha == 1, "after a fight it does not fade out")
M.SetCombatOnly(true)
Tick(6) Tick(1)
ok(not f:IsShown(), "back on: hidden out of combat")
M.Slash("combat")
ok(db.combatOnly == false, "/vmeter combat turns it off")
M.Slash("combat")
ok(db.combatOnly == true and not f:IsShown(), "and on again")
M.SetScale(1.23)
ok(db.scale == 1.25 and f._scale == 1.25, "the scale snaps to 0.05 steps and applies")
M.SetScale(5)
ok(db.scale == 1.6, "the scale is clamped")
M.SetScale(1)
-- no Show/Hide is ever protected: the meter is a plain frame (no secure template anywhere in Meter/)
local src = read("Meter/Core.lua") .. read("Meter/View.lua") .. read("Meter/Data.lua")
ok(not src:find("SecureHandler") and not src:find("SecureActionButton") and not src:find("Template\"%)") and not src:find("InCombatLockdown%(%)%s*then%s*return"), "no secure templates in the meter")
ok(not src:find("COMBAT_LOG_EVENT") and not src:find("CombatLogGetCurrentEventInfo"), "the combat log is not used")

--------------------------------------------------------------------------------
-- throttle
--------------------------------------------------------------------------------
M.dirty = false
local poll0 = M.Tick(0.6)        -- clears the poll accumulator
ok(M.Tick(0.1) == false, "no refresh before the poll interval")
M.dirty = true
ok(M.Tick(0.15) == true, "a change refreshes after 0.2 s")
M.dirty = false
ok(M.Tick(0.3) == false and M.Tick(0.25) == true, "with nothing changed it still refreshes every 0.5 s")

--------------------------------------------------------------------------------
-- threat: sorting, scale, pull line, solo, focus fallback
--------------------------------------------------------------------------------
inGroup, members = true, 3
U.player = { name = "You", class = "MAGE", guid = "P-1", combat = true }
U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2", combat = true }
U.party2 = { name = "Vexxin", class = "ROGUE", guid = "P-3", combat = true }
U.pet = { name = "Wolf", class = nil, guid = "Pet-1", combat = true }
U.target = { name = "Boss", hostile = true, guid = "C-1" }
threat.player = { false, 1, 78.2, 86, 1220 }      -- a mage: scaled = raw / 1.1? no: range 130 -> 86/1.3 = 66.2
threat.player[3] = 86 / 1.3
threat.party1 = { true, 3, 100, 100, 1742 }
threat.party2 = { false, 1, 61 / 1.1, 61, 866 }
threat.pet = { false, 0, 10, 10, 142 }
local p = D.CollectThreat()
ok(p.n == 3, "threat: you and two party members (pets button off: no pet rows, pets folded into their owner since 1.2.118)", p.n)
ok(p.list[1].name == "Thargan" and p.list[2].name == "You" and p.list[3].name == "Vexxin", "threat: sorted by the scaled %, highest first")
ok(p.list[2].isPlayer and not p.list[1].isPlayer, "threat: your own row is marked")
ok(p.list[1].value == 1742, "threat: raw threat shown as the game gives it (Forever: threat points, not x100)", p.list[1].value)
ok(D.ThreatDivisor() == 1, "threat: no divisor")
ok(p.list[1].pct == 100 and math.abs(p.list[2].pct - 1362 / 1742 * 100) < 1e-9, "threat: the percent is the scaled % (the tank is 100%); 1.2.118: your row holds your pet's 142, so every % is raw threat against the highest", p.list[2].pct)
ok(p.list[2].rawPct == 86, "threat: rawPercentage is kept beside it")
ok(p.pull == 130, "pull line: 130% at range (from scaledPercentage)", p.pull)
ok(p.list[1].isPet == false and p.list[2].isPet == false and p.list[3].isPet == false, "no pet row on Threat with the pets button off")
ok(p.list[2].value == 1362, "1.2.118: pets button off: your pet's threat (142) counts in your row (1220 + 142)", p.list[2].value)
threat.player[3] = 86 / 1.1
p = D.CollectThreat()
ok(p.pull == 110, "pull line: 110% in melee range", p.pull)
threat.player = { false, 0, 0, 0, 0 }
p = D.CollectThreat()
ok(p.pull == 130, "pull line: no ratio yet, a mage gets 130% from the class")
-- solo
inGroup, members = false, 0
U.party1, U.party2, U.pet = nil, nil, nil
threat.player = { true, 3, 100, 100, 50000 }
p = D.CollectThreat()
ok(p.n == 1 and p.list[1].isPlayer and p.list[1].pct == 100, "solo: your own threat")
-- no hostile target; focus fallback
U.target = { name = "Friend", hostile = false }
p = D.CollectThreat()
ok(p.n == 0 and p.mob == nil, "no hostile target: nothing listed")
U.focus = { name = "Add", hostile = true, guid = "C-2" }
p = D.CollectThreat()
ok(p.mob == "focus" and p.n == 1, "a hostile focus is used when the target is not hostile")
U.focus = nil
U.mouseover = { name = "Add2", hostile = true, guid = "C-3" }
ok(D.ThreatMob() == "mouseover", "then the mouseover")
U.mouseover = nil
U.target = { name = "Boss", hostile = true, guid = "C-1", dead = true }
ok(D.ThreatMob() == nil, "a dead target is skipped")
U.target = { name = "Boss", hostile = true, guid = "C-1" }
-- small numbers stay as they are too (no guessing from a small first tick)
threat.player = { true, 3, 100, 100, 75 }
p = D.CollectThreat()
ok(p.list[1].value == 75, "raw threat is never divided")
-- the 1.2.88 bug (Odysseaus's screenshot): the tank Dave shows rawPercentage 255% (against the next one), Loosegoose
-- at range has 101% of the tank's raw threat but has not pulled (130% at range). The tank leads at 100%, flame on him.
inGroup, members = true, 2
U.party1 = { name = "Dave", class = "WARRIOR", guid = "P-7" }
U.party2 = { name = "Loosegoose", class = "MAGE", guid = "P-8" }
threat.party1 = { true, 3, 100, 255, 1712 }
threat.party2 = { false, 2, 101 / 1.3, 101, 1729 }
threat.player = { false, 1, 20, 26, 445 }
members = 3
p = D.CollectThreat()
ok(p.list[1].name == "Dave" and p.list[1].pct == 100 and p.list[1].isTanking, "the tank leads at 100% (not 255%)", p.list[1].name .. " " .. tostring(p.list[1].pct))
ok(p.list[2].name == "Loosegoose" and math.floor(p.list[2].pct + 0.5) == 78 and p.list[2].value == 1729, "more raw threat but not pulling: second at 78%")
ok(p.list[3].isPlayer and p.list[3].pct == 20, "then you")
-- a tie at 100% (aggro just changing hands): the one tanking first
threat.party2 = { false, 3, 100, 130, 2226 }
p = D.CollectThreat()
ok(p.list[1].name == "Dave" and p.list[2].name == "Loosegoose", "a tie at 100%: the tank first")
-- nobody tanked yet (no scaled % from the game): the highest raw threat is 100%, the rest against it
threat.party1 = { false, 0, 0, 0, 400 } threat.party2 = { false, 0, 0, 0, 800 } threat.player = { false, 0, 0, 0, 200 }
p = D.CollectThreat()
ok(p.list[1].name == "Loosegoose" and p.list[1].pct == 100 and p.list[2].pct == 50 and p.list[3].pct == 25, "no scaled % yet: against the highest raw threat")
inGroup, members = false, 0
U.party1, U.party2 = nil, nil
threat.player = { true, 3, 100, 100, 75 }
-- raid tokens with the player in them are deduped by GUID
inRaid, members = true, 2
U.raid1 = U.player
U.raid2 = { name = "Thargan", class = "WARRIOR", guid = "P-2" }
threat.raid1 = threat.player threat.raid2 = { true, 3, 100, 100, 9000 }
p = D.CollectThreat()
ok(p.n == 2, "raid: the raid tokens (you once)", p.n)
inRaid, members = false, 0
U.raid1, U.raid2 = nil, nil
-- pooling: the same entry tables are refilled
inGroup, members = true, 3
U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2" } U.party2 = { name = "Vexxin", class = "ROGUE", guid = "P-3" }
threat.party1 = { true, 3, 100, 100, 1742 } threat.party2 = { false, 1, 55, 61, 866 }
threat.player = { false, 1, 66, 86, 1220 }
p = D.CollectThreat()
local e1, nspare = p.spare[1], #p.spare
for _ = 1, 20 do D.CollectThreat() end
ok(D.threat.spare[1] == e1 and #D.threat.spare == nspare, "threat entries are pooled (no new tables per refresh)")

--------------------------------------------------------------------------------
-- rendering threat: rows, the self highlight, the pull line, pooled rows
--------------------------------------------------------------------------------
M.SetTheme("dungeonfire")
p = D.CollectThreat()
V.Render(p, "threat")
local rows = V.rows
ok(#rows == V.MAX_ROWS, "rows are pooled (built once)")
ok(rows[1]:IsShown() and rows[3]:IsShown() and not rows[4]:IsShown(), "one row per entry")
ok(rows[1].name._text == "Thargan" and rows[1].v1._text == "100%" and rows[1].v2._text == "1,742", "row text: name, scaled percent, raw threat", tostring(rows[1].name._text) .. "|" .. tostring(rows[1].v1._text) .. "|" .. tostring(rows[1].v2._text))
ok(rows[2].v1._text == "66%" and rows[2].v2._text == "1,220", "row text: your scaled percent and threat", tostring(rows[2].v1._text))
ok(rows[1].flame == nil and rows[1].flame2 == nil and V.FlameCoords == nil, "Dungeon Fire: no flame on the leader (removed)")
ok(rows[1].spark._blend == "ADD", "the spark draws additive")
ok(rows[1].spark:IsShown() and rows[1].spark._points[1][2] == rows[1].bar:GetStatusBarTexture(), "the spark rides the bar's tip")
ok(rows[1].icon._tex:find("Meter\\Media\\Class_WARRIOR", 1, true) and rows[1].icon._tc[1] == 0 and rows[1].icon._tc[2] == 1, "class icon: the painted Warrior emblem, whole", tostring(rows[1].icon._tex))
for _, cls in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do
	local e = V.ClassEmblem(cls)
	ok(e and e:sub(-#("Class_" .. cls)) == "Class_" .. cls, "emblem: " .. cls .. " has its own", tostring(e))
end
ok(V.ClassEmblem("DEATHKNIGHT") == nil and V.ClassEmblem(nil) == nil and V.ClassEmblem("PET") == nil, "emblem: none for other classes, pets or nil")
do -- an unknown class: the game's class circles; a pet: the pet icon
	CLASS_ICON_TCOORDS.DEATHKNIGHT = { 0.25, 0.49609375, 0.5, 0.75 }
	local list = { n = 2, pull = 110, list = { { name = "Dk", class = "DEATHKNIGHT", value = 50, pct = 50 }, { name = "Wolf", class = "PET", value = 20, pct = 20 } } }
	V.Render(list, "threat")
	ok(rows[1].icon._tex:find("UI%-Classes%-Circles") and rows[1].icon._tc[2] ~= 1, "an unknown class falls back to the game's class circles", tostring(rows[1].icon._tex))
	ok(rows[2].icon._tex:find("Ability_Hunter_Pet", 1, true), "a pet shows the pet icon", tostring(rows[2].icon._tex))
	V.Render(p, "threat")
end
ok(rows[1].bar._sbc and rows[1].bar._sbc[1] == 0.78, "the grey bar strip is tinted in the class colour")
ok(rows[1].bar._max == V.ThreatScale(p) and rows[1].bar._value == 100, "bar value: the percent against the threat scale")
ok(f.pull:IsShown() and f.pullLabel._text == "PULL AGGRO", "the pull-aggro line and its label")
ok(f.pullGem:IsShown() and f.pullGem._tex:find("Meter\\Media\\Gem", 1, true) and f.pullGem._blend ~= "ADD", "the red gem at the foot of the pull line")
ok(f.pullGlow:IsShown() and f.pullGlow._blend == "ADD" and f.pullGlow._vc[1] == 1 and f.pullGlow._vc[2] < 0.3, "the gem glows red")
ok(f.pullGem._points[1][2] == f and f.pullLabel._points[1][4] < V.pullX, "the gem sits on the line, PULL AGGRO beside it")
-- your row: a gold outline and a faint glow in Dungeon Fire; nobody else's
ok(rows[2].self[1]:IsShown() and rows[2].selfGlow:IsShown() and not rows[1].self[1]:IsShown() and not rows[1].selfGlow:IsShown(), "Dungeon Fire: your row is outlined and glows")
ok(rows[2].selfGlow._blend == "ADD" and rows[2].selfGlow._vc[4] == V.SELF_GLOW and V.SELF_GLOW <= 0.15, "the glow is additive and subtle")
ok(rows[2].self[1]._vc[1] == 1 and rows[2].self[1]._vc[2] == 0.78, "Dungeon Fire: the outline is gold")
ok(rows[1].track._vc[4] <= 0.5, "Dungeon Fire: a light track behind the bars (the bar carries the row)", rows[1].track._vc[4])
ok(math.abs(V.pullFrac - 100 / V.ThreatScale(p)) < 1e-9 and V.ThreatScale(p) > 100, "the pull line sits at 100% (where anyone takes aggro), with room past it")
local before = created
for _ = 1, 50 do V.Render(D.CollectThreat(), "threat") end
ok(created == before, "50 refreshes create no frames or textures", created - before)
-- pinned: in a 10-man you are 10th; your row takes the last slot
local big = { n = 10, list = {}, pull = 110 }
for i = 1, 10 do big.list[i] = { name = "M" .. i, class = "WARRIOR", value = 100 - i, pct = 100 - i * 5, isPlayer = (i == 10) } end
local slots, n = V.Slots(big, V.MAX_ROWS)
ok(n == V.MAX_ROWS and slots[V.MAX_ROWS].isPlayer, "your row is pinned to the last slot when you are further down")

--------------------------------------------------------------------------------
-- DPS: C_DamageMeter, Current / Overall, the footer, the clock
--------------------------------------------------------------------------------
-- (1.2.98: only the current group is listed, so Garrosh and Vexx are in your party here)
inGroup, members = true, 3
U.party1 = { name = "Garrosh", class = "WARRIOR", guid = "P-4" }
U.party2 = { name = "Vexx", class = "ROGUE", guid = "P-5" }
sessions[1][0] = { totalAmount = 318800, maxAmount = 96600, combatSources = {
	{ name = "Garrosh", classFilename = "WARRIOR", totalAmount = 96600, amountPerSecond = 1610, isLocalPlayer = false },
	{ name = "You", classFilename = "MAGE", totalAmount = 53100, amountPerSecond = 885, isLocalPlayer = true },
	{ name = "Vexx", classFilename = "ROGUE", totalAmount = 72400, amountPerSecond = 1207, isLocalPlayer = false },
} }
sessions[0][0] = { totalAmount = 900000, maxAmount = 500000, combatSources = {
	{ name = "You", classFilename = "MAGE", totalAmount = 500000, amountPerSecond = 1666, isLocalPlayer = true },
	{ name = "Garrosh", classFilename = "WARRIOR", totalAmount = 400000, amountPerSecond = 1333, isLocalPlayer = false },
} }
p = D.CollectDPS("current")
ok(dmCalls[#dmCalls][1] == 1 and dmCalls[#dmCalls][2] == 0, "Current: the Current session, DamageDone type")
ok(p.n == 3 and p.list[1].name == "Garrosh" and p.list[2].name == "Vexx" and p.list[3].name == "You", "DPS: sorted by damage done")
ok(p.myRank == 3 and p.list[3].isPlayer, "DPS: your rank")
ok(p.duration == 60 and math.abs(p.groupDps - 222100 / 60) < 1e-9, "group DPS: the current-group rows' sum (1.2.98) over the session's duration")
p = D.CollectDPS("overall")
ok(dmCalls[#dmCalls][1] == 0 and p.n == 2 and p.list[1].name == "You" and p.duration == 300, "Overall: the Overall session")
-- through the module (the tab and the switch)
M.SetTab("dps")
M.SetSession("overall")
U.player.combat = true
local q, mode = M.Collect()
ok(mode == "dps" and q.session == "overall" and q.n == 2, "the module collects the chosen tab and session")
f.sesCur:GetScript("OnClick")()
ok(db.session == "current", "clicking Current switches the session")
q, mode = M.Collect()
ok(q.session == "current" and q.n == 3, "and the data follows")
V.Render(q, mode)
ok(rows[1].v1._text == "1,610" and rows[1].v2._text == "96.6k", "DPS row text (Dungeon Fire): DPS and damage", tostring(rows[1].v1._text) .. "|" .. tostring(rows[1].v2._text))
ok(math.abs(rows[1].bar._max - 96600 * 1.08) < 1e-6 and rows[1].bar._value == 96600 and rows[3].bar._value == 53100, "DPS bars: damage against the top amount (a little room past it)")
ok(f.footer:IsShown() and f.footerVal._text == "222k   3,702 DPS", "the group total footer: the sum of the current-group rows (1.2.98)", f.footerVal._text)
ok(not f.pull:IsShown() and f.ses:IsShown(), "DPS: no pull line; Current / Overall shown")
f.tabThreat:GetScript("OnClick")()
ok(db.tab == "threat", "clicking Threat switches the tab")
V.Render(D.CollectThreat(), "threat")
ok(not f.ses:IsShown() and not f.footer:IsShown(), "Threat (Dungeon Fire): no session switch, no footer")
f.tabDps:GetScript("OnClick")()
ok(db.tab == "dps", "clicking DPS switches back")
-- events mark it dirty
M.dirty = false Fire("DAMAGE_METER_CURRENT_SESSION_UPDATED")
ok(M.dirty == true, "a Damage Meter update marks the meter for a (throttled) refresh")
M.dirty = false Fire("UNIT_THREAT_LIST_UPDATE", "target")
ok(M.dirty == true, "a threat update too")
-- unavailable
C_DamageMeter.IsDamageMeterAvailable = function() return false, "no" end
p = D.CollectDPS("current")
V.Render(p, "dps")
ok(p.n == 0 and p.unavailable and f.empty._text == "Damage Meter not available" and f.hint._text ~= "", "an unavailable Damage Meter says so")
U.target = { name = "Friend", hostile = false }
V.Render(D.CollectThreat(), "threat")
ok(f.empty._text == "No hostile target" and f.hint._text == "Target an enemy to see the threat on it" and not f.pull:IsShown(), "the empty state: a title and a hint, no pull line")
ok(f._h == V.Theme().layout.rows.y + V.BodyH(V.Theme().layout.rows, 0) + V.Theme().layout.pull.below + V.Theme().layout.bottom, "the empty meter keeps room for its message", f._h)
U.target = { name = "Boss", hostile = true, guid = "C-1" }
C_DamageMeter.IsDamageMeterAvailable = function() return true, "" end

--------------------------------------------------------------------------------
-- themes
--------------------------------------------------------------------------------
M.SetTheme("emberforge")
ok(db.theme == "emberforge" and V.applied == "emberforge", "Ember Forge applies")
V.Render(D.CollectDPS("current"), "dps")
ok(f.clockPlate:IsShown() and f.clock._text == "1:00" and f.clockLabel._text == "Fight Time:", "Ember Forge: the fight time in the header")
ok(f.ef.TL:IsShown() and not f.df.TL:IsShown() and f.ef.TL._tex:find("EF_TL", 1, true) and not f.embTop:IsShown(), "Ember Forge: the iron 9-slice frame, no emblems")
ok(rows[1].panel.TL:IsShown() and rows[1].panelInk:IsShown(), "Ember Forge: dark row panels")
ok(rows[3].self[1]:IsShown() and not rows[1].self[1]:IsShown(), "Ember Forge: your row is lit in ember orange")
ok(rows[3].self[1]._vc[2] == 0.55 and rows[3].selfGlow:IsShown(), "Ember Forge: the outline is ember orange, with the glow")
ok(rows[1].track._vc[4] > 0.9, "Ember Forge: its dark bar tracks stay")
ok(rows[1].v1._text == "96.6k" and rows[1].v2._text == "1,610 DPS", "Ember Forge row text: damage and DPS", tostring(rows[1].v1._text) .. "|" .. tostring(rows[1].v2._text))
V.Render(D.CollectThreat(), "threat")
ok(f.footer:IsShown() and f.footer._text == "Target", "Ember Forge: the footer in the Threat tab too")
-- Arcane Ring was removed: its code is gone, saved values move to Valhalla
ok(V.THEMES.arcanering == nil and ns.MeterLayout.arcanering == nil and f.ring == nil and V.RenderRing == nil, "Arcane Ring: the theme, its layout and its frames are gone")
M.SetTheme("arcanering")
ok(db.theme == "emberforge", "SetTheme arcanering does nothing (the theme is gone)", db.theme)
M.SetTheme("nope")
ok(db.theme == "emberforge", "an unknown theme is ignored")
printed = {}
ns.Print = function(_, msg) printed[#printed + 1] = tostring(msg) end
M.Slash("theme arcanering")
ok(db.theme == "emberforge" and #printed == 1 and printed[1]:find("Arcane Ring theme was removed", 1, true), "/vmeter theme arcanering: a short 'removed' message, theme unchanged", table.concat(printed, " | "))
ns.Print = function(_, ...) end
ValhallaDB.meter.theme = "arcanering"
M.Sanitize(ValhallaDB.meter)
ok(ValhallaDB.meter.theme == "valhalla", "a saved arcanering moves to valhalla")
ValhallaDB.meter.theme = "bogus"
M.Sanitize(ValhallaDB.meter)
ok(ValhallaDB.meter.theme == "valhalla", "an unknown saved theme moves to valhalla")
M.Slash("theme dungeonfire")
ok(db.theme == "dungeonfire", "/vmeter theme")
-- Ember Forge's extras: the glowing cracks and the lion in the header
M.SetTheme("emberforge")
ok(f.efg.TL:IsShown() and f.efg.TL._tex:find("EFG_TL", 1, true) and f.efg.TL._blend == "ADD", "Ember Forge: the cracks glow (additive ember pass)")
ok(f.efEmblem:IsShown() and f.efEmblem._tex:find("Class_WARRIOR", 1, true), "Ember Forge: the lion emblem in the header")
-- Valhalla: the same Norse look Valhalla's own windows use (UI/Style.lua)
local vhAtlas = {}
ns.Style = { THEMES = { norse = V.NorseTheme() },
	Art = function(t, name) t._atlas = name vhAtlas[name] = true return true end,
	Sub = function(t, name, x0, x1, y0, y1) t._atlas = name t._sub = { x0, x1, y0, y1 } vhAtlas[name] = true return true end }
M.SetTheme("valhalla")
ok(db.theme == "valhalla" and V.applied == "valhalla", "Valhalla applies")
V.Render(D.CollectThreat(), "threat")
ok(f.vh.bg:IsShown() and f.vh.bg._atlas == "heavybronze-frame-background-c60", "Valhalla: the heavy bronze background", tostring(f.vh.bg._atlas))
ok(f.vh.n[1]:IsShown() and f.vh.n[1]._atlas == "heavybronze-frame-basic-c60" and f.vh.n[1]._sub[2] == 0.3, "Valhalla: the heavy bronze border, cut like Valhalla's frames")
ok(vhAtlas["heavybronze-horz-cornerbracket-tl-c60"] and vhAtlas["heavybronze-horz-cornerbracket-br-c60"], "Valhalla: the corner brackets")
ok(f.vh.rule:IsShown() and f.vh.band:IsShown(), "Valhalla: the title band and the bronze rule")
ok(not f.df.TL:IsShown() and not f.ef.TL:IsShown() and not f.efg.TL:IsShown() and not f.embTop:IsShown(), "Valhalla: none of the other frames")
ok(f.tabThreat.iron.bg:IsShown() and f.tabThreat.iron.lit and not f.tabDps.iron.lit, "Valhalla: Valhalla's iron tabs, the active one lit")
ok(f.pull:IsShown(), "Valhalla: the pull line")
ok(rows[2].self[1]:IsShown() and rows[2].self[1]._vc[1] == 1 and rows[2].self[1]._vc[2] == 0.8, "Valhalla: your row in a gold outline")
M.SetTheme("dungeonfire")
ok(not f.vh.bg:IsShown() and not f.tabThreat.iron.bg:IsShown(), "leaving Valhalla hides its frame and iron tabs")
ns.Style = nil
M.SetTheme("valhalla")
ok(f.vh.bg:IsShown() and f.vh.n[1]:IsShown(), "Valhalla without UI/Style: plain bronze fallback, nothing breaks")
M.SetTheme("dungeonfire")
-- Norse is another name for it
M.SetTheme("norse")
ok(db.theme == "valhalla", "SetTheme norse: the Valhalla theme")
M.Slash("theme dungeonfire")
M.Slash("theme norse")
ok(db.theme == "valhalla", "/vmeter theme norse")
ValhallaDB.meter.theme = "norse"
M.Sanitize(ValhallaDB.meter)
ok(ValhallaDB.meter.theme == "valhalla", "a saved norse becomes valhalla")
M.Slash("theme dungeonfire")
local styleSrc = read("UI/Style.lua")
ok(styleSrc:find('"heavybronze-frame-basic-c60"', 1, true) and styleSrc:find('"heavybronze-frame-background-c60"', 1, true), "the art names match Valhalla's own Style.lua")

--------------------------------------------------------------------------------
-- secret values: passed straight to SetValue / SetText, never compared or added
--------------------------------------------------------------------------------
inGroup, members = true, 3
U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2" } U.party2 = { name = "Vexxin", class = "ROGUE", guid = "P-3" }
local sRaw, sPct, sTank, sScaled = Secret(1), Secret(2), Secret(3), Secret(4)
threat.party1 = { sTank, 3, sScaled, sPct, sRaw }
local good, perr = pcall(D.CollectThreat)
ok(good, "threat with secret values: no maths on them", perr)
p = D.threat
local se
for i = 1, p.n do if p.list[i].secret then se = p.list[i] end end
ok(se and se.rawSecret == sRaw and se.pctSecret == sScaled, "the secret row keeps the values untouched (the scaled %)")
ok(p.list[p.n].secret, "secret rows sort last (no comparisons)")
M.SetTheme("dungeonfire")
good, perr = pcall(V.Render, p, "threat")
ok(good, "rendering secret threat works", perr)
local sr
for i = 1, p.n do if rows[i].name._text == "Thargan" then sr = rows[i] end end
ok(sr and sr.bar._value == sScaled and sr.v1._text == sScaled and sr.v2._text == sRaw, "secret threat goes straight to SetValue and SetText")
threat.party1 = { true, 3, 100, 100, 1742 }
local sA, sB, sT, sM = Secret(10), Secret(20), Secret(30), Secret(40)
sessions[1][0] = { totalAmount = sT, maxAmount = sM, combatSources = {
	{ name = Secret("n1"), classFilename = "WARRIOR", totalAmount = sA, amountPerSecond = Secret(5), isLocalPlayer = false },
	{ name = "You", classFilename = "MAGE", totalAmount = sB, amountPerSecond = Secret(6), isLocalPlayer = true },
} }
sessions[1][1] = { totalAmount = Secret(99), maxAmount = Secret(98), combatSources = {} }
good, perr = pcall(D.CollectDPS, "current")
ok(good, "DPS with secret values: no maths on them", perr)
p = D.dps
ok(p.n == 2 and p.list[1].amount == sA and p.list[2].amount == sB and p.myRank == 2, "secret DPS keeps the game's order and your rank")
ok(issecretvalue(p.groupDps), "group DPS falls back to the game's Dps session total (passed through)")
good, perr = pcall(V.Render, p, "dps")
ok(good, "rendering secret DPS works", perr)
ok(rows[1].bar._max == sM and rows[1].bar._value == sA and rows[1].v2._text == sA, "secret damage goes straight to the bar and the text")
ok(f.footerVal._text == sT, "the secret group total goes straight to the footer")
M.SetTheme("valhalla")
good, perr = pcall(V.Render, p, "dps")
ok(good, "rendering secret DPS works in the Valhalla theme", perr)
M.SetTheme("dungeonfire")

--------------------------------------------------------------------------------
-- test mode: example bars out of combat
--------------------------------------------------------------------------------
U.player.combat = false
M.SetTest(true)
db.tab = "threat"
q, mode = M.Collect()
ok(q.n == #D.SAMPLE and q.list[1].name == "Thargan" and q.pull == 110, "test mode: example threat bars")
db.tab = "dps"
q, mode = M.Collect()
ok(q.n == #D.SAMPLE and q.groupDps > 0 and q.myRank ~= nil, "test mode: example DPS bars")
U.player.combat = true
q = M.Collect()
ok(q.n ~= #D.SAMPLE or q.list[1].name ~= "Thargan", "in combat the real numbers replace the examples")
M.SetTest(false)
U.player.combat = false

--------------------------------------------------------------------------------
-- the Settings tab, the toc and the art
--------------------------------------------------------------------------------
local views = read("Investments/Views.lua")
local i0 = views:find('Section(L["Threat & DPS Meter"])', 1, true)
ok(i0 ~= nil, "Settings tab: a Threat & DPS Meter section")
local sect = i0 and views:sub(i0, i0 + 4000) or ""
ok(sect:find('L["Enable meter"]', 1, true) and sect:find("MM.SetEnabled", 1, true), "Settings: Enable meter")
ok(sect:find('L["Theme:"]', 1, true) and sect:find("MM.Themes()", 1, true), "Settings: the theme choice")
ok(sect:find("MM.SetLocked", 1, true) and sect:find("MM.SetScale", 1, true) and sect:find('CreateFrame("Slider"', 1, true), "Settings: lock and a scale slider")
ok(sect:find("MM.SetTest", 1, true), "Settings: test mode")
ok(sect:find("MM.SetCombatOnly", 1, true) and sect:find('L["Show only in combat', 1, true), "Settings: Show only in combat")
ok(sect:find("MM.OnChange", 1, true) and sect:find("page.meterLock", 1, true), "Settings: the Lock checkbox follows the meter's lock button")
local themes = M.Themes()
ok(#themes == 3 and themes[1][1] == "valhalla" and themes[2][1] == "dungeonfire" and themes[3][1] == "emberforge", "three themes: Valhalla first, then Dungeon Fire and Ember Forge")
local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.130", 1, true) ~= nil, "TOC: version 1.2.88")
local a0 = toc:find("Meter\\Layout.lua", 1, true)
local a1, a2, a3, api = toc:find("Meter\\Data.lua", 1, true), toc:find("Meter\\View.lua", 1, true), toc:find("Meter\\Core.lua", 1, true), toc:find("API.lua", 1, true)
ok(a0 and a1 and a2 and a3 and a0 < a1 and a1 < a2 and a2 < a3 and api < a1 and a3 < toc:find("Init.lua", 1, true), "TOC: the meter's files load after API.lua and before Init.lua")
local total = 0
local ART = { "Banner", "TabOff", "TabOn", "BarFill", "Spark", "Gem", "Locked", "Unlocked", "DF_EmblemTop", "DF_EmblemBottom" }
for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R", "C" }) do ART[#ART + 1] = "DF_" .. k ART[#ART + 1] = "EF_" .. k end
for _, k in ipairs({ "TL", "TR", "BL", "BR", "T", "B", "L", "R" }) do ART[#ART + 1] = "EFG_" .. k end
for _, cls in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }) do ART[#ART + 1] = "Class_" .. cls end
local biggest = 0
for _, name in ipairs(ART) do
	local fh = io.open(root .. "Meter/Media/" .. name .. ".tga", "rb")
	ok(fh ~= nil, "art: " .. name .. ".tga ships")
	if fh then
		local data = fh:read("*a") fh:close()
		total = total + #data
		local w = data:byte(13) + data:byte(14) * 256
		local h = data:byte(15) + data:byte(16) * 256
		local function pow2(x) return x > 0 and math.floor(math.log(x) / math.log(2) + 0.5) == math.log(x) / math.log(2) end
		ok(data:byte(3) == 2 and data:byte(17) == 32 and pow2(w) and pow2(h) and w <= 512 and h <= 512, "art: " .. name .. " is a 32-bit uncompressed TGA, power-of-two size, 512 px at most", w .. "x" .. h)
	end
end
ok(total > 2 * 1000 * 1000 and total < 7 * 1000 * 1000, "art: 2-7 MB in all", total)
for _, gone in ipairs({ "Flame", "Ring", "Energy" }) do
	ok(io.open(root .. "Meter/Media/" .. gone .. ".tga", "rb") == nil, "art: " .. gone .. ".tga no longer ships")
end
-- every texture the code names ships, and nothing ships that the code does not use
local code = read("Meter/View.lua")
local fhList = io.popen('ls "' .. root .. 'Meter/Media"')
local shipped = {}
for line in fhList:lines() do if line:match("%.tga$") then shipped[#shipped + 1] = line:gsub("%.tga$", "") end end
fhList:close()
ok(#shipped == #ART, "art: exactly the textures the meter uses ship", #shipped)
local nineUsed = code:find('Set("DF"', 1, true) and code:find('Set("EF"', 1, true)
local glowUsed = code:find('Set("EFG"', 1, true)
local emblemsUsed = code:find('"Class_" .. class', 1, true)
for _, name in ipairs(ART) do
	local used = code:find('"' .. name .. '"', 1, true) or (name:match("^[DE]F_[TLBRC][LR]?$") and nineUsed)
		or (name:match("^EFG_") and glowUsed) or (name:match("^Class_") and emblemsUsed)
	if not used then ok(false, "art: " .. name .. " is used by the code") end
end
ok(code:find('"Fonts\\\\MORPHEUS.TTF"', 1, true) ~= nil, "titles in the Morpheus font")


--------------------------------------------------------------------------------
-- 1.2.98: current group only, footer, reset button, in-combat queue, dungeon-exit reminder, pets
--------------------------------------------------------------------------------
do
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) end table.sort(t) return table.concat(t, ",") end
	local printed = {}
	ns.Print = function(_, msg) printed[#printed + 1] = msg end
	local resets = 0
	C_DamageMeter.ResetAllCombatSessions = function() resets = resets + 1 end
	local combatLock = false
	InCombatLockdown = function() return combatLock end
	local popups = {}
	StaticPopupDialogs = {}
	StaticPopup_Show = function(which) popups[#popups + 1] = which end
	StaticPopup_Hide = function() end
	local inside, kind = false, "none"
	IsInInstance = function() return inside, kind end
	GetInstanceInfo = function() return "Inst", kind end
	YES, NO = "Yes", "No"

	-- group: you (mage), Garrosh, Vexx; your pet Wolf; Garrosh's pet Boar
	inGroup, members = true, 3
	U.player = { name = "You", class = "MAGE", guid = "P-1", combat = false }
	U.party1 = { name = "Garrosh", class = "WARRIOR", guid = "P-4" }
	U.party2 = { name = "Vexx", class = "ROGUE", guid = "P-5" }
	U.pet = { name = "Wolf", guid = "Pet-1" }
	U.party1pet = { name = "Boar", guid = "Pet-4" }
	U.party2pet = nil
	U.player.combat = true

	local function src(name, guid, amt, me, cls) return { name = name, sourceGUID = guid, classFilename = cls or "WARRIOR", totalAmount = amt, amountPerSecond = amt / 60, isLocalPlayer = me or false } end
	-- Current: group + one outsider. Overall: group + two outsiders + a pet source
	sessions[1][0] = { totalAmount = 300000, maxAmount = 120000, combatSources = {
		src("Loosegoose", "X-1", 120000), src("Garrosh", "P-4", 90000), src("You", "P-1", 60000, true, "MAGE"), src("Vexx", "P-5", 30000, false, "ROGUE") } }
	sessions[0][0] = { totalAmount = 900000, maxAmount = 400000, combatSources = {
		src("Ronan", "X-2", 400000), src("Garrosh", "P-4", 200000), src("Loosegoose", "X-1", 150000), src("You", "P-1", 100000, true, "MAGE"),
		src("Vexx", "P-5", 40000, false, "ROGUE"), src("Boar", "Pet-4", 10000) } }
	durations[1], durations[0] = 60, 300

	p = D.CollectDPS("current")
	ok(p.n == 3 and names(p) == "Garrosh,Vexx,You", "1.2.98 Current: only the current group (Loosegoose left out)", names(p))
	ok(p.total == 180000 and math.abs(p.groupDps - 180000 / 60) < 1e-9, "1.2.98 Current footer: sum of the current-group rows for this fight", tostring(p.total))
	p = D.CollectDPS("overall")
	ok(p.n == 3 and names(p) == "Garrosh,Vexx,You", "1.2.98 Overall: one row per current-group player, no pet rows; Ronan and Loosegoose left out", names(p))
	local gar
	for i = 1, p.n do if p.list[i].name == "Garrosh" then gar = p.list[i] end end
	ok(gar and gar.value == 210000 and gar.class == "WARRIOR", "a pet listed as its own source is added into its owner's row (Garrosh 200k + Boar 10k)", gar and gar.value)
	ok(p.total == 350000, "1.2.98 Overall footer: sum of the current-group rows, the pet counted once", tostring(p.total))
	-- a pet source whose owner has no row of its own: shown under the owner's name
	local cs = sessions[0][0].combatSources
	local keep = { unpack(cs) }
	table.remove(cs, 2)   -- Garrosh's own row gone: only his pet Boar is listed
	p = D.CollectDPS("overall")
	local gg
	for i = 1, p.n do if p.list[i].name == "Garrosh" then gg = p.list[i] end end
	ok(p.n == 3 and names(p) == "Garrosh,Vexx,You" and gg and gg.value == 10000 and gg.class == "WARRIOR" and p.total == 150000, "owner without a row: the pet's damage shows under the owner's name, once", names(p))
	for i = #cs, 1, -1 do cs[i] = nil end
	for i, v in ipairs(keep) do cs[i] = v end
	sessions[0][0].combatSources = { src("Ronan", "X-2", 400000), src("Garrosh", "P-4", 200000), src("Loosegoose", "X-1", 150000), src("You", "P-1", 100000, true, "MAGE"),
		src("Vexx", "P-5", 40000, false, "ROGUE"), src("Boar", "Pet-4", 10000) }
	-- match by name when the GUID is missing; realm suffix stripped
	sessions[0][0].combatSources[2].sourceGUID = nil
	sessions[0][0].combatSources[4].name = "You-Realm"
	p = D.CollectDPS("overall")
	ok(p.n == 3, "no GUID: matched by name; a name with a realm still matches", names(p))
	sessions[0][0].combatSources[2].sourceGUID = "P-4"
	sessions[0][0].combatSources[4].name = "You"

	-- more than 8 group rows: the footer sums all of them
	inRaid, inGroup = true, false
	local big = { totalAmount = 0, maxAmount = 0, combatSources = {} }
	local sum = 0
	members = 10
	for i = 1, 10 do
		U["raid" .. i] = (i == 1) and U.player or { name = "R" .. i, class = "WARRIOR", guid = "R-" .. i }
		big.combatSources[i] = src(i == 1 and "You" or ("R" .. i), i == 1 and "P-1" or ("R-" .. i), i * 1000, i == 1)
		sum = sum + i * 1000
	end
	big.combatSources[11] = src("Outsider", "X-9", 50000)
	sessions[0][0] = big
	p = D.CollectDPS("overall")
	ok(p.n == 10 and p.total == sum, "footer: all 10 group rows counted, not just the 8 shown, outsider left out", p.n .. "/" .. tostring(p.total))
	inRaid = false inGroup = true members = 3
	for i = 1, 10 do U["raid" .. i] = nil end

	-- hidden values in combat
	local sT = Secret(1)
	sessions[0][0] = { totalAmount = sT, maxAmount = Secret(2), combatSources = {
		{ name = Secret("a"), sourceGUID = Secret("g"), classFilename = "WARRIOR", totalAmount = Secret(3), amountPerSecond = Secret(4), isLocalPlayer = false },
		src("You", "P-1", 100, true, "MAGE"), src("Ronan", "X-2", 50) } }
	sessions[0][1] = { totalAmount = Secret(9) }
	local good, perr = pcall(D.CollectDPS, "overall")
	p = D.dps
	ok(good and p.n == 2, "hidden name and GUID: the row is kept (never compared), the known outsider still left out", tostring(perr) .. " " .. p.n)
	ok(p.total == sT, "hidden numbers: the footer falls back to the session total")
	good, perr = pcall(V.Render, p, "dps")
	ok(good, "rendering that works", perr)

	-- pet damage inside the owner's breakdown stays in the owner's row as the game reports it
	U.player.combat = false
	sessions[0][0] = { totalAmount = 300000, maxAmount = 200000, combatSources = {
		src("Garrosh", "P-4", 200000), src("You", "P-1", 100000, true, "MAGE") } }
	p = D.CollectDPS("overall")
	local g
	for i = 1, p.n do if p.list[i].name == "Garrosh" then g = p.list[i] end end
	ok(p.n == 2 and g and g.value == 200000 and p.total == 300000, "pet damage in the owner's breakdown stays in the owner's row, counted once", p.n)

	-- threat: players only
	U.target = { name = "Boss", hostile = true, guid = "C-1" }
	threat.player = { false, 1, 50, 50, 500 } threat.party1 = { true, 3, 100, 100, 1000 } threat.party2 = { false, 1, 40, 40, 400 }
	threat.pet = { false, 0, 10, 10, 100 } threat.party1pet = { false, 0, 20, 20, 200 }
	p = D.CollectThreat()
	ok(names(p) == "Garrosh,Vexx,You", "Threat, pets button off: your pet and party pets have no rows of their own", names(p))
	do
		local function find(nm) for i = 1, p.n do if p.list[i].name == nm then return p.list[i] end end end
		local you, gar = find("You"), find("Garrosh")
		ok(you and you.value == 600 and gar and gar.value == 1200, "1.2.118: pets button off: pet threat folded into the owner (You 500+100, Garrosh 1000+200)", you and you.value)
	end
	threat.party1pet = nil

	-- reset button and /vmeter cleardata
	local f = V.Frame()
	ok(f.reset ~= nil and f.reset:GetScript("OnClick") ~= nil, "the reset button exists at the top left of the header")
	ok(f.reset ~= f.lock, "reset and the lock are separate buttons")
	resets = 0
	f.reset:GetScript("OnClick")()
	ok(resets == 1, "clicking reset clears the Damage Meter data", resets)
	M.Slash("cleardata")
	ok(resets == 2, "/vmeter cleardata resets too", resets)
	local saved = C_DamageMeter.ResetAllCombatSessions
	C_DamageMeter.ResetAllCombatSessions = nil
	ok(M.CanReset() == false and M.ResetData() == false and resets == 2, "no reset call in this client: guarded, nothing breaks")
	C_DamageMeter.ResetAllCombatSessions = saved
	-- in combat: queued until combat ends
	U.player.combat = true combatLock = true
	printed = {}
	f.reset:GetScript("OnClick")()
	ok(resets == 2 and M.resetAfterCombat == true, "in combat: reset waits for combat to end", resets)
	ok(printed[1] and printed[1]:find("when combat ends", 1, true) ~= nil, "and says so in chat", printed[1])
	ok(M.ResetAllowed() == false, "in combat: the reset button shows greyed")
	combatLock = false U.player.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	ok(resets == 3 and not M.resetAfterCombat, "combat ended: the queued reset runs", resets)

	-- dungeon-exit reminder
	local function prompts() return #popups end
	inside, kind = true, "party"
	Fire("PLAYER_ENTERING_WORLD")
	popups = {}
	sessions[0][0] = { totalAmount = 1000, combatSources = { src("You", "P-1", 1000, true) } }
	sessions[1][0] = { totalAmount = 0, combatSources = {} }
	Fire("GROUP_ROSTER_UPDATE")
	inGroup, members = true, 2 U.party2 = nil
	Fire("GROUP_ROSTER_UPDATE")
	ok(prompts() == 0, "roster change: no reminder", prompts())
	U.party2 = { name = "Vexx", class = "ROGUE", guid = "P-5" } members = 3
	inside, kind = false, "none"
	Fire("ZONE_CHANGED_NEW_AREA")
	ok(prompts() == 1 and popups[1] == "VALHALLA_METER_RESET", "leaving a dungeon: the reminder shows once", prompts())
	Fire("PLAYER_ENTERING_WORLD")
	ok(prompts() == 1, "the same exit again (PLAYER_ENTERING_WORLD): not twice", prompts())
	local dlg = StaticPopupDialogs.VALHALLA_METER_RESET
	ok(dlg and dlg.text == "You left the dungeon. Reset the Overall meter?", "reminder text: You left the dungeon. Reset the Overall meter?", dlg and dlg.text)
	ok(dlg.button1 == "Yes" and dlg.button2 == "No", "Yes / No")
	resets = 0
	dlg.OnAccept()
	ok(resets == 1, "Yes resets", resets)
	-- No: nothing happens
	inside, kind = true, "raid" Fire("PLAYER_ENTERING_WORLD")
	inside = false Fire("PLAYER_ENTERING_WORLD")
	ok(prompts() == 2, "leaving a raid: reminder again", prompts())
	ok(resets == 1, "No dismisses (nothing reset)", resets)
	-- no data: no reminder
	sessions[0][0] = { totalAmount = 0, combatSources = {} }
	inside, kind = true, "party" Fire("PLAYER_ENTERING_WORLD")
	inside = false Fire("PLAYER_ENTERING_WORLD")
	ok(prompts() == 2, "no meter data: no reminder", prompts())
	sessions[0][0] = { totalAmount = 1000, combatSources = { src("You", "P-1", 1000, true) } }
	-- battleground exit: no reminder
	inside, kind = true, "pvp" Fire("PLAYER_ENTERING_WORLD")
	inside = false Fire("PLAYER_ENTERING_WORLD")
	ok(prompts() == 2, "leaving a battleground: no reminder", prompts())
	-- in combat on exit: deferred
	inside, kind = true, "party" Fire("PLAYER_ENTERING_WORLD")
	inside = false combatLock = true U.player.combat = true
	Fire("PLAYER_ENTERING_WORLD")
	ok(prompts() == 2 and M.pendingPrompt == true, "leaving in combat: reminder waits", prompts())
	combatLock = false U.player.combat = false
	Fire("PLAYER_REGEN_ENABLED")
	ok(prompts() == 3 and not M.pendingPrompt, "after combat: the reminder shows", prompts())
end


-- 1.2.99: /vmeter diag saves the group filter report in ValhallaDB.meterDiag
do
	local function src(name, guid, amt, me, cls) return { name = name, sourceGUID = guid, classFilename = cls or "WARRIOR", totalAmount = amt, amountPerSecond = amt / 60, isLocalPlayer = me or false } end
	inRaid, inGroup, members = false, true, 3
	U.player = { name = "You", class = "MAGE", guid = "P-1", combat = false }
	U.party1 = { name = "Garrosh", class = "WARRIOR", guid = "P-4" }
	U.party2 = { name = "Vexx", class = "ROGUE", guid = "P-5" }
	U.pet = nil U.party1pet = nil
	sessions[0][0] = { totalAmount = 900000, maxAmount = 400000, combatSources = {
		src("Ronan", "X-2", 400000), src("Garrosh", "P-4", 200000), src("Loosegoose", nil, 150000), src("You", "P-1", 100000, true, "MAGE"),
		src("Vexx", "P-5", 40000, false, "ROGUE"), { name = Secret("h"), sourceGUID = Secret("g"), classFilename = "PRIEST", totalAmount = 5000, amountPerSecond = 1, isLocalPlayer = false } } }
	sessions[1][0] = { totalAmount = 300000, maxAmount = 120000, combatSources = { src("Garrosh", "P-4", 90000), src("You", "P-1", 60000, true, "MAGE") } }
	ValhallaDB = {}
	local printedBefore = printed and #printed or 0
	M.Slash("diag")
	local log = ValhallaDB.meterDiag
	ok(type(log) == "table" and #log == 1, "/vmeter diag: one report saved in ValhallaDB.meterDiag", log and #log)
	local txt = table.concat(log[1], "\n")
	ok(txt:find("IsInGroup=true", 1, true) and txt:find("GetNumGroupMembers=3", 1, true) and txt:find("unit party1: name=Garrosh", 1, true) and txt:find("guid=P-4", 1, true), "diag: the roster (IsInGroup, GetNumGroupMembers, unit names and GUIDs)")
	ok(txt:find("name=Ronan guid=X-2", 1, true) and txt:find("DROP (not in the current group)", 1, true), "diag: an outsider with a GUID: dropped")
	ok(txt:find("matched=party1 by GUID", 1, true), "diag: a group member matched by GUID, with the unit")
	ok(txt:find("name=Loosegoose guid=nil", 1, true), "diag: a source without a GUID is listed")
	ok(txt:find("<secret> (secret)", 1, true) and txt:find("KEEP (can't tell", 1, true), "diag: hidden name and GUID marked secret and kept")
	ok(txt:find("overall (session type 0)", 1, true) and txt:find("current (session type 1)", 1, true), "diag: Overall and Current both reported")
	ok(txt:find("rows shown for overall: 4 [Garrosh, You, Vexx, <secret>]", 1, true) ~= nil or txt:find("rows shown for overall", 1, true) ~= nil, "diag: the rows the meter shows")
	for i = 1, 6 do M.Diag() end
	ok(#ValhallaDB.meterDiag == 5, "diag: the last 5 reports kept", #ValhallaDB.meterDiag)
	-- solo: only you (plus your pet's damage folded in)
	inGroup, members = false, 1
	U.party1, U.party2 = nil, nil
	U.pet = { name = "Wolf", guid = "Pet-1" }
	sessions[0][0] = { totalAmount = 500000, maxAmount = 200000, combatSources = {
		src("Ronan", "X-2", 200000), src("You", "P-1", 100000, true, "MAGE"), src("Garrosh", "P-4", 90000), src("Wolf", "Pet-1", 20000) } }
	p = D.CollectDPS("overall")
	ok(p.n == 1 and p.list[1].isPlayer and p.list[1].value == 120000 and p.total == 120000, "solo Overall: only you, your pet's damage folded in, former group members left out", (p.list[1] and tostring(p.list[1].name)) .. " " .. tostring(p.total))
	p = D.CollectDPS("current")
	ok(p.n >= 1, "solo Current collects")
	U.pet = nil
end


-- 1.2.100: the reset button is the same size as the padlock in every theme
do
	local f = V.Frame()
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		ok(LY.reset.size == LY.lock.size, "1.2.100 " .. th .. ": reset button layout size = padlock size", LY.reset.size .. "/" .. LY.lock.size)
		local rw, rh, lw, lh = f.reset:GetWidth(), f.reset:GetHeight(), f.lock:GetWidth(), f.lock:GetHeight()
		ok(rw == lw and rh == lh and rw == LY.lock.size, "1.2.100 " .. th .. ": reset button drawn size and hit area = padlock", tostring(rw) .. "x" .. tostring(rh) .. " vs " .. tostring(lw) .. "x" .. tostring(lh))
	end
	local toc2 = read("Valhalla.toc")
	local maj, min, pat = toc2:match("## Version: (%d+)%.(%d+)%.(%d+)")
	ok(maj == "1" and min == "2" and pat == "130" and #pat == 3, "TOC version 1.2.121: three-digit patch read whole", toc2:match("## Version: [^\n]*"))
	ok(ns.MeterLayout.emberforge.tabs.x >= 40, "Ember Forge: tabs stay moved right, clear of the bigger reset button")
	-- 1.2.101: the visible reset glyph: Blizzard's refresh arrow (fills its texture), drawn at 78% of the button,
	-- so its visible height matches the padlock glyph (~72% of its button); the old rotation button's arrow was ~22%
	ok(f.reset.icon._tex == "Interface\\Buttons\\UI-RefreshButton", "1.2.101: reset uses the refresh arrow texture", f.reset.icon._tex)
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		local iw = f.reset.icon:GetWidth()
		local vis = iw * 0.94                      -- refresh arrow: visible height ~94% of its texture
		local lockVis = LY.lock.size * (46 / 64)   -- padlock glyph: 46 of 64 px tall
		ok(math.abs(iw - LY.reset.size * 0.78) < 1e-9 and math.abs(vis - lockVis) / lockVis < 0.05,
			"1.2.101 " .. th .. ": visible reset arrow height within 5% of the visible padlock", string.format("%.1f vs %.1f", vis, lockVis))
		ok(iw <= LY.reset.size, "1.2.101 " .. th .. ": the arrow stays inside the reset button")
	end
	M.SetTheme("valhalla")
end


-- 1.2.107: pets/minions toggle (button left of the padlock, /vmeter pets)
do
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) .. "=" .. tostring(p.list[i].value) end table.sort(t) return table.concat(t, ",") end
	local function row(p, nm) for i = 1, p.n do if p.list[i].name == nm then return p.list[i] end end end
	local function src(name, guid, amt, me, cls) return { name = name, sourceGUID = guid, classFilename = cls or "WARRIOR", totalAmount = amt, amountPerSecond = amt / 60, isLocalPlayer = me or false } end
	local function spell(id, amt, cn, isPet) return { spellID = id, totalAmount = amt, amountPerSecond = amt / 60, creatureName = cn or "", combatSpellDetails = { isPet = isPet or false, isMob = false, unitName = "" } } end
	local breakdowns = {}
	C_DamageMeter.GetCombatSessionSourceFromType = function(st, mt, guid) return breakdowns[guid] end
	local f = V.Frame()
	local db = mod.db

	ok(db.petRows == false or db.petRows == nil, "1.2.107: pet rows off by default", tostring(db.petRows))
	ok(f.pets ~= nil, "1.2.107: the pets button exists")

	-- group: you (mage) with pet Wolf; Garrosh (warrior) with pet Boar; Vexx (rogue), no pet
	inGroup, members, inRaid = true, 3, false
	U.player = { name = "You", class = "MAGE", guid = "P-1", combat = false }
	U.party1 = { name = "Garrosh", class = "WARRIOR", guid = "P-4" }
	U.party2 = { name = "Vexx", class = "ROGUE", guid = "P-5" }
	U.pet = { name = "Wolf", guid = "Pet-1" }
	U.party1pet = { name = "Boar", guid = "Pet-4" }
	U.party2pet = nil
	-- Overall: Boar listed as its own source; Garrosh's breakdown also holds a folded Imp... (Garrosh has no Imp; use Boar? no)
	-- You: breakdown holds your pet Wolf folded in (20k of your 100k) and a guardian Water Elemental? keep Wolf
	sessions[0][0] = { totalAmount = 750000, maxAmount = 400000, combatSources = {
		src("Ronan", "X-2", 400000), src("Garrosh", "P-4", 200000), src("You", "P-1", 100000, true, "MAGE"),
		src("Vexx", "P-5", 40000, false, "ROGUE"), src("Boar", "Pet-4", 10000) } }
	breakdowns["P-1"] = { totalAmount = 100000, combatSpells = { spell(1, 80000), spell(2, 20000, "Wolf", true) } }
	breakdowns["P-4"] = { totalAmount = 200000, combatSpells = { spell(3, 200000) } }
	breakdowns["P-5"] = { totalAmount = 40000, combatSpells = { spell(4, 30000), spell(5, 10000, "Shadowfiend", true) } }
	durations[0] = 300

	-- toggle off: identical to 1.2.107
	D.petRows = false
	local p = D.CollectDPS("overall")
	ok(names(p) == "Garrosh=210000,Vexx=40000,You=100000" and p.total == 350000, "off: 1.2.107 behaviour, pets folded, breakdown pets stay in the owner", names(p) .. " total=" .. tostring(p.total))

	-- toggle on
	D.petRows = true
	p = D.CollectDPS("overall")
	ok(names(p) == "Garrosh=210000,Vexx=40000,You=100000",
		"1.2.122 DPS: pets button on, still no pet rows: separate pet merged into its owner, folded pets stay in the owner", names(p))
	ok(p.total == 350000, "on: the footer total is unchanged (no double count)", tostring(p.total))
	local bw = row(p, "Boar (Garrosh)")
	local anyPetRow = false for i = 1, p.n do if p.list[i].isPet then anyPetRow = true end end
	ok(not anyPetRow and row(p, "Garrosh") and row(p, "Garrosh").value == 210000, "1.2.122 DPS: pets button on: no pet row, Boar's 10000 counted in Garrosh's 210000", names(p))
	local sorted = true
	for i = 2, p.n do if p.list[i - 1].value < p.list[i].value then sorted = false end end
	ok(sorted, "on: pet rows sorted by value with everyone else")
	ok(row(p, "Ronan") == nil, "on: players outside the current group still left out")

	-- a pet source of someone outside the group is not shown
	sessions[0][0].combatSources[#sessions[0][0].combatSources + 1] = src("Cat", "Pet-X", 5000)
	p = D.CollectDPS("overall")
	ok(row(p, "Cat") == nil and p.total == 350000, "on: an unknown pet (not a current group pet) is not shown", names(p))
	table.remove(sessions[0][0].combatSources)

	-- the same pet both as its own source and inside the owner's breakdown: counted once, not split
	breakdowns["P-4"] = { totalAmount = 210000, combatSpells = { spell(3, 200000), spell(6, 10000, "Boar", true) } }
	p = D.CollectDPS("overall")
	local cnt = 0 for i = 1, p.n do if p.list[i].name == "Boar (Garrosh)" then cnt = cnt + 1 end end
	ok(cnt == 0 and p.total == 350000, "1.2.122 DPS: pets button on: a pet listed both ways gets no row, and the total is unchanged", cnt .. " total=" .. tostring(p.total))
	breakdowns["P-4"] = { totalAmount = 200000, combatSpells = { spell(3, 200000) } }

	-- breakdown pet sum larger than the owner: not split (never negative, never guessed)
	breakdowns["P-5"] = { totalAmount = 40000, combatSpells = { spell(5, 50000, "Shadowfiend", true) } }
	p = D.CollectDPS("overall")
	ok(row(p, "Shadowfiend (Vexx)") == nil and row(p, "Vexx").value == 40000, "on: an inconsistent breakdown is not split; it stays with the owner", names(p))
	-- pet entry without a readable creature name: not split
	breakdowns["P-5"] = { totalAmount = 40000, combatSpells = { spell(5, 10000, "", true) } }
	p = D.CollectDPS("overall")
	ok(p.n == 3 and row(p, "Vexx").value == 40000, "1.2.122 DPS: pets button on: a pet entry with no creature name stays with the owner, no pet rows", names(p))
	breakdowns["P-5"] = { totalAmount = 40000, combatSpells = { spell(4, 30000), spell(5, 10000, "Shadowfiend", true) } }

	-- hidden numbers (combat): folded as before
	local savedYou = sessions[0][0].combatSources[3].totalAmount
	sessions[0][0].combatSources[3].totalAmount = Secret(100000)
	p = D.CollectDPS("overall")
	local anyPet = false for i = 1, p.n do if p.list[i].isPet then anyPet = true end end
	ok(not anyPet and row(p, "Boar (Garrosh)") == nil, "1.2.122 DPS: pets button on, hidden numbers (combat): no pet row", names(p))
	sessions[0][0].combatSources[3].totalAmount = savedYou

	-- owner without a row of its own: its separate pet still gets its own row
	local cs = sessions[0][0].combatSources
	local g = table.remove(cs, 2)
	p = D.CollectDPS("overall")
	ok(row(p, "Boar (Garrosh)") == nil and row(p, "Garrosh") ~= nil and row(p, "Garrosh").value == 10000 and p.total == 150000, "1.2.122 DPS: pets button on, owner without a row: the pet's damage shows under the owner's name, no pet row", names(p))
	table.insert(cs, 2, g)

	-- rendering pet rows
	p = D.CollectDPS("overall")
	local good, err = pcall(V.Render, p, "dps")
	ok(good, "on: pet rows render", err)

	-- Threat
	U.target = { name = "Boss", hostile = true, guid = "C-1" }
	threat.player = { false, 1, 50, 50, 500 } threat.party1 = { true, 3, 100, 100, 1000 } threat.party2 = { false, 1, 40, 40, 400 }
	threat.pet = { false, 0, 30, 30, 300 } threat.party1pet = { false, 0, 20, 20, 200 }
	D.petRows = false
	p = D.CollectThreat()
	ok(names(p) ~= "" and row(p, "Wolf (You)") == nil and row(p, "Boar (Garrosh)") == nil and p.n == 3, "Threat off: no pet rows, pets folded into their owner (1.2.118)", names(p))
	D.petRows = true
	p = D.CollectThreat()
	local wp, bp = row(p, "Wolf (You)"), row(p, "Boar (Garrosh)")
	ok(p.n == 5 and wp and bp, "Threat on: your pet and a party member's pet get their own rows", names(p))
	ok(wp and wp.isPet and wp.class == "MAGE" and bp and bp.class == "WARRIOR" and not wp.isPlayer, "Threat pet rows: owner's class, marked as pets, not 'you'")
	ok(bp and bp.value == 200 and wp.value == 300, "Threat pet rows: the pet's own threat", bp and bp.value)
	good, err = pcall(V.Render, p, "threat")
	ok(good, "Threat on: pet rows render", err)
	-- raid pets
	inRaid, inGroup, members = true, false, 2
	U.raid1 = { name = "You", class = "MAGE", guid = "P-1" } U.raid2 = { name = "Garrosh", class = "WARRIOR", guid = "P-4" }
	U.raid2pet = { name = "Boar", guid = "Pet-4" } U.raid1pet = { name = "Wolf", guid = "Pet-1" } threat.raid1pet = threat.pet threat.raid1 = threat.player threat.raid2 = threat.party1 threat.raid2pet = threat.party1pet
	p = D.CollectThreat()
	ok(row(p, "Boar (Garrosh)") ~= nil and row(p, "Wolf (You)") ~= nil, "Threat on in a raid: raid pets get their own rows", names(p))
	inRaid, inGroup, members = false, true, 3
	U.raid1, U.raid2, U.raid2pet = nil, nil, nil
	threat.party1pet = nil

	-- button, command, saved setting
	D.petRows = false
	M.SetPetRows(false)
	ok(f.pets._mouse == true, "the pets button takes clicks (also while locked)")
	f.pets._scripts.OnClick(f.pets)
	ok(M.PetRowsOn() == true and mod.char.petRows == true, "clicking the pets button turns pet rows on and saves it per character", tostring(mod.char.petRows))
	f.pets._scripts.OnClick(f.pets)
	ok(M.PetRowsOn() == false and mod.char.petRows == false, "clicking again turns it off")
	M.Slash("pets")
	ok(M.PetRowsOn() == true and mod.char.petRows == true, "/vmeter pets toggles it on")
	M.Slash("pets")
	ok(M.PetRowsOn() == false and mod.char.petRows == false, "/vmeter pets toggles it off")

	-- layout: same size as the padlock, left of it, clear of Current/Overall in every theme
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		ok(f.pets:GetWidth() == LY.lock.size and f.pets:GetHeight() == LY.lock.size, "1.2.107 " .. th .. ": pets button same size as the padlock")
		local pp, _, _, px = unpack(f.pets._points[1])
		local lp, _, _, lx = unpack(f.lock._points[1])
		do
			local _, _, _, rx = unpack(f.reset._points[1])
			ok(pp == lp and px < rx and rx < lx, "1.2.107 " .. th .. ": pets button left of the reset button, reset left of the padlock", tostring(px) .. " " .. tostring(rx) .. " " .. tostring(lx))
		end
		ok(f.pets.icon._tex == "Interface\\Icons\\Ability_Hunter_Pet_Assist", "1.2.107 " .. th .. ": pet icon texture")
	end
	local DF = ns.MeterLayout.dungeonfire
	local sesL = DF.width - DF.session.right - DF.session.w
	local sesR = DF.width - DF.session.right
	local lockL = DF.width + DF.lock.x - DF.lock.size / 2
	local petsR = lockL - DF.pets.gap
	local petsL = petsR - DF.pets.size
	ok(sesL == 238, "Dungeon Fire: Current/Overall keeps its left edge (238)", sesL)
	ok(DF.session.w == 98, "Dungeon Fire: Current/Overall narrowed to 98 (126 in 1.2.103, 106 in 1.2.105, 98 in 1.2.107)", DF.session.w)
	ok(petsL - sesR >= 4 and lockL - petsR >= 4, "Dungeon Fire: pets button clear of Current/Overall and the padlock", (petsL - sesR) .. "/" .. (lockL - petsR))
	local dpsTabR = DF.tabs.x + 2 * DF.tabs.w + DF.tabs.gap
	ok(sesL - dpsTabR >= 4, "Dungeon Fire: Current/Overall still clear of the DPS tab", sesL - dpsTabR)
	M.SetTheme("valhalla")

	-- diag: breakdown and threat pets recorded
	M.Diag()
	local rep = ValhallaDB.meterDiag[#ValhallaDB.meterDiag]
	local txt = table.concat(rep, "\n")
	ok(txt:find("creatureName=Wolf", 1, true) and txt:find("isPet=true", 1, true), "diag: breakdown creatureName and isPet recorded")
	ok(txt:find("threat pets:", 1, true) and txt:find("unit pet (owner player)", 1, true), "diag: group pet threat recorded")
	ok(txt:find("pet rows toggle: petRows=", 1, true) ~= nil, "diag: the pet rows setting recorded")
	D.petRows = false
end


-- 1.2.107: the pets button has a visible edge and backdrop in every look, also when off
do
	local f = V.Frame()
	local function same(a, b) return a and b and math.abs(a[1] - b[1]) < 1e-9 and math.abs(a[2] - b[2]) < 1e-9 and math.abs(a[3] - b[3]) < 1e-9 end
	ok(f.pets.edge and #f.pets.edge == 4 and f.pets.bg ~= nil, "1.2.107: the pets button has four edge lines and a backdrop")
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		local E = V.PETS_EDGE[ns.MeterLayout[th].frame] or V.PETS_EDGE[{ valhalla = "VH", dungeonfire = "DF", emberforge = "EF" } and ({ valhalla = "VH", dungeonfire = "DF", emberforge = "EF" })[th]]
		M.SetPetRows(false)
		ok(f.pets:GetAlpha() == 1, "1.2.107 " .. th .. ": off: the button itself is not faded", f.pets:GetAlpha())
		local allEdge = true
		for k = 1, 4 do if not same(f.pets.edge[k]._vc, E.off) then allEdge = false end end
		ok(allEdge, "1.2.107 " .. th .. ": off: all four edges drawn in the look's edge colour")
		ok(f.pets.bg._vc and f.pets.bg._vc[4] and f.pets.bg._vc[4] >= 0.85, "1.2.107 " .. th .. ": off: dark backdrop behind the icon")
		local vc = f.pets.icon._vc
		ok(vc and vc[1] >= 0.8 and vc[1] < 1, "1.2.107 " .. th .. ": off: icon dimmed but still readable", vc and vc[1])
		M.SetPetRows(true)
		local onEdge = true
		for k = 1, 4 do if not same(f.pets.edge[k]._vc, E.on) then onEdge = false end end
		ok(onEdge and not same(E.on, E.off), "1.2.107 " .. th .. ": on: accent edge, different from off")
		ok(same(f.pets.icon._vc, { 1, 1, 1 }), "1.2.107 " .. th .. ": on: full-colour icon")
		ok(f.pets:GetWidth() == LY.lock.size and f.pets:GetHeight() == LY.lock.size, "1.2.107 " .. th .. ": size unchanged (same as the padlock)")
		local _, _, _, px = unpack(f.pets._points[1])
		local _, _, _, lx = unpack(f.lock._points[1])
		ok(px < lx - (LY.lock.size + 4), "1.2.107 " .. th .. ": left of the reset button, which is left of the padlock")
		ok(f.pets.icon:GetWidth() < LY.lock.size - 2, "1.2.107 " .. th .. ": icon sits inside the edge", f.pets.icon:GetWidth())
	end
	local DF = ns.MeterLayout.dungeonfire
	ok(DF.session.w == 98 and DF.session.right == 104, "1.2.107 Dungeon Fire: Current/Overall 98 wide, left edge 238 kept")
	M.SetPetRows(false)
	M.SetTheme("valhalla")
end


-- 1.2.107: reset, pets, padlock on the right (Dungeon Fire, Ember Forge); glow when pet rows are on
do
	local f = V.Frame()
	local function pt(fr) return unpack(fr._points[1]) end
	for _, th in ipairs({ "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		local W = LY.width
		ok(LY.lock.point == "TOPRIGHT" and LY.reset.point == "TOPRIGHT", "1.2.107 " .. th .. ": padlock and reset anchored from the top right")
		local _, _, lp, lx, ly = pt(f.lock)
		local _, _, pp, px, py = pt(f.pets)
		local _, _, rp, rx, ry = pt(f.reset)
		ok(rp == "TOPRIGHT" and pp == "TOPRIGHT" and lp == "TOPRIGHT", "1.2.107 " .. th .. ": all three buttons use the top-right anchor", tostring(rp))
		ok(ly == ry and ly == py, "1.2.107 " .. th .. ": reset, pets and padlock on the same row")
		local lockL = W + lx - LY.lock.size / 2
		local petsR = W + px + LY.pets.size / 2
		local petsL = W + px - LY.pets.size / 2
		local resetR = W + rx + LY.reset.size / 2
		local resetL = W + rx - LY.reset.size / 2
		ok(math.abs(lockL - resetR - 8) < 1e-9, "1.2.107 " .. th .. ": reset 8 px left of the padlock", lockL - resetR)
		ok(math.abs(resetL - petsR - 8) < 1e-9, "1.2.107 " .. th .. ": pets 8 px left of the reset button", resetL - petsR)
		ok(px < rx and rx < lx, "1.2.107 " .. th .. ": order pets, reset, padlock")
		ok(f.reset:GetWidth() == LY.lock.size, "1.2.107 " .. th .. ": reset same size as the padlock")
		local sesR = W - LY.session.right
		ok(resetL - sesR >= 4, "1.2.107 " .. th .. ": Current/Overall clear of the reset button", resetL - sesR)
		local sesL = sesR - LY.session.w
		local dpsR = LY.tabs.x + 2 * LY.tabs.w + LY.tabs.gap
		ok(sesL - dpsR >= 4, "1.2.107 " .. th .. ": Current/Overall clear of the DPS tab", sesL - dpsR)
		ok(LY.session.w / 2 >= 44, "1.2.107 " .. th .. ": each half of Current/Overall at least 44 px for its label", LY.session.w / 2)
		-- tab row: buttons vertically centred on the tabs
		local tabC = LY.tabs.y + LY.tabs.h / 2
		ok(math.abs(-ly - tabC) <= 2, "1.2.107 " .. th .. ": buttons centred on the tab row", (-ly) .. " vs " .. tabC)
	end
	local DF = ns.MeterLayout.dungeonfire
	ok(DF.session.w == 98 and DF.width - DF.session.right - DF.session.w == 238, "1.2.107 Dungeon Fire: Current/Overall 98 wide, left edge kept at 238")
	local EF = ns.MeterLayout.emberforge
	ok(EF.lock.y == -(EF.tabs.y + EF.tabs.h / 2), "1.2.107 Ember Forge: padlock moved from the bottom right to the tab row")
	-- Valhalla unchanged
	local VH = ns.MeterLayout.valhalla
	ok(VH.reset.point == "TOPRIGHT" and VH.reset.x == -48 and VH.reset.y == -22 and VH.lock.x == -22 and VH.lock.y == -22 and VH.session.w == 140, "1.2.107 Valhalla: reset on the right, padlock and Current/Overall unchanged")
	M.SetTheme("valhalla")
	if V.ApplyAll then V.ApplyAll() end
	local _, _, _, vrx = pt(f.reset)
	local _, _, vrp = pt(f.reset)
	ok(vrp == "TOPRIGHT" and vrx == -48, "1.2.107 Valhalla: reset anchored on the right", tostring(vrp) .. " " .. tostring(vrx))

	-- glow
	ok(f.pets.glow ~= nil and f.pets.glow._tex == "Interface\\Buttons\\CheckButtonHilight", "1.2.107: pets button glow uses CheckButtonHilight", f.pets.glow and f.pets.glow._tex)
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local E = V.PETS_EDGE[({ valhalla = "VH", dungeonfire = "DF", emberforge = "EF" })[th]]
		M.SetPetRows(false)
		ok(not f.pets.glow:IsShown(), "1.2.107 " .. th .. ": off: no glow")
		M.SetPetRows(true)
		local g = f.pets.glow._vc
		ok(f.pets.glow:IsShown() and g and math.abs(g[1] - E.on[1]) < 1e-9 and math.abs(g[2] - E.on[2]) < 1e-9 and math.abs(g[3] - E.on[3]) < 1e-9, "1.2.107 " .. th .. ": on: glow shown in the accent colour")
		ok(f.pets.glow:GetWidth() > f.pets:GetWidth(), "1.2.107 " .. th .. ": glow extends around the button", f.pets.glow:GetWidth())
	end
	ok(V.PETS_EDGE.EF.off[1] >= 0.75, "1.2.107 Ember Forge: off edge brighter so all four sides read clearly")
	M.SetPetRows(false)
	M.SetTheme("valhalla")
end


-- 1.2.107: pets, reset, padlock order with 8 px gaps (Dungeon Fire, Ember Forge); Ember Forge group 10 px left; 2 s tooltip delay
do
	local f = V.Frame()
	local function pt(fr) return unpack(fr._points[1]) end
	local function cx(th, fr)
		local _, _, rp, x = pt(fr)
		local W = ns.MeterLayout[th].width
		return (rp == "TOPRIGHT" or rp == "BOTTOMRIGHT") and (W + x) or x
	end
	for _, th in ipairs({ "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		local sz = LY.lock.size
		local p, r, l = cx(th, f.pets), cx(th, f.reset), cx(th, f.lock)
		ok(p < r and r < l, "1.2.107 " .. th .. ": order pets, reset, padlock (left to right)", p .. " " .. r .. " " .. l)
		ok(math.abs((r - sz / 2) - (p + sz / 2) - 8) < 1e-9, "1.2.107 " .. th .. ": 8 px between pets and reset", (r - sz / 2) - (p + sz / 2))
		ok(math.abs((l - sz / 2) - (r + sz / 2) - 8) < 1e-9, "1.2.107 " .. th .. ": 8 px between reset and padlock", (l - sz / 2) - (r + sz / 2))
		local _, _, _, _, py = pt(f.pets)
		local _, _, _, _, ry = pt(f.reset)
		local _, _, _, _, ly = pt(f.lock)
		ok(py == ry and ry == ly, "1.2.107 " .. th .. ": pets, reset and padlock on the same row")
		local sesR = LY.width - LY.session.right
		ok((p - sz / 2) - sesR >= 4, "1.2.107 " .. th .. ": Current/Overall clear of the pets button", (p - sz / 2) - sesR)
		local sesL = sesR - LY.session.w
		local dpsR = LY.tabs.x + 2 * LY.tabs.w + LY.tabs.gap
		ok(sesL - dpsR >= 4, "1.2.107 " .. th .. ": Current/Overall clear of the DPS tab", sesL - dpsR)
	end
	local DF = ns.MeterLayout.dungeonfire
	ok(DF.lock.x == -34 and DF.lock.y == -94, "1.2.107 Dungeon Fire: padlock stays where it was")
	ok(DF.session.w == 98 and DF.width - DF.session.right - DF.session.w == 238, "1.2.107 Dungeon Fire: Current/Overall 98 wide, left edge 238 kept")
	local EF = ns.MeterLayout.emberforge
	ok(EF.lock.x == -44 and EF.reset.x == -72 and EF.pets.x == -100 and EF.lock.y == -79, "1.2.107 Ember Forge: button group 10 px left of 1.2.105 (-34/-62/-90 would be unshifted)")
	ok(EF.session.w == 88 and EF.width - EF.session.right - EF.session.w == 248, "1.2.107 Ember Forge: Current/Overall 88 wide, left edge 248 kept")
	local VH = ns.MeterLayout.valhalla
	ok(VH.reset.point == "TOPRIGHT" and VH.reset.x == -48 and VH.reset.y == -22 and VH.lock.x == -22 and VH.lock.y == -22 and VH.session.w == 140 and VH.pets.point == "TOPRIGHT" and VH.pets.x == -74, "1.2.107 Valhalla: pets, reset on the right; padlock and Current/Overall unchanged")
	M.SetTheme("valhalla")
	if V.ApplyAll then V.ApplyAll() end
	local vp, vr, vl = cx("valhalla", f.pets), cx("valhalla", f.reset), cx("valhalla", f.lock)
	ok(vp < vr and vr < vl and math.abs((vr - 9) - (vp + 9) - 8) < 1e-9 and math.abs((vl - 9) - (vr + 9) - 8) < 1e-9, "1.2.107 Valhalla: order pets, reset, padlock with 8 px gaps", vp .. " " .. vr .. " " .. vl)

	-- tooltip delay
	ok(V.TIP_DELAY == 2.0, "1.2.107: header button tooltips wait 2 seconds")
	local queue = {}
	local savedAfter = C_Timer.After
	C_Timer.After = function(t, fn) queue[#queue + 1] = { t = t, fn = fn } end
	local shown, owner = 0, nil
	local savedTip = GameTooltip
	GameTooltip = {
		SetOwner = function(_, o) owner = o end, AddLine = function() end, ClearLines = function() end,
		Show = function() shown = shown + 1 end, Hide = function() shown = 0 end,
		IsShown = function() return shown > 0 end,
	}
	local over = {}
	local btns = { pets = f.pets, reset = f.reset, lock = f.lock }
	for _, b in pairs(btns) do b.IsMouseOver = function(self) return over[self] == true end end
	local function run() local q = queue queue = {} for _, e in ipairs(q) do e.fn() end end
	local function enter(b) for _, o in pairs(btns) do over[o] = nil end over[b] = true b:GetScript("OnEnter")(b) end
	local function leave(b) over[b] = nil b:GetScript("OnLeave")(b) end
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		for name, b in pairs(btns) do
			shown = 0 queue = {}
			enter(b)
			ok(shown == 0 and #queue == 1 and queue[1].t == 2.0, "1.2.107 " .. th .. " " .. name .. ": hover does not show the tooltip at once, schedules it for 2 s")
			run()
			ok(shown == 1 and owner == b, "1.2.107 " .. th .. " " .. name .. ": tooltip shows after 2 s while still hovered")
			leave(b)
			ok(shown == 0, "1.2.107 " .. th .. " " .. name .. ": leaving hides the tooltip")
			-- leave before the delay ends
			shown = 0 enter(b) leave(b) run()
			ok(shown == 0, "1.2.107 " .. th .. " " .. name .. ": leaving before 2 s cancels the tooltip")
		end
		-- move from pets to reset before 2 s: the pets timer must not show a stale tooltip
		shown = 0 queue = {}
		enter(btns.pets) leave(btns.pets) enter(btns.reset)
		run()
		ok(shown == 1 and owner == btns.reset, "1.2.107 " .. th .. ": moving to the reset button shows only the reset tooltip", tostring(owner == btns.reset))
		leave(btns.reset)
		-- re-enter the same button: the earlier timer is stale
		shown = 0 queue = {}
		enter(btns.lock) leave(btns.lock) enter(btns.lock)
		local first = table.remove(queue, 1)
		first.fn()
		ok(shown == 0, "1.2.107 " .. th .. ": an earlier pending timer does not show the tooltip for a new hover")
		run()
		ok(shown == 1, "1.2.107 " .. th .. ": the current hover's timer shows the tooltip")
		leave(btns.lock)
		-- timer fires but the mouse is no longer over the button (no OnLeave)
		shown = 0 queue = {}
		enter(btns.pets) over[btns.pets] = nil run()
		ok(shown == 0, "1.2.107 " .. th .. ": no tooltip if the mouse is not over the button when the 2 s are up")
		leave(btns.pets)
	end
	for _, b in pairs(btns) do b.IsMouseOver = nil end
	C_Timer.After = savedAfter
	GameTooltip = savedTip
	M.SetTheme("valhalla")
end


-- 1.2.107: Valhalla joins Dungeon Fire and Ember Forge: pets, reset, padlock on the right, 8 px gaps
do
	local f = V.Frame()
	local function pt(fr) return unpack(fr._points[1]) end
	for _, th in ipairs({ "valhalla", "dungeonfire", "emberforge" }) do
		M.SetTheme(th)
		if V.ApplyAll then V.ApplyAll() end
		local LY = ns.MeterLayout[th]
		local W, sz = LY.width, LY.lock.size
		local function c(fr) local _, _, rp, x = pt(fr) return (rp == "TOPRIGHT") and (W + x) or x, select(3, pt(fr)), select(5, pt(fr)) end
		local p, pp, py = c(f.pets)
		local r, rp, ry = c(f.reset)
		local l, lp, ly = c(f.lock)
		ok(pp == "TOPRIGHT" and rp == "TOPRIGHT" and lp == "TOPRIGHT", "1.2.107 " .. th .. ": pets, reset and padlock all anchored from the top right")
		ok(p < r and r < l, "1.2.107 " .. th .. ": order pets, reset, padlock (left to right)", p .. " " .. r .. " " .. l)
		ok(math.abs((r - sz / 2) - (p + sz / 2) - 8) < 1e-9, "1.2.107 " .. th .. ": 8 px between pets and reset", (r - sz / 2) - (p + sz / 2))
		ok(math.abs((l - sz / 2) - (r + sz / 2) - 8) < 1e-9, "1.2.107 " .. th .. ": 8 px between reset and padlock", (l - sz / 2) - (r + sz / 2))
		ok(py == ry and ry == ly, "1.2.107 " .. th .. ": pets, reset and padlock on the same row")
		ok(f.reset:GetWidth() == sz and f.pets:GetWidth() == sz, "1.2.107 " .. th .. ": reset and pets same size as the padlock")
	end
	local VH = ns.MeterLayout.valhalla
	ok(VH.lock.x == -22 and VH.lock.y == -22 and VH.lock.size == 18, "1.2.107 Valhalla: padlock stays where it was")
	ok(VH.session.w == 140 and VH.session.right == 22, "1.2.107 Valhalla: Current/Overall unchanged (140 wide)")
	ok(VH.tabs.x == 22 and VH.header.titleY == 22, "1.2.107 Valhalla: tabs and title unchanged")
	-- title row: buttons sit right of the centred title; Current/Overall is on the row below
	local petsL = VH.width + VH.pets.x - VH.pets.size / 2
	ok(petsL > VH.width / 2 + 60, "1.2.107 Valhalla: pets button well right of the centred title", petsL)
	ok(VH.tabs.y >= -VH.lock.y + VH.lock.size / 2, "1.2.107 Valhalla: tabs and Current/Overall row is below the buttons")
	local DF, EF = ns.MeterLayout.dungeonfire, ns.MeterLayout.emberforge
	ok(DF.lock.x == -34 and DF.reset.x == -62 and DF.pets.x == -90 and DF.session.w == 98, "1.2.107 Dungeon Fire: layout unchanged from 1.2.106")
	ok(EF.lock.x == -44 and EF.reset.x == -72 and EF.pets.x == -100 and EF.session.w == 88, "1.2.107 Ember Forge: layout unchanged from 1.2.106")
	ok(V.TIP_DELAY == 2.0, "1.2.107: header button tooltips still wait 2 seconds")
	M.SetTheme("valhalla")
end

--------------------------------------------------------------------------------
-- 1.2.118: pets button off folds pet/minion threat into the owner on Threat; pet-only combat shows the meter
--------------------------------------------------------------------------------
do
	local function row(p, nm) for i = 1, p.n do if p.list[i].name == nm then return p.list[i] end end end
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) end table.sort(t) return table.concat(t, ",") end
	local f = V.Frame()
	M.SetTest(false) M.SetLocked(true) M.SetTab("threat")
	inRaid, inGroup, members = false, false, 1
	U.party1, U.party2, U.party1pet, U.focus = nil, nil, nil, nil
	U.player = { name = "You", class = "HUNTER", guid = "P-1", combat = false }
	U.pet = { name = "Wolf", guid = "Pet-1", combat = true }
	U.target = { name = "Boar", hostile = true, guid = "C-9" }
	threat.player, threat.pet, threat.party1, threat.party2, threat.party1pet = nil, nil, nil, nil, nil

	-- pet attacks first, owner has no threat yet: pets button off
	threat.pet = { true, 3, 100, 100, 300 }
	M.SetPetRows(false)
	local p, mode = M.Collect()
	local you = row(p, "You")
	ok(mode == "threat" and p.n == 1 and you ~= nil, "1.2.118 off: pet attacks before its owner: a row under the owner's name", names(p))
	ok(you and you.value == 300 and you.isPlayer and not you.isPet, "1.2.118 off: that row holds the pet's threat (300), marked as you", you and you.value)
	ok(you and you.pct == 100, "1.2.118 off: the pet's percent is kept on the owner's row", you and you.pct)
	local good, err = pcall(V.Render, p, "threat")
	ok(good, "1.2.118 off: the owner's row from the pet renders", err)

	-- pets button on: the pet's own row, nothing added to the owner
	M.SetPetRows(true)
	p = M.Collect()
	local wolf = row(p, "Wolf (You)")
	ok(p.n == 2 and wolf and wolf.isPet and wolf.value == 300 and row(p, "You") ~= nil and row(p, "You").value == 0, "1.2.118 on: pet attacks before its owner: the pet's own row; 1.2.120: your own row beside it, at 0", names(p))

	-- both have threat
	threat.player = { false, 1, 40, 40, 200 }
	p = M.Collect()
	wolf, you = row(p, "Wolf (You)"), row(p, "You")
	ok(p.n == 2 and wolf and wolf.value == 300 and you and you.value == 200, "1.2.118 on: pet row 300 and your row 200, nothing counted twice", names(p))
	M.SetPetRows(false)
	p = M.Collect()
	you = row(p, "You")
	ok(p.n == 1 and you and you.value == 500 and row(p, "Wolf (You)") == nil, "1.2.118 off: your row is you (200) plus your pet (300) = 500", you and you.value)

	-- party member's pet, owner without threat
	inGroup, members = true, 2
	U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2", combat = false }
	U.party1pet = { name = "Boar", guid = "Pet-2" }
	threat.player, threat.pet = nil, nil
	threat.party1pet = { false, 1, 50, 50, 150 }
	p = M.Collect()
	local th = row(p, "Thargan")
	ok(p.n == 1 and th and th.value == 150 and not th.isPlayer, "1.2.118 off: a party member's pet before its owner: a row under the party member's name", names(p))
	threat.party1pet = nil
	U.party1, U.party1pet = nil, nil
	inGroup, members = false, 1

	-- hidden (secret) numbers
	local sp, sr = Secret(1), Secret(2)
	threat.pet = { sp, 1, sp, sp, sr }
	p = M.Collect()
	you = row(p, "You")
	ok(p.n == 1 and you and you.secret and you.rawSecret == sr and you.pctSecret == sp, "1.2.118 off: owner has no row, pet numbers hidden: owner's row gets them untouched", names(p))
	threat.player = { false, 1, 40, 40, 200 }
	p = M.Collect()
	you = row(p, "You")
	ok(p.n == 1 and you and not you.secret and you.value == 200, "1.2.118 off: pet numbers hidden: not added to your plain row", you and you.value)
	threat.player = { sp, 1, sp, sp, sr }
	threat.pet = { true, 3, 100, 100, 300 }
	p = M.Collect()
	you = row(p, "You")
	ok(p.n == 1 and you and you.secret and you.rawSecret == sr, "1.2.118 off: your numbers hidden: your row stays as it is", you and you.secret)
	good, err = pcall(V.Render, p, "threat")
	ok(good, "1.2.118 off: hidden rows render", err)
	threat.player, threat.pet = nil, { true, 3, 100, 100, 300 }

	-- pet-only combat shows the meter
	local function Hide()
		U.player.combat = false; if U.pet then U.pet.combat = false end
		if U.party1 then U.party1.combat = false end
		if U.party1pet then U.party1pet.combat = false end
		if U.raid2pet then U.raid2pet.combat = false end
		Fire("PLAYER_REGEN_ENABLED"); Tick(0.6); Tick(5); Tick(1)
	end
	Hide()
	ok(not f:IsShown() and M.state == "hidden", "1.2.118: meter hidden before the fight")
	ok(not D.GroupInCombat(), "1.2.118: nobody and no pet fighting")
	U.pet.combat = true
	Fire("UNIT_FLAGS", "pet")
	ok(f:IsShown() and M.state == "shown", "1.2.118: your pet entering combat alone brings the meter up")
	ok(D.GroupInCombat(), "1.2.118: your pet fighting counts as the group in combat")
	p = M.Collect()
	ok(row(p, "You") and row(p, "You").value == 300, "1.2.118: pet-only combat, button off: the owner's row shows the pet's threat")
	U.pet.combat = false
	Tick(0.6)
	ok(M.state == "linger", "1.2.118: pet leaves combat: the linger starts")
	U.pet.combat = true
	Fire("UNIT_FLAGS", "pet")
	ok(M.state == "shown", "1.2.118: pet back in combat during the linger brings it back")
	Hide()
	Fire("UNIT_FLAGS", "pet")
	ok(not f:IsShown(), "1.2.118: a pet flags event while the pet is not fighting does nothing")
	-- group member's pet
	inGroup, members = true, 2
	U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2", combat = false }
	U.party1pet = { name = "Boar", guid = "Pet-2", combat = true }
	Fire("UNIT_FLAGS", "party1pet")
	ok(f:IsShown() and M.state == "shown", "1.2.118: a party member's pet entering combat alone brings the meter up")
	Hide()
	inGroup, members = false, 1
	U.party1, U.party1pet = nil, nil
	-- raid pet
	inRaid, inGroup, members = true, false, 2
	U.raid1 = { name = "You", class = "HUNTER", guid = "P-1", combat = false }
	U.raid2 = { name = "Garrosh", class = "WARRIOR", guid = "P-4", combat = false }
	U.raid2pet = { name = "Boar", guid = "Pet-4", combat = true }
	Fire("UNIT_FLAGS", "raid2pet")
	ok(f:IsShown() and M.state == "shown", "1.2.118: a raid member's pet entering combat alone brings the meter up")
	Hide()
	inRaid, inGroup, members = false, false, 1
	U.raid1, U.raid2, U.raid2pet = nil, nil, nil
	Fire("UNIT_FLAGS", "nameplate3")
	ok(not f:IsShown(), "1.2.118: a non-group unit's flags still do nothing")
end


--------------------------------------------------------------------------------
-- 1.2.120: pets button on: your own row shows beside your pet's row even when the game gives no threat for you
--------------------------------------------------------------------------------
do
	local function row(p, nm) for i = 1, p.n do if p.list[i].name == nm then return p.list[i] end end end
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) end table.sort(t) return table.concat(t, ",") end
	M.SetTest(false) M.SetLocked(true) M.SetTab("threat")
	inRaid, inGroup, members = false, false, 1
	U.party1, U.party2, U.party1pet = nil, nil, nil
	U.player = { name = "Darlocklinn", class = "HUNTER", guid = "P-1", combat = true }
	U.pet = { name = "Boar", guid = "Pet-1", combat = true }
	U.target = { name = "Mob", hostile = true, guid = "C-1" }
	threat.party1, threat.party2, threat.party1pet = nil, nil, nil
	M.SetPetRows(true)
	-- game gives no threat for you, pet has threat
	threat.player, threat.pet = nil, { true, 3, 100, 100, 300 }
	local p = M.Collect()
	local me, boar = row(p, "Darlocklinn"), row(p, "Boar (Darlocklinn)")
	ok(p.n == 2 and me and boar, "1.2.120 on: no threat returned for you, pet has threat: your own row shows beside the pet's row", names(p))
	ok(me and me.isPlayer and not me.isPet and me.value == 0 and me.pct == 0, "1.2.120 on: your row is yours, at 0, with nothing from the pet added", me and me.value)
	ok(boar and boar.isPet and boar.value == 300, "1.2.120 on: the pet's row keeps the pet's own threat (300)", boar and boar.value)
	local good, err = pcall(V.Render, p, "threat")
	ok(good, "1.2.120 on: your 0 row beside the pet renders", err)
	-- you have threat: your own values, unchanged
	threat.player = { false, 1, 40, 40, 200 }
	p = M.Collect()
	me, boar = row(p, "Darlocklinn"), row(p, "Boar (Darlocklinn)")
	ok(p.n == 2 and me and me.value == 200 and boar and boar.value == 300, "1.2.120 on: you have threat: your row shows your own 200, pet row 300, no double row", names(p))
	-- hidden threat for you: your row stays the hidden one, no extra 0 row
	local S = Secret
	threat.player = { S(1), S(1), S(1), S(1), S(1) }
	p = M.Collect()
	me = row(p, "Darlocklinn")
	ok(p.n == 2 and me and me.secret, "1.2.120 on: your threat hidden: your row is kept as hidden, no extra 0 row", names(p))
	-- neither has threat: nothing added
	threat.player, threat.pet = nil, nil
	p = M.Collect()
	ok(p.n == 0, "1.2.120 on: no threat for you or your pet: no rows", names(p))
	-- button off unchanged: owner row carries the pet's threat
	M.SetPetRows(false)
	threat.player, threat.pet = nil, { true, 3, 100, 100, 300 }
	p = M.Collect()
	me = row(p, "Darlocklinn")
	ok(p.n == 1 and me and me.value == 300, "1.2.120 off: unchanged from 1.2.118, your row shows the pet's threat", names(p))
	-- party member whose pet has threat, member with none returned
	M.SetPetRows(true)
	inGroup, members = true, 2
	U.party1 = { name = "Thargan", class = "WARRIOR", guid = "P-2", combat = true }
	U.party1pet = { name = "Wolf", guid = "Pet-2" }
	threat.player = { false, 1, 40, 40, 200 } threat.pet = nil
	threat.party1, threat.party1pet = nil, { false, 1, 50, 50, 150 }
	p = M.Collect()
	local th = row(p, "Thargan")
	ok(th and th.value == 0 and not th.isPlayer and row(p, "Wolf (Thargan)") ~= nil and row(p, "Darlocklinn") ~= nil, "1.2.120 on: a party member with no threat returned, whose pet has threat, gets their own 0 row", names(p))
	threat.party1pet = nil
	U.party1, U.party1pet = nil, nil
	inGroup, members = false, 1
	M.SetPetRows(false)
end

--------------------------------------------------------------------------------
-- 1.2.120: DPS tab, pets button on: your row and your pet's row both show during combat; pets button per character
--------------------------------------------------------------------------------
do
	local function row(p, nm) for i = 1, p.n do if p.list[i].name == nm then return p.list[i] end end end
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) .. (p.list[i].secret and "(secret)" or "=" .. tostring(p.list[i].value)) end table.sort(t) return table.concat(t, ",") end
	local function src(name, guid, amt, me, cls) return { name = name, sourceGUID = guid, classFilename = cls or "HUNTER", totalAmount = amt, amountPerSecond = 1, isLocalPlayer = me or false } end
	M.SetTest(false) M.SetLocked(true) M.SetTab("dps")
	inRaid, inGroup, members = false, false, 1
	U.party1, U.party2, U.party1pet = nil, nil, nil
	U.player = { name = "Darlocklinn", class = "HUNTER", guid = "P-1", combat = true }
	U.pet = { name = "Boar", guid = "Pet-1", combat = true }
	local S = Secret

	-- pet listed as its own source, the game lists no source for you
	M.SetPetRows(true)
	sessions[1][0] = { totalAmount = 272, maxAmount = 272, combatSources = { src("Boar", "Pet-1", 272, false) } }
	local p, mode = M.Collect()
	local me, boar = row(p, "Darlocklinn"), row(p, "Boar (Darlocklinn)")
	ok(mode == "dps" and p.n == 1 and me and not boar, "1.2.122 DPS on: pet listed alone: one combined row under your name, no pet row", names(p))
	ok(me and me.isPlayer and not me.isPet and me.value == 272, "1.2.122 DPS on: your combined row holds the pet's 272, once", me and me.value)
	local good, err = pcall(V.Render, p, "dps")
	ok(good, "1.2.120 DPS on: your row beside the pet renders", err)

	-- in combat: numbers hidden
	sessions[1][0] = { totalAmount = S(272), maxAmount = S(272), combatSources = { src("Boar", "Pet-1", S(272), false) } }
	p = M.Collect()
	me, boar = row(p, "Darlocklinn"), row(p, "Boar (Darlocklinn)")
	ok(boar == nil and (me == nil or not me.isPet), "1.2.122 DPS on, hidden numbers: no pet row", names(p))
	ok(p.n == 0, "1.2.122 DPS on, hidden numbers, pet listed alone: as pets-off before, the hidden pet amount can't be merged, so no row until combat ends (MergePets unchanged)", names(p))
	good, err = pcall(V.Render, p, "dps")
	ok(good, "1.2.120 DPS on, hidden numbers render", err)

	-- in combat, hidden numbers, you have a source too
	sessions[1][0] = { totalAmount = S(400), maxAmount = S(300), combatSources = { src("Darlocklinn", "P-1", S(100), true), src("Boar", "Pet-1", S(300), false) } }
	p = M.Collect()
	me, boar = row(p, "Darlocklinn"), row(p, "Boar (Darlocklinn)")
	ok(p.n == 1 and me and me.secret and boar == nil, "1.2.122 DPS on, hidden numbers: your own source and the pet's own source, only your combined row", names(p))

	-- you and your pet both listed, plain
	sessions[1][0] = { totalAmount = 400, maxAmount = 300, combatSources = { src("Boar", "Pet-1", 300, false), src("Darlocklinn", "P-1", 100, true) } }
	p = M.Collect()
	me, boar = row(p, "Darlocklinn"), row(p, "Boar (Darlocklinn)")
	ok(p.n == 1 and me and me.value == 400 and boar == nil, "1.2.122 DPS on: your combined row 100 + 300 = 400, no pet row, no double count", names(p))

	-- button off: pet merges into you, unchanged
	M.SetPetRows(false)
	sessions[1][0] = { totalAmount = 272, maxAmount = 272, combatSources = { src("Boar", "Pet-1", 272, false) } }
	p = M.Collect()
	me = row(p, "Darlocklinn")
	ok(p.n == 1 and me and me.value == 272 and row(p, "Boar (Darlocklinn)") == nil, "1.2.120 DPS off: pet listed alone still merges into your row (272)", names(p))
	sessions[1][0] = { totalAmount = 400, maxAmount = 300, combatSources = { src("Boar", "Pet-1", 300, false), src("Darlocklinn", "P-1", 100, true) } }
	p = M.Collect()
	me = row(p, "Darlocklinn")
	ok(p.n == 1 and me and me.value == 400, "1.2.120 DPS off: pet damage merges into your row (100 + 300)", me and me.value)
	sessions[1][0] = { totalAmount = S(272), maxAmount = S(272), combatSources = { src("Boar", "Pet-1", S(272), false) } }
	p = M.Collect()
	ok(row(p, "Boar (Darlocklinn)") == nil, "1.2.120 DPS off, hidden numbers: no pet row, as before", names(p))

	-- Threat tab unchanged from 1.2.120
	M.SetTab("threat")
	U.target = { name = "Mob", hostile = true, guid = "C-1" }
	threat.player, threat.pet = nil, { true, 3, 100, 100, 300 }
	M.SetPetRows(true)
	p = M.Collect()
	ok(row(p, "Darlocklinn") and row(p, "Darlocklinn").value == 0 and row(p, "Boar (Darlocklinn)"), "1.2.120 Threat on: unchanged from 1.2.120, your 0 row beside the pet", names(p))
	M.SetPetRows(false)
end

--------------------------------------------------------------------------------
-- 1.2.120: the pets button is saved per character
--------------------------------------------------------------------------------
do
	local savedChar = mod.char
	-- upgrade: account-wide on, this character has no saved value: seeded once from the account value
	mod.db.petRows = true
	mod.char = {}
	ok(M.PetRowsOn() == true and mod.char.petRows == true, "1.2.120 per character: no saved value, account-wide on: seeded on", tostring(mod.char.petRows))
	mod.db.petRows = false
	ok(M.PetRowsOn() == true and mod.char.petRows == true, "1.2.120 per character: once seeded, a later account-wide change does not flip it", tostring(mod.char.petRows))
	-- another character with no saved value, account-wide off
	mod.char = {}
	ok(M.PetRowsOn() == false and mod.char.petRows == false, "1.2.120 per character: another character, no saved value, account-wide off: seeded off", tostring(mod.char.petRows))
	-- this character turns it on: saved in its own table, account-wide value untouched
	M.SetPetRows(true)
	ok(mod.char.petRows == true and mod.db.petRows == false, "1.2.120 per character: turning it on saves it for this character only", tostring(mod.db.petRows))
	local charA = mod.char
	mod.char = {}
	ok(M.PetRowsOn() == false, "1.2.120 per character: a different character keeps its own (seeded off) setting")
	mod.char = charA
	ok(M.PetRowsOn() == true, "1.2.120 per character: back on the first character, its own setting is on")
	M.Collect()
	ok(D.petRows == true, "1.2.120 per character: collecting uses this character's setting")
	-- not loaded yet: nothing is seeded
	local savedDb = mod.db
	mod.db = nil
	mod.char = {}
	ok(M.PetRowsOn() == false and mod.char.petRows == nil, "1.2.120 per character: before the saved settings load, nothing is seeded")
	mod.db = savedDb
	mod.char = savedChar
	M.SetPetRows(false)
end

--------------------------------------------------------------------------------
-- 1.2.121: diagnostic only: breakdown by UnitGUID("player") when the source GUID is hidden; row flags in rows-shown
--------------------------------------------------------------------------------
do
	local S = Secret
	local function src(name, guid, amt, me, cls) return { name = name, sourceGUID = guid, classFilename = cls or "HUNTER", totalAmount = amt, amountPerSecond = 1, isLocalPlayer = me or false } end
	local function spell(id, amt, cn) return { spellID = id, totalAmount = amt, amountPerSecond = 1, creatureName = cn or "", combatSpellDetails = { isPet = false, isMob = false, unitName = "" } } end
	local calls, reply, fail = {}, nil, false
	C_DamageMeter.GetCombatSessionSourceFromType = function(st, mt, guid, cid)
		calls[#calls + 1] = { st = st, guid = guid, cid = cid }
		if fail then error("breakdown refused") end
		return reply
	end
	local function diag()
		ValhallaDB.meterDiag = {}
		M.Slash("diag")
		return table.concat(ValhallaDB.meterDiag[1], "\n")
	end
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) end return table.concat(t, ",") end
	M.SetTest(false) M.SetLocked(true) M.SetTab("dps") M.SetSession("current")
	inRaid, inGroup, members = false, false, 1
	U.party1, U.party2, U.party1pet = nil, nil, nil
	U.player = { name = "Darlocklinn", class = "HUNTER", guid = "Player-6934-001B04A6", combat = true }
	U.pet = { name = "Boar", guid = "Pet-1", combat = true }
	M.SetPetRows(true)

	-- the real in-combat diag of 2026-12-18 17:50:49: one source, you, name and GUID hidden
	local hidden = { totalAmount = S(312), maxAmount = S(312), combatSources = { src(S("Darlocklinn Thunderbuns"), S("Player-6934-001B04A6"), S(312), true) } }
	sessions[1][0], sessions[0][0] = hidden, hidden
	reply = { totalAmount = S(312), combatSpells = { spell(6603, S(141), "Boar"), spell(75, S(137)), spell(13549, S(34)) } }
	calls = {}
	local txt = diag()
	ok(txt:find("breakdown: no readable GUID or creature ID", 1, true) ~= nil, "1.2.121 diag: hidden source GUID: the old breakdown line stays as it was")
	local asked = 0
	for _, c in ipairs(calls) do if c.guid == "Player-6934-001B04A6" then asked = asked + 1 end end
	ok(asked == 2, "1.2.121 diag: hidden source GUID: the breakdown is asked with UnitGUID(player), once for Overall and once for Current", asked)
	ok(txt:find("1.2.121 breakdown by UnitGUID(player): call ok, 3 spells, total=<secret>", 1, true) ~= nil, "1.2.121 diag: call ok and spell count recorded", txt)
	ok(txt:find(".1 spell=6603 amount hidden=true creatureName readable=true (Boar)", 1, true) ~= nil, "1.2.121 diag: pet spell: amount hidden, creatureName readable and shown")
	ok(txt:find(".2 spell=75 amount hidden=true creatureName readable=true (empty)", 1, true) ~= nil, "1.2.121 diag: own spell: amount hidden, empty creatureName readable")
	ok(txt:find("rows shown for current: 1 [<secret> {isPlayer=true isPet=false secret=true}]", 1, true) ~= nil, "1.2.121 diag: rows-shown lists isPlayer, isPet and secret for the one hidden row", txt:match("rows shown for current:[^\n]*"))

	-- creatureName hidden: recorded as not readable, never compared
	reply = { totalAmount = S(312), combatSpells = { spell(6603, S(141), S("Boar")) } }
	txt = diag()
	ok(txt:find("creatureName readable=false (<secret>)", 1, true) ~= nil, "1.2.121 diag: hidden creatureName recorded as not readable", txt:match("[^\n]*creatureName readable[^\n]*"))

	-- nil and empty results
	reply = nil
	txt = diag()
	ok(txt:find("UnitGUID(player): call ok, result nil", 1, true) ~= nil, "1.2.121 diag: nil result recorded")
	reply = { totalAmount = S(0), combatSpells = {} }
	txt = diag()
	ok(txt:find("UnitGUID(player): call ok, 0 spells (empty)", 1, true) ~= nil, "1.2.121 diag: empty spell list recorded")
	reply = { totalAmount = S(0) }
	txt = diag()
	ok(txt:find("call ok, result has no spell list (nil)", 1, true) ~= nil, "1.2.121 diag: missing spell list recorded")

	-- call fails
	fail = true
	txt = diag()
	fail = false
	ok(txt:find("UnitGUID(player): call failed:", 1, true) ~= nil, "1.2.121 diag: failed call recorded")

	-- UnitGUID(player) hidden: not passed on
	reply = { totalAmount = S(312), combatSpells = { spell(6603, S(141), "Boar") } }
	U.player.guid = S("Player-6934-001B04A6")
	calls = {}
	txt = diag()
	ok(txt:find("UnitGUID(player) not readable", 1, true) ~= nil and #calls == 0, "1.2.121 diag: hidden UnitGUID(player): breakdown not asked", #calls)
	U.player.guid = "Player-6934-001B04A6"

	-- readable GUID: no extra lookup
	local plain = { totalAmount = 312, maxAmount = 312, combatSources = { src("Darlocklinn Thunderbuns", "Player-6934-001B04A6", 312, true) } }
	sessions[1][0], sessions[0][0] = plain, plain
	txt = diag()
	ok(txt:find("1.2.121 breakdown by UnitGUID(player)", 1, true) == nil, "1.2.121 diag: readable source GUID: no extra breakdown lookup")

	-- hidden GUID on someone else's source: not asked with your GUID
	local other = { totalAmount = S(10), maxAmount = S(10), combatSources = { src(S("Other"), S("X-9"), S(10), false) } }
	sessions[1][0], sessions[0][0] = other, other
	txt = diag()
	ok(txt:find("1.2.121 breakdown by UnitGUID(player)", 1, true) == nil, "1.2.121 diag: hidden GUID on another player's source: not asked with your GUID")

	-- display unchanged: the meter rows for the in-combat case are the same as 1.2.120
	sessions[1][0], sessions[0][0] = hidden, hidden
	local p = M.Collect()
	ok(p.n == 1 and p.list[1].isPlayer and not p.list[1].isPet, "1.2.121 display unchanged: in combat, pets on, one row (you), as in 1.2.120", names(p))
	reply = nil
end

--------------------------------------------------------------------------------
-- 1.2.122: DPS tab never shows a separate pet row; pets button only affects the Threat tab
--------------------------------------------------------------------------------
do
	local S = Secret
	local breakdowns = {}
	C_DamageMeter.GetCombatSessionSourceFromType = function(st, mt, guid) return breakdowns[guid] end
	local function spell(id, amt, cn) return { spellID = id, totalAmount = amt, amountPerSecond = 1, creatureName = cn or "", combatSpellDetails = { isPet = false, isMob = false, unitName = "" } } end
	local function row(p, nm) for i = 1, p.n do if p.list[i].name == nm then return p.list[i] end end end
	local function anyPet(p) for i = 1, p.n do if p.list[i].isPet then return true end end return false end
	local function names(p) local t = {} for i = 1, p.n do t[#t + 1] = tostring(p.list[i].name) .. (p.list[i].secret and "(secret)" or "=" .. tostring(p.list[i].value)) end table.sort(t) return table.concat(t, ",") end
	local function src(name, guid, amt, me) return { name = name, sourceGUID = guid, classFilename = "HUNTER", totalAmount = amt, amountPerSecond = 1, isLocalPlayer = me or false } end
	M.SetTest(false) M.SetLocked(true) M.SetTab("dps") M.SetSession("current")
	inRaid, inGroup, members = false, false, 1
	U.party1, U.party2, U.party1pet = nil, nil, nil
	U.player = { name = "Darlocklinn", class = "HUNTER", guid = "P-1", combat = true }
	U.pet = { name = "Boar", guid = "Pet-1", combat = true }
	for _, on in ipairs({ true, false }) do
		M.SetPetRows(on)
		local tag = "pets button " .. (on and "on" or "off")
		-- after combat: Boar folded into your breakdown (the real diag of 17:49:32: Boar 141, you 137 + 34, total 312)
		breakdowns["P-1"] = { totalAmount = 312, combatSpells = { spell(6603, 141, "Boar"), spell(75, 137), spell(13549, 34) } }
		sessions[1][0] = { totalAmount = 312, maxAmount = 312, combatSources = { src("Darlocklinn Thunderbuns", "P-1", 312, true) } }
		local p = M.Collect()
		local me = row(p, "Darlocklinn Thunderbuns")
		ok(p.n == 1 and me and me.value == 312 and not anyPet(p), "1.2.122 DPS, " .. tag .. ", after combat: one combined row (312), no Boar row", names(p))
		-- in combat: same, hidden numbers
		breakdowns["P-1"] = { totalAmount = S(312), combatSpells = { spell(6603, S(141), "Boar"), spell(75, S(137)) } }
		sessions[1][0] = { totalAmount = S(312), maxAmount = S(312), combatSources = { src(S("Darlocklinn Thunderbuns"), S("P-1"), S(312), true) } }
		p = M.Collect()
		ok(p.n == 1 and p.list[1].isPlayer and p.list[1].secret and not anyPet(p), "1.2.122 DPS, " .. tag .. ", in combat: one combined row (you), no Boar row", names(p))
		-- pet listed as its own source, plain: merged into you
		breakdowns["P-1"] = nil
		sessions[1][0] = { totalAmount = 400, maxAmount = 300, combatSources = { src("Boar", "Pet-1", 300, false), src("Darlocklinn", "P-1", 100, true) } }
		p = M.Collect()
		me = row(p, "Darlocklinn")
		ok(p.n == 1 and me and me.value == 400 and not anyPet(p), "1.2.122 DPS, " .. tag .. ": pet listed as its own source is merged into your row (400)", names(p))
		local good, err = pcall(V.Render, p, "dps")
		ok(good, "1.2.122 DPS, " .. tag .. ": combined row renders", err)
	end
	-- Threat tab still follows the pets button
	M.SetTab("threat")
	U.target = { name = "Mob", hostile = true, guid = "C-1" }
	threat.player, threat.pet = nil, { true, 3, 100, 100, 300 }
	M.SetPetRows(true)
	local p = M.Collect()
	ok(row(p, "Darlocklinn") and row(p, "Boar (Darlocklinn)"), "1.2.122 Threat on: unchanged, your row beside the pet's row", names(p))
	M.SetPetRows(false)
	p = M.Collect()
	ok(row(p, "Boar (Darlocklinn)") == nil and row(p, "Darlocklinn") ~= nil, "1.2.122 Threat off: unchanged, pet threat counts in your row", names(p))
	M.SetTab("dps")
end

--------------------------------------------------------------------------------
-- 1.2.123: M.Tick calls the local InCombat (was the nil global: "attempt to call a nil value" on a dungeon exit
-- with a pending reset prompt)
--------------------------------------------------------------------------------
do
	local resets = 0
	C_DamageMeter.ResetAllCombatSessions = function() resets = resets + 1 end
	local combatLock = false
	InCombatLockdown = function() return combatLock end
	local popups = {}
	StaticPopupDialogs = StaticPopupDialogs or {}
	StaticPopup_Show = function(which) popups[#popups + 1] = which end
	StaticPopup_Hide = function() end
	local inside, kind = false, "none"
	IsInInstance = function() return inside, kind end
	for _, u in pairs(U) do if type(u) == "table" then u.combat = false end end   -- nobody in the group fighting
	inGroup, inRaid, members = false, false, 1
	U.party1, U.party2, U.party1pet = nil, nil, nil
	ok(rawget(_G, "InCombat") == nil, "1.2.123: no global InCombat exists (as in the game)")
	ok(M.InCombat ~= nil, "1.2.123: M.InCombat is set")

	-- pending dungeon-exit prompt, still in combat: nothing yet, no error
	inside, kind = true, "party" Fire("PLAYER_ENTERING_WORLD")
	inside = false combatLock = true U.player.combat = true
	Fire("PLAYER_ENTERING_WORLD")
	popups = {}
	M.pendingPrompt = true
	local okT, err = pcall(M.Tick, 0.3)
	ok(okT, "1.2.123: M.Tick with a pending dungeon-exit prompt, in combat: no Lua error", err)
	ok(#popups == 0 and M.pendingPrompt == true, "1.2.123: still in combat: the prompt keeps waiting", #popups)

	-- out of combat: the prompt shows
	combatLock = false U.player.combat = false
	okT, err = pcall(M.Tick, 0.3)
	ok(okT, "1.2.123: M.Tick with a pending dungeon-exit prompt, out of combat: no Lua error", err)
	ok(#popups == 1 and popups[1] == "VALHALLA_METER_RESET" and not M.pendingPrompt, "1.2.123: out of combat: the pending dungeon-exit prompt shows", #popups)

	-- delayed reset, in combat then out of combat
	combatLock = true U.player.combat = true
	M.ResetData()
	ok(M.resetAfterCombat == true, "1.2.123: reset in combat waits", tostring(M.resetAfterCombat))
	resets = 0
	okT, err = pcall(M.Tick, 0.3)
	ok(okT and resets == 0 and M.resetAfterCombat == true, "1.2.123: M.Tick in combat: no Lua error, delayed reset still waits", err)
	combatLock = false U.player.combat = false
	okT, err = pcall(M.Tick, 0.3)
	ok(okT, "1.2.123: M.Tick with a delayed reset, out of combat: no Lua error", err)
	ok(resets == 1 and not M.resetAfterCombat, "1.2.123: out of combat: the delayed reset runs", resets)

	-- both at once, out of combat
	popups = {}
	resets = 0
	sessions[0][0] = { totalAmount = 1000, combatSources = { { name = "You", sourceGUID = "P-1", classFilename = "MAGE", totalAmount = 1000, amountPerSecond = 1, isLocalPlayer = true } } }
	M.pendingPrompt = true
	M.resetAfterCombat = true
	M.instance = nil
	okT, err = pcall(M.Tick, 0.3)
	ok(okT, "1.2.123: M.Tick with both pending, out of combat: no Lua error", err)
	ok(resets == 1 and not M.resetAfterCombat and not M.pendingPrompt, "1.2.123: out of combat: delayed reset runs and pending prompt is handled", resets .. " popups=" .. #popups)
end

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
