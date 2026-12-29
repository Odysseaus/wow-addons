--------------------------------------------------------------------------------
-- The Valhalla window's tabs (v0.3.0): Map & Quest Log, Investments, Talents, Professions.
--
-- The window is the game's world map (WorldMapFrame, Map/Window.lua), so nothing of it is hidden, moved or
-- written on: the other tabs are Valhalla's own frame (the "view host") laid over the map and the quest
-- log, from under the title strip to the bottom edge, in the same dark rock and bronze. Back on Map &
-- Quest Log the host is simply hidden: the map and the quest log ran underneath all along.
-- Tabs: below the window (bottom, the default), along the top of its content, or icons down its right
-- side (Investments > Settings). Full-screen map: no tabs (the map's own layout), back to the map.
--
-- v0.3.1: the window always opens on Map & Quest Log (M, L, or anything else opening it), the other tabs'
-- host truly hidden (v0.3.0 left it shown underneath, so a stale Investments came back over the map).
-- With the window already open, on any tab, L closes it (as M does from another tab; M on Map & Quest
-- Log is the game's own). The keys are the game's: ToggleQuestLog/ToggleWorldMap are post-hooked (the
-- global functions, nothing written on the map), and the window is closed with HideUIPanel, never in
-- combat (in combat: back to Map & Quest Log instead).
-- v0.3.5: a fifth tab, Settings (out of Investments' menu). The window's title is "Valhalla" (windowed and
-- full screen: set again after the game's own SetTitle calls). On the other tabs the strip between the
-- title bar and the map (the game's breadcrumb, the quest log's search box and Quests count) is covered too,
-- by a band of Valhalla's own (solid, it takes the clicks): nothing of the game's is hidden or moved.
-- Valhalla's own map menu is put away there, and back on Map & Quest Log.
--------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local mod = ns:GetModule("invest")
local I = mod.I
local T = {}
I.Tabs = T

T.LIST = {
	{ key = "map", label = L["Map & Quest Log"], icon = "Interface\\Icons\\INV_Misc_Map_01" },
	{ key = "invest", label = L["Investments"], icon = "Interface\\Icons\\INV_Misc_Coin_01" },
	{ key = "gear", label = L["Gear Tracker"], icon = "Interface\\Icons\\INV_Helmet_06" },
	{ key = "goldfarm", label = L["Gold Farm"], icon = "Interface\\Icons\\INV_Misc_Coin_05" },   -- (1.2.131: replaces the Professions placeholder)
	{ key = "settings", label = L["Settings"], icon = "Interface\\Icons\\Trade_Engineering" },
}
T.TITLE = L["Valhalla"]
T.TITLE_H = 23                                       -- (the title bar: the band starts under it)
T.PORTRAIT_W = 64                                    -- (the band starts right of the portrait, as the game's breadcrumb does)
T.TAB_W, T.TAB_H, T.GAP, T.EDGE = 132, 28, 4, 30      -- (bottom/top: clear of the corners' resize grips)
T.SIDE = 40                                          -- side icons
T.LEVEL = 9920                                       -- over the map, the quest log and Valhalla's map overlays (HIGH strata), under the grips (9990)
T.BRONZE = { 0.66, 0.49, 0.28 }
T.GOLD = { 1, 0.82, 0 }

local map, strip, host, band
local buttons = {}
local views = {}
local current = "map"
local attached = false
local hooked = false
local shownAt, sizedAt                               -- (GetTime() the map last opened / last went full screen or back)

local function Maximized() return map and map.IsMaximized and map:IsMaximized() or false end
function T.Current() return current end
function T.Host() return host end
function T.Band() return band end
function T.Strip() return strip end
function T.Buttons() return buttons end
function T.Views() return views end

-- the flat look of v0.3-v0.4.1: a dark panel with a bronze edge. Only the AH list's secure Search
-- buttons keep it (v0.4.2: secure buttons are never restyled)
function T.SkinFlat(f, alpha, edge)
	if not f.SetBackdrop then return f end
	f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
	f:SetBackdropColor(0.07, 0.06, 0.05, alpha or 0.95)
	local e = edge or T.BRONZE
	f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
	return f
end

-- v0.4.2: the look's (UI/Style.lua). A panel: the look's dark panel (edge: a row's fainter one); a
-- button, tab or tick box already skinned: edge gold = lit (the current tab, mode, page, sort)
function T.Skin(f, alpha, edge, framed)
	local Style = ns.Style
	if not Style then return T.SkinFlat(f, alpha, edge) end
	if f.vh and f.vh.kind ~= "panel" then return Style.Select(f, edge == T.GOLD) end
	return Style.Panel(f, alpha, edge ~= nil and edge ~= T.BRONZE and edge ~= T.GOLD, framed)
end

function T.Font(fs, size, color)
	if ns.Look and ns.Look.Font then ns.Look:Font(fs, size) end
	if color then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

-- the host's background (v0.4.2): the look's (Profession: the profession window's own background; Norse:
-- heavy bronze's), else the map window's dark rock
local function Rock(f, strip)
	if ns.Style then ns.Style.Content(f, strip) return f.vh and f.vh.parts.bg end
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	if bg:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT") == false then
		bg:SetColorTexture(0.1, 0.09, 0.08, 1)
	end
	if bg.SetHorizTile then bg:SetHorizTile(true) bg:SetVertTile(true) end
	local shade = f:CreateTexture(nil, "BACKGROUND", nil, 1)
	shade:SetAllPoints()
	shade:SetColorTexture(0, 0, 0, 0.45)
	return bg
end

--------------------------------------------------------------------------------
-- The view host and the placeholders
--------------------------------------------------------------------------------

local function Placeholder(parent, entry)
	local f = CreateFrame("Frame", nil, parent)
	f:SetAllPoints()
	local card = CreateFrame("Frame", nil, f, "BackdropTemplate")
	card:SetSize(360, 170)
	card:SetPoint("CENTER")
	T.Skin(card, 0.9)
	local icon = card:CreateTexture(nil, "ARTWORK")
	icon:SetSize(48, 48)
	icon:SetPoint("TOP", 0, -18)
	icon:SetTexture(entry.icon)
	local title = T.Font(card:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge"), 18, T.GOLD)
	if ns.Style then ns.Style.Title(title, 18) end
	title:SetPoint("TOP", icon, "BOTTOM", 0, -10)
	title:SetText(entry.label)
	local text = T.Font(card:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), 13)
	text:SetPoint("TOP", title, "BOTTOM", 0, -8)
	text:SetText(L["Under construction: coming soon"])
	f.title, f.text = title, text
	return f
end

local function BuildHost()
	host = CreateFrame("Frame", "ValhallaViews", map)
	host:SetFrameStrata("HIGH")
	host:SetFrameLevel(T.LEVEL)
	host:EnableMouse(true)            -- (clicks and the wheel stay here, not on the map under it)
	host:EnableMouseWheel(true)
	host:SetScript("OnMouseWheel", function() end)
	Rock(host)
	-- the strip above the map (the game's breadcrumb, the quest log's search and count): a band of ours, a
	-- child of the host (shown and hidden with it), reaching up to the title bar, right of the portrait
	band = CreateFrame("Frame", nil, host)
	band:SetFrameStrata("HIGH")
	band:SetFrameLevel(T.LEVEL)
	band:EnableMouse(true)
	band:EnableMouseWheel(true)
	band:SetScript("OnMouseWheel", function() end)
	band.bg = Rock(band, true)
	host:Hide()
	T.PlaceHost()
end

function T.PlaceHost()
	if not host then return end
	host:ClearAllPoints()
	local top = map.ScrollContainer or map
	host:SetPoint("TOPLEFT", top, "TOPLEFT", 0, 0)
	host:SetPoint("BOTTOMRIGHT", map, "BOTTOMRIGHT", -2, 2)
	band:ClearAllPoints()
	band:SetPoint("TOPLEFT", map, "TOPLEFT", T.PORTRAIT_W, -T.TITLE_H)
	band:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 0)
end

local function View(key)
	if views[key] then return views[key] end
	local entry
	for _, e in ipairs(T.LIST) do if e.key == key then entry = e end end
	if not entry or key == "map" then return nil end
	local inner = CreateFrame("Frame", nil, host)
	inner:SetPoint("TOPLEFT", 0, (I.S.tabPos == "top") and -(T.TAB_H + 6) or 0)
	inner:SetPoint("BOTTOMRIGHT")
	inner:Hide()
	views[key] = inner   -- (1.2.125) kept before it is built, so a build error never leaves a stray view shown over another tab
	local ok, page = pcall(function()
		if key == "invest" and I.Views then
			return I.Views.BuildInvest(inner)
		elseif key == "gear" and ns.GearView then
			return ns.GearView.Build(inner)
		elseif key == "settings" and I.Views then
			return I.Views.BuildSettings(inner)
		elseif key == "goldfarm" and ns.GoldFarmView then
			return ns.GoldFarmView.Build(inner)
		end
		return Placeholder(inner, entry)
	end)
	if ok then
		inner.page = page
	else
		inner.buildError = page
		geterrorhandler()(page)
	end
	inner:Hide()
	return inner
end

--------------------------------------------------------------------------------
-- The tab buttons
--------------------------------------------------------------------------------

local function Paint(b)
	local on = b.key == current
	local e = on and T.GOLD or T.BRONZE
	T.Skin(b, on and 0.98 or 0.85, e)
	if b.label then
		local norse = ns.Style and b.vh and b.vh.as == "tab" and ns.Style.Look() == "norse"
		if on then
			local c = (ns.Style and b.vh and b.vh.as == "tab") and (norse and { 1, 0.95, 0.72 } or ns.Style.WHITE) or T.GOLD   -- (the current tab: bright)
			b.label:SetTextColor(c[1], c[2], c[3])
		elseif b.soon then b.label:SetTextColor(0.55, 0.52, 0.48)
		elseif norse then b.label:SetTextColor(0.7, 0.62, 0.45)   -- (Norse: the others grey-gold, the current one lit)
		else b.label:SetTextColor(0.85, 0.8, 0.7) end
	end
	if b.icon and b.icon.SetDesaturated then b.icon:SetDesaturated(b.soon and not on) end   -- (our own texture)
end

local function MakeButton(entry)
	local b = CreateFrame("Button", nil, strip, "BackdropTemplate")
	b.key, b.soon = entry.key, entry.soon
	b.label = T.Font(b:CreateFontString(nil, "OVERLAY", "GameFontNormal"), 12)
	b.label:SetText(entry.label)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(entry.icon)
	if entry.soon then
		b.tag = T.Font(b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall"), 9, { 0.6, 0.6, 0.6 })
		b.tag:SetText(L["soon"])
	end
	b:SetScript("OnClick", function(self) T.Select(self.key, self.key == "invest" and "market" or nil) end)   -- (1.2.16: Investments opens on AH Market)
	b:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(entry.label, 1, 0.82, 0)
		if entry.soon then GameTooltip:AddLine(L["Under construction: coming soon"], 1, 1, 1) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	if ns.Style then ns.Style.Tab(b, I.S and I.S.tabPos or "bottom", T.TAB_W, T.TAB_H) end
	return b
end

-- where the tabs go: bottom (hanging below the window), top (a row at the top of the content), side
-- (icons down the right edge, outside)
function T.Layout()
	if not strip then return end
	local pos = I.S.tabPos
	local n = #buttons
	local width = (map.GetWidth and map:GetWidth()) or 800
	local norseBottom = (pos ~= "side" and pos ~= "top") and ns.Style and ns.Style.Look() == "norse"
	if strip.bar then
		if norseBottom then
			strip.bar:ClearAllPoints()
			strip.bar:SetPoint("TOPLEFT", map, "BOTTOMLEFT", 2, 1)
			strip.bar:SetPoint("TOPRIGHT", map, "BOTTOMRIGHT", -2, 1)
			strip.bar:SetHeight(T.TAB_H + 10)
			strip.bar:Show()
		else
			strip.bar:Hide()
		end
	end
	for i, b in ipairs(buttons) do
		b:ClearAllPoints()
		b.label:ClearAllPoints()
		b.icon:ClearAllPoints()
		if b.tag then b.tag:ClearAllPoints() end
		if pos == "side" then
			b:SetSize(T.SIDE, T.SIDE)
			if ns.Style then ns.Style.Tab(b, "side", T.SIDE, T.SIDE) end
			b:SetPoint("TOPLEFT", map, "TOPRIGHT", 0, -70 - (i - 1) * (T.SIDE + T.GAP))
			b.icon:SetSize(T.SIDE - 10, T.SIDE - 10)
			b.icon:SetPoint("CENTER")
			b.icon:Show()
			b.label:Hide()
			if b.tag then b.tag:SetPoint("BOTTOM", b, "BOTTOM", 0, 1) end
		else
			local pad = norseBottom and 10 or T.EDGE
			local h = norseBottom and (T.TAB_H + 2) or T.TAB_H
			local w = norseBottom
				and math.max(76, math.floor((width - 2 * pad - (n - 1) * T.GAP) / n))
				or math.max(80, math.min(T.TAB_W, math.floor((width - 2 * T.EDGE - (n - 1) * T.GAP) / n)))
			b:SetSize(w, h)
			if ns.Style then ns.Style.Tab(b, pos == "top" and "top" or "bottom", w, h) end
			local x = pad + (i - 1) * (w + T.GAP)
			if pos == "top" then
				b:SetPoint("TOPLEFT", host, "TOPLEFT", x, -3)
			elseif norseBottom then
				b:SetPoint("TOPLEFT", map, "BOTTOMLEFT", x, -4)
			else
				b:SetPoint("TOPLEFT", map, "BOTTOMLEFT", x, 1)
			end
			b.icon:Hide()
			b.label:Show()
			b.label:SetPoint("CENTER", 0, b.tag and 4 or 0)
			if b.tag then b.tag:SetPoint("BOTTOM", b, "BOTTOM", 0, 2) end
		end
		Paint(b)
	end
	-- the views' tops follow the top row
	for _, v in pairs(views) do
		v:ClearAllPoints()
		v:SetPoint("TOPLEFT", 0, pos == "top" and -(T.TAB_H + 6) or 0)
		v:SetPoint("BOTTOMRIGHT")
	end
end

local function BuildStrip()
	strip = CreateFrame("Frame", nil, map)
	strip:SetFrameStrata("HIGH")
	strip:SetFrameLevel(T.LEVEL + 40)
	strip:SetAllPoints(map)
	local bar = CreateFrame("Frame", nil, strip, "BackdropTemplate")
	bar:SetFrameLevel(T.LEVEL + 35)
	if bar.SetBackdrop then
		bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		bar:SetBackdropColor(0.06, 0.05, 0.04, 0.96)
		bar:SetBackdropBorderColor(0.45, 0.33, 0.16, 1)
	end
	bar:Hide()
	strip.bar = bar
	for _, entry in ipairs(T.LIST) do buttons[#buttons + 1] = MakeButton(entry) end
end

--------------------------------------------------------------------------------
-- Switching
--------------------------------------------------------------------------------

-- The map's minimize / maximize button (BorderFrame.MaximizeMinimizeFrame, left of the close button)
-- belongs only on Map & Quest Log. 1.2.133: the state is worked out fresh every time, never from a
-- remembered "was it shown before" value (1.2.132 kept mmHiddenByUs / mmWasShown, and once the button
-- had been hidden on another tab it stayed hidden on Map & Quest Log too).
--   Map & Quest Log: shown, unless the game itself turns it off (the MaximizeWorldMapDisabled game rule,
--     or the gamepad UI, which hides it in WorldMapMixin:InitializeGamepad). One of the two inner buttons
--     (MaximizeButton / MinimizeButton) is made visible to match the map's real state, with
--     SetMaximizedLook / SetMinimizedLook only: those just show and hide the inner buttons, while
--     Maximize() / Minimize() would change the map itself, so they are never called here.
--   The other tabs: hidden.
-- Blizzard can show it again itself (leaving the gamepad map), so its OnShow and Show are hooked and the
-- state is applied again. It isn't a protected frame; if it ever is and we're in combat, the change waits
-- for PLAYER_REGEN_ENABLED.
local mmHooked, mmWaitRegen = false, false
local regen = CreateFrame("Frame")
local function MaxMinFrame()
	local b = map and map.BorderFrame
	local mm = b and b.MaximizeMinimizeFrame
	return type(mm) == "table" and mm or nil
end
local function CombatLocked(f)
	return InCombatLockdown() and f.IsProtected and f:IsProtected()
end
-- does the game itself keep the button off?
local function GameHidesMaxMin()
	if C_GameRules and C_GameRules.IsGameRuleActive and Enum and Enum.GameRule and Enum.GameRule.MaximizeWorldMapDisabled then
		local ok, v = pcall(C_GameRules.IsGameRuleActive, Enum.GameRule.MaximizeWorldMapDisabled)
		if ok and v then return true end
	end
	if InputUtil and InputUtil.IsGamepadUIEnabled then
		local ok, v = pcall(InputUtil.IsGamepadUIEnabled)
		if ok and v then return true end
	end
	return false
end
local function WantMaxMin()
	if not attached then return nil end
	if current ~= "map" and not Maximized() then return false end
	return not GameHidesMaxMin()
end
-- one inner button visible, matching the map's state (windowed: the maximize arrow; full screen: minimize)
local function SyncInnerButtons(mm)
	local maxB, minB = mm.MaximizeButton, mm.MinimizeButton
	if type(maxB) ~= "table" or type(minB) ~= "table" then return end
	local full = Maximized()
	local shownMax = maxB:IsShown() and true or false
	local shownMin = minB:IsShown() and true or false
	if shownMax == (not full) and shownMin == full then return end
	if full then
		if mm.SetMinimizedLook then pcall(mm.SetMinimizedLook, mm) end
	else
		if mm.SetMaximizedLook then pcall(mm.SetMaximizedLook, mm) end
	end
end
local applying = false
function T.UpdateMinimizeButton()
	if not attached or applying then return end
	local mm = MaxMinFrame()
	if not mm then return end
	if not mmHooked and mm.HookScript then
		mmHooked = true
		mm:HookScript("OnShow", function() T.UpdateMinimizeButton() end)
		if hooksecurefunc and mm.Show then
			hooksecurefunc(mm, "Show", function() T.UpdateMinimizeButton() end)
		end
	end
	local want = WantMaxMin()
	if want == nil then return end
	if CombatLocked(mm) then
		mmWaitRegen = true
		regen:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	applying = true
	if want then
		if not mm:IsShown() then mm:Show() end
		SyncInnerButtons(mm)
	elseif mm:IsShown() then
		mm:Hide()
	end
	applying = false
end
function T.MinimizeButtonHiddenByTab() return attached and current ~= "map" and not Maximized() or false end
regen:SetScript("OnEvent", function(self)
	self:UnregisterEvent("PLAYER_REGEN_ENABLED")
	if mmWaitRegen then mmWaitRegen = false T.UpdateMinimizeButton() end
end)

function T.Select(key, page)
	if not attached then return false end
	if Maximized() then key = "map" end
	current = key
	if key == "map" then
		host:Hide()
	else
		for k, other in pairs(views) do if k ~= key then other:Hide() end end   -- (1.2.125) the other tabs hidden before the new one is built
		local v = View(key)
		for k, other in pairs(views) do if k ~= key then other:Hide() end end
		host:Show()
		if v and not v.buildError then v:Show() end   -- (1.2.125) a view that failed to build stays hidden
		if key == "invest" and v and v.page and v.page.ShowPage then v.page:ShowPage(page) end
		if (key == "settings" or key == "gear") and v and v.page and v.page.Refresh then v.page:Refresh() end
	end
	local wm = ns:GetModule("worldmap")
	if wm and wm.TabAway then pcall(wm.TabAway, key ~= "map") end   -- (Valhalla's own map menu: away on the other tabs)
	for _, b in ipairs(buttons) do Paint(b) end
	T.UpdateMinimizeButton()
	if ns.GoldTrackerView and ns.GoldTrackerView.initialized then ns.GoldTrackerView.UpdateLauncher() end   -- (1.2.140)
	return true
end

-- the window's title: Valhalla (after the game's own SetupTitle / SynchronizeDisplayState: text only)
function T.Title()
	if not attached then return end
	local b = map and map.BorderFrame
	if b and b.SetTitle then pcall(b.SetTitle, b, T.TITLE) end
end

-- shown with the map (not full screen), hidden with it
function T.Refresh()
	if not attached then return end
	if Maximized() then
		strip:Hide()
		if current ~= "map" then T.Select("map") end
		host:Hide()
		return
	end
	strip:Show()
	T.Layout()
	if current ~= "map" then T.Select(current) end
end

-- /valhalla tab, /valhalla invest: the map opened first if it's closed (never in combat: the menu's rule)
function T.Open(key, page)
	if not attached then
		ns:Print(L["The tabs need Valhalla's map (it's off, or waiting for the Gamepad UI to be off)."])
		return false
	end
	if map:IsShown() then return T.Select(key, page) end
	if InCombatLockdown() then ns:Print(L["The map can't be opened in combat."]) return false end
	if ToggleWorldMap then ToggleWorldMap() end
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function() if map:IsShown() then T.Select(key, page) end end)
	end
	return true
end

-- the map opening, whatever opened it: Map & Quest Log, the other tabs' host hidden
function T.OnMapShow()
	if not attached then return end
	shownAt = GetTime()
	T.Title()
	T.Refresh()
	T.Select("map")
end

-- closing the window (the game's own way); in combat Valhalla doesn't, it goes back to Map & Quest Log
function T.Close()
	if InCombatLockdown() or not HideUIPanel then
		T.Select("map")
		return false
	end
	pcall(HideUIPanel, map)
	if map:IsShown() then T.Select("map") return false end
	return true
end

-- after the game's ToggleQuestLog (L) / ToggleWorldMap (M), and OpenQuestLog/OpenWorldMap (key: nil)
function T.AfterKey(key)
	if not attached or not map:IsShown() then return end
	local now = GetTime()
	if shownAt == now then                     -- it just opened: Map & Quest Log (OnShow saw to it)
		if current ~= "map" then T.Select("map") end
		return
	end
	if not key then if current ~= "map" then T.Select("map") end return end
	if sizedAt == now then return end           -- (leaving full screen: the game's own step)
	if key == "L" or current ~= "map" then T.Close() end
end

local function Attach()
	if attached or not mod.enabled then return end
	local wm = ns:GetModule("worldmap")
	if wm and not wm.enabled then return end
	map = _G.WorldMapFrame
	if not map then return end
	if not host then BuildHost() BuildStrip() end
	attached = true
	if not hooked then
		hooked = true
		map:HookScript("OnShow", function() T.OnMapShow() end)
		if map.HookScript then map:HookScript("OnSizeChanged", function() if attached then T.Layout() T.UpdateMinimizeButton() end end) end
		for _, method in ipairs({ "Maximize", "Minimize" }) do
			if map[method] then hooksecurefunc(map, method, function() sizedAt = GetTime() if attached then T.Refresh() end end) end
		end
		if _G.ToggleQuestLog then hooksecurefunc("ToggleQuestLog", function() T.AfterKey("L") end) end
		if _G.ToggleWorldMap then hooksecurefunc("ToggleWorldMap", function() T.AfterKey("M") end) end
		if _G.OpenQuestLog then hooksecurefunc("OpenQuestLog", function() T.AfterKey() end) end
		if _G.OpenWorldMap then hooksecurefunc("OpenWorldMap", function() T.AfterKey() end) end
		if map.SynchronizeDisplayState then hooksecurefunc(map, "SynchronizeDisplayState", function() T.Title() end) end
	end
	current = "map"
	T.Title()
	T.Refresh()
	if host then host:Hide() end
	T.UpdateMinimizeButton()
end
T.Attach = Attach

function T.Enable()
	if _G.WorldMapFrame then
		if C_Timer and C_Timer.After then C_Timer.After(0, Attach) else Attach() end
	elseif EventUtil and EventUtil.ContinueOnAddOnLoaded then
		EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", function() C_Timer.After(0, Attach) end)
	end
end

function T.Disable()
	if not attached then return end
	current = "map"
	host:Hide()
	strip:Hide()
	local wm = ns:GetModule("worldmap")
	if wm and wm.TabAway then pcall(wm.TabAway, false) end
	-- the game's own title back
	local b = map and map.BorderFrame
	if b and b.SetTitle then pcall(b.SetTitle, b, Maximized() and (_G.WORLD_MAP or "World Map") or (_G.MAP_AND_QUEST_LOG or "Map & Quest Log")) end
	T.UpdateMinimizeButton()   -- (current is "map": the minimize button back as it was)
	attached = false
end

function T.Attached() return attached end

-- another look (Settings > Look): the tabs' labels coloured again (their art: Style.Reskin)
if ns.Style then ns.Style.OnLook(function() if attached then T.Layout() else for _, b in ipairs(buttons) do Paint(b) end end end) end

-- the map's menu: Investments (Map/Panel.lua)
function ns.InvestAction(Icon)
	return { L["Investments"], id = "invest", icon = Icon and Icon("INV_Misc_Coin_01") or { texture = "Interface\\Icons\\INV_Misc_Coin_01" },
		tip = L["Your shopping lists and the Auction House market: the Investments tab."],
		run = function()
			if not mod.enabled then ns:Print(L["Investments is off. /valhalla invest on"]) return end
			T.Open("invest", "market")   -- (1.2.16)
		end, lit = function() return attached and current == "invest" end }
end
