-- Unit tests for Valhalla Character Gear Tracker (1.2.126, Phase 1)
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
ok(toc:find("## Version: 1.2.132", 1, true) ~= nil, "TOC version is 1.2.131")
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
	"Valhalla/Gear/Phase2Views.lua",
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
ok(syntaxErr == nil, "all 5 Gear Lua files compile cleanly under Lua 5.1", syntaxErr)
ok(badPhrase == false, "no forbidden phrase in any Gear file", badPhrase)
ok(badQuestAPI == false, "no SetSelectedQuest or SelectQuestLogEntry calls in any Gear file", badQuestAPI)

--------------------------------------------------------------------------------
-- 2. GearBiS.lua data integrity
--------------------------------------------------------------------------------
print("== 2. Wowhead Forever GearBiS.lua data integrity")
local ns = {
	L = setmetatable({}, { __index = function(_, k) return k end }),
	modules = {},
	NewModule = function(self, key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} self.modules[key] = m return m end,
	Print = function(self, fmt, ...) end,
	GetModule = function(self, key) return self.modules[key] end,
}

local function LoadAddonFile(path)
	local fn, err = loadfile(path)
	assert(fn, err)
	return fn("Valhalla", ns)
end

LoadAddonFile("Valhalla/Data/Forever/GearBiS.lua")
LoadAddonFile("Valhalla/Data/Forever/GearSets.lua")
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
local eqLinks = {}
local bagCounts = {}
local requestedLoads = {}

function _G.GetInventorySlotInfo(name)
	return slotIds[name], "Interface\\Buttons\\UI-Quickslot2"
end
function _G.GetInventoryItemLink(unit, slotID)
	if unit ~= "player" then return nil end
	return eqLinks[slotID]
end
function _G.GetInventoryItemTexture(unit, slotID)
	if unit ~= "player" or not eqLinks[slotID] then return nil end
	return "Interface\\Icons\\INV_Helmet_06"
end
function _G.IsEquippedItem(itemID)
	for _, link in pairs(eqLinks) do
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
eqLinks[1] = "|cffa335ee|Hitem:" .. bisHeadId .. "::::::::60:::::::|h[BiS Head]|h|r"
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


--------------------------------------------------------------------------------
-- 6. (1.2.126) Real addon load: the real Core.lua from the TOC, every TOC file in order,
--    login (InitDB + EnableModules), then clicking the Gear Tracker tab in both looks.
--    Catches calls to ns methods that don't exist (1.2.124: ns:RegisterModule) and nil upvalues.
--------------------------------------------------------------------------------
print("== 6. real Core.lua load sequence and Gear Tracker tab click")
do
	local chunk, serr = loadfile("tests/investments/stubs.lua")
	ok(chunk ~= nil, "investments stubs load", serr)
	chunk()
	C_AddOns = C_AddOns or { GetAddOnMetadata = function() return "1.2.126" end }
	debugprofilestop = debugprofilestop or function() return 0 end
	SlashCmdList = SlashCmdList or {}
	DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME or { AddMessage = function() end }
	function UnitClass() return "Warrior", "WARRIOR" end
	function UnitLevel() return 60 end

	local toc = {}
	for line in io.lines("Valhalla/Valhalla.toc") do
		local f = line:gsub("%s+$", "")
		if f ~= "" and not f:match("^#") and not f:find("AllowLoadTextLocale") and not f:find("%.xml$") then
			toc[#toc + 1] = (f:gsub("\\", "/"))
		end
	end
	local rns = {}
	local loadErr = {}
	for _, f in ipairs(toc) do
		local c, e = loadfile("Valhalla/" .. f)
		if not c then loadErr[#loadErr + 1] = f .. ": " .. tostring(e)
		else
			local good, err = pcall(c, "Valhalla", rns)
			if not good then loadErr[#loadErr + 1] = f .. ": " .. tostring(err) end
		end
	end
	local function LoadError(name)
		for _, e in ipairs(loadErr) do if e:sub(1, #name + 1) == name .. ":" then return e end end
	end
	ok(LoadError("Core.lua") == nil, "real Core.lua runs", LoadError("Core.lua"))
	ok(type(rns.NewModule) == "function" and rns.RegisterModule == nil, "real Core.lua has ns:NewModule and no ns:RegisterModule")
	for _, f in ipairs({ "Data/Forever/GearBiS.lua", "Gear/Data.lua", "Gear/Core.lua", "Gear/View.lua", "Gear/Phase2Views.lua", "Investments/Tabs.lua", "Init.lua" }) do
		ok(LoadError(f) == nil, f .. " runs without error in the real load order", LoadError(f))
	end
	ok(rns.modules and type(rns.modules.gear) == "table", "gear module registered through ns:NewModule")
	ok(type(rns.Gear) == "table" and type(rns.GearView) == "table", "ns.Gear and ns.GearView exist after loading")

	local okI, eI = pcall(rns.InitDB, rns)
	ok(okI, "ADDON_LOADED: ns:InitDB", eI)
	local okE, eE = pcall(rns.EnableModules, rns)
	ok(okE, "PLAYER_LOGIN: ns:EnableModules", eE)
	local gmod = rns.modules and rns.modules.gear
	ok(gmod and gmod.enabled == true, "gear module started at login")
	ok(type(ValhallaCharDB) == "table" and type(ValhallaCharDB.gear) == "table" and gmod and gmod.char == ValhallaCharDB.gear,
		"gear module's per-character table is ValhallaCharDB.gear")
	ok(type(SlashCmdList.VALHALLAGEAR) == "function", "/vgear registered at login")

	local inv = rns:GetModule("invest")
	pcall(inv.I.Start)
	W.RunTimers()
	local T = inv.I.Tabs
	ok(T.Attached(), "tabs attached to the map window")
	WorldMapFrame:Show()
	local handlerErrs = {}
	geterrorhandler = function() return function(e) handlerErrs[#handlerErrs + 1] = tostring(e) end end

	for _, look in ipairs({ "profession", "norse" }) do
		if rns.Style and rns.Style.SetLook then pcall(rns.Style.SetLook, look) end
		T.Select("invest", "list")
		local iv = T.Views().invest
		ok(iv and iv:IsShown(), look .. ": on Investments")
		local okS, eS = pcall(T.Select, "gear")
		ok(okS and T.Current() == "gear", look .. ": Investments -> Gear Tracker without error", eS)
		local gv = T.Views().gear
		ok(gv and gv:IsShown() and gv.page ~= nil and not gv.buildError, look .. ": Gear Tracker view built and shown", gv and gv.buildError)
		ok(iv and not iv:IsShown(), look .. ": Investments hidden while Gear Tracker is shown")
		local root = gv and gv.page
		if root then
			local steps = {
				{ "click Head slot", function() W.Click(root.slotButtons.head) end },
				{ "click Neck slot", function() W.Click(root.slotButtons.neck) end },
				{ "click Ring 2 slot", function() W.Click(root.slotButtons.finger2) end },
				{ "click Main Hand slot", function() W.Click(root.slotButtons.mainhand) end },
				{ "Mockup Builder sub-tab", function() W.Click(root.subButtons[2]) end },
				{ "Where to Farm sub-tab", function() W.Click(root.subButtons[3]) end },
				{ "Character Gear sub-tab", function() W.Click(root.subButtons[1]) end },
				{ "click first BiS row", function() W.Click(root.bisRows[1]) end },
				{ "row Favorite star", function() W.Click(root.bisRows[1].favBtn) end },
				{ "detail Favorite button", function() W.Click(root.detFavBtn) end },
				{ "Wowhead Link button", function() W.Click(root.detLinkBtn) end },
				{ "Class dropdown", function() W.Click(root.classDD) if root.classDD.menu.rows[2] then W.Click(root.classDD.menu.rows[2]) end end },
				{ "Spec dropdown", function() W.Click(root.specDD) if root.specDD.menu.rows[1] then W.Click(root.specDD.menu.rows[1]) end end },
				{ "BiS List dropdown", function() W.Click(root.bracketDD) if root.bracketDD.menu.rows[3] then W.Click(root.bracketDD.menu.rows[3]) end end },
				{ "refresh", function() root:Refresh() end },
			}
			for _, st in ipairs(steps) do
				local okc, ec = pcall(st[2])
				ok(okc, look .. ": " .. st[1] .. " without error", ec)
			end
			ok(root.model ~= nil and rns.Gear.modelFrameType ~= "uninitialized", look .. ": 3D preview created (" .. tostring(rns.Gear.modelFrameType) .. ")")
		end
		T.Select("invest")
		ok(iv and iv:IsShown() and gv and not gv:IsShown(), look .. ": back to Investments, Gear Tracker hidden")
		W.Click(T.Buttons()[3])
		ok(T.Current() == "gear" and gv:IsShown() and not iv:IsShown(), look .. ": clicking the Gear Tracker tab button")
	end
	local okD, eD = pcall(SlashCmdList.VALHALLAGEAR, "diag")
	ok(okD and type(ValhallaDB.gearDiag) == "table" and ValhallaDB.gearDiag.modelFrameType ~= nil, "/vgear diag saves ValhallaDB.gearDiag", eD)

	-- a Gear Tracker build error on a fresh load: Investments is hidden first, and the half-built view stays hidden
	do
		local toc = {}
		for line in io.lines("Valhalla/Valhalla.toc") do
			local f = line:gsub("%s+$", "")
			if f ~= "" and not f:match("^#") and not f:find("AllowLoadTextLocale") and not f:find("%.xml$") then toc[#toc + 1] = (f:gsub("\\", "/")) end
		end
		local fns = {}
		ValhallaDB, ValhallaCharDB, ValhallaInvestDB = nil, nil, nil
		local rns = {}
		for _, f in ipairs(toc) do
			local c = loadfile("Valhalla/" .. f)
			if c then pcall(c, "Valhalla", rns) end
			if f == "Gear/View.lua" then
				local real = rns.GearView.Build
				rns.GearView.Build = function(parent)
					real(parent)
					error("simulated build failure after the view was partly built")
				end
			end
		end
		pcall(rns.InitDB, rns)
		pcall(rns.EnableModules, rns)
		local inv = rns:GetModule("invest")
		pcall(inv.I.Start)
		W.RunTimers()
		local T = inv.I.Tabs
		WorldMapFrame:Show()
		local errs = {}
		geterrorhandler = function() return function(e) errs[#errs + 1] = tostring(e) end end
		T.Select("invest", "list")
		local iv = T.Views().invest
		local okS = pcall(T.Select, "gear")
		local gv = T.Views().gear
		ok(okS and gv ~= nil and gv.buildError ~= nil, "a Gear Tracker build error is caught and recorded", gv and gv.buildError)
		ok(#errs == 1, "the build error is reported once to the error handler", #errs)
		ok(gv and not gv:IsShown(), "the half-built Gear Tracker view stays hidden")
		ok(iv and not iv:IsShown(), "Investments is hidden even though Gear Tracker failed to build")
		local stray = 0
		for _, f in ipairs(W.frames) do
			if f._parent == gv and f:IsShown() and gv:IsShown() then stray = stray + 1 end
		end
		ok(stray == 0, "no partly built Gear Tracker pieces show over another tab")
		T.Select("invest")
		ok(iv and iv:IsShown() and (not gv or not gv:IsShown()), "Investments opens again afterwards")
	end
	ok(#handlerErrs == 0, "no errors reached the error handler", table.concat(handlerErrs, " | "))
end


--------------------------------------------------------------------------------
-- 7. (1.2.126) Phase 2: Mockup Builder, Stat Diff, Loadouts, Where to Farm, Layout bounds
--------------------------------------------------------------------------------
print("== 7. Phase 2: Mockup Builder, Where to Farm, and Check 5 layout bounds")
do
	local chunk = assert(loadfile("tests/investments/stubs.lua"))
	chunk()
	C_AddOns = C_AddOns or { GetAddOnMetadata = function() return "1.2.126" end }
	debugprofilestop = debugprofilestop or function() return 0 end
	SlashCmdList = SlashCmdList or {}
	DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME or { AddMessage = function() end }
	function UnitClass() return "Warrior", "WARRIOR" end
	function UnitLevel() return 60 end

	local slotIds = {
		HeadSlot = 1, NeckSlot = 2, ShoulderSlot = 3, BackSlot = 15, ChestSlot = 5,
		WristSlot = 9, HandsSlot = 10, WaistSlot = 6, LegsSlot = 7, FeetSlot = 8,
		Finger0Slot = 11, Finger1Slot = 12, Trinket0Slot = 13, Trinket1Slot = 14,
		MainHandSlot = 16, SecondaryHandSlot = 17, RangedSlot = 18,
		ShirtSlot = 4, TabardSlot = 19,
	}
	local eqLinks = {}
	local itemStats = {}
	local tryOnCalls = {}
	local dressCalls = 0
	function _G.GetInventorySlotInfo(n) return slotIds[n], "Interface\\Buttons\\UI-Quickslot2" end
	function _G.GetInventoryItemLink(u, sid) return u == "player" and eqLinks[sid] or nil end
	function _G.IsEquippedItem(id)
		for _, l in pairs(eqLinks) do if tonumber(l:match("item:(%d+)")) == id then return true end end
		return false
	end
	local origCreateFrame = CreateFrame
	function _G.CreateFrame(kind, name, parent, template)
		local f = origCreateFrame(kind, name, parent, template)
		if kind == "DressUpModel" or kind == "PlayerModel" then
			function f:SetUnit(u) self._unit = u end
			function f:Dress() dressCalls = dressCalls + 1 end
			if kind == "DressUpModel" then
				function f:TryOn(link) tryOnCalls[#tryOnCalls + 1] = link end
			end
		end
		function f:SetTextInsets(...) end
		function f:SetMaxLines(n) self._maxLines = n end
		function f:SetVerticalScroll(v) self._vscroll = v end
		function f:GetVerticalScroll() return self._vscroll or 0 end
		function f:GetVerticalScrollRange() return 200 end
		function f:SetScrollChild(c) self._scrollChild = c end
		function f:HighlightText() end
		return f
	end

	local toc = {}
	for line in io.lines("Valhalla/Valhalla.toc") do
		local f = line:gsub("%s+$", "")
		if f ~= "" and not f:match("^#") and not f:find("AllowLoadTextLocale") and not f:find("%.xml$") then
			toc[#toc + 1] = (f:gsub("\\", "/"))
		end
	end
	ValhallaDB, ValhallaCharDB, ValhallaInvestDB = nil, nil, nil
	local rns = {}
	for _, f in ipairs(toc) do
		local c = loadfile("Valhalla/" .. f)
		if c then pcall(c, "Valhalla", rns) end
	end
	pcall(rns.InitDB, rns)
	pcall(rns.EnableModules, rns)

	local GD = rns.GearData
	local GG = rns.Gear
	GG.SetSelection("WARRIOR", "arms", "phase1")
	local headBiS = GD.GetSlotEntries("WARRIOR", "arms", "phase1", "head")[1].id
	local neckBiS = GD.GetSlotEntries("WARRIOR", "arms", "phase1", "neck")[1].id
	local eqHeadId = 10001
	eqLinks[1] = "|cff0070dd|Hitem:" .. eqHeadId .. "::::::::60:::::::|h[Old Helm]|h|r"

	-- Mock raw item stats (C_Item.GetItemStats)
	itemStats[eqHeadId] = { ITEM_MOD_STRENGTH_SHORT = 10, ITEM_MOD_STAMINA_SHORT = 20 }
	itemStats[headBiS]  = { ITEM_MOD_STRENGTH_SHORT = 25, ITEM_MOD_STAMINA_SHORT = 15, ITEM_MOD_CRIT_RATING_SHORT = 2 }
	C_Item.GetItemStats = function(link)
		local id = tonumber(tostring(link):match("item:(%d+)"))
		return id and itemStats[id] or nil
	end
	local origGetItemCount = C_Item.GetItemCount
	local ownedBag = { [neckBiS] = 1 }
	C_Item.GetItemCount = function(id) return ownedBag[id] or 0 end

	-- 7a. Raw stat diff math
	GG.ResetMockup()
	GG.SetMockupSlot("head", headBiS)
	local diff = GD.ComputeStatDiff(GG.GetMockupSlots(), GD.GetAllEquipped())
	local byKey = {}
	for _, r in ipairs(diff.rows) do byKey[r.key] = r end
	ok(byKey.ITEM_MOD_STRENGTH_SHORT and byKey.ITEM_MOD_STRENGTH_SHORT.delta == 15, "Stat diff: Strength +15", byKey.ITEM_MOD_STRENGTH_SHORT and byKey.ITEM_MOD_STRENGTH_SHORT.delta)
	ok(byKey.ITEM_MOD_STAMINA_SHORT and byKey.ITEM_MOD_STAMINA_SHORT.delta == -5, "Stat diff: Stamina -5", byKey.ITEM_MOD_STAMINA_SHORT and byKey.ITEM_MOD_STAMINA_SHORT.delta)
	ok(byKey.ITEM_MOD_CRIT_RATING_SHORT and byKey.ITEM_MOD_CRIT_RATING_SHORT.delta == 2, "Stat diff: Crit +2", byKey.ITEM_MOD_CRIT_RATING_SHORT and byKey.ITEM_MOD_CRIT_RATING_SHORT.delta)

	-- 7b. Start from BiS, Start from equipped, Save / Load / Rename / Delete Loadouts
	GG.StartMockupFromBiS()
	ok(GG.GetMockupSlots().head == headBiS and GG.GetMockupSlots().neck == neckBiS, "StartMockupFromBiS populates tracked BiS slots")
	local lo = GG.SaveLoadout("Phase 1 Arms")
	ok(lo and lo.name == "Phase 1 Arms" and #ValhallaCharDB.gear.loadouts == 1, "SaveLoadout persists per-character loadout in ValhallaCharDB.gear.loadouts")
	ok(GG.RenameLoadout(lo.id, "Arms Raid Set") and ValhallaCharDB.gear.loadouts[1].name == "Arms Raid Set", "RenameLoadout updates saved loadout name")
	GG.StartMockupFromEquipped()
	ok(next(GG.GetMockupSlots()) == nil, "StartMockupFromEquipped clears mockup overrides")
	GG.LoadLoadout(lo.id)
	ok(GG.GetMockupSlots().head == headBiS, "LoadLoadout restores saved mockup slots")
	ok(GG.DeleteLoadout(lo.id) and #ValhallaCharDB.gear.loadouts == 0, "DeleteLoadout removes loadout")

	-- 7c. Where to Farm grouping & Hide owned filter
	GG.ToggleFavorite(neckBiS, "neck")
	local farmBoth = GD.BuildFarmChecklist("WARRIOR", "arms", "phase1", "both", false, GG.GetFavorites(), GD.GetAllEquipped())
	ok(farmBoth.summary.total >= 10 and farmBoth.summary.owned >= 1 and farmBoth.summary.missing >= 1,
		"Where to Farm summary counts tracked/owned/missing",
		string.format("tot=%d eq=%d own=%d miss=%d", farmBoth.summary.total, farmBoth.summary.equipped, farmBoth.summary.owned, farmBoth.summary.missing))
	local totalBuckets = #farmBoth.buckets.instances + #farmBoth.buckets.vendors + #farmBoth.buckets.crafted + #farmBoth.buckets.other
	ok(totalBuckets >= 2, "Where to Farm groups items across source categories", totalBuckets)

	local farmHidden = GD.BuildFarmChecklist("WARRIOR", "arms", "phase1", "both", true, GG.GetFavorites(), GD.GetAllEquipped())
	local shownWithHide = 0
	for _, b in pairs(farmHidden.buckets) do
		for _, g in ipairs(b) do shownWithHide = shownWithHide + #g.items end
	end
	ok(shownWithHide == farmHidden.summary.missing, "Hide owned shows only missing items", shownWithHide .. " vs " .. farmHidden.summary.missing)

	local farmFavOnly = GD.BuildFarmChecklist("WARRIOR", "arms", "phase1", "favorites", false, GG.GetFavorites(), GD.GetAllEquipped())
	ok(farmFavOnly.summary.total == 1, "Favorites only filter includes only favorited items", farmFavOnly.summary.total)

	-- 7d. Full UI interactions: Try on in Mockup, Mockup Builder UI, Where to Farm UI, and Layout bounds
	local inv = rns:GetModule("invest")
	pcall(inv.I.Start)
	W.RunTimers()
	local T = inv.I.Tabs
	WorldMapFrame:Show()
	T.Select("gear")
	local gv = T.Views().gear
	local root = gv and gv.page
	ok(root ~= nil, "Gear Tracker root built")

	-- Layout bounds checks (Check 5 fixes):
	-- subBar top = -10, height = 28 -> ends at -38; content top = -50 -> 12px clear gap (no border overlap!)
	local subTop = root.subBar._points[1][3]
	local subH = root.subBar:GetHeight()
	local contentTop = root.content._points[1][3]
	ok(math.abs(contentTop) >= math.abs(subTop) + subH + 10,
		"Check 5 layout: >=10px clear gap between sub-tab bar and content frames",
		string.format("subEnd=%d contentTop=%d", math.abs(subTop) + subH, math.abs(contentTop)))
	-- Check sub-tab buttons do not overlap each other horizontally
	local b1x = root.subButtons[1]._points[1][2]
	local b2x = root.subButtons[2]._points[1][2]
	local b3x = root.subButtons[3]._points[1][2]
	local bw = root.subButtons[1]:GetWidth()
	ok(b2x >= b1x + bw + 8 and b3x >= b2x + bw + 8,
		"Check 5 layout: sub-tab buttons spaced with >=8px non-overlapping gaps",
		string.format("x=%d,%d,%d w=%d", b1x, b2x, b3x, bw))
	-- Bottom-right eqCard height >= 120 and farmCard leaves >=10px gap above eqCard
	local eqH = root.eqCard:GetHeight()
	local farmBot = root.farmCard._points[3][5]
	ok(eqH >= 120 and farmBot >= eqH + 10,
		"Check 5 layout: bottom-right Equipped/Legend card expanded with >=10px gap below Farm card",
		string.format("eqH=%d farmBot=%d", eqH, farmBot))

	-- Click "Try on in Mockup" from Character Gear -> slots item & switches to Mockup Builder
	tryOnCalls = {}
	dressCalls = 0
	W.Click(root.detTryBtn)
	ok(root.activeSub == "mockup" and root.subViews.mockup:IsShown(), "Try on in Mockup switches to Mockup Builder sub-tab")
	ok(dressCalls >= 1 and #tryOnCalls >= 1, "Mockup Builder calls Dress() and TryOn() on 3D character model", string.format("dress=%d tryOn=%d", dressCalls, #tryOnCalls))

	local mp = root.subViews.mockup
	W.Click(mp.fromBisBtn)
	ok(GG.GetMockupSlots().head == headBiS, "Mockup Builder 'Start from BiS list' button works")
	W.Click(mp.clearSlotBtn)
	ok(GG.GetMockupSlots()[mp.selectedSlot] == nil, "Mockup Builder 'Use equipped' clears selected slot")
	W.Click(mp.fromEqBtn)
	ok(next(GG.GetMockupSlots()) == nil, "Mockup Builder 'Start from equipped' clears mockup")

	-- Switch to Where to Farm sub-tab & toggle Hide owned
	W.Click(root.subButtons[3])
	local fp = root.subViews.farm
	ok(root.activeSub == "farm" and fp and fp:IsShown(), "Where to Farm sub-tab builds and renders cleanly")
	W.Click(fp.hideOwnedBtn)
	ok(GG.GetFarmHideOwned() == true, "Where to Farm 'Hide owned' toggles state")
	W.Click(fp.hideOwnedBtn)
	ok(GG.GetFarmHideOwned() == false, "Where to Farm 'Hide owned' toggles back off")

	C_Item.GetItemCount = origGetItemCount
end

--------------------------------------------------------------------------------
-- 8. (1.2.127) Tier 0 (Dungeon Set 1) and Tier 0.5 (Dungeon Set 2) dropdown options,
--    set-aware labels, and the scrollable missing-items list
--------------------------------------------------------------------------------
print("== 8. (1.2.127) Tier 0 / Tier 0.5 sets, labels, scrollable missing list")
do
	-- section 7 rebound these lookups to its own tables; point them at this section's tables
	local eq8, bag8 = {}, {}
	_G.GetInventoryItemLink = function(u, sid) return u == "player" and eq8[sid] or nil end
	_G.IsEquippedItem = function(id)
		for _, l in pairs(eq8) do if tonumber(l:match("item:(%d+)")) == id then return true end end
		return false
	end
	C_Item.GetItemCount = function(id) return bag8[id] or 0 end
	local S = ns.GearSets
	ok(type(S) == "table" and type(S.T0) == "table" and type(S.T05) == "table", "ns.GearSets loaded from Data/Forever/GearSets.lua")
	local toc = ReadFile("Valhalla/Valhalla.toc")
	local pB = toc:find("Data\\Forever\\GearBiS.lua", 1, true)
	local pS = toc:find("Data\\Forever\\GearSets.lua", 1, true)
	local pD = toc:find("Gear\\Data.lua", 1, true)
	ok(pB and pS and pD and pB < pS and pS < pD, "TOC loads GearSets.lua right after GearBiS.lua and before Gear/Data.lua")
	local order = table.concat(bis.BRACKET_ORDER, ",")
	ok(order == "phase1,preraid,tier05,tier0,level30", "dropdown order: Phase 1, Pre-raid, Tier 0.5, Tier 0, Level 30", order)
	ok(bis.BRACKET_LABELS.tier0 == "Tier 0 (Dungeon Set 1)" and bis.BRACKET_LABELS.tier05 == "Tier 0.5 (Dungeon Set 2)",
		"dropdown labels: 'Tier 0 (Dungeon Set 1)' and 'Tier 0.5 (Dungeon Set 2)'")

	local SET_SLOTS = { head = true, shoulder = true, chest = true, wrist = true, hands = true, waist = true, legs = true, feet = true }
	local t0Sets = { DRUID = 185, HUNTER = 186, MAGE = 181, PALADIN = 188, PRIEST = 182, ROGUE = 184, SHAMAN = 187, WARLOCK = 183, WARRIOR = 189 }
	local t05Sets = { DRUID = 1667, HUNTER = 1669, MAGE = 1671, PALADIN = 1673, PRIEST = 1675, ROGUE = 1676, SHAMAN = 1679, WARLOCK = 1681, WARRIOR = 1778 }
	local expectVariant = {
		DRUID = { balance = 226773, restoration = 226786, ["feral-dps"] = 226792, ["feral-tank"] = 226801 },
		PALADIN = { retribution = 226976, holy = 226981, protection = 226989 },
		SHAMAN = { elemental = 227002, restoration = 227013, enhancement = 227021 },
		PRIEST = { discipline = 226947, holy = 226947, shadow = 226957 },
		WARRIOR = { arms = 226860, fury = 226860, protection = 226869 },
	}
	local generic = {}
	for _, id in ipairs({ 226815,226816,226817,226818,226819,226820,226821,226822, 226897,226898,226899,226900,226901,226902,226903,226904,
		226937,226938,226939,226940,226941,226942,226943,226944, 226993,226994,226995,226996,226997,226998,226999,227000,
		226961,226962,226963,226964,226965,226966,226967,226968, 226845,226846,226847,226848,226849,226850,226851,226852,
		227033,227034,227035,227036,227037,227038,227039,227040, 226873,226874,226875,226876,226877,226878,226879,226880,
		226921,226922,226923,226924,226925,226926,226927,226928 }) do generic[id] = true end

	local classes, specs = 0, 0
	local badT0, badT05, badMeta, badSrc, badBracket, genericUsed, classicUsed, badOther = 0, 0, 0, 0, 0, 0, 0, 0
	local t0Names = {}
	for _, cls in ipairs(bis.CLASS_ORDER) do
		classes = classes + 1
		ok(S.T0[cls] and S.T0[cls].set == t0Sets[cls], cls .. " Tier 0 set id " .. tostring(t0Sets[cls]), S.T0[cls] and S.T0[cls].set)
		ok(S.T05[cls] and S.T05[cls].set == t05Sets[cls], cls .. " Tier 0.5 Forever set id " .. tostring(t05Sets[cls]), S.T05[cls] and S.T05[cls].set)
		for _, sp in ipairs(D.GetSpecsForClass(cls)) do
			specs = specs + 1
			local brs = {}
			for _, b in ipairs(D.GetBracketsForSpec(cls, sp.key)) do brs[#brs + 1] = b.key end
			if table.concat(brs, ",") ~= "phase1,preraid,tier05,tier0,level30" then badBracket = badBracket + 1 end
			for _, br in ipairs({ "tier0", "tier05" }) do
				local n = 0
				for _, s in ipairs(D.SLOTS) do
					local e = D.GetSlotEntries(cls, sp.key, br, s.key)
					if s.tracked and SET_SLOTS[s.key] then
						n = n + 1
						if #e < 1 then if br == "tier0" then badT0 = badT0 + 1 else badT05 = badT05 + 1 end end
						for i, en in ipairs(e) do
							local m = bis.ITEMS[en.id]
							if not m or not m.n or m.n == "" or not m.ic or m.ic == "" or not m.q or not m.il then badMeta = badMeta + 1 end
							if not en.s or en.s == "" then badSrc = badSrc + 1 end
							if generic[en.id] then genericUsed = genericUsed + 1 end
							if en.id >= 21994 and en.id <= 22113 then classicUsed = classicUsed + 1 end
							if i == 1 and en.r ~= (br == "tier0" and "Tier 0" or "Tier 0.5") then badOther = badOther + 1 end
							if i > 1 and en.r ~= "Other spec" then badOther = badOther + 1 end
						end
						if br == "tier0" and #e ~= 1 then badT0 = badT0 + 1 end
					elseif #e > 0 then
						if br == "tier0" then badT0 = badT0 + 1 else badT05 = badT05 + 1 end
					end
				end
				if n ~= 8 then if br == "tier0" then badT0 = badT0 + 1 else badT05 = badT05 + 1 end end
			end
			local want = expectVariant[cls] and expectVariant[cls][sp.key]
			if want then
				local e = D.GetSlotEntries(cls, sp.key, "tier05", "head")
				ok(e[1] and e[1].id == want, cls .. " " .. sp.key .. ": Tier 0.5 head is the spec-matched piece " .. want, e[1] and e[1].id)
			end
		end
	end
	ok(classes == 9 and specs == 28, "checked all 9 classes / 28 specs", classes .. "/" .. specs)
	ok(badBracket == 0, "every spec offers both Tier 0 and Tier 0.5 in the dropdown", badBracket)
	ok(badT0 == 0, "Tier 0: exactly 8 pieces (Head, Shoulders, Chest, Wrist, Hands, Waist, Legs, Feet) for every spec; other slots empty", badT0)
	ok(badT05 == 0, "Tier 0.5: exactly 8 slots for every spec; other slots empty", badT05)
	ok(badMeta == 0, "every set piece has name, icon, quality and item level metadata", badMeta)
	ok(badSrc == 0, "every set piece has a source", badSrc)
	ok(badOther == 0, "first entry is the set piece (rank Tier 0 / Tier 0.5); later entries are 'Other spec' variants", badOther)
	ok(genericUsed == 0, "unused generic set-block item IDs are left out", genericUsed)
	ok(classicUsed == 0, "unused classic Tier 0.5 item IDs (21994-22113) are left out", classicUsed)

	-- Tier 0 sources: boss + dungeon + BoE/BoP from the Forever guide
	local drHead = D.GetSlotEntries("DRUID", "balance", "tier0", "head")[1]
	ok(drHead.s == "BoP: Darkmaster Gandling (Scholomance)" and drHead.c == "dungeon", "Tier 0 head source: BoP Darkmaster Gandling (Scholomance)", drHead.s)
	local drWaist = D.GetSlotEntries("DRUID", "balance", "tier0", "waist")[1]
	ok(drWaist.s == "BoE: Trash (Blackrock Spire / Scholomance)" and drWaist.bind == "BoE", "Tier 0 belt source: BoE trash drop", drWaist.s)
	local wlHands = D.GetSlotEntries("WARLOCK", "affliction", "tier0", "hands")[1]
	ok(wlHands.s == "BoE: Trash (Scholomance)", "Warlock Tier 0 gloves: BoE trash drop in Scholomance", wlHands.s)
	-- Tier 0.5 sources: quest chain stage
	local fh = D.GetSlotEntries("DRUID", "feral-dps", "tier05", "wrist")[1]
	ok(fh.s:find("Part 1: Wrists", 1, true) and fh.s:find("Deliana (Ironforge) or Mokvar (Orgrimmar)", 1, true) and fh.c == "quest",
		"Tier 0.5 wrist source: quest chain Part 1 from Deliana or Mokvar", fh.s)
	local fc = D.GetSlotEntries("DRUID", "feral-dps", "tier05", "chest")[1]
	ok(fc.s:find("Part 4: Helm and Chest", 1, true) ~= nil, "Tier 0.5 chest source: quest chain Part 4", fc.s)
	local dr05 = D.GetSlotEntries("DRUID", "balance", "tier05", "hands")
	ok(#dr05 == 4 and dr05[1].r == "Tier 0.5", "Option A: Druid Balance hands lists the spec-matched piece first, then 3 other spec variants", #dr05)
	local pal05 = D.GetSlotEntries("PALADIN", "holy", "tier05", "head")
	ok(#pal05 == 3, "Option A: Paladin Holy head lists the Holy piece plus Retribution and Protection variants", #pal05)
	local hu05 = D.GetSlotEntries("HUNTER", "survival", "tier05", "head")
	ok(#hu05 == 1, "Hunter Tier 0.5 has a single variant", #hu05)

	-- Status: set pieces count as the target piece
	eq8, bag8 = {}, {}
	local eqMap = D.GetAllEquipped()
	local st = D.ComputeSlotStatus("DRUID", "feral-dps", "tier05", "head", {}, eqMap)
	ok(st.status == "missing", "Tier 0.5 head not owned -> missing", st.status)
	eq8[1] = "|cffa335ee|Hitem:226792::::::::60:::::::|h[Feralheart Cap]|h|r"
	eqMap = D.GetAllEquipped()
	st = D.ComputeSlotStatus("DRUID", "feral-dps", "tier05", "head", {}, eqMap)
	ok(st.status == "bis_equipped", "Tier 0.5 spec-matched head equipped -> equipped", st.status)
	eq8[1] = "|cffa335ee|Hitem:226801::::::::60:::::::|h[Feralheart Faceguard]|h|r"
	eqMap = D.GetAllEquipped()
	st = D.ComputeSlotStatus("DRUID", "feral-dps", "tier05", "head", {}, eqMap)
	ok(st.status == "upgrade_available", "Tier 0.5 other-spec head equipped -> upgrade available", st.status)
	eq8 = {}
	bag8[16720] = 1
	eqMap = D.GetAllEquipped()
	st = D.ComputeSlotStatus("DRUID", "feral-dps", "tier0", "head", {}, eqMap)
	ok(st.status == "upgrade_available", "Tier 0 head in bags -> upgrade available", st.status)
	bag8[16720] = 0

	eqMap = D.GetAllEquipped()
	local prog0 = D.ComputeProgress("DRUID", "feral-dps", "tier0", {}, eqMap)
	ok(prog0.totalSlots == 8 and prog0.equippedBiS == 0 and prog0.missingCount == 8, "Tier 0 progress: 0 / 8 set pieces, 8 missing",
		string.format("%d/%d missing=%d", prog0.equippedBiS, prog0.totalSlots, prog0.missingCount))
	local prog5 = D.ComputeProgress("DRUID", "feral-dps", "tier05", {}, eqMap)
	ok(prog5.totalSlots == 8 and prog5.missingCount == 8 and prog5.missingList[1].entry.id == 226792, "Tier 0.5 progress: 8 missing, first is the spec-matched head",
		string.format("total=%d missing=%d", prog5.totalSlots, prog5.missingCount))

	-- Where to Farm and Mockup Builder slot search on set brackets
	for _, br in ipairs({ "tier0", "tier05" }) do
		local farm = D.BuildFarmChecklist("PALADIN", "holy", br, "both", false, {}, eqMap)
		ok(farm.summary.total == 8 and farm.summary.missing == 8, "BuildFarmChecklist " .. br .. ": 8 set pieces tracked", farm.summary.total)
		local n = 0
		for _, bucket in pairs(farm.buckets) do for _, g in ipairs(bucket) do n = n + #g.items end end
		ok(n == 8, "BuildFarmChecklist " .. br .. ": all 8 pieces grouped", n)
	end
	local farmBis = D.BuildFarmChecklist("PALADIN", "holy", "tier05", "bis", false, {}, eqMap)
	ok(farmBis.summary.total == 8, "BuildFarmChecklist tier05 with 'BiS only' filter still lists the 8 set pieces", farmBis.summary.total)
	local cands = D.SearchSlotItems("PALADIN", "holy", "tier05", "head", "bis", "", {}, eqMap)
	ok(#cands == 1 and cands[1].id == 226981, "Mockup Builder 'BiS' pill on tier05 shows the spec-matched set piece", #cands)
	local alts = D.SearchSlotItems("PALADIN", "holy", "tier05", "head", "alt", "", {}, eqMap)
	ok(#alts == 2, "Mockup Builder 'Alts' pill on tier05 shows the other spec variants", #alts)
	local cands0 = D.SearchSlotItems("PALADIN", "holy", "tier0", "head", "bis", "", {}, eqMap)
	ok(#cands0 == 1 and cands0[1].id == 16727, "Mockup Builder 'BiS' pill on tier0 shows the Tier 0 piece", #cands0)

	-- View: labels, dropdown, scrollable missing list
	eq8, bag8 = {}, {}
	G.DB().favorites = {}
	LoadAddonFile("Valhalla/Gear/Phase2Views.lua")
	local host = MakeWidget("Frame", "GearTestHost127")
	local v = ns.GearView.Build(host)
	ok(v.missScroll and v.missScroll._kind == "ScrollFrame" and v.missScroll._wheel == true and v.missScroll._scrollChild == v.missChild,
		"missing-items list is a mouse-wheel ScrollFrame")
	ok(v.missScroll._parent == v.leftPanel, "missing-items scroll frame sits inside the left column")

	G.SetSelection("DRUID", "feral-dps", "preraid")
	v:Refresh()
	local shown = 0
	for _, r in ipairs(v.missRows) do if r:IsShown() then shown = shown + 1 end end
	local pre = D.ComputeProgress("DRUID", "feral-dps", "preraid", {}, D.GetAllEquipped())
	ok(pre.missingCount > 6 and shown == pre.missingCount, "Pre-raid Druid Feral DPS: all missing items rendered (more than the old 6-row limit)", shown .. "/" .. pre.missingCount)
	local handsIdx
	for i, m in ipairs(pre.missingList) do if m.slotKey == "hands" then handsIdx = i end end
	ok(handsIdx and handsIdx > 6 and v.missRows[handsIdx]:IsShown() and v.missRows[handsIdx].name:GetText():find("Theramore Gloves", 1, true) ~= nil,
		"Theramore Gloves (hands, missing row " .. tostring(handsIdx) .. ") is shown in the scrollable list", handsIdx)
	ok(v.missTitle:GetText() == "BiS Items Still Missing", "BiS bracket heading: 'BiS Items Still Missing'", v.missTitle:GetText())
	ok(v.progText:GetText():find("BiS items equipped", 1, true) ~= nil, "BiS bracket progress: 'BiS items equipped'", v.progText:GetText())
	v.missRows[handsIdx]:GetScript("OnClick")(v.missRows[handsIdx])
	ok(v.selectedSlot == "hands" and v.selectedItemID == pre.missingList[handsIdx].entry.id, "clicking a scrolled missing row jumps to that slot and item")
	local wheel = v.missScroll:GetScript("OnMouseWheel")
	ok(type(wheel) == "function", "missing list handles the mouse wheel")
	wheel(v.missScroll, -1)
	ok((v.missScroll:GetVerticalScroll() or 0) > 0, "mouse wheel scrolls the missing list down", v.missScroll:GetVerticalScroll())
	wheel(v.missScroll, 1)
	ok((v.missScroll:GetVerticalScroll() or 0) == 0, "mouse wheel scrolls the missing list back up")

	G.SetSelection("DRUID", "feral-dps", "tier05")
	v:Refresh()
	ok(G.GetSelection() == "DRUID" and select(3, G.GetSelection()) == "tier05", "Tier 0.5 selection persists")
	ok(v.bracketDD.text:GetText() == "Tier 0.5 (Dungeon Set 2)", "Character Gear dropdown shows 'Tier 0.5 (Dungeon Set 2)'", v.bracketDD.text:GetText())
	ok(v.missTitle:GetText() == "Set Items Still Missing", "Tier 0.5 heading: 'Set Items Still Missing'", v.missTitle:GetText())
	ok(v.progText:GetText() == "0 / 8 set pieces equipped", "Tier 0.5 progress: '0 / 8 set pieces equipped'", v.progText:GetText())
	shown = 0
	for _, r in ipairs(v.missRows) do if r:IsShown() then shown = shown + 1 end end
	ok(shown == 8, "Tier 0.5: all 8 missing set pieces listed", shown)
	v.slotButtons.head:GetScript("OnClick")(v.slotButtons.head)
	ok(v.bisRows[1]:IsShown() and v.bisRows[1].rank:GetText() == "Tier 0.5" and v.bisRows[2]:IsShown() and v.bisRows[2].rank:GetText() == "Other spec",
		"Tier 0.5 head slot lists the spec-matched piece then other spec variants")
	ok(v.eqStatus:GetText() == "Status: Set piece not owned", "Tier 0.5 slot status text: 'Status: Set piece not owned'", v.eqStatus:GetText())
	v.slotButtons.neck:GetScript("OnClick")(v.slotButtons.neck)
	ok(v.emptySlotNote:IsShown() and v.emptySlotNote:GetText():find("Not part of this set", 1, true) ~= nil, "neck slot on a set bracket says it is not part of the set", v.emptySlotNote:GetText())

	eq8[1] = "|cffa335ee|Hitem:226792::::::::60:::::::|h[Feralheart Cap]|h|r"
	v:Refresh()
	ok(v.progText:GetText() == "1 / 8 set pieces equipped", "Tier 0.5 progress counts the equipped set piece", v.progText:GetText())
	v.slotButtons.head:GetScript("OnClick")(v.slotButtons.head)
	ok(v.eqStatus:GetText() == "Status: Set piece equipped", "Tier 0.5 slot status text: 'Status: Set piece equipped'", v.eqStatus:GetText())
	eq8 = {}

	G.SetSelection("DRUID", "feral-dps", "tier0")
	v:Refresh()
	ok(v.bracketDD.text:GetText() == "Tier 0 (Dungeon Set 1)", "Character Gear dropdown shows 'Tier 0 (Dungeon Set 1)'", v.bracketDD.text:GetText())
	ok(v.progText:GetText() == "0 / 8 set pieces equipped" and v.missTitle:GetText() == "Set Items Still Missing", "Tier 0 labels: set pieces equipped / Set Items Still Missing")

	-- Mockup Builder follows the set selection
	ns.Gear.StartMockupFromBiS()
	local mk = ns.Gear.GetMockupSlots()
	local mkN = 0
	for _ in pairs(mk) do mkN = mkN + 1 end
	ok(mk.head == 16720 and mkN == 8, "Mockup Builder 'Start from BiS list' on Tier 0 fills the 8 Wildheart pieces", tostring(mk.head) .. "/" .. mkN)
	G.SetSelection("DRUID", "feral-dps", "tier05")
	ns.Gear.StartMockupFromBiS()
	mk = ns.Gear.GetMockupSlots()
	ok(mk.head == 226792 and mk.hands == 226793, "Mockup Builder 'Start from BiS list' on Tier 0.5 fills the spec-matched Feral DPS pieces", tostring(mk.head))
	ns.Gear.StartMockupFromEquipped()

	-- Where to Farm dropdown follows too
	v.subButtons[3]:GetScript("OnClick")(v.subButtons[3])
	local fp = v.subViews.farm
	fp:Refresh()
	ok(fp.bracketDD and fp.bracketDD.text and fp.bracketDD.text:GetText() == "Tier 0.5 (Dungeon Set 2)", "Where to Farm dropdown shows the Tier 0.5 option", fp.bracketDD and fp.bracketDD.text and fp.bracketDD.text:GetText())
	v.subButtons[1]:GetScript("OnClick")(v.subButtons[1])
	G.SetSelection("WARRIOR", "arms", "phase1")
end


--------------------------------------------------------------------------------
-- 9. (1.2.128) Raid Tier 1.0 sets, item tooltip lines, tooltip settings
--------------------------------------------------------------------------------
print("== 9. (1.2.128) Raid Tier 1.0 sets, item tooltip lines, tooltip settings")
do
	local chunk = assert(loadfile("tests/investments/stubs.lua"))
	chunk()
	C_AddOns = C_AddOns or { GetAddOnMetadata = function() return "1.2.128" end }
	debugprofilestop = debugprofilestop or function() return 0 end
	SlashCmdList = SlashCmdList or {}
	DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME or { AddMessage = function() end }
	local playerClass = "DRUID"
	function UnitClass() return playerClass:sub(1, 1) .. playerClass:sub(2):lower(), playerClass end
	function UnitLevel() return 60 end

	-- tooltip stubs: lines, item, name
	local function SetupTip(tip, name)
		tip._name = name
		tip._lines = {}
		function tip:GetName() return self._name end
		function tip:NumLines() return #self._lines end
		function tip:AddLine(text, r, g, b) self._lines[#self._lines + 1] = { text = text, r = r, g = g, b = b } end
		function tip:ClearLines() self._lines = {} end
		function tip:SetItem(id) self._item = id end
		function tip:GetItem() return self._item and "item", "item:" .. self._item end
	end
	GameTooltip = GameTooltip or W.NewFrame("GameTooltip")
	ItemRefTooltip = W.NewFrame("ItemRefTooltip")
	SetupTip(GameTooltip, "GameTooltip")
	SetupTip(ItemRefTooltip, "ItemRefTooltip")
	local otherTip = W.NewFrame("OtherTip")
	SetupTip(otherTip, "OtherTip")
	local postCalls = {}
	TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn) postCalls[#postCalls + 1] = { kind = kind, fn = fn } end }
	Enum = Enum or {}
	Enum.TooltipDataType = Enum.TooltipDataType or { Item = 0 }

	tinsert = tinsert or table.insert
	bit = bit or { band = function(a, b) return 0 end, bor = function(a, b) return 0 end }
	StaticPopupDialogs = StaticPopupDialogs or {}
	local toc = {}
	for line in io.lines("Valhalla/Valhalla.toc") do
		local f = line:gsub("%s+$", "")
		if f ~= "" and not f:match("^#") and not f:find("AllowLoadTextLocale") and not f:find("%.xml$") then toc[#toc + 1] = (f:gsub("\\", "/")) end
	end
	local rns, errs = {}, {}
	for _, f in ipairs(toc) do
		local c, e = loadfile("Valhalla/" .. f)
		if not c then errs[#errs + 1] = f .. ": " .. tostring(e)
		else local good, err = pcall(c, "Valhalla", rns); if not good then errs[#errs + 1] = f .. ": " .. tostring(err) end end
	end
	ok(#errs == 0, "full TOC load order runs without error (with Gear/Tooltip.lua)", table.concat(errs, " | "))
	local tocSrc = ReadFile("Valhalla/Valhalla.toc")
	local pC, pT, pV = tocSrc:find("Gear\\Core.lua", 1, true), tocSrc:find("Gear\\Tooltip.lua", 1, true), tocSrc:find("Gear\\View.lua", 1, true)
	ok(pC and pT and pV and pC < pT and pT < pV, "TOC loads Gear\\Tooltip.lua right after Gear\\Core.lua")
	ok(tocSrc:find("## Version: 1.2.132", 1, true) ~= nil, "TOC version is 1.2.131")
	ok(ReadFile("Valhalla/Data/Forever/Changelog.lua"):find('version = "1.2.128"', 1, true) ~= nil, "changelog has 1.2.128")
	pcall(rns.InitDB, rns)
	pcall(rns.EnableModules, rns)
	local TT = rns.GearTooltip
	ok(type(TT) == "table", "ns.GearTooltip exists after loading")

	-- hook registration
	local gearCalls = 0
	for _, pc in ipairs(postCalls) do if pc.fn == TT.OnItem then gearCalls = gearCalls + 1 end end
	ok(TT.hooked == "processor" and gearCalls == 1, "TooltipDataProcessor post-call registered once for items at login", TT.hooked .. " " .. gearCalls)
	TT.Hook()
	local again = 0
	for _, pc in ipairs(postCalls) do if pc.fn == TT.OnItem then again = again + 1 end end
	ok(again == 1, "calling Hook() again does not register a second post-call")

	-- T1 data
	local S, G = rns.GearSets, rns.GearBiS
	ok(type(S.T1) == "table" and type(S.T1_SPEC_VARIANT) == "table", "GearSets has T1 and T1_SPEC_VARIANT")
	ok(type(S.T0) == "table" and type(S.T05) == "table" and S.T0.DRUID and S.T0.DRUID.set == 185 and S.T05.DRUID and S.T05.DRUID.set == 1667,
		"T0 and T0.5 data still intact")
	local expect = {
		DRUID = { balance = { 2114, 280998 }, restoration = { 2112, 280977 }, ["feral-dps"] = { 2115, 280992 }, ["feral-tank"] = { 2113, 280986 } },
		HUNTER = { ["beast-mastery"] = { 2101, 280898 }, marksmanship = { 2101, 280898 }, survival = { 2101, 280898 } },
		MAGE = { arcane = { 2098, 280455 }, fire = { 2098, 280455 }, frost = { 2098, 280455 } },
		PALADIN = { retribution = { 2106, 280930 }, holy = { 2107, 280936 }, protection = { 2108, 280937 } },
		PRIEST = { discipline = { 2104, 280918 }, holy = { 2104, 280918 }, shadow = { 2105, 280924 } },
		ROGUE = { assassination = { 2099, 280877 }, combat = { 2099, 280877 }, subtlety = { 2099, 280877 } },
		SHAMAN = { elemental = { 2111, 280963 }, restoration = { 2109, 280951 }, enhancement = { 2110, 280957 } },
		WARLOCK = { affliction = { 2100, 280887 }, demonology = { 2100, 280887 }, destruction = { 2100, 280887 } },
		WARRIOR = { arms = { 2102, 280904 }, fury = { 2102, 280904 }, protection = { 2103, 280910 } },
	}
	local names = { [2114] = "Grovekeeper Eclipse", [2112] = "Grovekeeper Raiment", [2115] = "Grovekeeper Ferocity", [2113] = "Grovekeeper Rage",
		[2101] = "Wildstalker Armor", [2098] = "Manaflare Regalia", [2106] = "Justice Battlegear", [2107] = "Justice Armor", [2108] = "Justice Battleplate",
		[2104] = "Vestments of Conviction", [2105] = "Raiments of Conviction", [2099] = "Grimstitch Armor", [2111] = "The Spiritcaller's Storm",
		[2109] = "The Spiritcaller", [2110] = "The Spiritcaller's Rage", [2100] = "Demonheart Raiment", [2102] = "Battlegear of Glory", [2103] = "Battleplate of Glory" }
	local T1S = { "head", "shoulder", "chest", "hands", "legs", "feet" }
	local nCls, nSpec, bad = 0, 0, {}
	local allIds = {}
	for _, cls in ipairs(G.CLASS_ORDER) do
		nCls = nCls + 1
		local t1 = S.T1[cls]
		if not t1 then bad[#bad + 1] = cls .. " missing" end
		for _, sp in ipairs(rns.GearData.GetSpecsForClass(cls)) do
			nSpec = nSpec + 1
			local vk = S.T1_SPEC_VARIANT[cls] and S.T1_SPEC_VARIANT[cls][sp.key]
			local v = vk and t1 and t1.variants[vk]
			local ex = expect[cls][sp.key]
			if not (v and ex and v.set == ex[1] and v.pieces.head == ex[2] and v.name == names[ex[1]]) then
				bad[#bad + 1] = cls .. "/" .. sp.key .. " -> " .. tostring(v and v.set) .. "/" .. tostring(v and v.pieces.head)
			end
			local n = 0
			for _, sl in ipairs(T1S) do
				local id = v and v.pieces[sl]
				if id then
					n = n + 1
					allIds[id] = true
					local m = G.ITEMS[id]
					if not (m and m.n and m.q and m.ic and m.il) then bad[#bad + 1] = "meta " .. tostring(id) end
				end
			end
			if n ~= 6 then bad[#bad + 1] = cls .. "/" .. sp.key .. " pieces " .. n end
			for sl in pairs(v and v.pieces or {}) do
				local known = false
				for _, k in ipairs(T1S) do if k == sl then known = true end end
				if not known then bad[#bad + 1] = "slot " .. tostring(sl) end
			end
		end
	end
	local nIds = 0
	for _ in pairs(allIds) do nIds = nIds + 1 end
	ok(nCls == 9 and nSpec == 28, "T1 checked for 9 classes and 28 specs", nCls .. "/" .. nSpec)
	ok(#bad == 0, "T1 set IDs, head pieces, set names, 6 pieces each and full metadata match Wowhead Forever", table.concat(bad, "; "))
	ok(nIds == 108, "T1 has 108 distinct pieces (18 sets x 6)", nIds)

	-- index
	local idx = TT.BuildIndex()
	ok(type(idx) == "table" and TT.indexCount > 1000, "tooltip index built lazily", TT.indexCount)
	ok(TT.BuildIndex() == idx, "index built once and reused")
	local function Texts(id)
		local out = {}
		for _, l in ipairs(TT.Lines(id)) do out[#out + 1] = l.text end
		return out
	end
	local function Has(id, text)
		for _, t in ipairs(Texts(id)) do if t == text then return true end end
		return false
	end
	local function Dump(id) return table.concat(Texts(id), " | ") end

	-- defaults
	ValhallaCharDB.gear.tooltip = nil
	local db = TT.DB()
	ok(db.enabled == true and db.rankMode == "bis", "defaults: enabled, BiS & Alt BiS only (Option A)")
	ok(db.brackets.phase1 == true and db.brackets.preraid == true and db.brackets.level30 == false, "defaults: Phase 1 and Pre-raid on, Level 30 off")
	ok(db.tiers.t0 and db.tiers.t05 and db.tiers.t1, "defaults: Dungeon T0, Dungeon T0.5 and Raid T1.0 on")
	ok(db.showOtherClasses == false, "default: other classes off")
	local _, curSpec = rns.Gear.GetSelection()
	local nOwn = 0
	for _ in pairs(db.ownSpecs) do nOwn = nOwn + 1 end
	ok(nOwn == 1 and db.ownSpecs[curSpec] == true, "default own specs: the current Gear Tracker spec only", curSpec)

	-- formatting: druid player, select feral-dps
	rns.Gear.SetSelection("DRUID", "feral-dps", "preraid")
	ValhallaCharDB.gear.tooltip = nil
	TT.DB()
	ok(TT.DB().ownSpecs["feral-dps"] == true, "default own spec follows the Gear Tracker spec (Feral DPS)")
	ok(Has(16720, "T0 item: Druid (Wildheart)"), "T0 line: T0 item: Druid (Wildheart)", Dump(16720))
	ok(Has(226792, "T0.5 item: Druid Feral DPS"), "T0.5 line: T0.5 item: Druid Feral DPS", Dump(226792))
	ok(not Has(226773, "T0.5 item: Druid Balance"), "another spec's T0.5 piece hidden while only Feral DPS is chosen", Dump(226773))
	ok(Has(280992, "T1.0 item: Druid Feral DPS"), "T1.0 line: T1.0 item: Druid Feral DPS", Dump(280992))
	ok(Has(280986, "T1.0 item: Druid Feral DPS") == false, "Feral Tank T1 piece not shown for Feral DPS only", Dump(280986))

	-- multi-spec own class: Feral DPS + Balance
	TT.SetOwnSpec("balance", true)
	ok(Has(226773, "T0.5 item: Druid Balance"), "multi-spec: Balance T0.5 piece shown after checking Balance", Dump(226773))
	ok(Has(280998, "T1.0 item: Druid Balance"), "multi-spec: T1.0 item: Druid Balance", Dump(280998))
	ok(Has(226792, "T0.5 item: Druid Feral DPS"), "multi-spec: Feral DPS still shown")

	-- find a BiS item for druid feral-dps in phase1 and one that is Alt BiS
	local function FindEntry(cls, spec, br, rank)
		local b = G.SPECS[cls][spec].brackets[br]
		for _, list in pairs(b or {}) do for _, e in ipairs(list) do if e.r == rank then return e.id end end end
	end
	local bisId = FindEntry("DRUID", "feral-dps", "phase1", "BiS")
	local found = false
	for _, t in ipairs(Texts(bisId)) do if t:match("^BiS item: Druid Feral DPS %(") then found = true end end
	ok(found, "BiS line: BiS item: Druid Feral DPS (...)", Dump(bisId))
	local altId
	for _, br in ipairs({ "phase1", "preraid" }) do
		local b = G.SPECS.DRUID["feral-dps"].brackets[br]
		for _, list in pairs(b or {}) do for _, e in ipairs(list) do
			if e.r == "Alt BiS" and not altId then
				for _, t in ipairs(Texts(e.id)) do if t:match("^Alt BiS item: Druid Feral DPS") then altId = e.id end end
			end
		end end
	end
	ok(altId ~= nil, "Alt BiS line: Alt BiS item: Druid Feral DPS (...)", altId and Dump(altId))

	-- merged brackets: item that is BiS for the same spec in phase1 and preraid
	local merged
	local p1 = {}
	for _, list in pairs(G.SPECS.DRUID["feral-dps"].brackets.phase1) do for _, e in ipairs(list) do if e.r == "BiS" then p1[e.id] = true end end end
	for _, list in pairs(G.SPECS.DRUID["feral-dps"].brackets.preraid) do for _, e in ipairs(list) do if e.r == "BiS" and p1[e.id] then merged = merged or e.id end end end
	if merged then
		ok(Has(merged, "BiS item: Druid Feral DPS (Phase 1, Pre-raid)"), "brackets merged on one line: (Phase 1, Pre-raid)", Dump(merged))
	else
		ok(true, "no Druid Feral DPS item is BiS in both Phase 1 and Pre-raid (merge checked below)")
	end
	-- generic merge check across all specs
	local mergeOk, mergeSeen = true, 0
	for _, cls in ipairs(G.CLASS_ORDER) do
		for _, sp in ipairs(rns.GearData.GetSpecsForClass(cls)) do
			local seen = {}
			for _, br in ipairs({ "phase1", "preraid" }) do
				for _, list in pairs(G.SPECS[cls][sp.key].brackets[br] or {}) do for _, e in ipairs(list) do
					if e.r == "BiS" then seen[e.id] = seen[e.id] or {}; seen[e.id][br] = true end
				end end
			end
			for id, brs in pairs(seen) do
				if brs.phase1 and brs.preraid and mergeSeen < 40 then
					mergeSeen = mergeSeen + 1
					local want = "BiS item: " .. G.CLASS_LABELS[cls] .. " " .. sp.label .. " (Phase 1, Pre-raid)"
					local sv = TT.DB().ownSpecs
					-- temporarily show every spec of own? use other classes toggle instead
					TT.Set("showOtherClasses", true)
					TT.SetAllOtherClasses(true)
					for _, s2 in ipairs(rns.GearData.GetSpecsForClass("DRUID")) do TT.SetOwnSpec(s2.key, true) end
					if not Has(id, want) then mergeOk = false; print("   merge miss", id, want, Dump(id)) end
				end
			end
		end
	end
	ok(mergeOk and mergeSeen > 0, "merged bracket lines verified for " .. mergeSeen .. " items across classes")

	-- other classes
	TT.Set("showOtherClasses", false)
	local hunterBis = FindEntry("HUNTER", "beast-mastery", "phase1", "BiS")
	local otherShown = false
	for _, t in ipairs(Texts(hunterBis)) do if t:find("Hunter", 1, true) then otherShown = true end end
	ok(not otherShown, "other classes off: no Hunter lines on a Druid", Dump(hunterBis))
	TT.Set("showOtherClasses", true)
	otherShown = false
	for _, t in ipairs(Texts(hunterBis)) do if t:find("Hunter", 1, true) then otherShown = true end end
	ok(otherShown, "other classes on: Hunter lines appear", Dump(hunterBis))
	ok(Has(16677, "T0 item: Hunter (Beaststalker)"), "T0 line for Hunter: T0 item: Hunter (Beaststalker)", Dump(16677))
	ok(Has(226887, "T0.5 item: Hunter"), "single-set class T0.5 line: T0.5 item: Hunter", Dump(226887))
	ok(Has(280898, "T1.0 item: Hunter"), "single-set class T1.0 line: T1.0 item: Hunter", Dump(280898))
	TT.SetOtherClass("HUNTER", false)
	otherShown = false
	for _, t in ipairs(Texts(hunterBis)) do if t:find("Hunter", 1, true) then otherShown = true end end
	ok(not otherShown and not Has(16677, "T0 item: Hunter (Beaststalker)"), "per-class filter: Hunter unticked hides Hunter lines", Dump(hunterBis))
	TT.SetAllOtherClasses(false)
	local anyOther = false
	for _, c in pairs(TT.DB().otherClasses) do if c then anyOther = true end end
	ok(not anyOther, "None button clears every other class")
	TT.SetAllOtherClasses(true)
	local allOther = true
	for _, c in ipairs(G.CLASS_ORDER) do if c ~= "DRUID" and TT.DB().otherClasses[c] ~= true then allOther = false end end
	ok(allOther, "All button ticks every other class")

	-- rank filtering
	TT.Set("rankMode", "bis")
	local lower
	for _, list in pairs(G.SPECS.DRUID["feral-dps"].brackets.phase1) do for _, e in ipairs(list) do
		if e.r ~= "BiS" and e.r ~= "Alt BiS" and not lower then lower = e end
	end end
	if lower then
		local shownLower = false
		for _, t in ipairs(Texts(lower.id)) do if t:sub(1, #lower.r + 6) == lower.r .. " item:" then shownLower = true end end
		ok(not shownLower, "Option A: lower rank '" .. lower.r .. "' not shown in BiS & Alt BiS only", Dump(lower.id))
		TT.Set("rankMode", "all")
		shownLower = false
		for _, t in ipairs(Texts(lower.id)) do if t:find(lower.r .. " item: Druid", 1, true) then shownLower = true end end
		ok(shownLower, "All listed ranks: '" .. lower.r .. "' shown", Dump(lower.id))
		TT.Set("rankMode", "bis")
	end

	-- bracket toggles
	TT.SetBracket("phase1", false)
	TT.SetBracket("preraid", false)
	local bisLines = 0
	for _, t in ipairs(Texts(bisId)) do if t:find("BiS item:", 1, true) then bisLines = bisLines + 1 end end
	ok(bisLines == 0, "Phase 1 and Pre-raid off: no BiS lines", Dump(bisId))
	TT.SetBracket("phase1", true)
	TT.SetBracket("preraid", true)
	TT.SetBracket("level30", true)
	ok(TT.DB().brackets.level30 == true, "Level 30 bracket can be turned on")
	TT.SetBracket("level30", false)

	-- tier toggles
	TT.SetTier("t0", false)
	ok(#Texts(16720) == 0 or not Has(16720, "T0 item: Druid (Wildheart)"), "Dungeon T0 off: no T0 line", Dump(16720))
	TT.SetTier("t0", true)
	TT.SetTier("t05", false)
	ok(not Has(226792, "T0.5 item: Druid Feral DPS"), "Dungeon T0.5 off: no T0.5 line", Dump(226792))
	TT.SetTier("t05", true)
	TT.SetTier("t1", false)
	ok(not Has(280992, "T1.0 item: Druid Feral DPS"), "Raid T1.0 off: no T1.0 line", Dump(280992))
	TT.SetTier("t1", true)

	-- master toggle
	TT.Set("enabled", false)
	ok(#TT.Lines(16720) == 0 and #TT.Lines(bisId) == 0, "master toggle off: no lines")
	TT.Set("enabled", true)

	-- persistence
	ok(ValhallaCharDB.gear.tooltip == TT.DB(), "settings live in ValhallaCharDB.gear.tooltip")
	TT.SetOwnSpec("balance", true)
	ok(ValhallaCharDB.gear.tooltip.ownSpecs.balance == true and ValhallaCharDB.gear.tooltip.rankMode == "bis", "changes saved in ValhallaCharDB.gear.tooltip")
	SlashCmdList.VALHALLAGEAR("diag")
	ok(type(ValhallaDB.gearDiag.tooltip) == "table" and ValhallaDB.gearDiag.tooltip.rankMode == "bis" and ValhallaDB.gearDiag.tooltip.tiers.t1 == true,
		"/vgear diag snapshot includes tooltip settings")

	-- tooltip pass, duplicate guard, ignored frames
	local function LinesOf(tip) local o = {} for _, l in ipairs(tip._lines) do o[#o + 1] = l.text end return table.concat(o, " | ") end
	GameTooltip:ClearLines()
	GameTooltip:AddLine("Wildheart Cowl")
	GameTooltip:SetItem(16720)
	TT.OnItem(GameTooltip, { id = 16720 })
	local after1 = #GameTooltip._lines
	ok(after1 >= 2 and LinesOf(GameTooltip):find("T0 item: Druid (Wildheart)", 1, true) ~= nil, "hover adds the T0 line to GameTooltip", LinesOf(GameTooltip))
	TT.OnItem(GameTooltip, { id = 16720 })
	ok(#GameTooltip._lines == after1, "same tooltip pass again: no duplicate lines", LinesOf(GameTooltip))
	GameTooltip:ClearLines()
	GameTooltip:AddLine("Wildheart Cowl")
	TT.OnItem(GameTooltip, { id = 16720 })
	ok(#GameTooltip._lines == after1, "tooltip rebuilt for the same item: lines added again once", LinesOf(GameTooltip))
	ItemRefTooltip:ClearLines()
	ItemRefTooltip:AddLine("Wildheart Cowl")
	TT.OnItem(ItemRefTooltip, { id = 16720 })
	ok(#ItemRefTooltip._lines == 2, "chat link tooltip (ItemRefTooltip) gets the line", LinesOf(ItemRefTooltip))
	otherTip:ClearLines()
	TT.OnItem(otherTip, { id = 16720 })
	ok(#otherTip._lines == 0, "other tooltip frames are ignored")
	GameTooltip:ClearLines()
	GameTooltip:SetItem(6948)
	TT.OnItem(GameTooltip, { id = 6948 })
	ok(#GameTooltip._lines == 0, "an item on no list gets no lines")
	local colored = false
	GameTooltip:ClearLines()
	TT.OnItem(GameTooltip, { id = 16720 })
	for _, l in ipairs(GameTooltip._lines) do if l.text:find("T0 item", 1, true) and l.r and l.g and l.b then colored = true end end
	ok(colored, "tooltip lines carry a color")

	-- fallback hook when TooltipDataProcessor is missing
	do
		local saved = TooltipDataProcessor
		TooltipDataProcessor = nil
		TT.hooked = nil
		local hooksBefore = #(GameTooltip._hooks and GameTooltip._hooks.OnTooltipSetItem or {})
		TT.Hook()
		local hooksAfter = #(GameTooltip._hooks and GameTooltip._hooks.OnTooltipSetItem or {})
		ok(TT.hooked == "script" and hooksAfter == hooksBefore + 1, "fallback: OnTooltipSetItem hook on GameTooltip", tostring(TT.hooked))
		TooltipDataProcessor = saved
		TT.hooked = "processor"
	end

	-- settings UI and jump button
	local inv = rns:GetModule("invest")
	pcall(inv.I.Start)
	W.RunTimers()
	local Tabs = inv.I.Tabs
	WorldMapFrame:Show()
	local okS, eS = pcall(Tabs.Select, "settings")
	local sv = Tabs.Views().settings
	local page = sv and (sv.page or sv)
	ok(okS and page ~= nil, "Settings tab opens", eS)
	print("DBG", sv and sv.buildError, tostring(page), tostring(page and page.gearTooltip), tostring(page and page.key), tostring(sv and sv.page))
	local ui = page and page.gearTooltip
	ok(ui ~= nil and page.gearTooltipSection ~= nil, "Settings has the Item Tooltips - BiS & Tier Sets section")
	print("DBG2", tostring(page.gearTooltipSection), okC, eC, tostring(ui.ownSpecs.restoration))
	ok(ui and ui.enabled and ui.rankMode and ui.brackets.phase1 and ui.brackets.level30 and ui.tiers.t0 and ui.tiers.t05 and ui.tiers.t1,
		"section has master, rank, BiS list and tier set controls")
	local ownCount = 0
	for _ in pairs(ui and ui.ownSpecs or {}) do ownCount = ownCount + 1 end
	ok(ownCount == 4, "Your Class Specs lists all 4 Druid specs", ownCount)
	local ocCount = 0
	for _ in pairs(ui and ui.otherClasses or {}) do ocCount = ocCount + 1 end
	ok(ocCount == 8 and ui.allBtn and ui.noneBtn, "Other Classes has 8 class boxes plus All / None", ocCount)
	if ui then
		TT.SetOwnSpec("restoration", false); local okC, eC = pcall(W.Click, ui.ownSpecs.restoration); print("BEFORE", before, "after", TT.DB().ownSpecs.restoration, "ok", okC, "alpha", ui.ownSpecs.restoration.GetAlpha and ui.ownSpecs.restoration:GetAlpha())
		ok(okC and TT.DB().ownSpecs.restoration == true, "clicking a spec box saves it", eC)
		pcall(W.Click, ui.noneBtn)
		ok(TT.DB().otherClasses.MAGE == false, "None button works from the UI")
		pcall(W.Click, ui.allBtn)
		ok(TT.DB().otherClasses.MAGE == true, "All button works from the UI")
	end
	pcall(Tabs.Select, "gear")
	local gv = Tabs.Views().gear
	local root = gv and gv.page
	ok(root and root.tooltipSettingsBtn ~= nil, "Gear Tracker has the Tooltip Settings button")
	if root and root.tooltipSettingsBtn then
		local okJ, eJ = pcall(W.Click, root.tooltipSettingsBtn)
		ok(okJ and Tabs.Current() == "settings", "Tooltip Settings button opens the Settings tab", eJ)
		local pg = Tabs.Views().settings
		pg = pg and (pg.page or pg)
		ok(pg and (pg.scroll or 0) >= 0, "Settings scrolled toward the Item Tooltips section", pg and pg.scroll)
	end

	-- guardrails
	for _, f in ipairs({ "Gear/Tooltip.lua", "Gear/Core.lua", "Gear/View.lua", "Investments/Views.lua", "Data/Forever/GearSets.lua" }) do
		local src = ReadFile("Valhalla/" .. f)
		ok(src and not src:lower():find("paper doll", 1, true) and not src:find("SetSelectedQuest", 1, true) and not src:find("SelectQuestLogEntry", 1, true),
			f .. ": no forbidden phrase or quest selection call")
	end
end


--------------------------------------------------------------------------------
-- 10. (1.2.129) Shift-click item linking into chat across Gear Tracker
--------------------------------------------------------------------------------
print("== 10. (1.2.129) Shift-click item linking into chat across Gear Tracker")
do
	local chunk = assert(loadfile("tests/investments/stubs.lua"))
	chunk()
	C_AddOns = C_AddOns or { GetAddOnMetadata = function() return "1.2.131" end }
	debugprofilestop = debugprofilestop or function() return 0 end
	SlashCmdList = SlashCmdList or {}
	DEFAULT_CHAT_FRAME = DEFAULT_CHAT_FRAME or { AddMessage = function() end }
	tinsert = tinsert or table.insert
	bit = bit or { band = function() return 0 end, bor = function() return 0 end }
	StaticPopupDialogs = StaticPopupDialogs or {}
	function UnitClass() return "Druid", "DRUID" end
	function UnitLevel() return 60 end

	-- chat link capture
	local shift, chatOpen, inserted, handled = false, true, {}, {}
	IsShiftKeyDown = function() return shift end
	IsModifiedClick = function(action) return action == "CHATLINK" and shift end
	ChatFrameUtil = { InsertLink = function(link) if chatOpen then inserted[#inserted + 1] = link; return true end return false end }
	ChatEdit_InsertLink = nil
	HandleModifiedItemClick = function(link) handled[#handled + 1] = link; return false end
	local function Reset() inserted, handled = {}, {} end

	-- equipped gear: head slot has Wildheart Cowl
	local eqLinks = { [1] = "|cffa335ee|Hitem:16720::::::::60:::::|h[Wildheart Cowl]|h|r" }
	GetInventoryItemLink = function(u, sid) return u == "player" and eqLinks[sid] or nil end
	IsEquippedItem = function(id)
		for _, l in pairs(eqLinks) do if tonumber(l:match("item:(%d+)")) == id then return true end end
		return false
	end
	local names = { [16720] = { "Wildheart Cowl", 3 }, [226792] = { "Feralheart Cap", 4 } }
	C_Item = C_Item or {}
	local uncached = {}
	C_Item.GetItemInfo = function(x)
		local id = tonumber(x) or (type(x) == "string" and tonumber(x:match("item:(%d+)")))
		if not id or uncached[id] or id == 999999999 then return nil end
		local m = names[id]
		local q = m and m[2] or 3
		local hex = ({ [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee" })[q]
		return (m and m[1]) or ("Item " .. id), "|c" .. hex .. "|Hitem:" .. id .. "::::::::60:::::|h[" .. ((m and m[1]) or ("Item " .. id)) .. "]|h|r", q, 60
	end
	GetItemInfo = C_Item.GetItemInfo

	local toc = {}
	for line in io.lines("Valhalla/Valhalla.toc") do
		local f = line:gsub("%s+$", "")
		if f ~= "" and not f:match("^#") and not f:find("AllowLoadTextLocale") and not f:find("%.xml$") then toc[#toc + 1] = (f:gsub("\\", "/")) end
	end
	local rns, errs = {}, {}
	for _, f in ipairs(toc) do
		local c, e = loadfile("Valhalla/" .. f)
		if not c then errs[#errs + 1] = f .. ": " .. tostring(e)
		else local good, err = pcall(c, "Valhalla", rns); if not good then errs[#errs + 1] = f .. ": " .. tostring(err) end end
	end
	ok(#errs == 0, "full TOC load order runs without error", table.concat(errs, " | "))
	ok(ReadFile("Valhalla/Valhalla.toc"):find("## Version: 1.2.132", 1, true) ~= nil, "TOC version is 1.2.131")
	ok(ReadFile("Valhalla/Data/Forever/Changelog.lua"):find('version = "1.2.129"', 1, true) ~= nil, "changelog has 1.2.129")
	pcall(rns.InitDB, rns)
	pcall(rns.EnableModules, rns)
	local D = rns.GearData
	ok(type(D.GetItemChatLink) == "function" and type(D.HandleItemModifiedClick) == "function", "D.GetItemChatLink and D.HandleItemModifiedClick exist")

	-- GetItemChatLink
	local fb = "|cffa335ee|Hitem:16720::::::::60:::::|h[Wildheart Cowl]|h|r"
	ok(D.GetItemChatLink(16720, fb) == fb, "GetItemChatLink uses a valid fallback hyperlink first")
	local live = D.GetItemChatLink(16720, "item:16720")
	ok(type(live) == "string" and live:find("|Hitem:16720", 1, true) ~= nil, "GetItemChatLink ignores a non-hyperlink fallback and uses the live item link", live)
	uncached[226792] = true
	local built = D.GetItemChatLink(226792)
	local meta = rns.GearBiS.ITEMS[226792]
	local hex = ({ [0] = "ff9d9d9d", [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd", [4] = "ffa335ee", [5] = "ffff8000" })[meta.q]
	ok(built == "|c" .. hex .. "|Hitem:226792::::::::|h[" .. meta.n .. "]|h|r", "GetItemChatLink builds a quality-colored link from bundled data for an uncached item", built)
	ok(D.GetItemChatLink(999999999) == nil, "GetItemChatLink returns nil for an unknown uncached item")
	ok(D.LINK_QUALITY_HEX[0] == "ff9d9d9d" and D.LINK_QUALITY_HEX[1] == "ffffffff" and D.LINK_QUALITY_HEX[2] == "ff1eff00"
		and D.LINK_QUALITY_HEX[3] == "ff0070dd" and D.LINK_QUALITY_HEX[4] == "ffa335ee" and D.LINK_QUALITY_HEX[5] == "ffff8000",
		"standard WoW quality colors 0..5")

	-- HandleItemModifiedClick
	shift = false; chatOpen = true; Reset()
	ok(D.HandleItemModifiedClick(16720) == false and #inserted == 0, "no Shift: returns false and inserts nothing")
	shift = true; Reset()
	ok(D.HandleItemModifiedClick(16720) == true and #inserted == 1 and inserted[1]:find("|Hitem:16720", 1, true) ~= nil,
		"Shift with chat open: link inserted, returns true", inserted[1])
	chatOpen = false; Reset()
	local okClosed, resClosed = pcall(D.HandleItemModifiedClick, 16720)
	ok(okClosed and resClosed == true and #inserted == 0 and #handled == 1, "Shift with chat closed: no crash, falls back to HandleModifiedItemClick, still returns true", resClosed)
	Reset()
	local okUnk, resUnk = pcall(D.HandleItemModifiedClick, 999999999)
	ok(okUnk and resUnk == true and #handled == 0, "Shift on an item with no link: no crash, returns true so nothing is selected", resUnk)
	chatOpen = true; shift = false

	-- Links.lua compatibility: the Valhalla box hook sits on the same InsertLink the helper calls
	local linksSrc = ReadFile("Valhalla/Links.lua")
	ok(linksSrc and linksSrc:find('hooksecurefunc(_G.ChatFrameUtil, "InsertLink"', 1, true) ~= nil, "Links.lua post-hooks ChatFrameUtil.InsertLink, so focused Valhalla boxes get the link too")

	-- UI wiring
	local inv = rns:GetModule("invest")
	pcall(inv.I.Start)
	W.RunTimers()
	local Tabs = inv.I.Tabs
	WorldMapFrame:Show()
	local okG, eG = pcall(Tabs.Select, "gear")
	local gv = Tabs.Views().gear
	local root = gv and gv.page
	ok(okG and root ~= nil, "Gear Tracker opens", eG)
	rns.Gear.SetSelection("DRUID", "feral-dps", "preraid")
	root:Refresh()

	local function Click(f) return pcall(W.Click, f) end

	-- 1. BiS / set slot table rows
	local bisRow
	for _, r in ipairs(root.bisRows or {}) do if r:IsShown() and r.entryID or (r:IsShown() and r.itemID) then bisRow = r break end end
	if not bisRow then for _, r in ipairs(root.bisRows or {}) do if r:IsShown() then bisRow = r break end end end
	ok(bisRow ~= nil, "a BiS list row is shown")
	if bisRow then
		root.selectedItemID = nil
		shift = false; Reset(); Click(bisRow)
		local normalSel = root.selectedItemID
		ok(normalSel ~= nil and #inserted == 0, "BiS row normal click selects the item, no link", normalSel)
		root.selectedItemID = nil
		shift = true; Reset(); Click(bisRow)
		ok(#inserted == 1 and root.selectedItemID == nil, "BiS row Shift-click links the item and does not select it", (#inserted) .. "/" .. tostring(root.selectedItemID))
		shift = false
	end

	-- 2. missing rows
	local missRow
	for _, r in ipairs(root.missRows or {}) do if r:IsShown() then missRow = r break end end
	ok(missRow ~= nil, "a missing-items row is shown")
	if missRow then
		root.selectedItemID = nil
		shift = false; Reset(); Click(missRow)
		ok(root.selectedItemID ~= nil and #inserted == 0, "missing row normal click jumps to the item", root.selectedItemID)
		root.selectedItemID = nil
		shift = true; Reset(); Click(missRow)
		ok(#inserted == 1 and root.selectedItemID == nil, "missing row Shift-click links the item and does not jump", (#inserted) .. "/" .. tostring(root.selectedItemID))
		shift = false
	end

	-- 3. equipped slot buttons
	local head = root.slotButtons and root.slotButtons.head
	ok(head ~= nil, "equipped Head slot button exists")
	if head then
		root.selectedSlot = "legs"
		shift = false; Reset(); Click(head)
		ok(root.selectedSlot == "head" and #inserted == 0, "slot button normal click selects the slot", root.selectedSlot)
		root.selectedSlot = "legs"
		shift = true; Reset(); Click(head)
		ok(#inserted == 1 and inserted[1] == eqLinks[1] and root.selectedSlot == "legs", "slot button Shift-click links the equipped item and keeps the selection", tostring(inserted[1]) .. "/" .. tostring(root.selectedSlot))
		local hands = root.slotButtons.hands
		root.selectedSlot = "legs"
		Reset(); Click(hands)
		ok(#inserted == 0 and root.selectedSlot == "hands", "Shift-click on an empty equipped slot links nothing and selects the slot as usual", root.selectedSlot)
		shift = false
	end

	-- 4 + 5. Mockup Builder
	root.SelectSub("mockup")
	local mk = root.subViews and root.subViews.mockup
	ok(mk ~= nil, "Mockup Builder opens")
	if mk then
		local srow
		for _, r in ipairs(mk.searchRows or mk.candidateRows or mk.candRows or {}) do if r:IsShown() then srow = r break end end
		if not srow then
			local namesFound = {}
			for k, v in pairs(mk) do if type(v) == "table" and type(k) == "string" and k:lower():find("row") then namesFound[#namesFound + 1] = k end end
			print("   mockup row tables: " .. table.concat(namesFound, ", "))
		end
		mk._testSearchRow = srow
		local mslot = mk.slotButtons and (mk.slotButtons.head or mk.slotButtons.hands)
		ok(mslot ~= nil, "Mockup Builder slot button exists")
		if mslot then
			rns.Gear.SetMockupSlot(mslot.slotKey, 226792)
			mk:Refresh()
			mk.selectedSlot = "legs"
			shift = false; Reset(); Click(mslot)
			ok(mk.selectedSlot == mslot.slotKey and #inserted == 0, "Mockup slot normal click selects the slot", mk.selectedSlot)
			mk.selectedSlot = "legs"
			shift = true; Reset(); Click(mslot)
			ok(#inserted == 1 and inserted[1]:find("|Hitem:226792", 1, true) ~= nil and mk.selectedSlot == "legs",
				"Mockup slot Shift-click links the mockup item (uncached: built link) and keeps the selection", tostring(inserted[1]) .. "/" .. tostring(mk.selectedSlot))
			rns.Gear.ClearMockupSlot(mslot.slotKey)
			mk:Refresh()
			if mslot.slotKey == "head" then
				Reset(); Click(mslot)
				ok(#inserted == 1 and inserted[1] == eqLinks[1], "Mockup slot Shift-click with no mockup item links the equipped item", inserted[1])
			end
			shift = false
		end
	end

	-- 6. Where to Farm
	root.SelectSub("farm")
	local farm = root.subViews and root.subViews.farm
	ok(farm ~= nil, "Where to Farm opens")
	if farm then
		local frow
		local lists = {}
		for k, v in pairs(farm) do if type(v) == "table" and type(k) == "string" then lists[#lists + 1] = k end end
		local function Scan(tbl, depth)
			if depth > 3 or frow then return end
			for _, v in pairs(tbl) do
				if type(v) == "table" then
					if v.itemID and v.GetScript and v:GetScript("OnClick") and v.IsShown and v:IsShown() then frow = v; return end
				end
			end
			for _, v in pairs(tbl) do if type(v) == "table" and v ~= farm then Scan(v, depth + 1) end end
		end
		for _, col in ipairs({ farm.leftCol, farm.rightCol }) do
			for _, r in ipairs((col and col.lines) or {}) do
				if not frow and r:IsShown() and r.icon and r.icon:IsShown() and r:GetScript("OnClick") then frow = r end
			end
		end
		if not frow then print("   farm tables: " .. table.concat(lists, ", ")) end
		ok(frow ~= nil, "a Where to Farm item row is shown")
		if frow then
			root.selectedItemID = nil
			shift = false; Reset(); Click(frow)
			ok(root.activeSub == "gear" and root.selectedItemID ~= nil and #inserted == 0, "farm row normal click jumps to Character Gear", tostring(root.activeSub) .. "/" .. tostring(root.selectedItemID))
			root.SelectSub("farm")
			root.selectedItemID = nil
			shift = true; Reset(); Click(frow)
			ok(#inserted == 1 and root.activeSub == "farm" and root.selectedItemID == nil, "farm row Shift-click links the item and stays on Where to Farm", (#inserted) .. "/" .. tostring(root.activeSub))
			shift = false
		end
	end

	-- Mockup Builder search result rows
	root.SelectSub("mockup")
	if mk then
		local crow
		for _, r in ipairs(mk.candRows or {}) do if r:IsShown() then crow = r break end end
		ok(crow ~= nil, "a Mockup Builder search result row is shown", mk.candRows and #mk.candRows)
		if crow then
			mk.selectedCandidateID = nil
			shift = false; Reset(); Click(crow)
			ok(mk.selectedCandidateID ~= nil and #inserted == 0, "search row normal click selects the candidate", mk.selectedCandidateID)
			mk.selectedCandidateID = nil
			shift = true; Reset(); Click(crow)
			ok(#inserted == 1 and mk.selectedCandidateID == nil, "search row Shift-click links the item and does not select it", (#inserted) .. "/" .. tostring(mk.selectedCandidateID))
			shift = false
		end
	end

	for _, f in ipairs({ "Gear/Data.lua", "Gear/View.lua", "Gear/Phase2Views.lua" }) do
		local src = ReadFile("Valhalla/" .. f)
		ok(src and not src:lower():find("paper doll", 1, true) and not src:find("SetSelectedQuest", 1, true) and not src:find("SelectQuestLogEntry", 1, true),
			f .. ": no forbidden phrase or quest selection call")
	end
end


--------------------------------------------------------------------------------
-- 11. (1.2.131) BiS Slot Completeness Guard
-- 1.2.129 and earlier dropped whole guide sections because the importer did not
-- recognise headings such as "Offhands", "Off-Hands", "Main-Hand Weapons" and
-- "Ranged Weapons". Frost Mage lost its off-hand options. This guard fails if any
-- spec loses a slot again, or if weapons land in the wrong slot.
--------------------------------------------------------------------------------
print("== 11. (1.2.131) BiS Slot Completeness Guard")
do
	local nsG = LoadAddon and nil
	local G = nil
	do
		local env = setmetatable({}, { __index = _G })
		local ns2 = {}
		local chunk = assert(loadfile("Valhalla/Data/Forever/GearBiS.lua"))
		setfenv(chunk, env)
		chunk("Valhalla", ns2)
		G = ns2.GearBiS
	end
	ok(G and G.SPECS and G.ITEMS, "GearBiS data loads for the completeness guard")

	local CORE = { "head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet", "finger1", "trinket1", "mainhand" }
	-- Specs whose Wowhead Forever guide lists only two-handed weapons and has no off-hand section.
	local TWO_HAND_ONLY = {
		["DRUID/feral-dps"] = "Feral DPS uses two-handed weapons only",
		["DRUID/feral-tank"] = "Feral tank uses two-handed weapons only",
		["PALADIN/retribution"] = "Retribution uses two-handed weapons only",
		["WARRIOR/arms"] = "Arms uses two-handed weapons only",
		["SHAMAN/enhancement"] = "Enhancement guide lists two-handed weapons only",
		["HUNTER/beast-mastery"] = "Hunter guide lists no off-hand",
		["HUNTER/marksmanship"] = "Hunter guide lists no off-hand",
		["HUNTER/survival"] = "Hunter guide lists no off-hand",
	}
	local specCount = 0
	local coreMiss, ohMiss, rgMiss = {}, {}, {}
	for _, c in ipairs(G.CLASS_ORDER) do
		local keys = {}
		for k in pairs(G.SPECS[c]) do keys[#keys + 1] = k end
		table.sort(keys)
		for _, sk in ipairs(keys) do
			specCount = specCount + 1
			local id = c .. "/" .. sk
			for _, b in ipairs({ "preraid", "phase1" }) do
				local br = G.SPECS[c][sk].brackets[b]
				for _, s in ipairs(CORE) do
					if not (br and br[s] and #br[s] > 0) then coreMiss[#coreMiss + 1] = id .. " " .. b .. " " .. s end
				end
				-- ring 2 / trinket 2 are covered by the paired-slot fallback to ring 1 / trinket 1
				if not TWO_HAND_ONLY[id] and not (br and br.offhand and #br.offhand > 0) then
					ohMiss[#ohMiss + 1] = id .. " " .. b
				end
				if not (br and br.ranged and #br.ranged > 0) then rgMiss[#rgMiss + 1] = id .. " " .. b end
			end
		end
	end
	ok(specCount == 28, "guard covers all 28 specs", specCount)
	ok(#coreMiss == 0, "every spec has the core armor, jewelry, trinket and main-hand slots in Pre-raid and Phase 1 BiS", table.concat(coreMiss, ", "))
	ok(#ohMiss == 0, "every spec that can use an off-hand has off-hand options in Pre-raid and Phase 1 BiS", table.concat(ohMiss, ", "))
	ok(#rgMiss == 0, "every spec has ranged / wand / relic options in Pre-raid and Phase 1 BiS", table.concat(rgMiss, ", "))

	-- Frost Mage specifically (the reported bug)
	local frost = G.SPECS.MAGE.frost.brackets
	local function ids(l) local t = {} for _, e in ipairs(l or {}) do t[e.id] = true end return t end
	local fp, f1 = ids(frost.preraid.offhand), ids(frost.phase1.offhand)
	ok(fp[19310] and fp[19315] and fp[18316] and fp[22253] and fp[221344], "Frost Mage Pre-raid off-hand lists Tome of the Ice Lord and its alternatives")
	ok(f1[17067] and f1[19310] and f1[22253], "Frost Mage Phase 1 off-hand lists Ancient Cornerstone Grimoire, Tome of the Ice Lord and Tome of the Lost")
	ok(frost.phase1.offhand[1] and frost.phase1.offhand[1].id == 17067, "Frost Mage Phase 1 off-hand starts with the raid BiS Ancient Cornerstone Grimoire")

	-- Every referenced item has metadata
	local badMeta, noSource, refs = {}, {}, 0
	local seen = {}
	for _, c in ipairs(G.CLASS_ORDER) do
		for sk, sp in pairs(G.SPECS[c]) do
			for b, br in pairs(sp.brackets) do
				for s, l in pairs(br) do
					for _, e in ipairs(l) do
						refs = refs + 1
						local m = G.ITEMS[e.id]
						if not m or type(m.n) ~= "string" or m.n == "" or type(m.q) ~= "number" or m.q < 0 or m.q > 5 or type(m.ic) ~= "string" then
							if not seen[e.id] then badMeta[#badMeta + 1] = tostring(e.id) end
							seen[e.id] = true
						end
						if b ~= "level30" and (s == "offhand" or s == "ranged") and (type(e.s) ~= "string" or e.s == "") then
							noSource[#noSource + 1] = c .. "/" .. sk .. " " .. b .. " " .. s .. " " .. tostring(e.id)
						end
					end
				end
			end
		end
	end
	ok(refs > 5000, "guard scanned all BiS entries", refs)
	ok(#badMeta == 0, "every BiS item ID has a name, quality and icon in GearBiS.ITEMS", table.concat(badMeta, ", "))
	-- Entries with no source text fall back to the item's Wowhead drop info; require that fallback to exist.
	local noFallback = {}
	for _, x in ipairs(noSource) do
		local id = tonumber(x:match("(%d+)$"))
		local m = id and G.ITEMS[id]
		if not (m and (m.b or m.d)) then noFallback[#noFallback + 1] = x end
	end
	ok(#noFallback == 0, "every Pre-raid and Phase 1 off-hand and ranged entry has a source, or item drop info to show instead", table.concat(noFallback, ", "))

	-- Weapons must not sit in the wrong slot
	local rangedIds, weaponIds = {}, {}
	for _, c in ipairs(G.CLASS_ORDER) do
		for sk, sp in pairs(G.SPECS[c]) do
			for b, br in pairs(sp.brackets) do
				if b ~= "level30" then
					for _, e in ipairs(br.ranged or {}) do rangedIds[e.id] = true end
					for _, s in ipairs({ "mainhand", "offhand" }) do
						for _, e in ipairs(br[s] or {}) do weaponIds[e.id] = true end
					end
				end
			end
		end
	end
	local mhBad, handsBad = {}, {}
	for _, c in ipairs(G.CLASS_ORDER) do
		for sk, sp in pairs(G.SPECS[c]) do
			for b, br in pairs(sp.brackets) do
				if b ~= "level30" then
					for _, e in ipairs(br.mainhand or {}) do
						if rangedIds[e.id] and not weaponIds[e.id] then mhBad[#mhBad + 1] = c .. "/" .. sk .. " " .. b .. " " .. e.id end
					end
					for _, e in ipairs(br.hands or {}) do
						if weaponIds[e.id] or rangedIds[e.id] then handsBad[#handsBad + 1] = c .. "/" .. sk .. " " .. b .. " " .. e.id end
					end
				end
			end
		end
	end
	ok(#mhBad == 0, "no ranged weapon is listed under Main Hand", table.concat(mhBad, ", "))
	ok(#handsBad == 0, "no weapon or off-hand is listed under Hands", table.concat(handsBad, ", "))

	-- Tooltip index picks up the restored off-hand and ranged items automatically
	local tns = {}
	for line in io.lines("Valhalla/Valhalla.toc") do
		local f = line:gsub("%s+$", "")
		if f ~= "" and not f:match("^#") and not f:find("AllowLoadTextLocale") and not f:find("%.xml$") then
			local c = loadfile("Valhalla/" .. (f:gsub("\\", "/")))
			if c then pcall(c, "Valhalla", tns) end
		end
	end
	local TT = tns.GearTooltip
	local idx = TT and TT.BuildIndex and TT.BuildIndex()
	ok(type(idx) == "table", "tooltip index builds")
	if idx then
		local missing = {}
		for _, c in ipairs(G.CLASS_ORDER) do
			for sk, sp in pairs(G.SPECS[c]) do
				for _, b in ipairs({ "preraid", "phase1" }) do
					local br = sp.brackets[b]
					for _, s in ipairs({ "offhand", "ranged" }) do
						for _, e in ipairs((br and br[s]) or {}) do
							if not (idx[e.id] and idx[e.id].bis) then missing[#missing + 1] = tostring(e.id) end
						end
					end
				end
			end
		end
		ok(#missing == 0, "tooltip index includes every off-hand and ranged BiS item", table.concat(missing, ", "))
		local frostTip = idx[19310] and idx[19310].bis
		local found = false
		for _, x in ipairs(frostTip or {}) do if x.cls == "MAGE" and x.spec == "frost" then found = true end end
		ok(found, "tooltip index lists Tome of the Ice Lord as a Frost Mage BiS item")
	end
end

print(string.format("\nGear Tracker tests: %d passed, %d failed", pass, fail))
if fail > 0 then os.exit(1) end
