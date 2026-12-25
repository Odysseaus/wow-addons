--------------------------------------------------------------------------------
-- 1.2.137: stop the "<addon> has been blocked from an action only available to the
-- Blizzard UI" popup that Blizzard's hidden guild control window causes.
--
-- Blizzard_GuildControlUI (loaded with the Communities window at login) keeps its
-- GuildControlUI frame registered for guild events while the window is hidden. For a
-- player who is not the guild leader, GuildControlUI_Setup selects the Discord tab, so
-- GUILD_RANKS_UPDATE_ACTIVE_PLAYER runs GuildControlUI_Setup -> Discord tab ->
-- C_Discord.IsUserOAuthed / GetGuildLinkStatus / UpdateDiscordServers / UpdateGuildLobby,
-- and GUILD_RANKS_UPDATE / GUILDBANK_UPDATE_TABS (and the Discord frame's own DISCORD_*
-- events) run GuildControlUI.rankUpdate, which is then the Discord update and calls
-- IsUserOAuthed / GetGuildLinkStatus. When that runs tainted, the game blames an addon.
--
-- While the window is hidden, this unregisters those events, so the hidden refresh no
-- longer reaches the Discord calls. While the window is shown, every event is registered
-- again, so the open window updates exactly as Blizzard designed it. Guild events that
-- cannot reach the Discord calls (a leader on a non-Discord tab) stay registered, so the
-- leader's tabs are not stale when opened. Nothing is called on Blizzard's behalf and no
-- popup is touched. The blocked-action diagnostic is unchanged.
--------------------------------------------------------------------------------

local _, ns = ...

local RANK_EVENTS = { "GUILD_RANKS_UPDATE", "GUILDBANK_UPDATE_TABS" }
local ACTIVE_EVENT = "GUILD_RANKS_UPDATE_ACTIVE_PLAYER"
local DISCORD_EVENTS = { "DISCORD_LINK_UPDATE", "DISCORD_STATUS_UPDATE", "DISCORD_SERVER_LIST_UPDATE", "DISCORD_GUILD_LOBBY_UPDATE" }

local hooked = {}

local function SetReg(frame, event, want)
	if not frame or type(frame.RegisterEvent) ~= "function" or type(frame.UnregisterEvent) ~= "function" then return end
	local has = true
	if type(frame.IsEventRegistered) == "function" then
		local ok, v = pcall(frame.IsEventRegistered, frame, event)
		if ok then has = v and true or false end
	end
	if want and not has then
		pcall(frame.RegisterEvent, frame, event)
	elseif not want and has then
		pcall(frame.UnregisterEvent, frame, event)
	elseif type(frame.IsEventRegistered) ~= "function" then
		if want then pcall(frame.RegisterEvent, frame, event) else pcall(frame.UnregisterEvent, frame, event) end
	end
end

local function IsLeader()
	if type(IsGuildLeader) ~= "function" then return false end
	local ok, v = pcall(IsGuildLeader)
	return ok and v and true or false
end

local function Apply()
	local ui = rawget(_G, "GuildControlUI")
	if type(ui) ~= "table" and type(ui) ~= "userdata" then return end
	if type(ui.IsShown) ~= "function" then return end
	local okShown, shown = pcall(ui.IsShown, ui)
	if not okShown then return end
	shown = shown and true or false

	-- GUILD_RANKS_UPDATE_ACTIVE_PLAYER always runs GuildControlUI_Setup, which picks the
	-- Discord tab for anyone who is not the guild leader.
	SetReg(ui, ACTIVE_EVENT, shown or IsLeader())

	-- The other events run rankUpdate, which is the Discord update only while tab 4 is selected.
	local discordTab = ui.selectedTab == 4
	local keep = shown or not discordTab
	for _, e in ipairs(RANK_EVENTS) do SetReg(ui, e, keep) end
	local df = rawget(_G, "GuildControlUIRankDiscordFrame") or ui.discordFrame
	for _, e in ipairs(DISCORD_EVENTS) do SetReg(df, e, keep) end
end
ns.GuildPopupGuardApply = Apply

local function Hook(frame)
	if not frame or hooked[frame] then return end
	hooked[frame] = true
	if type(frame.HookScript) == "function" then
		pcall(frame.HookScript, frame, "OnShow", function() pcall(Apply) end)
		pcall(frame.HookScript, frame, "OnHide", function() pcall(Apply) end)
	end
end

local function Setup()
	local ui = rawget(_G, "GuildControlUI")
	if not ui then return end
	Hook(ui)
	Apply()
end
ns.GuildPopupGuardSetup = Setup

local watcher = CreateFrame("Frame")
pcall(watcher.RegisterEvent, watcher, "ADDON_LOADED")
pcall(watcher.RegisterEvent, watcher, "PLAYER_LOGIN")
watcher:SetScript("OnEvent", function(_, event, name)
	if event == "ADDON_LOADED" and name ~= "Blizzard_GuildControlUI" then return end
	pcall(Setup)
end)

-- Already loaded (for example when this file runs after Blizzard_GuildControlUI).
do
	local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
	local ok, v = pcall(function() return loaded and loaded("Blizzard_GuildControlUI") end)
	if ok and v then pcall(Setup) end
end
