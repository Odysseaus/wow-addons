--------------------------------------------------------------------------------
-- (1.2.87) Item levels in the Character window.
-- On each gear slot of the Character window, the equipped item's item level, in the item's quality colour, on a small dark
-- backing:
--   left column (Head, Neck, Shoulder, Back, Chest, Wrist)      just right of the slot
--   right column (Hands, Waist, Legs, Feet, Finger0/1, Trinket0/1)  just left of the slot
--   MainHand, SecondaryHand, Ranged                           centred above the slot
-- Shirt, Tabard, Ammo and empty slots get no number. If a slot shows a gem socket display, the number moves past it.
-- The item level is C_Item.GetDetailedItemLevelInfo of the item link (GetInventoryItemLink); the link of an item the game
-- has not sent yet is read again on GET_ITEM_INFO_RECEIVED. Refreshed on PLAYER_EQUIPMENT_CHANGED and when the Character
-- window shows. Setting: ValhallaDB.objectives.charItemLevel (default true), the checkbox "Item levels in Character window"
-- on the Settings tab; C.SetEnabled turns the numbers on or off at once.
-- Slot buttons (PaperDollFrame.xml, Camelot): CharacterHeadSlot ... CharacterRangedSlot; the socket display is the
-- button's SocketDisplay (PaperDollItemSocketDisplayMixin).
-- Each label is a small frame whose parent is its slot button, anchored with SetPoint relative to that button only, so it
-- moves with the Character window when other windows shift it. No absolute or UIParent positions are used.
-- Game reads, all pcall'd and all in the WoW Forever API: GetInventoryItemLink, C_Item.GetDetailedItemLevelInfo,
-- C_Item.GetItemInfo (quality), C_Item.GetItemQualityColor.
--------------------------------------------------------------------------------
local _, ns = ...
local mod = ns:GetModule("objectives")

local C = {}
mod.CharItemLevel = C

C.SIZE = 13
-- slot id, button name, side: "left" (number right of the slot), "right" (number left of it), "bottom" (above it)
C.SLOTS = {
	{ 1, "CharacterHeadSlot", "left" }, { 2, "CharacterNeckSlot", "left" }, { 3, "CharacterShoulderSlot", "left" },
	{ 15, "CharacterBackSlot", "left" }, { 5, "CharacterChestSlot", "left" }, { 9, "CharacterWristSlot", "left" },
	{ 10, "CharacterHandsSlot", "right" }, { 6, "CharacterWaistSlot", "right" }, { 7, "CharacterLegsSlot", "right" },
	{ 8, "CharacterFeetSlot", "right" }, { 11, "CharacterFinger0Slot", "right" }, { 12, "CharacterFinger1Slot", "right" },
	{ 13, "CharacterTrinket0Slot", "right" }, { 14, "CharacterTrinket1Slot", "right" },
	{ 16, "CharacterMainHandSlot", "bottom" }, { 17, "CharacterSecondaryHandSlot", "bottom" }, { 18, "CharacterRangedSlot", "bottom" },
}
C.GAP = 3          -- between the slot frame and the number's backing
C.SOCKET_GAP = 3   -- between a shown socket display and the number's backing
C.SOCKET_OUT = 7   -- the socket display's outer edge is 7 px past the slot's edge (PaperDollFrame.xml: x=7 / y=7)
C.PAD_X, C.PAD_Y = 3, 1

local function Call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, a, b, c, d = pcall(fn, ...)
	if ok then return a, b, c, d end
end

function C.Enabled()
	return not (mod.db and mod.db.charItemLevel == false)
end

-- the item level and quality of the item in an equipment slot: level, quality; nil when the slot is empty;
-- nil, nil, true when the item is there but its info has not arrived yet
function C.SlotInfo(slot)
	local link = Call(rawget(_G, "GetInventoryItemLink"), "player", slot)
	if type(link) ~= "string" or link == "" then return nil end
	local I = rawget(_G, "C_Item")
	if not I then return nil, nil, true end
	local level = Call(I.GetDetailedItemLevelInfo, link)
	local _, _, quality = Call(I.GetItemInfo, link)
	if type(level) ~= "number" or level <= 0 then return nil, nil, true end
	return level, tonumber(quality)
end

local function QualityColor(q)
	local I = rawget(_G, "C_Item")
	if q and I then
		local r, g, b = Call(I.GetItemQualityColor, q)
		if r then return r, g, b end
	end
	return 1, 1, 1
end

--------------------------------------------------------------------------------
-- The labels
--------------------------------------------------------------------------------
local labels = {}   -- [slot] = { frame, text, button, side }
C.labels = labels
local hooked, waiting = false, false
local events

local function SocketsShown(button)
	local sd = button and button.SocketDisplay
	if not sd or type(sd.IsShown) ~= "function" then return false, nil end
	local ok, shown = pcall(sd.IsShown, sd)
	return ok and shown and true or false, sd
end

-- put the label beside (or above) its slot, past the socket display when that is shown
local function Place(l)
	local f, b, side = l.frame, l.button, l.side
	f:ClearAllPoints()
	local sockets, sd = SocketsShown(b)
	if side == "left" then
		f:SetPoint("LEFT", b, "RIGHT", C.GAP + (sockets and (C.SOCKET_OUT + C.SOCKET_GAP) or 0), 0)
	elseif side == "right" then
		f:SetPoint("RIGHT", b, "LEFT", -(C.GAP + (sockets and (C.SOCKET_OUT + C.SOCKET_GAP) or 0)), 0)
	else
		f:SetPoint("BOTTOM", b, "TOP", 0, C.GAP + (sockets and (C.SOCKET_OUT + C.SOCKET_GAP) or 0))
	end
end

local function MakeLabel(button, side)
	local f = CreateFrame("Frame", nil, button)
	f:SetFrameLevel((button:GetFrameLevel() or 1) + 6)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(f)
	bg:SetColorTexture(0, 0, 0, 0.55)
	f.bg = bg
	local fs = f:CreateFontString(nil, "OVERLAY")
	local font = rawget(_G, "STANDARD_TEXT_FONT") or "Fonts\\FRIZQT__.TTF"
	if not (fs.SetFont and fs:SetFont(font, C.SIZE, "OUTLINE")) then
		fs:SetFontObject(rawget(_G, "NumberFontNormal") or rawget(_G, "GameFontNormal"))
	end
	fs:SetPoint("CENTER", f, "CENTER", 0, 0)
	f.text = fs
	f:EnableMouse(false)
	f:Hide()
	local l = { frame = f, text = fs, button = button, side = side }
	Place(l)   -- anchored to its slot from the start, even while hidden
	return l
end

local function Fit(l)
	local w = l.text:GetStringWidth() or 0
	local h = l.text:GetStringHeight() or C.SIZE
	l.frame:SetSize(math.max(12, w + 2 * C.PAD_X), math.max(C.SIZE, h) + 2 * C.PAD_Y)
end

-- the Character window's slot buttons, if the window exists
function C.ButtonsReady()
	return rawget(_G, "CharacterHeadSlot") ~= nil and rawget(_G, "CharacterFrame") ~= nil
end

local function EnsureLabels()
	if not C.ButtonsReady() then return false end
	for _, s in ipairs(C.SLOTS) do
		local b = rawget(_G, s[2])
		if b and not labels[s[1]] then labels[s[1]] = MakeLabel(b, s[3]) end
	end
	if not hooked then
		local cf = rawget(_G, "CharacterFrame")
		if cf and cf.HookScript then
			cf:HookScript("OnShow", function() C.Refresh() end)
			hooked = true
		end
	end
	return true
end

-- one slot: show its number, or hide it
local function UpdateSlot(slot)
	local l = labels[slot]
	if not l then return false end
	if not C.Enabled() then l.frame:Hide() return false end
	local level, quality, pending = C.SlotInfo(slot)
	if not level then
		l.frame:Hide()
		return pending and true or false
	end
	l.text:SetText(tostring(math.floor(level + 0.5)))
	l.text:SetTextColor(QualityColor(quality))
	Fit(l)
	Place(l)
	l.frame:Show()
	return false
end

-- refresh every slot; the labels are made the first time the Character window exists
local RefreshGearScoreLater
function C.Refresh()
	if not EnsureLabels() then
		waiting = true
		RefreshGearScoreLater()
		return
	end
	waiting = false
	local pending = false
	for _, s in ipairs(C.SLOTS) do
		if UpdateSlot(s[1]) then pending = true end
	end
	C.pending = pending
	RefreshGearScoreLater()
end

function C.SetEnabled(on)
	if mod.db then mod.db.charItemLevel = on and true or false end
	C.Refresh()
end


--------------------------------------------------------------------------------
-- (1.2.144) Shared item level badges, beside the item, and (1.2.148) GearScore.
-- The badge is the Character window's own (font 13 OUTLINE, quality colour, black 55% backing, 3 px gap).
-- Smaller icons get the same badge scaled as a whole (SetScale), so the font, the outline and the backing
-- shrink together: k = icon size / 37 (the game's gear slot buttons are 37 px). Offsets are divided by k,
-- because a scaled frame's own offsets are scaled too.
-- Gear Tracker: ValhallaDB.objectives.gearItemLevel (default on). Inspect: .inspectItemLevel (default on).
-- The Character window and its average follow charItemLevel.
--
-- Counted slots: Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Waist,
-- Legs, Feet, both rings, both trinkets, Ranged, Main Hand and Off Hand. Shirt, Tabard and Ammo are never counted.
-- Every game value is passed through ns.Safe (secret values count as missing).
--------------------------------------------------------------------------------
local function Plain(v)
	if ns.Safe and ns.Safe.Value then return ns.Safe.Value(v) end
	return v
end
C.Plain = Plain

C.BASE = 37
C.AVG_SLOTS = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

local function Num(v)
	v = Plain(v)
	if type(v) == "number" and v == v and v > 0 and v < math.huge then return v end
	return nil
end

function C.ScaleFor(size)
	size = Num(size) or C.BASE
	return size / C.BASE
end

-- a badge frame: the same look as the Character window's labels
function C.MakeBadge(parent)
	local f = CreateFrame("Frame", nil, parent)
	if parent and parent.GetFrameLevel then f:SetFrameLevel((parent:GetFrameLevel() or 1) + 6) end
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints(f)
	bg:SetColorTexture(0, 0, 0, 0.55)
	f.bg = bg
	local fs = f:CreateFontString(nil, "OVERLAY")
	local font = rawget(_G, "STANDARD_TEXT_FONT") or "Fonts\\FRIZQT__.TTF"
	if not (fs.SetFont and fs:SetFont(font, C.SIZE, "OUTLINE")) then
		fs:SetFontObject(rawget(_G, "NumberFontNormal") or rawget(_G, "GameFontNormal"))
	end
	fs:SetPoint("CENTER", f, "CENTER", 0, 0)
	f.text = fs
	if f.EnableMouse then f:EnableMouse(false) end
	f:Hide()
	return f
end

function C.FitBadge(f)
	local w = Plain(f.text:GetStringWidth()) or 0
	local h = Plain(f.text:GetStringHeight()) or C.SIZE
	f:SetSize(math.max(12, w + 2 * C.PAD_X), math.max(C.SIZE, h) + 2 * C.PAD_Y)
end

-- level: number; quality: number or nil; size: the icon's size in px
function C.PaintBadge(f, level, quality, size)
	level = Num(level)
	if not level then f:Hide() return false end
	local k = C.ScaleFor(size)
	if f.SetScale then f:SetScale(k) end
	f.k = k
	f.text:SetText(tostring(math.floor(level + 0.5)))
	f.text:SetTextColor(QualityColor(tonumber(Plain(quality))))
	C.FitBadge(f)
	f:Show()
	return true
end

-- item level and quality of a link or item id; pending = true when the item is not cached yet
function C.ItemLevel(item)
	item = Plain(item)
	if item == nil or item == "" then return nil end
	local I = rawget(_G, "C_Item")
	local level, quality
	if I then
		level = Num(Call(I.GetDetailedItemLevelInfo, item))
		local _, _, q = Call(I.GetItemInfo, item)
		quality = tonumber(Plain(q))
	end
	if not level then
		local _, _, q, il = Call(rawget(_G, "GetItemInfo"), item)
		level = Num(il)
		quality = quality or tonumber(Plain(q))
	end
	if not level then return nil, quality, true end
	return level, quality, false
end

local function Request(item)
	local I = rawget(_G, "C_Item")
	if I and I.RequestLoadItemDataByID and item then pcall(I.RequestLoadItemDataByID, item) end
end
C.Request = Request

-- Gear Tracker items: the game's item level, else the bundled Wowhead Forever data
function C.GearItemLevel(id, link, fallbackLevel, fallbackQuality)
	local level, quality, pending = C.ItemLevel(link or id)
	if not level and id then level, quality = C.ItemLevel(id) end
	level = level or Num(fallbackLevel)
	quality = quality or tonumber(Plain(fallbackQuality))
	return level, quality, pending and not level
end

--------------------------------------------------------------------------------
-- (1.2.148) GearScore, from the TacoTip 0.5.1 GearScore module by kebabstorm (MIT), based on GearScoreLite by
-- Mirrikat45 and others. Copyright (C) kebabstorm. Shown in the Character window, Gear Tracker's Character Gear
-- and the Inspect window. The per-slot numbers are still the items' item levels.
--------------------------------------------------------------------------------
local GS_BRACKET = 200
local GS_MAX = GS_BRACKET * 6 - 1
local GS_Slots = {
	INVTYPE_RELIC = 0.3164,
	INVTYPE_TRINKET = 0.5625,
	INVTYPE_2HWEAPON = 2.000,
	INVTYPE_WEAPONMAINHAND = 1.0000,
	INVTYPE_WEAPONOFFHAND = 1.0000,
	INVTYPE_RANGED = 0.3164,
	INVTYPE_THROWN = 0.3164,
	INVTYPE_RANGEDRIGHT = 0.3164,
	INVTYPE_SHIELD = 1.0000,
	INVTYPE_WEAPON = 1.0000,
	INVTYPE_HOLDABLE = 1.0000,
	INVTYPE_HEAD = 1.0000,
	INVTYPE_NECK = 0.5625,
	INVTYPE_SHOULDER = 0.7500,
	INVTYPE_CHEST = 1.0000,
	INVTYPE_ROBE = 1.0000,
	INVTYPE_WAIST = 0.7500,
	INVTYPE_LEGS = 1.0000,
	INVTYPE_FEET = 0.75,
	INVTYPE_WRIST = 0.5625,
	INVTYPE_HAND = 0.7500,
	INVTYPE_FINGER = 0.5625,
	INVTYPE_CLOAK = 0.5625,
	INVTYPE_BODY = 0,
}
local GS_Formula = {
    A = {
        [4] = { A = 91.4500, B = 0.6500 },
        [3] = { A = 81.3750, B = 0.8125 },
        [2] = { A = 73.0000, B = 1.0000 }
    },
    B = {
        [4] = { A = 26.0000, B = 1.2000 },
        [3] = { A = 0.7500, B = 1.8000 },
        [2] = { A = 8.0000, B = 2.0000 },
        [1] = { A = 0.0000, B = 2.2500 }
    },
    C = {
        [4] = { A = 0.2500, B = 1.6275 }
    },
}
local GS_Quality = {
    [GS_BRACKET*6] = {
        Red = { A = 0.94, B = GS_BRACKET*5, C = 0.00006, D = 1 },
        Blue = { A = 0.47, B = GS_BRACKET*5, C = 0.00047, D = -1 },
        Green = { A = 0, B = 0, C = 0, D = 0 },
        Description = "Legendary"
    },
    [GS_BRACKET*5] = {
        Red = { A = 0.69, B = GS_BRACKET*4, C = 0.00025, D = 1 },
        Blue = { A = 0.28, B = GS_BRACKET*4, C = 0.00019, D = 1 },
        Green = { A = 0.97, B = GS_BRACKET*4, C = 0.00096, D = -1 },
        Description = "Epic"
    },
    [GS_BRACKET*4] = {
        Red = { A = 0.0, B = GS_BRACKET*3, C = 0.00069, D = 1 },
        Blue = { A = 0.5, B = GS_BRACKET*3, C = 0.00022, D = -1 },
        Green = { A = 1, B = GS_BRACKET*3, C = 0.00003, D = -1 },
        Description = "Superior"
    },
    [GS_BRACKET*3] = {
        Red = { A = 0.12, B = GS_BRACKET*2, C = 0.00012, D = -1 },
        Blue = { A = 1, B = GS_BRACKET*2, C = 0.00050, D = -1 },
        Green = { A = 0, B = GS_BRACKET*2, C = 0.001, D = 1 },
        Description = "Uncommon"
    },
    [GS_BRACKET*2] = {
        Red = { A = 1, B = GS_BRACKET, C = 0.00088, D = -1 },
        Blue = { A = 1, B = 000, C = 0.00000, D = 0 },
        Green = { A = 1, B = GS_BRACKET, C = 0.001, D = -1 },
        Description = "Common"
    },
    [GS_BRACKET] = {
        Red = { A = 0.55, B = 0, C = 0.00045, D = 1 },
        Blue = { A = 0.55, B = 0, C = 0.00045, D = 1 },
        Green = { A = 0.55, B = 0, C = 0.00045, D = 1 },
        Description = "Trash"
    },
}

local function GSFinite(v)
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

local function IsSecret(v)
	return ns.Safe and ns.Safe.IsSecret and ns.Safe.IsSecret(v) or false
end

-- the score and slot type of an item link; nil, nil, true while the game has not sent the item's info
function C.ItemGearScore(link)
	link = Plain(link)
	if link == nil or link == "" then return 0 end
	local I = rawget(_G, "C_Item")
	local fn = I and I.GetItemInfo
	if type(fn) ~= "function" then return nil, nil, true end
	local ok, name, itemLink, rarity, level, _, _, _, _, loc = pcall(fn, link)
	if not ok then return nil, nil, true end
	name, itemLink, rarity, level, loc = Plain(name), Plain(itemLink), Plain(rarity), Plain(level), Plain(loc)
	if name == nil and itemLink == nil and rarity == nil and level == nil then return nil, nil, true end
	if not GSFinite(rarity) or not GSFinite(level) or type(loc) ~= "string" then return nil, nil, true end
	local mod2 = GS_Slots[loc]
	if not mod2 then return 0, loc end
	local quality = 1
	if rarity == 5 then
		quality = 1.3
		rarity = 4
	elseif rarity == 1 or rarity == 0 then
		quality = 0.005
		rarity = 2
	elseif rarity == 7 then
		rarity = 3
		level = 187.05
	end
	if rarity < 2 or rarity > 4 then return 0, loc end
	local T
	if level < 100 and rarity == 4 then T = GS_Formula.C
	elseif level < 168 and rarity == 4 then T = GS_Formula.B
	elseif level < 148 and rarity == 3 then T = GS_Formula.B
	elseif level < 138 and rarity == 2 then T = GS_Formula.B
	elseif level <= 120 then T = GS_Formula.B
	else T = GS_Formula.A end
	local f = T[rarity]
	if not f then return 0, loc end
	local score = math.floor(((level - f.A) / f.B) * mod2 * 1.8618 * quality)
	if score < 0 then score = 0 end
	return score, loc
end

-- the total of a unit's equipped gear; nil, true while any of it (or the unit's class) is not known
function C.GearScore(unit)
	local pending = false
	local scores, locs = {}, {}
	for i = 1, 18 do
		if i ~= 4 then
			local fn = rawget(_G, "GetInventoryItemLink")
			if type(fn) ~= "function" then return nil, true end
			local ok, link = pcall(fn, unit, i)
			if not ok or IsSecret(link) then
				pending = true
			elseif type(link) == "string" and link ~= "" then
				local score, loc, wait = C.ItemGearScore(link)
				if wait then
					pending = true
					Request(link)
				else
					scores[i], locs[i] = score, loc
					scores["has" .. i] = true
				end
			else
				-- the game knows an item is there but has not sent its link yet
				local idFn = rawget(_G, "GetInventoryItemID")
				if type(idFn) == "function" then
					local ok2, id = pcall(idFn, unit, i)
					if not ok2 or IsSecret(id) then
						pending = true
					elseif Num(id) then
						pending = true
						Request(Num(id))
					end
				end
			end
		end
	end
	local _, class = Call(rawget(_G, "UnitClass"), unit)
	class = Plain(class)
	if type(class) ~= "string" or class == "" then return nil, true end
	if pending then return nil, true end

	local titan = 1
	if (locs[16] == "INVTYPE_2HWEAPON" and scores["has17"]) or locs[17] == "INVTYPE_2HWEAPON" then titan = 0.5 end
	local total = 0
	for i = 1, 18 do
		if i ~= 4 and scores[i] then
			local v = scores[i]
			if class == "HUNTER" then
				if i == 16 or i == 17 then v = v * 0.3164
				elseif i == 18 then v = v * 5.3224 end
			end
			if i == 16 or i == 17 then v = v * titan end
			total = total + v
		end
	end
	return math.floor(total), false
end

local function Clamp(v)
	if v < 0 then return 0 elseif v > 1 then return 1 end
	return v
end

-- TacoTip's Classic gradient. Its table names Green and Blue the other way round: the returned green is the
-- table's Blue, and the returned blue is the table's Green.
function C.GearScoreColor(score)
	if not GSFinite(score) or score <= 0 then return 0.55, 0.55, 0.55 end
	if score > GS_MAX then score = GS_MAX end
	for i = 0, 6 do
		if score > i * GS_BRACKET and score <= (i + 1) * GS_BRACKET then
			local q = GS_Quality[(i + 1) * GS_BRACKET]
			local function ch(c) return Clamp(c.A + (((score - c.B) * c.C) * c.D)) end
			return ch(q.Red), ch(q.Blue), ch(q.Green)
		end
	end
	return 0.55, 0.55, 0.55
end

local gearScorePending = false
local function ScoreForBadge(unit)
	local v, pending = C.GearScore(unit)
	if unit == "player" and pending then gearScorePending = true end
	return v
end

-- the GearScore badge: same look as before, "GearScore 825"; FitBadge widens the badge to the text
local function PaintAverage(f, v)
	if not v then f:Hide() return end
	f.text:SetText("GearScore " .. tostring(v))
	f.text:SetTextColor(C.GearScoreColor(v))
	-- the approved mockup's darker backing and wider padding, on the GearScore badges only
	if f.bg then f.bg:SetColorTexture(0, 0, 0, 190 / 255) end
	local w = Plain(f.text:GetStringWidth()) or 0
	f:SetSize(math.max(12, w + 12), 22)
	f:Show()
end

--------------------------------------------------------------------------------
-- (1.2.149) Character window GearScore: centred at the bottom of the model area, above the weapon slots and
-- their item level numbers, clear of the model controls at the top.
-- Blizzard Forever PaperDollFrame.lua (PaperDollItemSlotButton_OnLoad): the main hand's BOTTOM is 30 above
-- CharacterFrameLeftPaneHost's BOTTOM; CharacterModelScene's bottom is the same edge.
--------------------------------------------------------------------------------
local charAvg
local function PlaceCharacterScore(f)
	local cf = rawget(_G, "CharacterFrame")
	local model = rawget(_G, "CharacterModelScene") or (cf and cf.LeftPaneHost) or cf
	if not model then return end
	local weapon = rawget(_G, "CharacterMainHandSlot")
	local height = weapon and weapon.GetHeight and Num(Call(weapon.GetHeight, weapon)) or C.BASE
	local top = 0
	for _, slot in ipairs({ 16, 17, 18 }) do
		local l = labels[slot]
		local h = 15
		local gap = C.GAP
		if l then
			h = math.max(h, Num(Call(l.frame.GetHeight, l.frame)) or 15)
			if SocketsShown(l.button) then gap = gap + C.SOCKET_OUT + C.SOCKET_GAP end
		end
		top = math.max(top, gap + h)
	end
	local y = 30 + height + top + 4
	local point, rel, _, x, oldY = f:GetPoint(1)
	if f:GetNumPoints() ~= 1 or point ~= "BOTTOM" or rel ~= model or x ~= 0 or oldY ~= y then
		f:ClearAllPoints()
		f:SetPoint("BOTTOM", model, "BOTTOM", 0, y)
	end
end

function C.RefreshCharacterAverage()
	local host = rawget(_G, "PaperDollLevelInfo")
	if not host then return end
	if not charAvg then
		-- parented to the level line so it hides with it when the pet model is shown
		charAvg = C.MakeBadge(host)
		C.charAvg = charAvg
	end
	PlaceCharacterScore(charAvg)
	if not C.Enabled() then charAvg:Hide() return end
	local v = ScoreForBadge("player")
	PaintAverage(charAvg, v)
end

--------------------------------------------------------------------------------
-- Gear Tracker
--------------------------------------------------------------------------------
function C.GearEnabled()
	return not (mod.db and mod.db.gearItemLevel == false)
end
function C.InspectEnabled()
	return not (mod.db and mod.db.inspectItemLevel == false)
end

local gearBadges = setmetatable({}, { __mode = "k" })
local gearRefreshers = {}
function C.OnGearRefresh(fn) gearRefreshers[#gearRefreshers + 1] = fn end

local function GearBadge(owner, parent)
	local b = gearBadges[owner]
	if not b then b = C.MakeBadge(parent or owner) gearBadges[owner] = b end
	return b
end

-- side slots: "left" column -> number right of the slot; "right" -> left; "bottom" -> above
function C.GearSlot(sb, side, level, quality, size, skip)
	if not sb then return end
	local b = GearBadge(sb)
	if not C.GearEnabled() or skip or not level then b:Hide() return end
	if not C.PaintBadge(b, level, quality, size) then return end
	local k = b.k or 1
	b:ClearAllPoints()
	if side == "left" then b:SetPoint("LEFT", sb, "RIGHT", C.GAP / k, 0)
	elseif side == "right" then b:SetPoint("RIGHT", sb, "LEFT", -C.GAP / k, 0)
	else b:SetPoint("BOTTOM", sb, "TOP", 0, C.GAP / k) end
end

-- lists and cards: number just right of the icon, before the next text; returns the width it takes (px)
function C.GearList(owner, icon, level, quality, size)
	if not owner or not icon then return 0 end
	local b = GearBadge(owner, owner)
	if not C.GearEnabled() or not level then b:Hide() return 0 end
	if not C.PaintBadge(b, level, quality, size) then return 0 end
	local k = b.k or 1
	b:ClearAllPoints()
	b:SetPoint("LEFT", icon, "RIGHT", C.GAP / k, 0)
	local w = Plain(b:GetWidth()) or 20
	return w * k + 2 * C.GAP
end

local gearAvg = setmetatable({}, { __mode = "k" })
-- average under the model (anchor frame), Gear Tracker Character Gear
function C.GearAverage(host, point, rel, relPoint, x, y)
	if not host then return end
	local f = gearAvg[host]
	if not f then
		f = C.MakeBadge(host)
		f:SetPoint(point or "TOP", rel or host, relPoint or "BOTTOM", x or 0, y or -2)
		gearAvg[host] = f
	end
	if not C.GearEnabled() then f:Hide() return end
	PaintAverage(f, (ScoreForBadge("player")))
end

RefreshGearScoreLater = function()
	gearScorePending = false
	C.RefreshCharacterAverage()
	for _, f in pairs(gearAvg) do
		if C.GearEnabled() then PaintAverage(f, (ScoreForBadge("player"))) else f:Hide() end
	end
end

function C.SetGearEnabled(on)
	if mod.db then mod.db.gearItemLevel = on and true or false end
	for _, fn in ipairs(gearRefreshers) do pcall(fn) end
end
function C.SetInspectEnabled(on)
	if mod.db then mod.db.inspectItemLevel = on and true or false end
	if C.RefreshInspect then C.RefreshInspect() end
end

--------------------------------------------------------------------------------
-- Inspect window (Blizzard_InspectUI, loaded on demand)
--------------------------------------------------------------------------------
local INSPECT = {
	{ 1, "InspectHeadSlot", "left" }, { 2, "InspectNeckSlot", "left" }, { 3, "InspectShoulderSlot", "left" },
	{ 15, "InspectBackSlot", "left" }, { 5, "InspectChestSlot", "left" }, { 9, "InspectWristSlot", "left" },
	{ 10, "InspectHandsSlot", "right" }, { 6, "InspectWaistSlot", "right" }, { 7, "InspectLegsSlot", "right" },
	{ 8, "InspectFeetSlot", "right" }, { 11, "InspectFinger0Slot", "right" }, { 12, "InspectFinger1Slot", "right" },
	{ 13, "InspectTrinket0Slot", "right" }, { 14, "InspectTrinket1Slot", "right" },
	{ 16, "InspectMainHandSlot", "bottom" }, { 17, "InspectSecondaryHandSlot", "bottom" }, { 18, "InspectRangedSlot", "bottom" },
}
C.INSPECT = INSPECT
local insp = { labels = {}, guid = nil, unit = nil, hooked = false }
C.insp = insp

local function InspectUnit()
	local f = rawget(_G, "InspectFrame")
	if type(f) ~= "table" then return nil end
	local u = f.unit
	if u == nil and type(f.GetInspectUnit) == "function" then u = Call(f.GetInspectUnit, f) end
	u = Plain(u)
	if type(u) ~= "string" then return nil end
	return u
end

local function SameGUID(a, b)
	a, b = Plain(a), Plain(b)
	return type(a) == "string" and a == b
end

function C.ClearInspect()
	for _, l in pairs(insp.labels) do l:Hide() end
	if insp.avg then insp.avg:Hide() end
end

function C.RefreshInspect()
	local frame = rawget(_G, "InspectFrame")
	if type(frame) ~= "table" or not rawget(_G, "InspectHeadSlot") then return end
	local unit = InspectUnit()
	if not C.InspectEnabled() or not unit or not (frame.IsShown and frame:IsShown()) then C.ClearInspect() return end
	local guid = Plain(Call(rawget(_G, "UnitGUID"), unit))
	if insp.guid and not SameGUID(insp.guid, guid) then C.ClearInspect() return end
	if insp.unit and insp.unit ~= unit then C.ClearInspect() end
	insp.unit = unit
	for _, s in ipairs(INSPECT) do
		local b = rawget(_G, s[2])
		if b then
			local l = insp.labels[s[1]]
			if not l then
				l = C.MakeBadge(b)
				l:SetFrameLevel(math.max((b:GetFrameLevel() or 1) + 6, 106))
				insp.labels[s[1]] = l
			end
			local link = Plain(Call(rawget(_G, "GetInventoryItemLink"), unit, s[1]))
			local level, quality
			if type(link) == "string" and link ~= "" then
				level, quality = C.ItemLevel(link)
				if not level then Request(link) end
			end
			local size = Plain(b.GetWidth and b:GetWidth()) or C.BASE
			if level and C.PaintBadge(l, level, quality, size) then
				local k = l.k or 1
				l:ClearAllPoints()
				if s[3] == "left" then l:SetPoint("LEFT", b, "RIGHT", C.GAP / k, 0)
				elseif s[3] == "right" then l:SetPoint("RIGHT", b, "LEFT", -C.GAP / k, 0)
				else l:SetPoint("BOTTOM", b, "TOP", 0, C.GAP / k) end
				-- sockets: move past a shown socket display, as in the Character window
				local sd = b.SocketDisplay
				if type(sd) == "table" and sd.IsShown and Plain(sd:IsShown()) then
					l:ClearAllPoints()
					local extra = (C.GAP + C.SOCKET_OUT + C.SOCKET_GAP) / k
					if s[3] == "left" then l:SetPoint("LEFT", b, "RIGHT", extra, 0)
					elseif s[3] == "right" then l:SetPoint("RIGHT", b, "LEFT", -extra, 0)
					else l:SetPoint("BOTTOM", b, "TOP", 0, extra) end
				end
			else
				l:Hide()
			end
		end
	end
	local host = rawget(_G, "InspectLevelText")
	local parent = host and host.GetParent and host:GetParent() or frame
	if not insp.avg then
		insp.avg = C.MakeBadge(parent)
		if host then insp.avg:SetPoint("TOP", host, "BOTTOM", 0, -3) else insp.avg:SetPoint("TOP", frame, "TOP", 0, -60) end
	end
	-- (1.2.148) only after INSPECT_READY for this same inspected player
	if insp.guid and SameGUID(insp.guid, guid) then
		PaintAverage(insp.avg, (C.GearScore(unit)))
	else
		insp.avg:Hide()
	end
end

local function HookInspect()
	if insp.hooked then return end
	local frame = rawget(_G, "InspectFrame")
	if type(frame) ~= "table" then return end
	insp.hooked = true
	if frame.HookScript then
		frame:HookScript("OnShow", function() C.RefreshInspect() end)
		frame:HookScript("OnHide", function() insp.guid = nil insp.unit = nil C.ClearInspect() end)
	end
	local pdf = rawget(_G, "InspectPaperDollFrame")
	if type(pdf) == "table" and pdf.HookScript then
		pdf:HookScript("OnShow", function() C.RefreshInspect() end)
	end
end
C.HookInspect = HookInspect

local function InspectLoaded()
	local A = rawget(_G, "C_AddOns")
	local fn = (A and A.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
	if type(fn) ~= "function" then return rawget(_G, "InspectFrame") ~= nil end
	local ok, _, loaded = pcall(fn, "Blizzard_InspectUI")
	return ok and loaded and true or false
end

function C.OnInspectEvent(event, a1)
	if event == "ADDON_LOADED" then
		if Plain(a1) == "Blizzard_InspectUI" then HookInspect() end
	elseif event == "INSPECT_READY" then
		HookInspect()
		insp.guid = Plain(a1)
		C.RefreshInspect()
	elseif event == "PLAYER_TARGET_CHANGED" then
		if insp.unit == "target" then insp.guid = nil C.ClearInspect() end
	elseif event == "GROUP_ROSTER_UPDATE" then
		if insp.unit and insp.unit ~= "target" then insp.guid = nil C.ClearInspect() end
	elseif event == "UNIT_INVENTORY_CHANGED" or event == "GET_ITEM_INFO_RECEIVED" then
		if event == "UNIT_INVENTORY_CHANGED" and insp.unit and Plain(a1) ~= insp.unit then return end
		C.RefreshInspect()
	end
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local function OnEvent(_, event, a1)
	if event == "ADDON_LOADED" or event == "INSPECT_READY" or event == "PLAYER_TARGET_CHANGED" or event == "GROUP_ROSTER_UPDATE" or event == "UNIT_INVENTORY_CHANGED" then
		C.OnInspectEvent(event, a1)
		if event ~= "GET_ITEM_INFO_RECEIVED" then return end
	end
	if event == "GET_ITEM_INFO_RECEIVED" then C.OnInspectEvent(event, a1) end
	if event == "PLAYER_EQUIPMENT_CHANGED" or event == "GET_ITEM_INFO_RECEIVED" or event == "PLAYER_ENTERING_WORLD" then
		-- item info arriving matters only while a slot waits for it (or the labels are not made yet)
		if event == "GET_ITEM_INFO_RECEIVED" and not C.pending and not waiting and not gearScorePending then return end
		C.Refresh()
	end
end

function C.Init()
	if events then return end
	events = CreateFrame("Frame")
	events:SetScript("OnEvent", OnEvent)
	for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD", "ADDON_LOADED", "INSPECT_READY", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE", "UNIT_INVENTORY_CHANGED" }) do
		pcall(events.RegisterEvent, events, e)
	end
	C.events = events
	if InspectLoaded() then HookInspect() end
	C.Refresh()
end

-- started once the game is up (the Character window's buttons exist by then; if not, PLAYER_ENTERING_WORLD tries again)
if rawget(_G, "C_Timer") and C_Timer.After then
	C_Timer.After(0, function() pcall(C.Init) end)
else
	pcall(C.Init)
end
