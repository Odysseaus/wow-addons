-- Unit tests for Valhalla Character Gear Tracker (1.2.124, Phase 1)
-- Covers: GearBiS.lua integrity, Gear/Data.lua ownership & slot status,
-- Gear/Core.lua per-character Favorites & /vgear diag, Gear/View.lua rendering
-- and 3D model fallback (DressUpModel -> PlayerModel), and tab/TOC wiring.

local pass, fail = 0, 0
local function ok(cond, msg, extra)
	if cond then
		pass = pass + 1
		print("PASS  " .. msg)
	else
		fail = fail + 1
		print("FAIL  " .. msg .. (extra ~= nil and ("  -- " .. tostring(extra)) or ""))
	end
end

-- Helper to read files relative to valhalla/
local function ReadFile(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local s = f:read("*a")
	f:close()
	return s
end

--------------------------------------------------------------------------------
-- 1. Static checks: TOC, forbidden phrases, forbidden APIs, Lua 5.1 syntax
--------------------------------------------------------------------------------
print("== 1. TOC registration, syntax, and guardrails")
local toc = ReadFile("Valhalla/Valhalla.toc")
ok(toc ~= nil, "Valhalla.toc readable")
ok(toc:find("## Version: 1.2.124", 1, true) ~= nil, "TOC version is 1.2.124")
local pBis = toc:find("Data\\Forever\\GearBiS.lua", 1, true)
local pData = toc:find("Gear\\Data.lua", 1, true)
local pCore = toc:find("Gear\\Core.lua", 1, true)
local pView = toc:find("Gear\\View.lua", 1, true)
local pInit = toc:find("Init.lua", 1, true)
ok(pBis and pData and pCore and pView and pInit and pBis < pData and pData < pCore and pCore < pView and pView < pInit,
	"Gear files registered in order before Init.lua")

local gearFiles = {
	"Valhalla/Data/Forever/GearBiS.lua",
	"Valhalla/Gear/Data.lua",
	"Valhalla/Gear/Core.lua",
	"Valhalla/Gear/View.lua",
}
local badPhrase, badQuestAPI, syntaxErr = false, false, nil
for _, fp in ipairs(gearFiles) do
	local src = ReadFile(fp)
	if not src then
		syntaxErr = fp .. " unreadable"
	else
		local fn, err = loadstring(src, "@" .. fp)
		if not fn then syntaxErr = err end
		if src:lower():find("paper doll", 1, true) then badPhrase = fp end
		if src:find("SetSelectedQuest", 1, true) or src:find("SelectQuestLogEntry", 1, true) then badQuestAPI = fp end
	end
end
ok(syntaxErr == nil, "all 4 Gear Lua files compile cleanly under Lua 5.1", syntaxErr)
ok(badPhrase == false, "no forbidden phrase in any Gear file", badPhrase)
ok(badQuestAPI == false, "no SetSelectedQuest or SelectQuestLogEntry calls in any Gear file", badQuestAPI)

--------------------------------------------------------------------------------
-- 2. GearBiS.lua data integrity
--------------------------------------------------------------------------------
print("== 2. Wowhead Forever GearBiS.lua data integrity")
local ns = {
	L = setmetatable({}, { __index = function(_, k) return k end }),
	modules = {},
	RegisterModule = function(self, key, mod) self.modules[key] = mod end,
	Print = function(self, fmt, ...) end,
	GetModule = function(self, key) return self.modules[key] end,
}

local function LoadAddonFile(path)
	local fn, err = loadfile(path)
	assert(fn, err)
	return fn("Valhalla", ns)
end

LoadAddonFile("Valhalla/Data/Forever/GearBiS.lua")
local bis = ns.GearBiS
ok(type(bis) == "table" and type(bis.SPECS) == "table" and type(bis.ITEMS) == "table", "ns.GearBiS loaded")

local classCount, specCount, p1Count, preCount, l30Count, entryCount = 0, 0, 0, 0, 0, 0
local missingItemMeta, badRank, badCat, emptyName = 0, 0, 0, 0
local validRanks = { ["BiS"] = true, ["Alt BiS"] = true, ["Great"] = true, ["Good"] = true, ["Option"] = true }
local validCats = { raid = true, dungeon = true, quest = true, vendor = true, crafted = true, world = true }

for cls, specs in pairs(bis.SPECS) do
	classCount = classCount + 1
	for spec, specData in pairs(specs) do
		specCount = specCount + 1
		local brackets = specData.brackets or {}
		if brackets.phase1 then p1Count = p1Count + 1 end
		if brackets.preraid then preCount = preCount + 1 end
		if brackets.level30 then l30Count = l30Count + 1 end
		for _, slots in pairs(brackets) do
			for _, list in pairs(slots) do
				for _, e in ipairs(list) do
					entryCount = entryCount + 1
					local meta = bis.ITEMS[e.id]
					if not meta then
						missingItemMeta = missingItemMeta + 1
					elseif not meta.n or meta.n == "" then
						emptyName = emptyName + 1
					end
					if type(e.r) ~= "string" or e.r == "" then badRank = badRank + 1 end
					if not validCats[e.c] then badCat = badCat + 1 end
				end
			end
		end
	end
end

local itemCount = 0
for _ in pairs(bis.ITEMS) do itemCount = itemCount + 1 end

ok(classCount == 9, "all 9 Classic/Forever classes bundled", classCount)
ok(specCount == 28, "all 28 specs bundled", specCount)
ok(p1Count == 28 and preCount == 28 and l30Count == 28, "28/28 phase1, 28/28 preraid, 28/28 level30 brackets",
	string.format("%d/%d/%d", p1Count, preCount, l30Count))
ok(itemCount >= 1800, "bundled unique items count verified", itemCount)
ok(entryCount >= 6000, "bundled slot entries count verified", entryCount)
ok(missingItemMeta == 0, "every guide entry references a valid bis.ITEMS metadata record", missingItemMeta)
ok(emptyName == 0, "every bundled item has a non-empty name", emptyName)
ok(badRank == 0, "every entry has a non-empty rank badge from Wowhead", badRank)
ok(badCat == 0, "every entry uses a valid source category", badCat)

--------------------------------------------------------------------------------
-- 3. Mock WoW API & Gear/Data.lua unit tests
--------------------------------------------------------------------------------
print("== 3. Gear/Data.lua: equipped gear, ownership, slot status, progress, async cache")
local slotIds = {
	HeadSlot = 1, NeckSlot = 2, ShoulderSlot = 3, BackSlot = 15, ChestSlot = 5,
	WristSlot = 9, HandsSlot = 10, WaistSlot = 6, LegsSlot = 7, FeetSlot = 8,
	Finger0Slot = 11, Finger1Slot = 12, Trinket0Slot = 13, Trinket1Slot = 14,
	MainHandSlot = 16, SecondaryHandSlot = 17, RangedSlot = 18,
	ShirtSlot = 4, TabardSlot = 19,
}
local equippedLinks = {}
local bagCounts = {}
local requestedLoads = {}

function _G.GetInventorySlotInfo(name)
	return slotIds[name], "Interface\\Buttons\\UI-Quickslot2"
end
function _G.GetInventoryItemLink(unit, slotID)
	if unit ~= "player" then return nil end
	return equippedLinks[slotID]
end
function _G.GetInventoryItemTexture(unit, slotID)
	if unit ~= "player" or not equippedLinks[slotID] then return nil end
	return "Interface\\Icons\\INV_Helmet_06"
end
function _G.IsEquippedItem(itemID)
	for _, link in pairs(equippedLinks) do
		if tonumber(link:match("item:(%d+)")) == itemID then return true end
	end
	return false
end
_G.C_Item = {
	GetItemCount = function(itemID, includeBank)
		return bagCounts[itemID] or 0
	end,
	GetItemInfo = function(itemID)
		local m = bis.ITEMS[itemID]
		if not m then return nil end
		return m.n, "|cff0070dd|Hitem:" .. itemID .. "::::::::60:::::::|h[" .. m.n .. "]|h|r", m.q or 3, m.il or 60, 0, "", "", 1, "", "Interface\\Icons\\" .. (m.ic or "INV_Misc_QuestionMark")
	end,
	RequestLoadItemDataByID = function(itemID)
		requestedLoads[itemID] = true
	end,
}
function _G.UnitClass(unit) return "Warrior", "WARRIOR" end
function _G.UnitName(unit) return "Odysseaus" end
function _G.UnitLevel(unit) return 60 end
function _G.GetRealmName() return "Forever" end
function _G.InCombatLockdown() return false end

-- Minimal frame mock
local failDressUp = false
local eventHandlers = {}
local function MakeWidget(ftype, name, parent, template)
	if ftype == "DressUpModel" and failDressUp then
		error("DressUpModel unavailable in test")
	end
	local w = {
		_type = ftype, _name = name, _parent = parent, _template = template,
		_shown = true, _scripts = {}, _points = {}, _children = {}, _w = 900, _h = 560,
	}
	if parent and parent._children then parent._children[#parent._children + 1] = w end
	function w:SetPoint(...) self._points[#self._points + 1] = { ... } end
	function w:ClearAllPoints() self._points = {} end
	function w:SetAllPoints(t) self._allPoints = t or self._parent end
	function w:SetSize(ww, hh) self._w, self._h = ww, hh end
	function w:SetWidth(ww) self._w = ww end
	function w:SetHeight(hh) self._h = hh end
	function w:GetWidth() return self._w end
	function w:GetHeight() return self._h end
	function w:Show() self._shown = true end
	function w:Hide() self._shown = false end
	function w:IsShown() return self._shown end
	function w:SetBackdrop(b) self._backdrop = b end
	function w:SetBackdropColor(...) self._bgc = { ... } end
	function w:SetBackdropBorderColor(...) self._bdc = { ... } end
	function w:SetFrameStrata(s) self._strata = s end
	function w:SetFrameLevel(l) self._level = l end
	function w:EnableMouse(b) self._mouse = b end
	function w:EnableMouseWheel(b) self._wheel = b end
	function w:SetText(t) self._text = tostring(t or "") end
	function w:GetText() return self._text or "" end
	function w:SetTextColor(...) self._tc = { ... } end
	function w:SetJustifyH(j) self._jh = j end
	function w:SetWordWrap(b) self._wrap = b end
	function w:SetMaxLines(n) self._maxLines = n end
	function w:SetTexture(t) self._tex = t end
	function w:SetTexCoord(...) self._tc2 = { ... } end
	function w:SetVertexColor(...) self._vc = { ... } end
	function w:SetColorTexture(...) self._ct = { ... } end
	function w:SetBlendMode(m) self._blend = m end
	function w:SetHighlightTexture(t) self._hl = t end
	function w:SetFontObject(f) self._fo = f end
	function w:SetAutoFocus(b) self._af = b end
	function w:SetTextInsets(...) end
	function w:SetCursorPosition(...) end
	function w:ClearFocus() end
	function w:HighlightText() end
	function w:SetFocus() end
	function w:SetScrollChild(c) self._scrollChild = c end
	function w:SetVerticalScroll(v) self._vscroll = v end
	function w:GetVerticalScroll() return self._vscroll or 0 end
	function w:GetVerticalScrollRange() return 200 end
	function w:SetUnit(u) self._unit = u end
	function w:SetFacing(f) self._facing = f end
	function w:GetFacing() return self._facing or 0 end
	function w:SetCamDistanceScale(s) self._cam = s end
	function w:SetScript(ev, fn)
		self._scripts[ev] = fn
		if ev == "OnEvent" then eventHandlers[#eventHandlers + 1] = w end
	end
	function w:GetScript(ev) return self._scripts[ev] end
	function w:RegisterEvent(ev) self._events = self._events or {}; self._events[ev] = true end
	function w:CreateTexture() return MakeWidget("Texture", nil, self) end
	function w:CreateFontString() return MakeWidget("FontString", nil, self) end
	return w
end
function _G.CreateFrame(ftype, name, parent, template)
	local f = MakeWidget(ftype, name, parent, template)
	if name then _G[name] = f end
	return f
end
_G.UIParent = MakeWidget("Frame", "UIParent")
_G.GameTooltip = MakeWidget("GameTooltip", "GameTooltip")
function _G.GameTooltip:SetOwner(o, a) self._owner, self._anchor = o, a end
function _G.GameTooltip:SetHyperlink(h) self._hyperlink = h end
function _G.GameTooltip:SetInventoryItem(u, s) self._inv = { u, s } end
function _G.GameTooltip:SetText(t) self._tipText = t end
function _G.GameTooltip:AddLine(t) self._lines = self._lines or {}; self._lines[#self._lines + 1] = t end
_G.SlashCmdList = {}

LoadAddonFile("Valhalla/Gear/Data.lua")
local D = ns.GearData
ok(type(D) == "table" and #D.SLOTS == 19, "GearData loaded with 19 character gear slots", #D.SLOTS)
ok(D.ParseItemID("|cff0070dd|Hitem:12640::::::::60:::::::|h[Lionheart Helm]|h|r") == 12640, "ParseItemID extracts item ID")
ok(D.ParseItemID(nil) == nil, "ParseItemID handles nil")

-- Pick real Warrior Arms phase1 BiS items from GearBiS.lua
local headList = D.GetSlotEntries("WARRIOR", "arms", "phase1", "head")
local neckList = D.GetSlotEntries("WARRIOR", "arms", "phase1", "neck")
local finger2List = D.GetSlotEntries("WARRIOR", "arms", "phase1", "finger2")
ok(headList and #headList > 0 and neckList and #neckList > 0, "real Warrior Arms Phase 1 BiS lists fetched")
ok(finger2List and #finger2List > 0, "paired slot finger2 resolves items")

local bisHeadId = headList[1].id
local bisNeckId = neckList[1].id
equippedLinks[1] = "|cffa335ee|Hitem:" .. bisHeadId .. "::::::::60:::::::|h[BiS Head]|h|r"
bagCounts[bisNeckId] = 1

local eqMap = D.GetAllEquipped()
ok(eqMap.head and eqMap.head.id == bisHeadId, "GetAllEquipped reads equipped HeadSlot via GetInventoryItemLink")
ok(D.GetOwnership(bisHeadId, eqMap) == "equipped", "GetOwnership -> equipped")
ok(D.GetOwnership(bisNeckId, eqMap) == "owned", "GetOwnership -> owned (in bags/bank)")
ok(D.GetOwnership(999999, eqMap) == "missing", "GetOwnership -> missing")

local stHead = D.ComputeSlotStatus("WARRIOR", "arms", "phase1", "head", {}, eqMap)
ok(stHead.status == "bis_equipped", "ComputeSlotStatus -> bis_equipped", stHead.status)
local stNeckOwned = D.ComputeSlotStatus("WARRIOR", "arms", "phase1", "neck", {}, eqMap)
ok(stNeckOwned.status == "upgrade_available", "ComputeSlotStatus -> upgrade_available", stNeckOwned.status)
local stNeckOwnedFav = D.ComputeSlotStatus("WARRIOR", "arms", "phase1", "neck", { [bisNeckId] = true }, eqMap)
ok(stNeckOwnedFav.status == "upgrade_available" and stNeckOwnedFav.hasFavorite == true, "owned BiS upgrade keeps hasFavorite flag")

bagCounts[bisNeckId] = 0
local stNeckFav = D.ComputeSlotStatus("WARRIOR", "arms", "phase1", "neck", { [bisNeckId] = true }, eqMap)
ok(stNeckFav.status == "missing" and stNeckFav.hasFavorite == true, "ComputeSlotStatus -> missing + hasFavorite when favorited")
local stNeckMiss = D.ComputeSlotStatus("WARRIOR", "arms", "phase1", "neck", {}, eqMap)
ok(stNeckMiss.status == "missing" and stNeckMiss.hasFavorite == false, "ComputeSlotStatus -> missing when not owned & not favorited")

local prog = D.ComputeProgress("WARRIOR", "arms", "phase1", { [bisNeckId] = true }, eqMap)
ok(prog.equippedBiS >= 1 and prog.totalSlots >= 10 and prog.favoriteCount == 1 and prog.missingCount >= 1,
	"ComputeProgress computes accurate counts",
	string.format("bis=%s/%s fav=%s farm=%s", tostring(prog.equippedBiS), tostring(prog.totalSlots), tostring(prog.favoriteCount), tostring(prog.missingCount)))

D.RequestItem(bisHeadId)
ok(requestedLoads[bisHeadId] == true, "RequestItem delegates to C_Item.RequestLoadItemDataByID")

--------------------------------------------------------------------------------
-- 4. Gear/Core.lua: per-character persistence, Favorites, /vgear diag
--------------------------------------------------------------------------------
print("== 4. Gear/Core.lua: ValhallaCharDB.gear persistence & /vgear diag")
ValhallaCharDB = {}
ValhallaDB = {}
local printed = {}
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end }

LoadAddonFile("Valhalla/Gear/Core.lua")
local G = ns.Gear
ok(type(G) == "table" and type(ns.modules.gear) == "table", "Gear module registered")
ns.modules.gear:OnEnable()

local db = G.DB()
ok(type(ValhallaCharDB.gear) == "table" and type(db.favorites) == "table" and type(db.loadouts) == "table",
	"ValhallaCharDB.gear initialized with favorites and loadouts tables")
ok(G.GetSelection() == "WARRIOR" and db.bracket == "preraid", "defaults to player class and preraid", tostring(G.GetSelection()) .. "/" .. tostring(db.bracket))

local added = G.ToggleFavorite(bisNeckId)
ok(added == true and G.IsFavorite(bisNeckId) == true and ValhallaCharDB.gear.favorites[bisNeckId] ~= nil,
	"ToggleFavorite adds per-character favorite")
local removed = G.ToggleFavorite(bisNeckId)
ok(removed == false and G.IsFavorite(bisNeckId) == false and ValhallaCharDB.gear.favorites[bisNeckId] == nil,
	"ToggleFavorite removes per-character favorite")

G.SetSelection(nil, nil, "level30")
ok(ValhallaCharDB.gear.bracket == "level30", "SetSelection persists bracket to ValhallaCharDB.gear")
G.SetSelection("WARRIOR", "arms", "phase1")

-- /vgear diag persists snapshot to ValhallaDB.gearDiag
ok(type(_G.SlashCmdList.VALHALLAGEAR) == "function", "/vgear slash command registered")
_G.SlashCmdList.VALHALLAGEAR("diag")
ok(type(ValhallaDB.gearDiag) == "table" and ValhallaDB.gearDiag.class == "WARRIOR" and ValhallaDB.gearDiag.bundled.classes == 9 and ValhallaDB.gearDiag.bundled.specs == 28,
	"/vgear diag persists structured snapshot to ValhallaDB.gearDiag")

--------------------------------------------------------------------------------
-- 5. Gear/View.lua: UI build, 3D model fallback, sub-tabs, Copy Link, Favorites
--------------------------------------------------------------------------------
print("== 5. Gear/View.lua: UI build, DressUpModel -> PlayerModel fallback, interactions")
LoadAddonFile("Valhalla/Gear/View.lua")
ok(type(ns.GearView) == "table" and type(ns.GearView.Build) == "function", "ns.GearView loaded")

-- 5a: DressUpModel succeeds
failDressUp = false
local host1 = MakeWidget("Frame", "GearTestHost1")
local view1 = ns.GearView.Build(host1)
ok(view1 ~= nil and G.modelFrameType == "DressUpModel", "GearView uses DressUpModel when available", G.modelFrameType)
ok(view1.model and view1.model._unit == "player", "3D preview calls SetUnit('player')")

local slotBtnCount = 0
for _ in pairs(view1.slotButtons) do slotBtnCount = slotBtnCount + 1 end
ok(slotBtnCount == 19, "19 gear slot buttons rendered around 3D preview", slotBtnCount)
ok(view1.activeSub == "gear" and view1.leftPanel:IsShown() and view1.rightPanel:IsShown(),
	"Character Gear sub-tab active by default")

-- Switch sub-tabs
view1.subButtons[2]:GetScript("OnClick")(view1.subButtons[2])
ok(view1.activeSub == "mockup", "Mockup Builder Phase 2 sub-tab switches cleanly")
view1.subButtons[3]:GetScript("OnClick")(view1.subButtons[3])
ok(view1.activeSub == "farm", "Where to Farm Phase 2 sub-tab switches cleanly")
view1.subButtons[1]:GetScript("OnClick")(view1.subButtons[1])
ok(view1.activeSub == "gear", "Character Gear sub-tab restores cleanly")

-- Click a slot and test Favorite + Copy Wowhead Link
view1.slotButtons.neck:GetScript("OnClick")(view1.slotButtons.neck)
ok(view1.selectedSlot == "neck", "clicking Neck slot selects neck")
ok(view1.bisRows[1]:IsShown() and view1.selectedItemID == bisNeckId, "ranked BiS table populated for selected slot")

view1.detFavBtn:GetScript("OnClick")(view1.detFavBtn)
ok(G.IsFavorite(bisNeckId) == true, "clicking Favorite button persists favorite")

view1.detLinkBtn:GetScript("OnClick")(view1.detLinkBtn)
local dlg = _G.ValhallaGearLinkDialog
ok(dlg and dlg:IsShown() and dlg.edit:GetText() == ("https://www.wowhead.com/forever/item=" .. bisNeckId),
	"Copy Wowhead Link dialog shows verified Forever URL", dlg and dlg.edit and dlg.edit:GetText())

-- 5b: DressUpModel errors -> falls back to PlayerModel
failDressUp = true
local host2 = MakeWidget("Frame", "GearTestHost2")
local view2 = ns.GearView.Build(host2)
ok(view2 ~= nil and G.modelFrameType == "PlayerModel" and view2.model._unit == "player",
	"GearView falls back cleanly to PlayerModel when DressUpModel errors", G.modelFrameType)

print(string.format("\nGear Tracker tests: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
