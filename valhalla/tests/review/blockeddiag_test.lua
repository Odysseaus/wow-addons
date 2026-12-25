-- 1.2.136: the blocked-action diagnostic (BlockedDiag.lua) records ADDON_ACTION_FORBIDDEN / ADDON_ACTION_BLOCKED
-- with the addon and function the game names, plus combat/group/instance context and recent events. Lua 5.1.
-- Run: lua5.1 valhalla/tests/review/blockeddiag_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

local frames = {}
function CreateFrame()
	local f = { events = {} }
	function f:RegisterEvent(e) self.events[e] = true end
	function f:SetScript(k, fn) self[k] = fn end
	frames[#frames + 1] = f
	return f
end
local clock = 100
function GetTime() return clock end
function date() return "2026-12-24 14:31:12" end
function InCombatLockdown() return false end
function UnitAffectingCombat() return false end
function IsInGroup() return true end
function IsInRaid() return false end
function GetNumGroupMembers() return 3 end
function IsInInstance() return false, "none" end
function GetInstanceInfo() return "Elwynn Forest", "none", 0, "", 0, 0, false, 0 end
function GetRealZoneText() return "Elwynn Forest" end
function IsGuildLeader() return false end
ValhallaDB = { existing = 1 }

local ns = { version = "1.2.136" }
local chunk = assert(loadfile(root .. "BlockedDiag.lua"))
chunk("Valhalla", ns)
local w = frames[1]
ok(w ~= nil, "diagnostic creates its own event frame")
ok(w and w.events.ADDON_ACTION_FORBIDDEN and w.events.ADDON_ACTION_BLOCKED, "listens for forbidden and blocked actions")

local fire = function(...) w.OnEvent(w, ...) end
fire("PLAYER_ENTERING_WORLD", false, false)
fire("ZONE_CHANGED_NEW_AREA")
fire("ADDON_LOADED", "Blizzard_GuildControlUI")
fire("ADDON_LOADED", "SomeOtherAddon")
fire("GROUP_ROSTER_UPDATE")
fire("ADDON_ACTION_FORBIDDEN", "Valhalla", "SomeProtectedFunction()")

local log = ValhallaDB.blockedDiag
ok(type(log) == "table" and #log == 1, "forbidden action saved in ValhallaDB.blockedDiag", log and #log)
local e = log and log[1] or {}
ok(e.event == "ADDON_ACTION_FORBIDDEN", "event name saved", e.event)
ok(e.addon == "Valhalla", "addon named by the game saved", e.addon)
ok(e.action == "SomeProtectedFunction()", "blocked function saved", e.action)
ok(e.inGroup == true and e.groupSize == 3, "group state saved", tostring(e.inGroup) .. "/" .. tostring(e.groupSize))
ok(e.zone == "Elwynn Forest" and e.inside == false, "zone and instance state saved")
ok(e.guildLeader == "false", "guild leader state saved", e.guildLeader)
ok(e.time == "2026-12-24 14:31:12", "time saved")
local before = table.concat(e.before or {}, " | ")
ok(before:find("PLAYER_ENTERING_WORLD", 1, true) and before:find("ZONE_CHANGED_NEW_AREA", 1, true) and before:find("GROUP_ROSTER_UPDATE", 1, true), "recent zone and group events saved", before)
ok(before:find("Blizzard_GuildControlUI", 1, true) ~= nil, "guild control window loading noted", before)
ok(before:find("SomeOtherAddon", 1, true) == nil, "other addon loads not noted", before)
ok(ValhallaDB.existing == 1, "other saved settings untouched")

fire("ADDON_ACTION_BLOCKED", "Valhalla", "UNKNOWN()")
ok(#ValhallaDB.blockedDiag == 2 and ValhallaDB.blockedDiag[2].event == "ADDON_ACTION_BLOCKED", "blocked action saved too")

issecretvalue = function(v) return v == "SECRET" end
fire("ADDON_ACTION_FORBIDDEN", "SECRET", nil)
local e3 = ValhallaDB.blockedDiag[3]
ok(e3 and e3.addon == "<secret>" and e3.action == "nil", "secret or missing names saved safely", e3 and (e3.addon .. "/" .. e3.action))

for i = 1, 40 do fire("ADDON_ACTION_BLOCKED", "Valhalla", "F" .. i) end
ok(#ValhallaDB.blockedDiag == 30, "keeps the last 30", #ValhallaDB.blockedDiag)
ok(ValhallaDB.blockedDiag[30].action == "F40", "newest kept")

local toc = io.open(root .. "Valhalla.toc") local tt = toc and toc:read("*a") if toc then toc:close() end
ok(tt and tt:find("\nBlockedDiag.lua", 1, true) ~= nil, "toc loads BlockedDiag.lua")
ok(tt and tt:find("## Version: 1.2.137", 1, true) ~= nil, "toc version 1.2.136")

-- behaviour elsewhere unchanged: the map's own battleground notice still listens
local combat = io.open(root .. "Map/Combat.lua") local ct = combat and combat:read("*a") if combat then combat:close() end
ok(ct and ct:find("ReportPlayerIsPVPAFK", 1, true) ~= nil, "battleground Report AFK notice left as it was")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
