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
P.BUTTON = 18               -- the minimize / expand button
P.BUTTON_GAP = 2            -- px between the button and the pet bar
P.FILL_ATLAS = "UI-HUD-ExperienceBar-Fill-Experience"
P.BG_ATLAS = "UI-HUD-ExperienceBar-Background"
P.GREEN = { 0.30, 0.80, 0.30 }   -- only if the pet menu green atlas is missing
P.GREEN_ATLAS = "common-stat-bar-green"   -- the pet menu bar's fill (ColoredProgressBar ColorType.Green)
P.TICK_MAX_W = 8                -- a copied piece this narrow and upright is a segment tick
P.WHITE = "Interface\\Buttons\\WHITE8x8"
P.PET_ICON = "Interface\\Icons\\Ability_Hunter_Pet_Assist"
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

--------------------------------------------------------------------------------
-- 1.2.109: the border and bar style of the player's experience bar.
-- Forever's own layout files for that bar aren't in the UI source, so the look is copied from the live bar: the
-- textures the game draws on MainStatusTrackingBarContainer and on the bar inside it (border pieces, caps, dividers,
-- background), with their files or atlases, texture coordinates, colours and places. Nothing on the game's bar changes.
-- Pieces at the left end keep their place from the left; pieces at the right end keep their place from the right;
-- pieces that run along the whole bar are cut at our right end (texture coordinates cut the same way), so the border
-- keeps its scale. The fill is the player's bar's own fill texture, coloured the pet menu's green.
--------------------------------------------------------------------------------
P.STYLE = { cloned = 0, fill = nil, font = nil, how = "not read yet" }

local function Regions(f)
	if not f or not f.GetRegions then return {} end
	local ok, list = pcall(function() return { f:GetRegions() } end)
	return ok and list or {}
end
local function Children(f)
	if not f or not f.GetChildren then return {} end
	local ok, list = pcall(function() return { f:GetChildren() } end)
	return ok and list or {}
end
local function IsType(o, t)
	if not o.IsObjectType then return false end
	local ok, v = pcall(o.IsObjectType, o, t)
	return ok and v and true or false
end

function P.HostTextures()
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	local out = {}
	if not host then return out end
	local hl, hb = Num(Call(host.GetLeft, host)), Num(Call(host.GetBottom, host))
	local hs = Num(Call(host.GetEffectiveScale, host)) or 1
	if not hl or not hb then return out end
	local seen = {}
	local function walk(f, depth)
		if not f or depth > 4 or seen[f] then return end
		seen[f] = true
		for _, r in ipairs(Regions(f)) do
			if IsType(r, "Texture") then
				local shown = r.IsShown and Call(r.IsShown, r)
				local l, rt = Num(Call(r.GetLeft, r)), Num(Call(r.GetRight, r))
				local b, t = Num(Call(r.GetBottom, r)), Num(Call(r.GetTop, r))
				if shown and l and rt and b and t then
					local es = Num(Call(r.GetEffectiveScale, r)) or hs
					local k = es / hs
					out[#out + 1] = { tex = r, l = (l * k) - hl, r = (rt * k) - hl, b = (b * k) - hb, t = (t * k) - hb }
				end
			elseif IsType(r, "FontString") and not P.STYLE.font then
				if r.GetFont then local ok, path, size, flags = pcall(r.GetFont, r) if ok and path then P.STYLE.font = { path, size, flags } end end
			end
		end
		for _, c in ipairs(Children(f)) do walk(c, depth + 1) end
	end
	walk(host, 0)
	return out
end

local function CopyLook(dst, src)
	local atlas = src.GetAtlas and Call(src.GetAtlas, src)
	if atlas and dst.SetAtlas then
		dst:SetAtlas(atlas)
	else
		local file = src.GetTexture and Call(src.GetTexture, src)
		if file then dst:SetTexture(file) end
	end
	if src.GetTexCoord and dst.SetTexCoord then
		local ok, a, b, c, d, e, f, g, h = pcall(src.GetTexCoord, src)
		if ok and a then
			if h then pcall(dst.SetTexCoord, dst, a, b, c, d, e, f, g, h) else pcall(dst.SetTexCoord, dst, a, b, c, d) end
		end
	end
	if src.GetVertexColor and dst.SetVertexColor then
		local ok, r, g, b, a = pcall(src.GetVertexColor, src)
		if ok and r then dst:SetVertexColor(r, g, b, a or 1) end
	end
	if src.GetAlpha and dst.SetAlpha then local a = Num(Call(src.GetAlpha, src)) if a then dst:SetAlpha(a) end end
	if src.GetBlendMode and dst.SetBlendMode then local m = Call(src.GetBlendMode, src) if m then pcall(dst.SetBlendMode, dst, m) end end
end

-- cut a texture's horizontal texture coordinates to the left share of its width (axis-aligned coordinates only)
local function CropRight(dst, src, share)
	if not (src.GetTexCoord and dst.SetTexCoord) then return end
	local ok, ulx, uly, llx, lly, urx, ury, lrx, lry = pcall(src.GetTexCoord, src)
	if not ok or not ulx or not urx then return end
	if math.abs(ulx - llx) > 0.001 or math.abs(urx - lrx) > 0.001 then return end
	share = math.max(0, math.min(1, share))
	pcall(dst.SetTexCoord, dst, ulx, uly, llx, lly, ulx + (urx - ulx) * share, ury, llx + (lrx - llx) * share, lry)
end

local function PlayerFill()
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	if not host then return nil end
	local bars = {}
	if host.GetShownBar then local b = Call(host.GetShownBar, host) if b then bars[#bars + 1] = b end end
	for _, c in ipairs(Children(host)) do bars[#bars + 1] = c end
	for _, b in ipairs(bars) do
		local sb = rawget(b, "StatusBar")
		if sb and sb.GetStatusBarTexture then
			local t = Call(sb.GetStatusBarTexture, sb)
			if t then return t end
		end
	end
	return nil
end


-- 1.2.110: a tick / segment divider: a narrow upright piece inside the bar (the player's bar has one per segment)
local function IsTick(e, hh)
	local w, h = e.r - e.l, e.t - e.b
	return w > 0 and w <= P.TICK_MAX_W and h >= w * 1.5
end

-- a texture with no file and no atlas draws as a plain white rectangle: never copy one
local function HasArt(src)
	local atlas = src.GetAtlas and Call(src.GetAtlas, src)
	if atlas then return true end
	local file = src.GetTexture and Call(src.GetTexture, src)
	return file ~= nil and file ~= "" and file ~= 0
end

-- 1.2.110: three dividers at 1/4, 2/4 and 3/4 of the pet bar, so it has four equal sections. They use the look of
-- the player's bar's own tick marks when one was found.
function P.PlaceDividers(tickLook)
	bar.dividers = bar.dividers or {}
	local W, H = bar:GetWidth(), bar:GetHeight()
	for i = 1, 3 do
		local d = bar.dividers[i]
		if not d then
			d = bar:CreateTexture(nil, "OVERLAY", nil, 3)
			bar.dividers[i] = d
		end
		d:ClearAllPoints()
		local w = 2
		if tickLook then
			CopyLook(d, tickLook.tex)
			w = math.max(1, tickLook.r - tickLook.l)
			d:SetSize(w, math.min(H, tickLook.t - tickLook.b))
		else
			d:SetColorTexture(0, 0, 0, 0.7)
			d:SetSize(w, math.max(1, H - 4))
		end
		d:SetPoint("CENTER", bar, "LEFT", W * i / 4, 0)
		d:Show()
	end
	P.STYLE.dividers = 3
end

function P.ApplyStyle()
	if not bar then return 0 end
	bar.pieces = bar.pieces or {}
	for _, p in ipairs(bar.pieces) do p:Hide() end
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	local hw = host and Num(Call(host.GetWidth, host))
	local hh = host and Num(Call(host.GetHeight, host))
	local W = bar:GetWidth()
	local list = P.HostTextures()
	local fillTex = PlayerFill()
	local n = 0
	local tickLook = nil
	if hw and hw > 0 then
		for _, e in ipairs(list) do
			local src = e.tex
			if src ~= fillTex and IsTick(e, hh) then
				if not tickLook then tickLook = e end
			elseif src ~= fillTex and HasArt(src) then
				local w = e.r - e.l
				if w > 0 then
					n = n + 1
					local p = bar.pieces[n]
					if not p then
						local layer, sub = "OVERLAY", 1
						if src.GetDrawLayer then local ok, l, sl = pcall(src.GetDrawLayer, src) if ok and l then layer, sub = l, sl or 0 end end
						p = bar:CreateTexture(nil, layer, nil, sub)
						bar.pieces[n] = p
					end
					p:ClearAllPoints()
					CopyLook(p, src)
					local top = e.t - (hh or bar:GetHeight())
					local h = e.t - e.b
					local spans = w > hw * 0.5
					local rightEnd = e.r >= hw - 2
					if spans then
						local newR = rightEnd and (W + (e.r - hw)) or math.min(e.r, W)
						local newL = e.l
						if newR > newL and newL < W then
							p:SetPoint("TOPLEFT", bar, "TOPLEFT", newL, top)
							p:SetSize(newR - newL, h)
							if newR - newL < w - 0.01 then CropRight(p, src, (newR - newL) / w) end
							p:Show()
						end
					elseif rightEnd and e.l > hw * 0.5 then
						p:SetPoint("TOPRIGHT", bar, "TOPRIGHT", e.r - hw, top)
						p:SetSize(w, h)
						p:Show()
					else
						p:SetPoint("TOPLEFT", bar, "TOPLEFT", e.l, top)
						p:SetSize(w, h)
						if e.l + w > W then
							local keep = W - e.l
							if keep > 0 then p:SetWidth(keep) CropRight(p, src, keep / w) p:Show() end
						else
							p:Show()
						end
					end
				end
			end
		end
	end
	P.STYLE.cloned = n
	-- 1.2.110: the fill is the pet menu's own green bar art (common-stat-bar-green), not a tint of the player's fill
	if HasAtlas(P.GREEN_ATLAS) then
		-- same call Blizzard's widgets use to put an atlas on a status bar
		fill:SetStatusBarTexture(P.GREEN_ATLAS)
		P.STYLE.fill = P.GREEN_ATLAS
	else
		fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		P.STYLE.fill = "UI-StatusBar tinted"
	end
	local t = fill:GetStatusBarTexture()
	if t then
		t:SetAlpha(1)
		if t.SetDesaturated then pcall(t.SetDesaturated, t, false) end
		if P.STYLE.fill == P.GREEN_ATLAS then t:SetVertexColor(1, 1, 1) else t:SetVertexColor(P.GREEN[1], P.GREEN[2], P.GREEN[3]) end
	end
	P.PlaceDividers(tickLook)
	if P.STYLE.font and text.SetFont then pcall(text.SetFont, text, P.STYLE.font[1], P.STYLE.font[2], P.STYLE.font[3]) end
	if n == 0 then bar.bg:Show() P.STYLE.how = "fallback" else bar.bg:Hide() P.STYLE.how = "copied from the player's bar" end
	return n
end

local function Build()
	if bar then return end
	bar = CreateFrame("Frame", "ValhallaPetXPBar", UIParent)
	bar:SetFrameStrata("MEDIUM")
	bar:EnableMouse(true)
	if bar.SetClipsChildren then bar:SetClipsChildren(true) end   -- 1.2.110: nothing draws past the pet bar
	bar.bg = bar:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAllPoints(bar)
	if HasAtlas(P.BG_ATLAS) then bar.bg:SetAtlas(P.BG_ATLAS) else bar.bg:SetColorTexture(0, 0, 0, 0.6) end
	fill = CreateFrame("StatusBar", nil, bar)
	fill:SetAllPoints(bar)
	if HasAtlas(P.FILL_ATLAS) then fill:SetStatusBarTexture(P.FILL_ATLAS) else fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
	text = bar:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	text:SetPoint("CENTER", bar, "CENTER", 0, 1)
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

	-- 1.2.109: the toggle button, styled like the Threat & DPS Meter's pets and minions button (Meter/View.lua,
	-- Valhalla look): pet icon inside a 1 px edge and dark backdrop; expanded = colour icon, gold edge and glow;
	-- minimized = grey icon, bronze edge, no glow.
	button = CreateFrame("Button", "ValhallaPetXPToggle", UIParent)
	button:SetFrameStrata("MEDIUM")
	button:SetSize(P.BUTTON, P.BUTTON)
	button.bg = button:CreateTexture(nil, "BACKGROUND")
	button.bg:SetColorTexture(P.EDGE.bg[1], P.EDGE.bg[2], P.EDGE.bg[3], P.EDGE.bg[4])
	button.bg:SetPoint("TOPLEFT", 1, -1) button.bg:SetPoint("BOTTOMRIGHT", -1, 1)
	button.edge = {}
	for k = 1, 4 do button.edge[k] = button:CreateTexture(nil, "BORDER") button.edge[k]:SetColorTexture(P.EDGE.off[1], P.EDGE.off[2], P.EDGE.off[3], 1) end
	button.edge[1]:SetPoint("TOPLEFT") button.edge[1]:SetPoint("TOPRIGHT") button.edge[1]:SetHeight(1)
	button.edge[2]:SetPoint("BOTTOMLEFT") button.edge[2]:SetPoint("BOTTOMRIGHT") button.edge[2]:SetHeight(1)
	button.edge[3]:SetPoint("TOPLEFT") button.edge[3]:SetPoint("BOTTOMLEFT") button.edge[3]:SetWidth(1)
	button.edge[4]:SetPoint("TOPRIGHT") button.edge[4]:SetPoint("BOTTOMRIGHT") button.edge[4]:SetWidth(1)
	button.icon = button:CreateTexture(nil, "ARTWORK")
	button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
	button.icon:SetTexture(P.PET_ICON)
	button.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local g = P.BUTTON * (1 - 2 * 0.14)
	button.icon:SetSize(g, g)
	button.glow = button:CreateTexture(nil, "OVERLAY")
	button.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
	button.glow:SetBlendMode("ADD")
	button.glow:SetPoint("CENTER", button, "CENTER", 0, 0)
	button.glow:SetSize(P.BUTTON * 1.7, P.BUTTON * 1.7)
	button:SetScript("OnClick", function() P.SetMinimized(not P.IsMinimized()) end)
	button:SetScript("OnEnter", function(self)
		self.icon:SetVertexColor(1, 1, 0.8)
		P.TipEnter(self)
	end)
	button:SetScript("OnLeave", function(self) P.ApplyButton() P.TipLeave(self) end)
	bar:Hide() button:Hide()
	P.ApplyButton()
end

-- the meter's Valhalla look edge colours (Meter/View.lua V.PETS_EDGE.VH)
P.EDGE = { off = { 0.69, 0.5, 0.25 }, on = { 1, 0.8, 0.35 }, bg = { 0.08, 0.07, 0.06, 0.92 } }

function P.ApplyButton()
	if not button then return end
	local on = not P.IsMinimized()
	if button.icon.SetDesaturated then button.icon:SetDesaturated(not on) end
	button:SetAlpha(1)
	if on then button.icon:SetVertexColor(1, 1, 1) else button.icon:SetVertexColor(0.85, 0.85, 0.85) end
	local E = P.EDGE
	local c = on and E.on or E.off
	for k = 1, 4 do button.edge[k]:SetVertexColor(c[1], c[2], c[3], 1) end
	button.bg:SetVertexColor(E.bg[1], E.bg[2], E.bg[3], E.bg[4])
	button.glow:SetVertexColor(E.on[1], E.on[2], E.on[3], 1)
	button.glow:SetShown(on)
end

-- tooltips wait 2 seconds, as on the meter's header buttons (Meter/View.lua V.HeaderTipEnter)
P.TIP_DELAY = 2.0
local tipToken = 0
function P.TipEnter(btn)
	tipToken = tipToken + 1
	local token = tipToken
	btn.tipToken = token
	local function fire()
		if btn.tipToken ~= token then return end
		if btn.IsMouseOver and not btn:IsMouseOver() then btn.tipToken = nil return end
		if not GameTooltip then return end
		GameTooltip:SetOwner(btn, "ANCHOR_TOP")
		GameTooltip:AddLine(L["Pet experience bar"], 1, 0.82, 0)
		if P.IsMinimized() then
			GameTooltip:AddLine(L["Minimized: the pet experience bar is hidden."], 1, 1, 1, true)
			GameTooltip:AddLine(L["Click to expand it."], 0.8, 0.8, 0.8, true)
		else
			GameTooltip:AddLine(L["Expanded: the pet experience bar is shown."], 1, 1, 1, true)
			GameTooltip:AddLine(L["Click to minimize it."], 0.8, 0.8, 0.8, true)
		end
		GameTooltip:Show()
	end
	if C_Timer and C_Timer.After then C_Timer.After(P.TIP_DELAY, fire) else fire() end
end
function P.TipLeave(btn)
	btn.tipToken = nil
	if GameTooltip then GameTooltip:Hide() end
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
	P.ApplyStyle()
	P.ApplyButton()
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
