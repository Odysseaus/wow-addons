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
P.BUTTON_GAP = 7            -- px between the button and the pet bar (1.2.111: was 2; moved 5 px left so it no longer touches the bar)
P.FILL_ATLAS = "UI-HUD-ExperienceBar-Fill-Experience"
P.BG_ATLAS = "UI-HUD-ExperienceBar-Background"
P.GREEN = { 0.30, 0.80, 0.30 }   -- only if the pet menu green atlas is missing
-- 1.2.111: the pet menu bar's fill (ColoredProgressBar ColorType.Green). In Forever's atlas data the art is stored as
-- "common-stat-bar-green-c60"; the plain name is tried first, as Blizzard's own code uses it.
P.GREEN_ATLAS = "common-stat-bar-green"
P.GREEN_ATLAS_C60 = "common-stat-bar-green-c60"
-- the player's experience bar art in Forever (Camelot atlases): dark background, the frame with rounded ends, dividers
P.BG_CAMELOT = "ui-hud-experiencebar-background-camelot"
-- 1.2.117: the player bar background (UI-HUD-ExperienceBar-Background) is the c60 art in Forever: black at alpha
-- 153/255, so the world shows through at 40%. The Camelot art is only 66/255 and looked pale on bright scenes.
P.BG_C60 = "ui-hud-experiencebar-background-c60"
P.FRAME_CAMELOT = "ui-hud-experiencebar-frame-camelot"
P.DIVIDER_ATLAS = "ui-hud-experiencebar-divider"
P.FRAME_W, P.FRAME_CAP = 1020, 14      -- frame atlas width, and the length of each rounded end piece
-- 1.2.116: backing under the 26% black background art, so the empty pet bar shows the player's empty colour
-- measured in his latest screenshot, about (110, 82, 59): 148 * 0.741 = 110, 111 * 0.741 = 82, 80 * 0.741 = 59
P.BACK = { 148 / 255, 111 / 255, 80 / 255 }
-- 1.2.113: the player's divider frame (StatusBarDividerTemplate, 3 x 10 in a 17 tall bar) and the player bar height
P.DIVIDER_W, P.DIVIDER_H, P.PLAYER_H = 3, 10, 17
-- 1.2.113: shading taken from the player bar's purple fill (ui-hud-experiencebar-fill-experience-camelot), made grey
-- and scaled so its lightest row at the top is white: white at the top, dark at the bottom
P.SHADE = "Interface\\AddOns\\Valhalla\\Media\\Textures\\PetXPShade.tga"
P.ROUND_MASK = "Interface\\AddOns\\Valhalla\\Media\\Textures\\PetXPRoundMask.tga"   -- 1.2.114: opaque copy of the rounded background shape
-- 1.2.114: the player bar fill sits inside its frame: STATUS_BAR_SIZE_ADJUSTMENT 3 smaller, placed at BOTTOMLEFT (1, 2)
P.FILL_INSET = { left = 1, right = 2, bottom = 2, top = 1 }
-- 1.2.115: the player bar's border is the same frame art, but drawn darker and browner than the art itself.
-- Tint measured from his screenshot: player border about (108, 98, 87), the same art on the pet bar about (127, 125, 120)
P.FRAME_TINT = { 108 / 127, 98 / 125, 87 / 120 }
P.PLAYER_W = 1192             -- STATUS_BAR_CONTAINER_WIDTH
P.SECTIONS = 5                        -- 1.2.111: five equal sections, each 20% of the experience needed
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

-- 1.2.111: four dividers at 20%, 40%, 60% and 80% of the pet bar, so it has five equal sections of 20% of the
-- experience needed. They use the player's own divider art.
function P.PlaceDividers()
	bar.dividers = bar.dividers or {}
	local W, H = bar:GetWidth(), bar:GetHeight()
	for i = 1, P.SECTIONS - 1 do
		local d = bar.dividers[i]
		if not d then
			d = fill:CreateTexture(nil, "OVERLAY", nil, 3)
			bar.dividers[i] = d
		end
		d:ClearAllPoints()
		if HasAtlas(P.DIVIDER_ATLAS) then
			d:SetAtlas(P.DIVIDER_ATLAS)
			-- 1.2.113: the same size as the player's dividers, scaled with the bar height (3 x 10 on a 17 tall bar)
			local k = H / P.PLAYER_H
			d:SetSize(P.DIVIDER_W * k, P.DIVIDER_H * k)
		else
			d:SetColorTexture(0.45, 0.43, 0.40, 1)
			d:SetSize(2, math.max(1, H - 4))
		end
		d:SetPoint("CENTER", bar, "LEFT", W * i / P.SECTIONS, 0)
		d:Show()
	end
	for i = P.SECTIONS, #bar.dividers do bar.dividers[i]:Hide() end
	P.STYLE.dividers = P.SECTIONS - 1
end

-- 1.2.111: the pet bar is drawn with the player's experience bar's own art (the Camelot background and frame, whose
-- ends are rounded, and the player's divider art), at the pet bar's length, with the pet menu's green fill.
-- Copying pieces from the live player bar (1.2.109 / 1.2.110) also copied the fill of the hidden artifact power bar,
-- which drew over the pet bar in tan / gold, and cut the frame's rounded ends square.
local function Slice(t, l, r)
	-- texture coordinates within the atlas, left share l to right share r
	pcall(t.SetTexCoord, t, l, r, 0, 1)
end

function P.ApplyStyle()
	if not bar then return 0 end
	bar.pieces = bar.pieces or {}
	for _, p in ipairs(bar.pieces) do p:Hide() end
	local W, H = bar:GetWidth(), bar:GetHeight()

	-- background: the player's dark bar background. 1.2.112: the Camelot background art is only a 26% black shade
	-- (alpha 66/255), so on its own the world showed through and the empty pet bar looked brown / tan. A dark backing
	-- is drawn under it, coloured so the two together match the player's empty bar (about 90, 58, 52 in his
	-- screenshots).
	if bar.back then
		bar.back:SetColorTexture(P.BACK[1], P.BACK[2], P.BACK[3], 1)
		-- 1.2.113: the backing is a rectangle, so it showed past the rounded ends of the frame as a boxed edge. It is
		-- masked with the player's background art, which has the same rounded ends, so it stays inside the border.
		if not bar.backMask and bar.CreateMaskTexture and bar.back.AddMaskTexture then
			local ok, m = pcall(bar.CreateMaskTexture, bar)
			if ok and m then
				bar.backMask = m
				pcall(m.SetAllPoints, m, bar)
				pcall(bar.back.AddMaskTexture, bar.back, m)
			else
				bar.backMaskFailed = true
			end
		end
		if bar.backMask then
			-- 1.2.114: the background art is only 26% opaque, and a mask uses its alpha, so the backing became
			-- see-through and the empty pet bar looked lighter than the player bar. An opaque copy of the same rounded
			-- shape keeps the backing solid and still inside the rounded ends.
			pcall(bar.backMask.SetTexture, bar.backMask, P.ROUND_MASK)
		end
		if not bar.backMask then
			-- no mask support: keep the rectangular backing inside the rounded ends
			local cap = math.max(4, P.FRAME_CAP * (H / 13) * 0.6)
			bar.back:ClearAllPoints()
			bar.back:SetPoint("TOPLEFT", bar, "TOPLEFT", cap, 0)
			bar.back:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -cap, 0)
		end
		-- 1.2.117: no opaque backing. The player's empty part is see-through, and the solid backing (1.2.116) blocked
		-- the world. The c60 background art below is dark enough on its own and has rounded ends.
		bar.back:Hide()
	end
	-- 1.2.117: the same background art the player bar draws, see-through and dark like the player's empty part
	if HasAtlas(P.BG_C60) then bar.bg:SetAtlas(P.BG_C60)
	elseif HasAtlas(P.BG_ATLAS) then bar.bg:SetAtlas(P.BG_ATLAS)
	elseif HasAtlas(P.BG_CAMELOT) then bar.bg:SetAtlas(P.BG_CAMELOT) else bar.bg:SetColorTexture(0, 0, 0, 0.6) end
	bar.bg:SetAlpha(1)
	bar.bg:Show()

	-- fill: the pet menu's green bar art, untinted
	local green = nil
	if HasAtlas(P.GREEN_ATLAS) then green = P.GREEN_ATLAS
	elseif HasAtlas(P.GREEN_ATLAS_C60) then green = P.GREEN_ATLAS_C60 end
	if green then
		fill:SetStatusBarTexture(green)
		P.STYLE.fill = green
	else
		fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		P.STYLE.fill = "UI-StatusBar tinted"
	end
	local t = fill:GetStatusBarTexture()
	if t then
		t:SetAlpha(1)
		if t.SetDesaturated then pcall(t.SetDesaturated, t, false) end
		if green then
			-- make sure the atlas is on the fill texture itself
			if t.SetAtlas and t.GetAtlas and not Call(t.GetAtlas, t) then pcall(t.SetAtlas, t, green) end
			t:SetVertexColor(1, 1, 1)
		else
			t:SetVertexColor(P.GREEN[1], P.GREEN[2], P.GREEN[3])
		end
	end
	P.ApplyShade()
	-- 1.2.114: the fill and its shading sit inside the border like the player's fill, and are cut to the rounded ends
	P.InsetFill()
	if t then P.MaskRounded(t) end
	if fill.shade then P.MaskRounded(fill.shade) end

	-- frame: left rounded end, stretched middle, right rounded end
	bar.frame = bar.frame or {}
	if HasAtlas(P.FRAME_CAMELOT) then
		local capPx = P.FRAME_CAP * (H / 13)
		capPx = math.max(6, math.min(capPx, W / 4))
		local share = P.FRAME_CAP / P.FRAME_W
		local L, M, R = bar.frame[1], bar.frame[2], bar.frame[3]
		if not L then
			L = fill:CreateTexture(nil, "OVERLAY", nil, 2)
			M = fill:CreateTexture(nil, "OVERLAY", nil, 2)
			R = fill:CreateTexture(nil, "OVERLAY", nil, 2)
			bar.frame[1], bar.frame[2], bar.frame[3] = L, M, R
		end
		for _, f in ipairs({ L, M, R }) do
			f:SetAtlas(P.FRAME_CAMELOT) f:ClearAllPoints() f:Show()
			f:SetVertexColor(P.FRAME_TINT[1], P.FRAME_TINT[2], P.FRAME_TINT[3])
			f:SetAlpha(1)
		end
		L:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0) L:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0) L:SetWidth(capPx)
		Slice(L, 0, share)
		R:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0) R:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", 0, 0) R:SetWidth(capPx)
		Slice(R, 1 - share, 1)
		M:SetPoint("TOPLEFT", L, "TOPRIGHT", 0, 0) M:SetPoint("BOTTOMRIGHT", R, "BOTTOMLEFT", 0, 0)
		-- 1.2.115: the frame art has a lighter band in its middle. The player's bar is long, so the part above the
		-- pet bar is the darker left part of the art; stretching the whole art over the short pet bar put the light
		-- band on it. The middle uses the same stretch as the player's bar, cut where the pet bar ends.
		local host = rawget(_G, "MainStatusTrackingBarContainer")
		local pw = host and host.GetWidth and Num(host:GetWidth()) or nil
		if not pw or pw < W then pw = P.PLAYER_W end
		local midEnd = (W - capPx) / pw
		Slice(M, share, math.max(share, math.min(1 - share, midEnd)))
		P.STYLE.how = "player bar art"
	else
		for _, f in ipairs(bar.frame) do f:Hide() end
		P.STYLE.how = "fallback"
	end

	P.ApplyTextStyle()
	P.PlaceDividers(nil)
	P.STYLE.cloned = 0
	return 0
end

-- 1.2.113: the pet green fill gets the player bar's vertical shading, lighter at the top and darker at the bottom.
-- A grey copy of the player bar's purple fill is laid over the filled part only and multiplied onto it (MOD), so the
-- green stays the pet menu's green at the top and darkens toward the bottom the way the purple does.
function P.ApplyShade()
	if not fill then return end
	if not fill.shade then
		local ok, sh = pcall(fill.CreateTexture, fill, nil, "ARTWORK", nil, 1)
		if not ok or not sh then return end
		fill.shade = sh
		sh:SetTexture(P.SHADE)
		if sh.SetBlendMode then pcall(sh.SetBlendMode, sh, "MOD") end
		P.MaskRounded(sh)
	end
	P.PlaceShade()
end

function P.PlaceShade()
	local sh = fill and fill.shade
	if not sh then return end
	local cur, need = P.curXP, P.needXP
	local frac = (cur and need and need > 0) and math.max(0, math.min(1, cur / need)) or 0
	local w = (fill:GetWidth() or 0) * frac
	sh:ClearAllPoints()
	if w < 0.5 then sh:Hide() P.STYLE.shade = "none" return end
	sh:SetPoint("TOPLEFT", fill, "TOPLEFT", 0, 0)
	sh:SetPoint("BOTTOMLEFT", fill, "BOTTOMLEFT", 0, 0)
	sh:SetWidth(w)
	sh:Show()
	P.STYLE.shade = "player fill shading"
end

-- 1.2.114: keep a texture inside the rounded border with the opaque rounded mask
function P.MaskRounded(t)
	if not t or not bar or not bar.CreateMaskTexture or not t.AddMaskTexture then return false end
	if not bar.roundMask then
		local ok, m = pcall(bar.CreateMaskTexture, bar)
		if not ok or not m then return false end
		bar.roundMask = m
		pcall(m.SetTexture, m, P.ROUND_MASK)
		pcall(m.SetAllPoints, m, bar)
	end
	if t._vhMasked then return true end
	t._vhMasked = true
	return pcall(t.AddMaskTexture, t, bar.roundMask)
end

function P.InsetFill()
	if not fill or not bar then return end
	local k = (bar:GetHeight() or P.PLAYER_H) / P.PLAYER_H
	local i = P.FILL_INSET
	fill:ClearAllPoints()
	fill:SetPoint("TOPLEFT", bar, "TOPLEFT", i.left * k, -i.top * k)
	fill:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -i.right * k, i.bottom * k)
end

local function Build()
	if bar then return end
	bar = CreateFrame("Frame", "ValhallaPetXPBar", UIParent)
	bar:SetFrameStrata("MEDIUM")
	bar:EnableMouse(true)
	if bar.SetClipsChildren then bar:SetClipsChildren(true) end   -- 1.2.110: nothing draws past the pet bar
	bar.back = bar:CreateTexture(nil, "BACKGROUND", nil, -1)   -- 1.2.112: dark backing under the background art
	bar.back:SetAllPoints(bar)
	bar.back:SetColorTexture(P.BACK[1], P.BACK[2], P.BACK[3], 1)
	bar.bg = bar:CreateTexture(nil, "BACKGROUND")
	bar.bg:SetAllPoints(bar)
	if HasAtlas(P.BG_ATLAS) then bar.bg:SetAtlas(P.BG_ATLAS) else bar.bg:SetColorTexture(0, 0, 0, 0.6) end
	fill = CreateFrame("StatusBar", nil, bar)
	fill:SetAllPoints(bar)
	-- 1.2.114: the hover numbers go on their own frame above the fill, like the player's OverlayFrame. As a font
	-- string on the bar itself they were drawn under the fill, which is a child frame, and were hidden behind it.
	bar.overlay = CreateFrame("Frame", nil, bar)
	bar.overlay:SetAllPoints(bar)
	if bar.overlay.SetFrameLevel and fill.GetFrameLevel then
		bar.overlay:SetFrameLevel(fill:GetFrameLevel() + 2)
	end
	if HasAtlas(P.FILL_ATLAS) then fill:SetStatusBarTexture(P.FILL_ATLAS) else fill:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar") end
	text = bar.overlay:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
	text:SetPoint("CENTER", bar, "CENTER", 0, 1)
	bar.text = text
	-- 1.2.111: no tooltip. Hovering shows the numbers on the bar, "XP: 10/2525", like the player's bar; they go away
	-- when the mouse leaves.
	bar:SetScript("OnEnter", function(self)
		self.hover = true
		P.UpdateText()
	end)
	bar:SetScript("OnLeave", function(self) self.hover = nil P.UpdateText() end)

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

-- 1.2.112: the hover numbers use the player experience bar's own text style. The player bar keeps its text in
-- OverlayFrame.Text (StatusTrackingBarTemplate, inherits TextStatusBarText: Friz Quadrata 10 with outline).
-- 1.2.111 copied the font of the first text found anywhere on the player bar, which could be a bigger one, and the
-- numbers came out about 1.5 times as wide as the player's.
function P.PlayerText()
	local host = rawget(_G, "MainStatusTrackingBarContainer")
	if not host then return nil end
	local bars = {}
	if host.GetShownBar then local b = Call(host.GetShownBar, host) if b then bars[#bars + 1] = b end end
	for _, c in ipairs(Children(host)) do bars[#bars + 1] = c end
	for _, b in ipairs(bars) do
		local ov = rawget(b, "OverlayFrame")
		local t = ov and rawget(ov, "Text")
		if t and t.GetFont then return t end
	end
	return nil
end

function P.ApplyTextStyle()
	if not text then return end
	local src = P.PlayerText()
	local done = false
	if src then
		if src.GetFontObject and text.SetFontObject then
			local fo = Call(src.GetFontObject, src)
			if fo then done = pcall(text.SetFontObject, text, fo) end
		end
		if src.GetFont and text.SetFont then
			local ok, path, size, flags = pcall(src.GetFont, src)
			if ok and path and size then
				-- sizes are in each frame's own scale: convert to the pet bar's scale
				local ss = src.GetEffectiveScale and Num(Call(src.GetEffectiveScale, src))
				local ts = text.GetEffectiveScale and Num(Call(text.GetEffectiveScale, text))
				if ss and ts and ts > 0 then size = size * ss / ts end
				if pcall(text.SetFont, text, path, size, flags) then done = true end
			end
		end
		if src.GetTextColor and text.SetTextColor then
			local ok, r, g, b, a = pcall(src.GetTextColor, src)
			if ok and r then pcall(text.SetTextColor, text, r, g, b, a or 1) end
		end
		if src.GetShadowColor and text.SetShadowColor then
			local ok, r, g, b, a = pcall(src.GetShadowColor, src)
			if ok and r then pcall(text.SetShadowColor, text, r, g, b, a or 1) end
		end
		if src.GetShadowOffset and text.SetShadowOffset then
			local ok, x, y = pcall(src.GetShadowOffset, src)
			if ok and x then pcall(text.SetShadowOffset, text, x, y) end
		end
		P.STYLE.text = done and "player bar text" or P.STYLE.text
	end
	if not done then
		local fo = rawget(_G, "TextStatusBarText")
		if fo and text.SetFontObject then pcall(text.SetFontObject, text, fo) end
		P.STYLE.text = "TextStatusBarText"
	end
end

function P.UpdateText()
	if not bar or not text then return end
	local cur, need = P.curXP, P.needXP
	if cur and need then text:SetText(("XP: %d/%d"):format(cur, need)) end
	text:SetShown(bar.hover and true or false)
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
	P.curXP, P.needXP = cur, need
	P.PlaceShade()
	P.UpdateText()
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
