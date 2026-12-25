-- 1.2.137: GuildPopupGuard.lua stops Blizzard's hidden guild control window from making the
-- Discord calls that raise "<addon> has been blocked from an action only available to the Blizzard UI".
-- The model below follows Blizzard_GuildControlUI.lua (Setup, OnEvent, the Discord frame's events). Lua 5.1.
-- Run: lua5.1 valhalla/tests/review/guildpopup_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

local leader = false
function IsGuildLeader() return leader end
local loadedAddons = { Blizzard_GuildControlUI = true }
C_AddOns = { IsAddOnLoaded = function(n) return loadedAddons[n] end }

-- frames and event dispatch
local listeners = {}
local function NewFrame(name)
	local f = { name = name, events = {}, shown = false, scripts = {}, hooks = {} }
	function f:RegisterEvent(e) self.events[e] = true; listeners[e] = listeners[e] or {}; listeners[e][self] = true end
	function f:UnregisterEvent(e) self.events[e] = nil; if listeners[e] then listeners[e][self] = nil end end
	function f:IsEventRegistered(e) return self.events[e] == true end
	function f:IsShown() return self.shown end
	function f:SetScript(k, fn) self.scripts[k] = fn end
	function f:HookScript(k, fn) self.hooks[k] = self.hooks[k] or {}; table.insert(self.hooks[k], fn) end
	function f:Show() self.shown = true; if self.scripts.OnShow then self.scripts.OnShow(self) end; for _, h in ipairs(self.hooks.OnShow or {}) do h(self) end end
	function f:Hide() self.shown = false; if self.scripts.OnHide then self.scripts.OnHide(self) end; for _, h in ipairs(self.hooks.OnHide or {}) do h(self) end end
	if name then _G[name] = f end
	return f
end
function CreateFrame() return NewFrame() end

-- Blizzard guild control model
local calls = {}
local GuildControlUI = NewFrame("GuildControlUI")
local discordFrame = NewFrame("GuildControlUIRankDiscordFrame")
GuildControlUI.discordFrame = discordFrame
local rankUpdates = 0
local function DiscordUpdate()
	calls[#calls + 1] = "IsUserOAuthed()"
	calls[#calls + 1] = "GetGuildLinkStatus()"
end
local function RankOrderUpdate() rankUpdates = rankUpdates + 1 end
local function ResetDiscord()
	calls[#calls + 1] = "UpdateDiscordServers()"
	calls[#calls + 1] = "UpdateGuildLobby()"
end
local function SetSelected(tab)
	GuildControlUI.selectedTab = tab
	if tab == 4 then GuildControlUI.rankUpdate = DiscordUpdate; DiscordUpdate(); ResetDiscord()
	else GuildControlUI.rankUpdate = RankOrderUpdate end
end
local function Setup() if not leader then SetSelected(4) else SetSelected(1) end end
local function OnEvent(self, event)
	if event == "GUILD_RANKS_UPDATE_ACTIVE_PLAYER" then Setup(); return end
	GuildControlUI.rankUpdate(self)
end
GuildControlUI.scripts.OnEvent = OnEvent
GuildControlUI.scripts.OnShow = function() if GuildControlUI.selectedTab == 4 then ResetDiscord() end end
discordFrame.scripts.OnEvent = function() GuildControlUI.rankUpdate() end
-- OnLoad
GuildControlUI:RegisterEvent("GUILD_RANKS_UPDATE")
Setup()
GuildControlUI:RegisterEvent("GUILDBANK_UPDATE_TABS")
GuildControlUI:RegisterEvent("GUILD_RANKS_UPDATE_ACTIVE_PLAYER")
for _, e in ipairs({ "DISCORD_LINK_UPDATE", "DISCORD_STATUS_UPDATE", "DISCORD_SERVER_LIST_UPDATE", "DISCORD_GUILD_LOBBY_UPDATE" }) do discordFrame:RegisterEvent(e) end

local function Fire(event)
	local list = {}
	for f in pairs(listeners[event] or {}) do list[#list + 1] = f end
	for _, f in ipairs(list) do if f.scripts.OnEvent then f.scripts.OnEvent(f, event) end end
end

-- popup model: a forbidden call while tainted shows the popup naming the addon
local popup = { shown = false, addon = nil }
local function TaintedEvent(event, addon)
	calls = {}
	Fire(event)
	if #calls > 0 then popup.shown = true; popup.addon = addon; popup.calls = calls end
	return #calls
end

-- load Valhalla's guard (and the diagnostic, which must keep recording)
local ns = { version = "1.2.137" }
local guard = loadfile(root .. "GuildPopupGuard.lua")
ok(guard ~= nil, "GuildPopupGuard.lua exists")
if guard then guard("Valhalla", ns) end

ok(GuildControlUI.selectedTab == 4, "model: non-leader starts on the Discord tab")

-- hidden refresh no longer reaches the Discord calls
ok(TaintedEvent("GUILD_RANKS_UPDATE_ACTIVE_PLAYER", "Valhalla") == 0 and not popup.shown, "hidden: GUILD_RANKS_UPDATE_ACTIVE_PLAYER no longer reaches the Discord calls")
ok(TaintedEvent("GUILD_RANKS_UPDATE", "Valhalla") == 0 and not popup.shown, "hidden: GUILD_RANKS_UPDATE no longer reaches the Discord calls")
ok(TaintedEvent("GUILDBANK_UPDATE_TABS", "Valhalla") == 0 and not popup.shown, "hidden: GUILDBANK_UPDATE_TABS no longer reaches the Discord calls")
ok(TaintedEvent("DISCORD_SERVER_LIST_UPDATE", "Valhalla") == 0 and not popup.shown, "hidden: the Discord frame's own events no longer reach the Discord calls")
ok(TaintedEvent("DISCORD_GUILD_LOBBY_UPDATE", "Valhalla") == 0 and not popup.shown, "hidden: DISCORD_GUILD_LOBBY_UPDATE no longer reaches the Discord calls")

-- window still works when opened
GuildControlUI:Show()
ok(GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE_ACTIVE_PLAYER") and GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE")
	and GuildControlUI:IsEventRegistered("GUILDBANK_UPDATE_TABS"), "open: guild events are registered again")
ok(discordFrame:IsEventRegistered("DISCORD_LINK_UPDATE") and discordFrame:IsEventRegistered("DISCORD_GUILD_LOBBY_UPDATE"), "open: Discord frame events are registered again")
calls = {}
Fire("GUILD_RANKS_UPDATE")
ok(#calls == 2, "open: GUILD_RANKS_UPDATE refreshes the Discord tab as before", #calls)
calls = {}
Fire("GUILD_RANKS_UPDATE_ACTIVE_PLAYER")
ok(#calls == 4 and GuildControlUI.selectedTab == 4, "open: GUILD_RANKS_UPDATE_ACTIVE_PLAYER runs Setup as before", #calls)
calls = {}
Fire("DISCORD_LINK_UPDATE")
ok(#calls == 2, "open: Discord frame events refresh as before", #calls)
GuildControlUI:Hide()
ok(not GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE_ACTIVE_PLAYER") and not GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE"), "closed again: hidden refreshes are off again")
ok(TaintedEvent("GUILD_RANKS_UPDATE", "Valhalla") == 0, "closed again: no Discord calls")

-- guild leader on the ranks tab: hidden rank refresh stays, so the window is not stale
leader = true
GuildControlUI:Show(); Setup(); GuildControlUI:Hide()
if ns.GuildPopupGuardApply then ns.GuildPopupGuardApply() end
ok(GuildControlUI.selectedTab == 1, "leader: on the ranks tab")
ok(GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE"), "leader, hidden, ranks tab: GUILD_RANKS_UPDATE stays registered")
rankUpdates = 0
Fire("GUILD_RANKS_UPDATE")
ok(rankUpdates == 1, "leader, hidden, ranks tab: rank order still refreshes while hidden", rankUpdates)
ok(not GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE_ACTIVE_PLAYER") == false, "leader, hidden: ACTIVE_PLAYER stays registered (Setup picks the ranks tab, no Discord calls)")
calls = {}
Fire("GUILD_RANKS_UPDATE_ACTIVE_PLAYER")
ok(#calls == 0, "leader: ACTIVE_PLAYER makes no Discord calls")
-- leader who last used the Discord tab
GuildControlUI:Show(); SetSelected(4); GuildControlUI:Hide()
ok(not GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE"), "leader, hidden, Discord tab: GUILD_RANKS_UPDATE is off")
ok(TaintedEvent("GUILD_RANKS_UPDATE", "Valhalla") == 0, "leader, hidden, Discord tab: no Discord calls")
GuildControlUI:Show()
ok(GuildControlUI:IsEventRegistered("GUILD_RANKS_UPDATE"), "leader opens it: events back on")
leader = false

-- other blocked functions still show their popup: the guard never touches popups
local src = io.open(root .. "GuildPopupGuard.lua"); local gs = src and src:read("*a"); if src then src:close() end
ok(gs and not gs:find("StaticPopup", 1, true) and not gs:find("ADDON_ACTION_FORBIDDEN", 1, true), "guard does not touch popups or forbidden-action handling")
popup.shown = false
calls = { "SomeProtectedFunction()" }
popup.shown = true; popup.addon = "Valhalla"
if ns.GuildPopupGuardApply then ns.GuildPopupGuardApply() end
GuildControlUI:Show(); GuildControlUI:Hide()
ok(popup.shown and popup.addon == "Valhalla", "other blocked functions: their popup stays shown")

-- diagnostic unchanged and still loaded
local toc = io.open(root .. "Valhalla.toc"); local tt = toc and toc:read("*a"); if toc then toc:close() end
ok(tt and tt:find("\nGuildPopupGuard.lua", 1, true) ~= nil, "toc loads GuildPopupGuard.lua")
ok(tt and tt:find("\nBlockedDiag.lua", 1, true) ~= nil, "toc still loads BlockedDiag.lua")
ok(tt and tt:find("## Version: 1.2.137", 1, true) ~= nil, "toc version 1.2.137")

-- loads later: guild control not loaded yet, then ADDON_LOADED
print(pass .. " passed, " .. fail .. " failed")
os.exit(fail == 0 and 0 or 1)
