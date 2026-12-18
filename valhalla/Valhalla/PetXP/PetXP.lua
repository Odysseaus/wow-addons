-- Valhalla 1.2.108: the pet experience bar.
--
-- An option "Pet experience bar" (off at first, saved per character) shows a hunter pet's experience in a bar locked
-- directly under the game's own experience bar (MainStatusTrackingBarContainer), so it follows that bar when Edit Mode
-- moves it. It is never moved on its own.
--   width   257, the width of the experience bar in the Character window's pet menu (PetPaperDollFrameExpBar,
--           Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml), times that bar's scale over this bar's scale, so it
--           shows the same length on screen. It is not stretched to the player's bar.
--   left    the pet bar's left edge lines up with the player's experience bar's left edge (choice B); the
--           minimize / expand button sits just left of the pet bar, outside the player's bar.
--   look    the player's experience bar's shape and height (the fill UI-HUD-ExperienceBar-Fill-Experience over
--           UI-HUD-ExperienceBar-Background, in the height of the player's bar), with the fill in the green of the
--           pet menu's bar (common-stat-bar-green).
--   shown   only while the option is on, a pet is out, it is a hunter pet (the second result of HasPetUI) and it
--           still needs experience (GetPetExperience's second result above 0, as the pet menu decides).
--   button  left of the bar: minimizes it (the bar hides, the button stays, as an expand icon) or expands it again.
--           Remembered per character.
-- GetPetExperience is used by the game's own pet menu but isn't in the Forever API list: it is called only when it
-- exists. This file never touches the quest log selection.
--------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L

local mod = ns:NewModule("petxp", { defaults = {} })

local P = {}
mod.P = P

P.MENU_WIDTH = 257          -- PetPaperDollFrameExpBar: <Size x="257" y="29"/>
P.FALLBACK_HEIGHT = 12      -- the player's bar height when it can't be read (PetExpStatusBarTemplate is 12 high)
P.GAP_BELOW = 1             -- px between the player's bar and the pet bar
P.BUTTON = 14               -- the minimize / expand button
P.BUTTON_GAP = 2            -- px between the button and the pet bar
P.FILL_ATLAS = "UI-HUD-ExperienceBar-Fill-Experience"
P.BG_ATLAS = "UI-HUD-ExperienceBar-Background"
P.GREEN_ATLAS = "common-stat-bar-green"
P.GREEN = { 0.25, 0.75, 0.25 }   -- only when the green atlas is missing
P.ICON_MIN = "ui-questtrackerbutton-secondary-collapse"
P.ICON_EXP = "ui-questtrackerbutton-secondary-expand"

local function Finite(n) return ns.Safe and ns.Safe.Finite and ns.Safe.Finite(n) or (type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge) end
local function Num(v)
	if ns.Safe and ns.Safe.Value then v = ns.Safe.Value(v) end
	return type(v) == "number" and Finite(v) and v or nil
end
local function Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b = pcall(fn, ...)
	if not ok then return nil end
	return a, b
end

local function Char()
	mod.char = mod.char or {}
	return mod.char
end

function P.IsOn() return Char().enabled == true end
function P.IsMinimized() return Char().minimized == true end

-- the pet's experience: current, needed; nil when the game can't say
function P.ReadXP()
	local f = rawget(_G, "GetPetExperience")
	if type(f) ~= "function" then return nil end
	local cur, need = Call(f)
	cur, need = Num(cur), Num(need)
	if not cur or not need then return nil end
	return cur, need
end

-- why the bar (and its button) shows or hides: "shown", or the reason it's hidden
function P.State()
	if not P.IsOn() then return "off" end
	if not rawget(_G, "MainStatusTrackingBarContainer") then return "no player bar" end
	if not UnitExists or not UnitExists("pet") then return "no pet" end
	local hasUI, hunter = Call(rawget(_G, "HasPetUI"))
	if not hasUI or not hunter then return "not a hunter pet" end
	local cur, need = P.ReadXP()
	if not cur then return "experience unknown" end
	if need <= 0 then return "no experience needed" end
	return "shown", cur, need
end

-- the width: the pet menu bar's, as it shows on screen
function P.Width(bar)
	local w = P.MENU_WIDTH
	local menu = rawget(_G, "PetPaperDollFrameExpBar")
	if menu and menu.GetWidth then
		local mw = Num(Call(menu.GetWidth, menu))
		if mw and mw > 0 then w = mw end
	end
	local ms = menu and menu.GetEffectiveScale and Num(Call(menu.GetEffectiveScale, menu)) or nil
	if not ms and UIParent and UIParent.GetEffectiveScale then ms = Num(Call(UIParent.GetEffectiveScale, UIParent)) end
	local bs = bar and bar.GetEffectiveScale and Num(Call(bar.GetEffectiveScale, bar)) or nil
	if ms and bs and bs > 0 then w = w * ms / bs end
	return w
end

function P.Height()
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	local h = host and host.GetHeight and Num(Call(host.GetHeight, host))
	if h and h >= 6 and h <= 30 then return h end
	return P.FALLBACK_HEIGHT
end

local bar, button, fill, text

local function HasAtlas(name)
	if C_Texture and C_Texture.GetAtlasInfo then local ok, info = pcall(C_Texture.GetAtlasInfo, name) return ok and info ~= nil end
	return false
end

local function Build()
	if bar then return end
	bar = CreateFrame("Frame", "ValhallaPetXPBar", UIParent)
	bar:SetFrameStrata("MEDIUM")
	bar:EnableMouse(true)
	bar.bg = bar:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAllPoints(bar)
	if HasAtlas(P.BG_ATLAS) then bar.bg:SetAtlas(P.BG_ATLAS) else bar.bg:SetColorTexture(0, 0, 0, 0.6) end
	fill = CreateFrame("StatusBar", nil, bar)
	fill:SetAllPoints(bar)
	if HasAtlas(P.FILL_ATLAS) then fill:SetStatusBarTexture(P.FILL_ATLAS) else fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
	local t = fill:GetStatusBarTexture()
	if HasAtlas(P.GREEN_ATLAS) then
		-- the pet menu's green, laid over the experience fill's shape
		bar.green = fill:CreateTexture(nil, "ARTWORK")
		bar.green:SetAtlas(P.GREEN_ATLAS)
		bar.green:SetAllPoints(t)
		if t then t:SetAlpha(0) end
	elseif t and t.SetVertexColor then
		t:SetVertexColor(P.GREEN[1], P.GREEN[2], P.GREEN[3])
	end
	text = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	text:SetPoint("CENTER", bar, "CENTER", 0, 0)
	bar.text = text
	bar:SetScript("OnEnter", function(self)
		self.hover = true
		text:Show()
		local cur, need = P.ReadXP()
		if not cur or not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		local name = UnitName and UnitName("pet")
		if name then GameTooltip:AddLine(name, 1, 0.82, 0) end
		local lvl = UnitLevel and Num(UnitLevel("pet"))
		if lvl then GameTooltip:AddLine(L["Level %d"]:format(lvl), 1, 1, 1) end
		local pct = need > 0 and math.floor(cur / need * 100) or 0
		GameTooltip:AddLine(L["Experience: %d / %d (%d%%)"]:format(cur, need, pct), 1, 1, 1)
		GameTooltip:Show()
	end)
	bar:SetScript("OnLeave", function(self) self.hover = nil P.Refresh() if GameTooltip then GameTooltip:Hide() end end)

	button = CreateFrame("Button", "ValhallaPetXPToggle", UIParent)
	button:SetFrameStrata("MEDIUM")
	button:SetSize(P.BUTTON, P.BUTTON)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetAllPoints(button)
	button:SetScript("OnClick", function() P.SetMinimized(not P.IsMinimized()) end)
	button:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Pet experience bar"], 1, 0.82, 0)
		GameTooltip:AddLine(P.IsMinimized() and L["Click to expand."] or L["Click to minimize."], 1, 1, 1)
		GameTooltip:Show()
	end)
	button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	bar:Hide() button:Hide()
end

function P.Frames() return bar, button end

local function Place()
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	if not host then return end
	local h = P.Height()
	bar:ClearAllPoints()
	bar:SetSize(P.Width(bar), h)
	bar:SetPoint("TOPLEFT", host, "BOTTOMLEFT", 0, -P.GAP_BELOW)
	button:ClearAllPoints()
	button:SetPoint("RIGHT", bar, "LEFT", -P.BUTTON_GAP, 0)
	local icon = P.IsMinimized() and P.ICON_EXP or P.ICON_MIN
	if HasAtlas(icon) then button.icon:SetAtlas(icon, true) else button.icon:SetTexture("Interface\\Buttons\\UI-MinusButton-Up") end
end

function P.Refresh()
	if not bar then
		if not P.IsOn() then return end
		Build()
	end
	local state, cur, need = P.State()
	P.last = state
	if state ~= "shown" then bar:Hide() button:Hide() return end
	Place()
	fill:SetMinMaxValues(0, need)
	fill:SetValue(math.max(0, math.min(cur, need)))
	local showText = true
	if GetCVarBool then local ok, v = pcall(GetCVarBool, "xpBarText") if ok then showText = v and true or false end end
	text:SetText(("%d / %d"):format(cur, need))
	text:SetShown(showText or bar.hover and true or false)
	button:Show()
	bar:SetShown(not P.IsMinimized())
end

function P.SetOn(v)
	Char().enabled = v and true or false
	P.Refresh()
	if ns.NotifyOptions then ns.NotifyOptions() end
end

function P.SetMinimized(v)
	Char().minimized = v and true or false
	P.Refresh()
end

function P.Slash(arg)
	arg = (arg or ""):lower():match("^%s*(.-)%s*$")
	if arg == "on" then P.SetOn(true)
	elseif arg == "off" then P.SetOn(false)
	elseif arg == "" then P.SetOn(not P.IsOn())
	else ns:Print("%s", L["Use /valhalla petxp on or off."]) return end
	ns:Print("%s", P.IsOn() and L["Pet experience bar: on."] or L["Pet experience bar: off."])
end

local EVENTS = { "PLAYER_ENTERING_WORLD", "UNIT_PET", "UNIT_PET_EXPERIENCE", "PLAYER_LEVEL_UP", "UI_SCALE_CHANGED",
	"DISPLAY_SIZE_CHANGED", "EDIT_MODE_LAYOUTS_UPDATED", "CVAR_UPDATE", "PET_UI_UPDATE" }

function mod:OnEnable()
	if P.started then return end
	P.started = true
	local ev = CreateFrame("Frame")
	for _, e in ipairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
	ev:SetScript("OnEvent", function() P.Refresh() end)
	P.ev = ev
	if hooksecurefunc and EditModeManagerFrame and EditModeManagerFrame.ExitEditMode then
		pcall(hooksecurefunc, EditModeManagerFrame, "ExitEditMode", function() P.Refresh() end)
	end
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	if host and host.HookScript then
		pcall(host.HookScript, host, "OnSizeChanged", function() P.Refresh() end)
	end
	P.Refresh()
end
