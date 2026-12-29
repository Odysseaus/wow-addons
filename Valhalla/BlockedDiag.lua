--------------------------------------------------------------------------------
-- 1.2.136: diagnostic only. When the game blocks or forbids an addon action
-- ("<addon> has been blocked from an action only available to the Blizzard UI", or an
-- "action blocked" message), the popup names only the addon, not what was blocked. This
-- keeps the last KEEP of those events in ValhallaDB.blockedDiag: time, event, the addon
-- the game named, the blocked function, whether you were in combat, in a group, inside an
-- instance, and the recent zone, group and combat events before it. Nothing is shown in
-- game and nothing else changes. /reload (or log out) writes it to disk.
--------------------------------------------------------------------------------

local _, ns = ...

local KEEP = 30          -- blocked/forbidden events kept
local RECENT = 12        -- recent context events kept and copied into each entry
local recent = {}

local function Txt(v)
	if v == nil then return "nil" end
	if type(issecretvalue) == "function" then
		local ok, secret = pcall(issecretvalue, v)
		if ok and secret then return "<secret>" end
	end
	local ok, s = pcall(tostring, v)
	return ok and s or "<unreadable>"
end

local function Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c = pcall(fn, ...)
	if not ok then return nil end
	return a, b, c
end

local function Stamp()
	local t = date and date("%Y-%m-%d %H:%M:%S") or "?"
	local g = GetTime and GetTime() or 0
	return t, g
end

local function Note(event, detail)
	local t, g = Stamp()
	recent[#recent + 1] = { t = t, g = g, event = event, detail = detail }
	while #recent > RECENT do table.remove(recent, 1) end
end

local function Record(event, addon, action)
	local db = rawget(_G, "ValhallaDB")
	if type(db) ~= "table" then db = {} _G.ValhallaDB = db end
	if type(db.blockedDiag) ~= "table" then db.blockedDiag = {} end
	local log = db.blockedDiag
	local t, g = Stamp()
	local inside, kind = Call(IsInInstance)
	local _, instanceType, _, _, _, _, _, instanceID = Call(GetInstanceInfo)
	local before = {}
	for i, r in ipairs(recent) do
		before[i] = string.format("%s %s%s", r.t, r.event, r.detail and (" " .. r.detail) or "")
	end
	log[#log + 1] = {
		time = t, clock = g, event = event,
		addon = Txt(addon), action = Txt(action),
		version = ns.version,
		combat = Call(InCombatLockdown) and true or false,
		unitCombat = Call(UnitAffectingCombat, "player") and true or false,
		inGroup = Call(IsInGroup) and true or false,
		inRaid = Call(IsInRaid) and true or false,
		groupSize = Call(GetNumGroupMembers),
		inside = inside and true or false, instanceKind = Txt(kind), instanceType = Txt(instanceType), instanceID = instanceID,
		zone = Txt(Call(GetRealZoneText)),
		guildLeader = Txt(Call(IsGuildLeader)),
		before = before,
	}
	while #log > KEEP do table.remove(log, 1) end
end
ns.BlockedDiagRecord = Record

local watcher = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do pcall(watcher.RegisterEvent, watcher, e) end
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "GROUP_ROSTER_UPDATE", "PARTY_INVITE_REQUEST",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "GUILD_RANKS_UPDATE", "ADDON_LOADED", "PLAYER_LOGIN" }) do
	pcall(watcher.RegisterEvent, watcher, e)
end
watcher:SetScript("OnEvent", function(_, event, a, b)
	if event == "ADDON_ACTION_FORBIDDEN" or event == "ADDON_ACTION_BLOCKED" then
		pcall(Record, event, a, b)
		return
	end
	local detail
	if event == "ADDON_LOADED" then
		if a ~= "Blizzard_GuildControlUI" and a ~= "Blizzard_Communities" then return end
		detail = Txt(a)
	elseif event == "PLAYER_ENTERING_WORLD" then
		detail = "login=" .. Txt(a) .. " reload=" .. Txt(b)
	end
	pcall(Note, event, detail)
end)
