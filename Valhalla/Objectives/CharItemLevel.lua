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
function C.Refresh()
	if not EnsureLabels() then
		waiting = true
		return
	end
	waiting = false
	local pending = false
	for _, s in ipairs(C.SLOTS) do
		if UpdateSlot(s[1]) then pending = true end
	end
	C.pending = pending
end

function C.SetEnabled(on)
	if mod.db then mod.db.charItemLevel = on and true or false end
	C.Refresh()
end

--------------------------------------------------------------------------------
-- Events
--------------------------------------------------------------------------------
local function OnEvent(_, event)
	if event == "PLAYER_EQUIPMENT_CHANGED" or event == "GET_ITEM_INFO_RECEIVED" or event == "PLAYER_ENTERING_WORLD" then
		-- item info arriving matters only while a slot waits for it (or the labels are not made yet)
		if event == "GET_ITEM_INFO_RECEIVED" and not C.pending and not waiting then return end
		C.Refresh()
	end
end

function C.Init()
	if events then return end
	events = CreateFrame("Frame")
	events:SetScript("OnEvent", OnEvent)
	for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "GET_ITEM_INFO_RECEIVED", "PLAYER_ENTERING_WORLD" }) do
		pcall(events.RegisterEvent, events, e)
	end
	C.events = events
	C.Refresh()
end

-- started once the game is up (the Character window's buttons exist by then; if not, PLAYER_ENTERING_WORLD tries again)
if rawget(_G, "C_Timer") and C_Timer.After then
	C_Timer.After(0, function() pcall(C.Init) end)
else
	pcall(C.Init)
end
