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
ok(db.theme == "dungeonfire" and db.locked == true and db.scale == 1 and db.test == false, "defaults: Dungeon Fire, locked, scale 1, no test mode")
ok(db.tab == "threat" and db.session == "current", "defaults: Threat tab, Current fight")
ok(type(db.pos) == "table" and db.pos.point == "CENTER" and db.pos.x == 360, "defaults: a saved position")

-- an existing user (older save, no meter key at all) and a partial meter save
ValhallaDB = { worldmap = { icons = true }, objectives = { charItemLevel = false } }
ns:InitDB()
ok(ValhallaDB.meter.enabled == false and ValhallaDB.meter.theme == "dungeonfire", "an existing save without the meter gets its defaults")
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
ok(db.theme == "dungeonfire" and db.scale == 1.6 and db.tab == "threat" and db.session == "current", "bad values go back to defaults (scale clamped)")
ok(type(db.pos) == "table" and db.pos.point == "CENTER" and db.enabled == false and db.locked == true, "a broken position and flags are repaired")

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
M.SetLocked(false)
ok(f:IsShown() and f._mouse == true, "unlocked: shown and draggable")
f:GetScript("OnDragStop")(f)
ok(db.pos.point == "TOPLEFT" and db.pos.relPoint == "BOTTOMLEFT" and db.pos.x == 812 and db.pos.y == 641, "dragging saves the position (whole numbers)")
M.SetLocked(true)
ok(not f:IsShown() and f._mouse == false, "locked: hidden out of combat, no mouse")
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
threat.player = { false, 1, 78.2, 86, 12200000 }      -- a mage: scaled = raw / 1.1? no: range 130 -> 86/1.3 = 66.2
threat.player[3] = 86 / 1.3
threat.party1 = { true, 3, 100, 100, 14200000 }
threat.party2 = { false, 1, 61 / 1.1, 61, 8660000 }
threat.pet = { false, 0, 10, 10, 1420000 }
local p = D.CollectThreat()
ok(p.n == 4, "threat: you, two party members and your pet", p.n)
ok(p.list[1].name == "Thargan" and p.list[2].name == "You" and p.list[3].name == "Vexxin" and p.list[4].name == "Wolf", "threat: sorted highest first")
ok(p.list[2].isPlayer and not p.list[1].isPlayer, "threat: your own row is marked")
ok(math.abs(p.list[1].value - 142000) < 1e-6, "threat: raw threat divided by 100 (x100 convention)", p.list[1].value)
ok(p.list[2].pct == 86, "threat: the percent is the game's rawPercentage")
ok(p.pull == 130, "pull line: 130% at range (from scaledPercentage)", p.pull)
ok(p.list[4].isPet and p.list[4].class == "PET", "your pet's threat is listed")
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
-- the x100 convention holds for small numbers too (no guessing from a small first tick)
threat.player = { true, 3, 100, 100, 75 }
p = D.CollectThreat()
ok(p.list[1].value == 0.75, "raw threat is always divided by 100")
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
threat.party1 = { true, 3, 100, 100, 14200000 } threat.party2 = { false, 1, 55, 61, 8660000 }
threat.player = { false, 1, 66, 86, 12200000 }
p = D.CollectThreat()
local e1, nspare = p.spare[1], #p.spare
for _ = 1, 20 do D.CollectThreat() end
ok(D.threat.spare[1] == e1 and #D.threat.spare == nspare, "threat entries are pooled (no new tables per refresh)")

--------------------------------------------------------------------------------
-- rendering threat: rows, the self highlight, the flame, the pull line, pooled rows
--------------------------------------------------------------------------------
M.SetTheme("dungeonfire")
p = D.CollectThreat()
V.Render(p, "threat")
local rows = V.rows
ok(#rows == V.MAX_ROWS, "rows are pooled (built once)")
ok(rows[1]:IsShown() and rows[3]:IsShown() and not rows[4]:IsShown(), "one row per entry")
ok(rows[1].name._text == "Thargan" and rows[1].v1._text == "100%" and rows[1].v2._text == "142k", "row text: name, percent, threat", tostring(rows[1].name._text) .. "|" .. tostring(rows[1].v1._text) .. "|" .. tostring(rows[1].v2._text))
ok(rows[2].hl:IsShown() and not rows[1].hl:IsShown(), "your own row is highlighted")
ok(rows[1].flame:IsShown() and not rows[2].flame:IsShown(), "Dungeon Fire: a flame on the top bar only")
ok(rows[1].icon._tc and rows[1].icon._tc[2] == 0.25 and rows[1].icon._tex:find("UI%-Classes%-Circles"), "class icon from the game's class circles and its coords")
ok(rows[1].fill._vc[1] == 0.78, "the bar is class coloured")
ok(rows[1].bar._max == V.ThreatScale(p) and rows[1].bar._value == 100, "bar value: the percent against the threat scale")
ok(f.pull:IsShown() and f.pullLabel._text == "PULL AGGRO (130%)", "the pull-aggro line and its label")
ok(math.abs(V.pullFrac - 130 / V.ThreatScale(p)) < 1e-9, "the pull line sits at 130% of the bar scale")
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
ok(p.duration == 60 and math.abs(p.groupDps - 318800 / 60) < 1e-9, "group DPS: total over the session's duration")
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
ok(rows[1].v1._text == "96.6k" and rows[1].v2._text == "1,610 DPS", "DPS row text: damage and DPS", tostring(rows[1].v1._text) .. "|" .. tostring(rows[1].v2._text))
ok(rows[1].bar._max == 96600 and rows[1].bar._value == 96600 and rows[3].bar._value == 53100, "DPS bars: damage against the top amount")
ok(rows[3].hl:IsShown(), "DPS: your row is highlighted")
ok(f.footer:IsShown() and f.footerVal._text == "319k   5,313 DPS", "the group total footer", f.footerVal._text)
ok(not f.pull:IsShown() and f.sesCur:IsShown(), "DPS: no pull line; Current / Overall shown")
f.tabThreat:GetScript("OnClick")()
ok(db.tab == "threat", "clicking Threat switches the tab")
V.Render(D.CollectThreat(), "threat")
ok(not f.sesCur:IsShown() and not f.footer:IsShown(), "Threat (Dungeon Fire): no session switch, no footer")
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
ok(p.n == 0 and p.unavailable and f.empty._text == "The game's Damage Meter is not available", "an unavailable Damage Meter says so")
C_DamageMeter.IsDamageMeterAvailable = function() return true, "" end

--------------------------------------------------------------------------------
-- themes
--------------------------------------------------------------------------------
M.SetTheme("emberforge")
ok(db.theme == "emberforge" and V.applied == "emberforge", "Ember Forge applies")
V.Render(D.CollectDPS("current"), "dps")
ok(f.clock:IsShown() and f.clock._text == "Fight Time: 1:00", "Ember Forge: the fight time in the header")
ok(f.embers:IsShown() and not f.corners[1]:IsShown() and not rows[1].flame:IsShown(), "Ember Forge: ember seams, no gold corners, no flame")
V.Render(D.CollectThreat(), "threat")
ok(f.footer:IsShown() and f.footer._text == "Target", "Ember Forge: the footer in the Threat tab too")
M.SetTheme("arcanering")
ok(f.ring:IsShown() and not f.embers:IsShown(), "Arcane Ring: the ring is shown")
p = D.CollectThreat()
V.Render(p, "threat")
ok(f.ringValue._text == "86%" and V.lit == V.SegmentsFor(86) and V.lit == 34, "the ring: your threat % and its lit segments", V.lit)
ok(rows[1]:IsShown() and rows[3]:IsShown() and not rows[4]:IsShown(), "the Top 3 list beside it")
ok(f.listTitle._text == "TOP THREAT", "Top Threat title")
ok(f.segs[1]._rot ~= nil and f.segs[V.NSEG]._rot ~= nil, "the segments are rotated around the ring (SetRotation)")
V.Render(D.CollectDPS("current"), "dps")
ok(f.ringValue._text == "17%" and f.ringLabel._text == "DPS share", "the ring in DPS: your share of the damage", f.ringValue._text)
ok(V.SegmentsFor(150) == V.NSEG and V.SegmentsFor(0) == 0, "the ring is clamped")
M.SetTheme("nope")
ok(db.theme == "arcanering", "an unknown theme is ignored")
M.Slash("theme dungeonfire")
ok(db.theme == "dungeonfire", "/vmeter theme")

--------------------------------------------------------------------------------
-- secret values: passed straight to SetValue / SetText, never compared or added
--------------------------------------------------------------------------------
local sRaw, sPct, sTank = Secret(1), Secret(2), Secret(3)
threat.party1 = { sTank, 3, Secret(4), sPct, sRaw }
local good, perr = pcall(D.CollectThreat)
ok(good, "threat with secret values: no maths on them", perr)
p = D.threat
local se
for i = 1, p.n do if p.list[i].secret then se = p.list[i] end end
ok(se and se.rawSecret == sRaw and se.pctSecret == sPct, "the secret row keeps the values untouched")
ok(p.list[p.n].secret, "secret rows sort last (no comparisons)")
M.SetTheme("dungeonfire")
good, perr = pcall(V.Render, p, "threat")
ok(good, "rendering secret threat works", perr)
local sr
for i = 1, p.n do if rows[i].name._text == "Thargan" then sr = rows[i] end end
ok(sr and sr.bar._value == sPct and sr.v1._text == sPct and sr.v2._text == sRaw, "secret threat goes straight to SetValue and SetText")
threat.party1 = { true, 3, 100, 100, 14200000 }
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
ok(rows[1].bar._max == sM and rows[1].bar._value == sA and rows[1].v1._text == sA, "secret damage goes straight to the bar and the text")
ok(f.footerVal._text == sT, "the secret group total goes straight to the footer")
M.SetTheme("arcanering")
good, perr = pcall(V.Render, p, "dps")
ok(good and f.ringValue._text == "#2" and f.ringLabel._text == "DPS rank", "the ring with secret DPS shows your rank", perr)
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
local themes = M.Themes()
ok(#themes == 3 and themes[1][1] == "dungeonfire" and themes[2][1] == "arcanering" and themes[3][1] == "emberforge", "three themes, Dungeon Fire first")
local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.88", 1, true) ~= nil, "TOC: version 1.2.88")
local a1, a2, a3, api = toc:find("Meter\\Data.lua", 1, true), toc:find("Meter\\View.lua", 1, true), toc:find("Meter\\Core.lua", 1, true), toc:find("API.lua", 1, true)
ok(a1 and a2 and a3 and a1 < a2 and a2 < a3 and api < a1 and a3 < toc:find("Init.lua", 1, true), "TOC: the meter's files load after API.lua and before Init.lua")
local total = 0
for _, name in ipairs({ "Flame", "Spark", "Stone", "Iron", "Embers", "Parchment", "Corner", "Emblem", "RingTrack", "RingSeg", "Glow" }) do
	local fh = io.open(root .. "Meter/Media/" .. name .. ".tga", "rb")
	ok(fh ~= nil, "art: " .. name .. ".tga ships")
	if fh then
		local data = fh:read("*a") fh:close()
		total = total + #data
		local w = data:byte(13) + data:byte(14) * 256
		local h = data:byte(15) + data:byte(16) * 256
		local function pow2(x) return x > 0 and math.floor(math.log(x) / math.log(2) + 0.5) == math.log(x) / math.log(2) end
		ok(data:byte(3) == 2 and data:byte(17) == 32 and pow2(w) and pow2(h), "art: " .. name .. " is a 32-bit uncompressed TGA, power-of-two size", w .. "x" .. h)
	end
end
ok(total < 2 * 1024 * 1024, "art: under 2 MB in all", total)

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
