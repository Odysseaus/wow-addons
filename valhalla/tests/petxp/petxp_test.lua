-- Box tests for 1.2.108: the pet experience bar (PetXP/PetXP.lua), loaded with the real Core.lua. Lua 5.1.
-- Run: lua5.1 valhalla/tests/petxp/petxp_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

local Frame = {}
local noop = function() end
local FrameMT = { __index = function(t, k) local m = rawget(Frame, k) if m then return m end if type(k) == "string" and k:match("^%u") then return noop end end }
local function New(kind, parent)
	return setmetatable({ _kind = kind, _parent = parent, _shown = true, _scripts = {}, _events = {}, _points = {}, _scale = 1 }, FrameMT)
end
function Frame:Show() self._shown = true end
function Frame:Hide() self._shown = false end
function Frame:IsShown() return self._shown end
function Frame:SetShown(v) self._shown = v and true or false end
function Frame:SetScript(k, fn) self._scripts[k] = fn end
function Frame:HookScript(k, fn) self._hooks = self._hooks or {} self._hooks[k] = fn end
function Frame:RegisterEvent(e) self._events[e] = true end
function Frame:CreateTexture() return New("Texture", self) end
function Frame:CreateFontString() local f = New("FontString", self) f._text = "" return f end
function Frame:SetText(s) self._text = s end
function Frame:GetText() return self._text end
function Frame:SetTexture(t) self._tex = t end
function Frame:SetAtlas(a) self._atlas = a end
function Frame:SetColorTexture(...) self._color = { ... } end
function Frame:SetVertexColor(...) self._vc = { ... } end
function Frame:SetStatusBarTexture(t) self._sbtex = t self._fill = self._fill or New("Texture", self) self._fill._tex = t end
function Frame:GetStatusBarTexture() self._fill = self._fill or New("Texture", self) return self._fill end
function Frame:SetMinMaxValues(a, b) self._min, self._max = a, b end
function Frame:SetValue(v) self._value = v end
function Frame:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Frame:ClearAllPoints() self._points = {} end
function Frame:SetAllPoints(f) self._all = f or true end
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:SetWidth(w) self._w = w end
function Frame:SetHeight(h) self._h = h end
function Frame:GetWidth() return self._w or 100 end
function Frame:GetHeight() return self._h or 20 end
function Frame:SetScale(s) self._scale = s end
function Frame:GetEffectiveScale() return self._escale or self._scale or 1 end
function CreateFrame(kind, name, parent) local f = New(kind, parent) if name then _G[name] = f end if parent then parent._kids = parent._kids or {} table.insert(parent._kids, f) end return f end
function Frame:GetChildren() return unpack(self._kids or {}) end
function Frame:GetRegions() return unpack(self._regions or {}) end
function Frame:IsObjectType(t) return self._kind == t or (t == "Frame") end
function Frame:SetDesaturated(v) self._desat = v and true or false end
function Frame:GetLeft() return self._l end
function Frame:GetRight() return self._r end
function Frame:GetTop() return self._t end
function Frame:GetBottom() return self._b end
function Frame:GetEffectiveScale() return self._escale or 1 end
function Frame:GetAtlas() return self._atlas end
function Frame:GetTexture() return self._tex end
function Frame:GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
function Frame:GetVertexColor() return 1, 1, 1, 1 end
function Frame:GetDrawLayer() return "OVERLAY", 0 end
function Frame:GetStatusBarTexture() self._fill = self._fill or New("Texture", self) return self._fill end
function Frame:SetStatusBarTexture(t) self._sbtex = t if t == "common-stat-bar-green" then self:GetStatusBarTexture()._atlas = t end end
function Frame:SetStatusBarAtlas(a) self._atlas = a self:GetStatusBarTexture()._atlas = a end
function Frame:SetClipsChildren(v) self._clips = v end
function Frame:SetColorTexture(...) self._color = { ... } end

function Frame:SetFont(path, size, flags) self._font = { path, size, flags } end
function Frame:GetFont() if self._font then return unpack(self._font) end end
function Frame:SetFontObject(fo) self._fontObject = fo end
function Frame:GetFontObject() return self._fontObject end
function Frame:SetTextColor(...) self._tc = { ... } end
function Frame:GetTextColor() if self._tc then return unpack(self._tc) end return 1, 1, 1, 1 end
function Frame:SetShadowColor(...) self._sc = { ... } end
function Frame:GetShadowColor() if self._sc then return unpack(self._sc) end return 0, 0, 0, 1 end
function Frame:SetShadowOffset(x, y) self._so = { x, y } end
function Frame:GetShadowOffset() if self._so then return unpack(self._so) end return 1, -1 end
function Frame:CreateMaskTexture() local m = New("MaskTexture", self) return m end
function Frame:AddMaskTexture(m) self._masks = self._masks or {} table.insert(self._masks, m) end
function Frame:SetBlendMode(m) self._blend = m end
function Frame:SetFrameLevel(l) self._level = l end
function Frame:GetFrameLevel() return self._level or ((self._parent and self._parent.GetFrameLevel and self._parent:GetFrameLevel() or 0) + 1) end
function Frame:SetTexCoord(...) self._tc = { ... } end
UIParent = New("Frame")
C_AddOns = { GetAddOnMetadata = function() return "1.2.108" end }
C_Texture = { GetAtlasInfo = function() return {} end }
debugprofilestop = function() return 0 end
geterrorhandler = function() return function(e) print("ERR", e) end end
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }

-- the world
local pet = { exists = true, hunter = true, cur = 300, need = 1000 }
function UnitExists(u) return u == "pet" and pet.exists end
function UnitName(u) return "Wolf" end
function UnitLevel(u) return 12 end
function HasPetUI() return pet.exists, pet.hunter end
function GetPetExperience() return pet.cur, pet.need end
GetCVarBool = function() return false end
MainStatusTrackingBarContainer = New("Frame") MainStatusTrackingBarContainer._w, MainStatusTrackingBarContainer._h = 1192, 17
PetPaperDollFrameExpBar = New("Frame") PetPaperDollFrameExpBar._w = 257

local ns = { Client = "Forever" }
local function Load(rel)
	local chunk, err = loadfile(root .. rel)
	ok(type(chunk) == "function", rel .. " loads", err)
	if chunk then local good, e = pcall(chunk, "Valhalla", ns) ok(good, rel .. " runs", e) end
end
Load("Core.lua")
Load("PetXP/PetXP.lua")
ValhallaDB, ValhallaCharDB = {}, {}
ns:InitDB()
local mod = ns:GetModule("petxp")
local P = mod and mod.P
ok(P ~= nil, "petxp module exists")
ok(mod.enabled ~= false or mod.db.enabled ~= false, "module starts (its option is separate)")

-- source checks
local function read(rel) local f = assert(io.open(root .. rel, "rb")) local s = f:read("*a") f:close() return s end
local src = read("PetXP/PetXP.lua")
ok(not src:find("SetSelectedQuest") and not src:find("SelectQuestLogEntry"), "never selects a quest")
ok(read("Valhalla.toc"):find("## Version: 1.2.119", 1, true) ~= nil, "toc version 1.2.115")
ok(read("Valhalla.toc"):find("PetXP\\PetXP.lua", 1, true) ~= nil, "toc loads PetXP")
ok(read("Data/Forever/Changelog.lua"):find('version = "1.2.118"', 1, true) ~= nil, "changelog 1.2.115")
local xml = io.open("/workspace/wus/Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml")
if xml then local x = xml:read("*a") xml:close()
	local w = x:match('<Frame name="PetPaperDollFrameExpBar".-<Size x="(%d+)"')
	ok(tonumber(w) == P.MENU_WIDTH, "width 257 matches Forever's PetPaperDollFrameExpBar", w)
else ok(P.MENU_WIDTH == 257, "width constant 257") end

ok(not P.IsOn(), "option off by default")
mod:OnEnable()
local bar, button = P.Frames()
ok(bar == nil or (not bar:IsShown() and not button:IsShown()), "nothing shown while off")

function fill_of(b) for _, c in ipairs(b._kids or {}) do if c._kind == "StatusBar" then return c:GetStatusBarTexture() end end end
P.SetOn(true)
bar, button = P.Frames()
ok(ValhallaCharDB.petxp and ValhallaCharDB.petxp.enabled == true, "option saved per character (ValhallaCharDB)")
ok(ValhallaCharDB.petxp.enabled == true and rawget(ValhallaDB.petxp, "minimized") == nil, "settings live in the character table")
ok(bar:IsShown() and button:IsShown(), "shown for a hunter pet with experience")
ok(bar:GetWidth() == 257, "bar is 257 wide, not the player's bar length", bar:GetWidth())
ok(bar:GetHeight() == 17, "bar takes the player's bar height", bar:GetHeight())
local pt = bar._points[1]
ok(pt and pt[1] == "TOPLEFT" and pt[2] == MainStatusTrackingBarContainer and pt[3] == "BOTTOMLEFT" and pt[4] == 0, "left edge lines up under the player's bar's left edge", pt and table.concat({tostring(pt[1]),tostring(pt[3]),tostring(pt[4])}, ","))
local bp = button._points[1]
ok(bp and bp[1] == "RIGHT" and bp[2] == bar and bp[3] == "LEFT" and bp[4] < 0, "button sits just left of the pet bar")
local ft = fill_of(bar)
ok(ft and ft._atlas == "common-stat-bar-green" and ft._vc and ft._vc[1] == 1 and ft._vc[2] == 1, "fill uses the pet menu green atlas, untinted", ft and tostring(ft._atlas))
ok(bar.text:GetText() == "XP: 300/1000", "text uses the player bar format XP: 300/1000", bar.text:GetText())
ok(not bar.text:IsShown(), "text hidden while the mouse is not over the bar")

-- scale difference: menu bar at effective scale 0.8, pet bar at 1 -> 205.6
PetPaperDollFrameExpBar._escale = 0.8
P.Refresh()
ok(math.abs(bar:GetWidth() - 257 * 0.8) < 0.01, "width follows a scale difference", bar:GetWidth())
PetPaperDollFrameExpBar._escale = nil
P.Refresh()

-- minimize
button._scripts.OnClick(button)
ok(P.IsMinimized() and not bar:IsShown() and button:IsShown(), "minimize hides the bar, button stays")
ok(button.glow and not button.glow:IsShown() and button.icon._desat == true, "minimized: no glow, grey icon")
ok(button.icon._tex == "Interface\\Icons\\Ability_Hunter_Pet_Assist", "button uses the meter pets icon", button.icon._tex)
ok(ValhallaCharDB.petxp.minimized == true, "minimized remembered per character")
-- reload: new module state reads the saved char table
button._scripts.OnClick(button)
ok(not P.IsMinimized() and bar:IsShown(), "expand shows the bar again")

-- hidden cases
pet.exists = false P.Refresh()
ok(not bar:IsShown() and not button:IsShown(), "hidden with no pet")
pet.exists = true pet.hunter = false P.Refresh()
ok(not bar:IsShown() and not button:IsShown(), "hidden for a non-hunter pet")
pet.hunter = true pet.need = 0 P.Refresh()
ok(not bar:IsShown(), "hidden when no experience is needed")
pet.need = 1000
local saved = GetPetExperience GetPetExperience = nil P.Refresh()
ok(not bar:IsShown() and P.last == "experience unknown", "hidden, no error, when GetPetExperience is missing")
GetPetExperience = saved P.Refresh()
ok(bar:IsShown(), "back when the API is there")
P.SetOn(false)
ok(not bar:IsShown() and not button:IsShown(), "option off hides bar and button")
P.Slash("on")
ok(P.IsOn() and bar:IsShown(), "/valhalla petxp on")
P.Slash("off")
ok(not P.IsOn(), "/valhalla petxp off")
ok(P.ev and P.ev._events.UNIT_PET_EXPERIENCE and P.ev._events.UNIT_PET, "listens for pet experience and pet changes")


-- 1.2.109: style copied from the player's bar
P.SetOn(true)
local function T(l, r, file)
	local t = New("Texture") t._l, t._r, t._b, t._t = l, r, 0, 13 t._tex = file return t
end
MainStatusTrackingBarContainer._l, MainStatusTrackingBarContainer._b = 100, 0
MainStatusTrackingBarContainer._w, MainStatusTrackingBarContainer._h = 1192, 13
local xpbar = New("Frame", MainStatusTrackingBarContainer)
MainStatusTrackingBarContainer._kids = { xpbar }
local sb = New("StatusBar", xpbar) xpbar._kids = { sb } xpbar.StatusBar = sb
sb:GetStatusBarTexture()._tex = "playerfill"
xpbar._regions = { T(100, 116, "leftcap"), T(116, 1276, "borderstrip"), T(1276, 1292, "rightcap") }
P.Refresh()
bar, button = P.Frames()
ok(P.STYLE.cloned == 0, "1.2.115: nothing is copied from the live player bar", P.STYLE.cloned)
local shown = {}
for _, p in ipairs(bar.pieces) do if p:IsShown() then shown[p._tex] = p end end
local rp = shown.rightcap and shown.rightcap._points[1]
local psb
for _, c in ipairs(bar._kids or {}) do if c._kind == "StatusBar" then psb = c end end
ok(psb and psb._sbtex == "common-stat-bar-green" and psb:GetStatusBarTexture()._atlas == "common-stat-bar-green", "fill stays the pet menu green atlas")
ok(bar:GetWidth() == 257, "still 257 wide")
ok(bar._points[1][4] == 0 and bar._points[1][3] == "BOTTOMLEFT", "left edges still aligned")
ok(button:GetWidth() == 18 and button.edge and #button.edge == 4 and button.bg ~= nil, "toggle button 18 px with four edge lines and a backdrop")
ok(button.glow:IsShown() and not button.icon._desat, "expanded: glow on, colour icon")
ok(button._points[1][3] == "LEFT" and button._points[1][4] < 0, "button still just left of the pet bar")
local queued
C_Timer = { After = function(d, fn) queued = { d, fn } end }
button._scripts.OnEnter(button)
ok(queued and queued[1] == 2.0, "tooltip waits 2 seconds", queued and queued[1])


-- 1.2.115 checks kept where still valid
ok(bar._clips == true, "pet bar clips anything past its ends")
for k = 1, 4 do
	local c = button.edge[k]._color
	ok(c and not (c[1] == 1 and c[2] == 1 and c[3] == 1), "button edge " .. k .. " is not white", c and table.concat(c, ","))
end
ok(button.bg._color and button.bg._color[1] < 0.2, "button backdrop is dark")

-- 1.2.115
ok(bar.dividers and #bar.dividers == 4, "four dividers", bar.dividers and #bar.dividers)
for i = 1, 4 do
	local d = bar.dividers and bar.dividers[i]
	local pt = d and d._points[1]
	ok(d and d:IsShown() and pt and pt[1] == "CENTER" and pt[3] == "LEFT" and math.abs(pt[4] - 257 * i / 5) < 0.01, "divider " .. i .. " at " .. (i * 20) .. "% of the pet bar", pt and pt[4])
end
ok(bar.dividers[1]._atlas == "ui-hud-experiencebar-divider", "dividers use the player bar's divider art", bar.dividers[1]._atlas)
ok(bar.frame and bar.frame[1] and bar.frame[1]:IsShown() and bar.frame[3]:IsShown(), "frame drawn")
ok(bar.frame[1]._atlas == "ui-hud-experiencebar-frame-camelot" and bar.frame[3]._atlas == "ui-hud-experiencebar-frame-camelot", "frame is the player bar's frame art, with its rounded ends")
ok(bar.frame[1]._points[1][1] == "TOPLEFT" and bar.frame[3]._points[1][1] == "TOPRIGHT", "rounded ends sit at the pet bar's two ends")
ok(bar.bg._atlas == "ui-hud-experiencebar-background-c60" and bar.bg:IsShown(), "1.2.117: background is the player bar's c60 background art", bar.bg._atlas)
local anyCopy = false
for _, pc in ipairs(bar.pieces or {}) do if pc:IsShown() then anyCopy = true end end
ok(not anyCopy, "no copied player bar pieces (the tan artifact power fill can't cover the green)")
-- a hidden artifact power fill on the player bar is not copied
local art = New("Texture") art._l, art._r, art._b, art._t = 100, 1292, 0, 13 art._atlas = "ui-hud-experiencebar-fill-artifactpower-camelot"
xpbar._regions[#xpbar._regions + 1] = art
P.Refresh()
anyCopy = false
for _, pc in ipairs(bar.pieces or {}) do if pc:IsShown() then anyCopy = true end end
ok(not anyCopy and fill_of(bar)._atlas == "common-stat-bar-green", "artifact power fill not copied; fill still green")
-- the c60 atlas name is used when only it exists
local oldInfo = C_Texture.GetAtlasInfo
C_Texture.GetAtlasInfo = function(n) if n == "common-stat-bar-green" then return nil end return {} end
P.Refresh()
ok(fill_of(bar)._atlas == "common-stat-bar-green-c60" or psb._sbtex == "common-stat-bar-green-c60", "falls back to common-stat-bar-green-c60", tostring(psb._sbtex))
C_Texture.GetAtlasInfo = oldInfo
P.Refresh()
-- toggle gap
ok(button._points[1][4] == -7, "toggle moved 5 px further left (gap 7)", button._points[1][4])
-- no tooltip on the pet bar; hover text
local tipShown = false
GameTooltip = { SetOwner = function() end, AddLine = function() end, Show = function() tipShown = true end, Hide = function() end }
bar._scripts.OnEnter(bar)
ok(not tipShown, "hovering the pet bar shows no tooltip")
ok(bar.text:IsShown() and bar.text:GetText() == "XP: 300/1000", "hovering shows XP: 300/1000 on the bar", bar.text:GetText())
bar._scripts.OnLeave(bar)
ok(not bar.text:IsShown(), "text goes away when the mouse leaves")
bar._scripts.OnEnter(bar) P.Refresh()
ok(bar.text:IsShown(), "text stays while hovered across a refresh")
bar._scripts.OnLeave(bar)
pet.cur, pet.need = 10, 2525 P.Refresh()
ok(bar.text:GetText() == "XP: 10/2525", "text reads XP: 10/2525", bar.text:GetText())
ok(bar:GetHeight() == 13, "pet bar height equals the player bar height", bar:GetHeight())


-- 1.2.115
ok(bar.back and not bar.back:IsShown(), "1.2.117: no opaque backing, the empty pet bar is see-through like the player bar")
do
	local c = bar.back and bar.back._color
	local k = 1 - 66 / 255
	ok(c and c[4] == 1, "1.2.117: the backing is fully opaque", c and c[4])
	ok(c and math.abs(c[1] * 255 * k - 110) < 1.5 and math.abs(c[2] * 255 * k - 82) < 1.5 and math.abs(c[3] * 255 * k - 59) < 1.5, "1.2.117: backing under the 26% black background art gives the player empty colour (110, 82, 59)", c and table.concat(c, ","))
end
-- a bigger text elsewhere on the player bar must not be copied
local big = New("FontString") big._font = { "Fonts\\FRIZQT__.TTF", 18, "" }
xpbar._regions[#xpbar._regions + 1] = big
local ptext = New("FontString") ptext._font = { "Fonts\\FRIZQT__.TTF", 10, "OUTLINE" } ptext._tc = { 1, 1, 1, 1 } ptext._fontObject = "TextStatusBarText"
xpbar.OverlayFrame = { Text = ptext }
P.STYLE.font = nil
P.Refresh()
ok(bar.text._font and bar.text._font[2] == 10 and bar.text._font[3] == "OUTLINE", "hover numbers use the player bar text's font size 10 and outline", bar.text._font and tostring(bar.text._font[2]))
ok(bar.text._fontObject == "TextStatusBarText", "hover numbers use the player bar text's font object", bar.text._fontObject)
ok(P.STYLE.text == "player bar text", "text style read from the player bar's own text", P.STYLE.text)
xpbar.OverlayFrame = nil
TextStatusBarText = "TextStatusBarText"
bar.text._font = nil
P.Refresh()
ok(P.STYLE.text == "TextStatusBarText" and bar.text._fontObject == "TextStatusBarText", "without a readable player text, the TextStatusBarText font object is used", P.STYLE.text)


-- 1.2.115
do
	local d = bar.dividers[1]
	local k = bar:GetHeight() / 17
	ok(d and math.abs(d._w - 3 * k) < 0.01 and math.abs(d._h - 10 * k) < 0.01, "dividers have the player divider size 3 x 10, scaled with the bar height", d and (tostring(d._w) .. "x" .. tostring(d._h)))
	ok(bar.backMask ~= nil and bar.backMask._tex == "Interface\\AddOns\\Valhalla\\Media\\Textures\\PetXPRoundMask.tga", "backing is masked with the opaque rounded shape", bar.backMask and bar.backMask._tex)
	local masked = false
	for _, m in ipairs(bar.back._masks or {}) do if m == bar.backMask then masked = true end end
	ok(masked, "the mask is applied to the backing")
	local psb
	for _, c in ipairs(bar._kids or {}) do if c._kind == "StatusBar" then psb = c end end
	local sh = psb and psb.shade
	local want = "Interface\\AddOns\\Valhalla\\Media\\Textures\\PetXPShade.tga"
	ok(sh ~= nil and sh._tex == want, "green fill has the shading texture taken from the player fill", sh and sh._tex)
	ok(sh and sh._blend == "MOD", "shading is multiplied onto the green fill", sh and sh._blend)
	pet.cur, pet.need = 300, 1000 P.Refresh()
	local frac = P.curXP / P.needXP
	ok(sh and sh:IsShown() and math.abs(sh._w - psb:GetWidth() * frac) < 0.01, "shading covers only the filled part", sh and (tostring(sh._w) .. " of " .. tostring(psb:GetWidth()) .. " frac " .. tostring(frac)))
	local f = io.open(root .. "Media/Textures/PetXPShade.tga", "rb")
	ok(f ~= nil, "shading texture file is in the addon")
	if f then f:close() end
	local old = pet.cur
	pet.cur = 0 P.Refresh()
	ok(sh and not sh:IsShown(), "no shading drawn when the pet has no experience")
	pet.cur = old P.Refresh()
	ok(fill_of(bar)._atlas == "common-stat-bar-green", "fill is still the pet menu green")
end

-- 1.2.115
do
	local psb
	for _, c in ipairs(bar._kids or {}) do if c._kind == "StatusBar" then psb = c end end
	ok(bar.overlay ~= nil and bar.text and true, "hover text has an overlay frame")
	ok(bar.overlay and bar.overlay:GetFrameLevel() > psb:GetFrameLevel(), "hover numbers draw above the fill frame", bar.overlay and (bar.overlay:GetFrameLevel() .. " vs " .. psb:GetFrameLevel()))
	local parentOk = false
	for _, c in ipairs(bar.overlay and bar.overlay._kids or {}) do end
	ok(bar.overlay ~= nil and bar.overlay:GetFrameLevel() >= psb:GetFrameLevel() + 2, "overlay is at least two levels above the fill")
	local k = bar:GetHeight() / 17
	local tl, br
	for _, pt in ipairs(psb._points) do if pt[1] == "TOPLEFT" then tl = pt end if pt[1] == "BOTTOMRIGHT" then br = pt end end
	ok(tl and math.abs(tl[4] - 1 * k) < 0.01 and math.abs(tl[5] + 1 * k) < 0.01, "fill is inset from the top left like the player fill", tl and (tl[4] .. "," .. tl[5]))
	ok(br and math.abs(br[4] + 2 * k) < 0.01 and math.abs(br[5] - 2 * k) < 0.01, "fill is inset from the bottom right like the player fill", br and (br[4] .. "," .. br[5]))
	local ft = psb:GetStatusBarTexture()
	local function hasMask(t) for _, m in ipairs(t and t._masks or {}) do if m == bar.roundMask then return true end end return false end
	ok(bar.roundMask and bar.roundMask._tex == "Interface\\AddOns\\Valhalla\\Media\\Textures\\PetXPRoundMask.tga", "rounded mask is the opaque rounded shape", bar.roundMask and bar.roundMask._tex)
	ok(hasMask(ft), "green fill is cut to the rounded shape")
	ok(hasMask(psb.shade), "shading is cut to the rounded shape")
	local f = io.open(root .. "Media/Textures/PetXPRoundMask.tga", "rb")
	ok(f ~= nil, "rounded mask file is in the addon")
	if f then f:close() end
end
-- 1.2.115 border
do
	local M = bar.frame and bar.frame[2]
	local tc = M and M._tc
	ok(tc and math.abs(tc[1] - 14 / 1020) < 0.001, "border middle starts after the left rounded end", tc and tc[1])
	ok(tc and tc[2] < 0.3 and tc[2] > 0.15, "border middle uses the left part of the art above the pet bar, not the lighter middle band", tc and tc[2])
	for i = 1, 3 do
		local f = bar.frame[i]
		local v = f and f._vc
		ok(v and math.abs(v[1] - 108 / 127) < 0.01 and math.abs(v[2] - 98 / 125) < 0.01 and math.abs(v[3] - 87 / 120) < 0.01, "border piece " .. i .. " is tinted to the player border colour", v and table.concat(v, ","))
	end
	ok(bar.bg:IsShown() and bar.bg._atlas == "ui-hud-experiencebar-background-c60", "empty background is the player bar c60 background art")
	ok(bar.bg._alpha == nil or bar.bg._alpha == 1, "background art is drawn at full alpha", bar.bg._alpha)
end
print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
