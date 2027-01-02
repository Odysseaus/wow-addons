
-- (1.2.149) Character window GearScore position, using the anchors from WoW Forever
-- Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml, PaperDollFrame.lua and CharacterFrame.xml.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

local F = {}
F.__index = F
local function New(w, h, parent)
	return setmetatable({ w = w, h = h, parent = parent, points = {}, shown = true, scripts = {} }, F)
end
function F:SetPoint(...) self.points[#self.points + 1] = { ... } end
function F:ClearAllPoints() self.points = {} end
function F:GetPoint(i) local p = self.points[i or 1] if p then return unpack(p) end end
function F:GetNumPoints() return #self.points end
function F:SetSize(w, h) self.w, self.h = w, h end
function F:GetWidth() return self.w end
function F:GetHeight() return self.h end
function F:GetFrameLevel() return 100 end
function F:SetFrameLevel() end
function F:Show() self.shown = true end
function F:Hide() self.shown = false end
function F:IsShown() return self.shown end
function F:EnableMouse(v) self.mouse = v end
function F:CreateTexture() return New(0, 0, self) end
function F:CreateFontString() local f = New(0, 0, self) f.text = "" return f end
function F:SetAllPoints() end
function F:SetColorTexture(...) self.color = { ... } end
function F:SetText(t) self.text = t end
function F:SetTextColor(...) self.tc = { ... } end
function F:SetFont(_, s) self.size = s return true end
function F:SetFontObject() end
function F:GetStringWidth() return #(self.text or "") * 13 * 0.68 end
function F:GetStringHeight() return 13 end
function F:HookScript() end
function F:SetScript(k, fn) self.scripts[k] = fn end
function F:RegisterEvent() end
function CreateFrame(_, _, parent) return New(0, 0, parent) end
C_Timer = { After = function() end }

local paneH, paneW = 484 - 20, 398
local left = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }
local right = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
local S = 37
CharacterFrame = New(631, 484)
CharacterFrameLeftPaneHost = New(paneW, paneH, CharacterFrame)
CharacterFrame.LeftPaneHost = CharacterFrameLeftPaneHost
CharacterModelScene = New(paneW, paneH - 36, CharacterFrame)
CharacterModelScene.fixed = { 0, 0, paneW, paneH - 36 }
PaperDollLevelInfo = New(220, 20, CharacterFrame)
PaperDollLevelInfo.fixed = { paneW / 2 - 110, paneH - 18 - 2 - 10, paneW / 2 + 110, paneH - 18 - 2 + 10 }

local slots = {}
local function slot(name, x, y, w, h)
	local f = New(w or S, h or S, CharacterFrame)
	f.fixed = { x, y, x + (w or S), y + (h or S) }
	_G["Character" .. name .. "Slot"] = f
	f.SocketDisplay = New(11, 11, f)
	f.SocketDisplay.shown = false
	slots[name] = f
	return f
end

-- top-left based percentages for each anchor
local frac = {
	TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 },
	LEFT = { 0, .5 }, CENTER = { .5, .5 }, RIGHT = { 1, .5 },
	BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 },
}
local function rect(f)
	if f.fixed then return { f.fixed[1], f.fixed[2], f.fixed[3], f.fixed[4] } end
	assert(#f.points == 1, "expected one anchor")
	local p = f.points[1]
	local r = rect(p[2])
	local a, b = frac[p[1]], frac[p[3]]
	local x = r[1] + (r[3] - r[1]) * b[1] + p[4] - f.w * a[1]
	local y = r[2] + (r[4] - r[2]) * b[2] + p[5] - f.h * a[2]
	return { x, y, x + f.w, y + f.h }
end
local function overlap(a, b)
	return a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4]
end
local function scaled(r, k) return { r[1] * k, r[2] * k, r[3] * k, r[4] * k } end

local level = 132
local function setupSlots(ammo, sockets, size)
	S = size
	for k in pairs(slots) do slots[k] = nil end
	for i, n in ipairs(left) do slot(n, 24, paneH - 60 - S - (i - 1) * (S + 6)) end
	for i, n in ipairs(right) do slot(n, paneW - 20 - S, paneH - 60 - S - (i - 1) * (S + 6)) end
	-- PaperDollItemSlotButton_OnLoad
	local x = paneW / 2 + (ammo and -60 or -40) - S / 2
	for i, n in ipairs({ "MainHand", "SecondaryHand", "Ranged" }) do
		slot(n, x + (i - 1) * (S + 6), 30)
	end
	local ranged = slots.Ranged.fixed
	if ammo then slot("Ammo", ranged[3] + 19, 30 + (S - 27) / 2, 27, 27) end
	for _, f in pairs(slots) do f.SocketDisplay.shown = sockets end
end

setupSlots(true, false, 37)
local ids = {}
function GetInventoryItemLink(unit, id)
	if unit ~= "player" then return nil end
	return ids[id]
end
C_Item = {
	GetDetailedItemLevelInfo = function() return level end,
	GetItemInfo = function(link) return "Item", link, 2, level, 1, "", "", 1, "INVTYPE_CHEST" end,
	GetItemQualityColor = function() return .12, 1, 0 end,
}
function UnitClass() return "Hunter", "HUNTER" end

local mod = { db = {} }
local ns = {}
function ns:GetModule() return mod end
assert(loadfile(root .. "Objectives/CharItemLevel.lua"))("Valhalla", ns)
local C = mod.CharItemLevel

local function load(idMap)
	for k in pairs(ids) do ids[k] = nil end
	for k, v in pairs(idMap) do ids[k] = v end
end
local all = {}
for _, s in ipairs(C.SLOTS) do all[s[1]] = "item:" .. s[1] end
-- labels refer to the slot buttons present when the module first creates them; reload the module for each layout
local function fresh()
	mod = { db = {} }
	assert(loadfile(root .. "Objectives/CharItemLevel.lua"))("Valhalla", ns)
	C = mod.CharItemLevel
end

for _, size in ipairs({ 37, 44 }) do
	for _, ammo in ipairs({ false, true }) do
		for _, sockets in ipairs({ false, true }) do
			for _, mode in ipairs({ "empty", "normal", "large" }) do
				setupSlots(ammo, sockets, size)
				fresh()
				level = mode == "empty" and 1 or (mode == "normal" and 25 or 200)
				load(mode == "empty" and {} or all)
				C.Refresh()
				local badge = C.charAvg
				local name = ("size %d, ammo %s, sockets %s, %s"):format(size, tostring(ammo), tostring(sockets), mode)
				ok(badge and badge:IsShown() and #badge.points == 1, "badge shown with one anchor: " .. name)
				local p = badge.points[1]
				local b = rect(badge)
				local obstacles = {}
				local controlLeft = paneW / 2 - 162 / 2
				for i = 1, 5 do
					obstacles[#obstacles + 1] = { "control " .. i, { controlLeft + (i - 1) * 32, paneH - 40 - 32, controlLeft + i * 32, paneH - 40 } }
				end
				obstacles[#obstacles + 1] = { "level line", rect(PaperDollLevelInfo) }
				for n, f in pairs(slots) do
					obstacles[#obstacles + 1] = { n .. " slot", rect(f) }
					if sockets then
						local r = rect(f)
						if n == "MainHand" or n == "SecondaryHand" or n == "Ranged" then
							obstacles[#obstacles + 1] = { n .. " sockets", { r[1], r[4] - 4, r[3], r[4] + 7 } }
						end
					end
				end
				for id, l in pairs(C.labels) do
					if l.frame:IsShown() then obstacles[#obstacles + 1] = { "item level " .. id, rect(l.frame) } end
				end

				local hits, inside, centered = {}, true, true
				for _, k in ipairs({ .64, .8, 1, 1.15, 1.5, 2 }) do
					local sb = scaled(b, k)
					for _, o in ipairs(obstacles) do
						if overlap(sb, scaled(o[2], k)) then hits[#hits + 1] = o[1] .. " at scale " .. k end
					end
					if not (sb[1] >= 0 and sb[2] >= 0 and sb[3] <= paneW * k and sb[4] <= (paneH - 36) * k) then inside = false end
					if math.abs((sb[1] + sb[3]) / 2 - paneW * k / 2) > .001 then centered = false end
				end
				ok(#hits == 0, "no overlap with model controls, slots or item levels at six scales: " .. name, table.concat(hits, ", "))
				ok(inside and centered and p[2] == CharacterModelScene, "centred inside the model area at every scale: " .. name)
				local weaponTop = C.labels[16] and rect(slots.MainHand)[4]
				local gap = b[2] - weaponTop
				ok(gap > 3 + 15 and gap < 50, "just above the weapon slots and their numbers: " .. name, gap)
				ok(badge.mouse == false and b[4] < paneH - 72, "model control buttons are uncovered and the badge ignores the mouse: " .. name)
			end
		end
	end
end

setupSlots(false, false, 37)
fresh()
level = 25
load(all)
C.Refresh()
local badge = C.charAvg
local before = rect(badge)
slots.MainHand.SocketDisplay.shown = true
C.Refresh()
local after = rect(badge)
ok(after[2] > before[2] and after[2] >= rect(C.labels[16].frame)[4] + 4, "moves up when a weapon shows sockets")
ok(badge.parent == PaperDollLevelInfo, "still hides with the player's level line in the pet view")
ok(badge.h == 22 and math.abs(badge.bg.color[4] - 190 / 255) < 1e-9, "keeps the same GearScore style")
C.SetEnabled(false)
ok(not badge:IsShown(), "the Character window setting still hides it")

print(("gearscore_position_test: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
