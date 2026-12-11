--------------------------------------------------------------------------------
-- (1.2.81) The game's tracker sections stay as you leave them
-- The side panel (the game's ObjectiveTrackerFrame) has sections: Quests, Professions (the recipe tracker),
-- Campaign ... Each section's header has a minimize button. The game keeps whether a section is collapsed only
-- while the UI is loaded (ObjectiveTrackerModuleHeaderMixin:OnLoad starts it expanded), so after /reload or
-- logging in again every section is expanded. Valhalla now remembers each section you collapse or expand, for
-- this character (ValhallaCharDB.objectives.trackerCollapsed[module frame name] = true collapsed / false
-- expanded), and puts it back when the tracker is loaded, at PLAYER_ENTERING_WORLD, and once more shortly after.
--
-- How: a post-hook (HookScript "OnClick") on each section's minimize button, and on its header if the header
-- takes clicks; the game's own click is never replaced. A section never clicked keeps the game's way.
-- Putting it back uses the module's own SetCollapsed, only when its state differs from the saved one, and
-- never in combat (queued through CombatQueue.lua, as the quest log's zones are). An applying flag keeps a
-- restore from being saved as a click.
-- Valhalla's own Ready to Turn In sections (side panel, quest log) and the quest log's zone headers are not
-- touched: they keep their own saved state.
--------------------------------------------------------------------------------

local _, ns = ...
local mod = ns:GetModule("objectives")
local O = mod.O

local TS = {}
O.TrackerSections = TS

-- the game's tracker modules (Blizzard_ObjectiveTracker, Forever 1.60.1); any other module the tracker's
-- container lists is covered too
TS.MODULES = {
	"QuestObjectiveTracker", "CampaignQuestObjectiveTracker", "ProfessionsRecipeTracker",
	"AchievementObjectiveTracker", "BonusObjectiveTracker", "WorldQuestObjectiveTracker",
	"ScenarioObjectiveTracker", "AdventureObjectiveTracker", "MonthlyActivitiesObjectiveTracker",
	"InitiativeTasksObjectiveTracker", "UIWidgetObjectiveTracker",
}
TS.TRACKER_ADDON = "Blizzard_ObjectiveTracker"
TS.LATER = 2            -- seconds: the restore once more shortly after entering the world

local applying = false
local hooked = setmetatable({}, { __mode = "k" })   -- buttons we hooked, once each
local events

local function Store()
	local c = mod.char
	if type(c) ~= "table" then return nil end
	if type(c.trackerCollapsed) ~= "table" then c.trackerCollapsed = {} end
	return c.trackerCollapsed
end
TS.Store = Store

-- the tracker's modules: the known names, then any the container lists
local function Modules()
	local out, seen = {}, {}
	for _, name in ipairs(TS.MODULES) do
		local m = rawget(_G, name)
		if type(m) == "table" and not seen[m] then seen[m] = true out[#out + 1] = { name = name, m = m } end
	end
	local T = rawget(_G, "ObjectiveTrackerFrame")
	local mods = type(T) == "table" and rawget(T, "modules")
	if type(mods) == "table" then
		for _, m in ipairs(mods) do
			if type(m) == "table" and not seen[m] and type(m.GetName) == "function" then
				local ok, name = pcall(m.GetName, m)
				if ok and type(name) == "string" and name ~= "" then seen[m] = true out[#out + 1] = { name = name, m = m } end
			end
		end
	end
	return out
end

local function Collapsed(m)
	if type(m.IsCollapsed) == "function" then
		local ok, c = pcall(m.IsCollapsed, m)
		if ok then return c and true or false end
	end
	return rawget(m, "isCollapsed") and true or false
end

-- a section's minimize button clicked (after the game's own click): its new state saved for this character
function TS.OnClick(name, m)
	if applying then return end
	local store = Store()
	if not store then return end
	store[name] = Collapsed(m)
end

local function HookButton(b, name, m)
	if type(b) ~= "table" or hooked[b] or type(b.HookScript) ~= "function" then return end
	-- HookScript only runs after the frame's own script; it answers false when the frame has no OnClick
	-- (a plain Frame, such as the header itself), so the header is simply skipped there.
	local ok, hookedOk = pcall(b.HookScript, b, "OnClick", function()
		local ok2, err = pcall(TS.OnClick, name, m)
		if not ok2 and geterrorhandler then geterrorhandler()(err) end
	end)
	if ok and hookedOk ~= false then hooked[b] = true end
end

function TS.Hook()
	for _, e in ipairs(Modules()) do
		local header = rawget(e.m, "Header")
		if type(header) == "table" then
			HookButton(rawget(header, "MinimizeButton"), e.name, e.m)
			HookButton(header, e.name, e.m)   -- (only if the header itself is a button: HookButton checks OnClick)
		end
	end
end

-- the saved states put back, only where the section's state differs
function TS.Apply()
	TS.Hook()
	local store = mod.char and mod.char.trackerCollapsed
	if type(store) ~= "table" or next(store) == nil then return 0 end
	local U = ns.Util
	if U and U.Defer and U.InCombat and U.InCombat() then
		U.Defer("objectives:trackerSections", function() TS.Apply() end)
		return 0
	end
	local n = 0
	applying = true
	for _, e in ipairs(Modules()) do
		local want = store[e.name]
		if want ~= nil and type(e.m.SetCollapsed) == "function" and Collapsed(e.m) ~= (want and true or false) then
			local ok = pcall(e.m.SetCollapsed, e.m, want and true or false)
			if ok then n = n + 1 end
		end
	end
	applying = false
	return n
end
TS.Applying = function() return applying end

local function Later()
	if C_Timer and C_Timer.After then C_Timer.After(TS.LATER, function() TS.Apply() end) end
end

local function OnEvent(_, event, name)
	if event == "ADDON_LOADED" then
		if name ~= TS.TRACKER_ADDON then return end
	end
	TS.Apply()
	if event == "PLAYER_ENTERING_WORLD" then Later() end
end

function TS.Enable()
	if not events then
		events = CreateFrame("Frame")
		events:SetScript("OnEvent", OnEvent)
		pcall(events.RegisterEvent, events, "ADDON_LOADED")
		pcall(events.RegisterEvent, events, "PLAYER_ENTERING_WORLD")
	end
	-- (the tracker may already be loaded: put back now, and once more shortly after)
	local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
	if type(loaded) ~= "function" or loaded(TS.TRACKER_ADDON) then
		TS.Apply()
		Later()
	end
end

-- Started on its own when the file loads (not tied to the Objectives module's on/off, so the game's
-- sections are remembered even with /valhalla objectives off): the events, and, if the tracker is already
-- loaded, the restore now and once more shortly after.
TS.Enable()
