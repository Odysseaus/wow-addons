-- Box tests for 1.2.87: item levels on the Character window's gear slots (Objectives/CharItemLevel.lua).
-- Lua 5.1. Run: lua5.1 valhalla/tests/objectives/charitemlevel_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function read(rel) local f = assert(io.open(root .. rel, "rb")) local s = f:read("*a") f:close() return s end

-- frame stubs that remember parent, points and scripts
local Frame = {}
Frame.__index = Frame
local function New(kind, parent)
	return setmetatable({ _kind = kind, _parent = parent, _points = {}, _scripts = {}, _hooks = {}, _shown = true }, Frame)
end
function Frame:SetScript(k, fn) self._scripts[k] = fn end
function Frame:GetScript(k) return self._scripts[k] end
function Frame:HookScript(k, fn) self._hooks[k] = self._hooks[k] or {} table.insert(self._hooks[k], fn) end
function Frame:Show() self._shown = true end
function Frame:Hide() self._shown = false end
function Frame:IsShown() return self._shown end
function Frame:SetShown(v) self._shown = v and true or false end
function Frame:SetPoint(...) self._points[#self._points + 1] = { ... } end
function Frame:ClearAllPoints() self._points = {} end
function Frame:GetPoint(i) local p = self._points[i or 1] if p then return unpack(p) end end
function Frame:GetNumPoints() return #self._points end
function Frame:SetSize(w, h) self._w, self._h = w, h end
function Frame:GetSize() return self._w, self._h end
function Frame:GetFrameLevel() return 5 end
function Frame:SetScale(s) self._scale = s end
function Frame:GetWidth() return self._w or 37 end
function Frame:SetFrameLevel(l) self._level = l end
function Frame:EnableMouse() end
function Frame:RegisterEvent(e) self._events = self._events or {} self._events[e] = true end
function Frame:CreateTexture() return New("Texture", self) end
function Frame:CreateFontString() local f = New("FontString", self) f._text = "" return f end
function Frame:SetAllPoints() end
function Frame:SetColorTexture(...) self._col = { ... } end
function Frame:SetText(s) self._text = s end
function Frame:GetText() return self._text end
function Frame:SetTextColor(r, g, b) self._tc = { r, g, b } end
function Frame:SetFont(f, s, flags) self._font = { f, s, flags } return true end
function Frame:SetFontObject() end
function Frame:GetStringWidth() return 6 * #(self._text or "") end
function Frame:GetStringHeight() return 13 end
function Frame:GetParent() return self._parent end
local created = {}
function CreateFrame(kind, name, parent) local f = New(kind, parent) created[#created + 1] = f return f end
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
local after
C_Timer = { After = function(_, fn) after = fn end }

-- equipped items: [slot] = { link, level, quality, cached }
local equipped = {}
function GetInventoryItemLink(unit, slot) local e = equipped[slot] return e and e.link or nil end
C_Item = {
	GetDetailedItemLevelInfo = function(link) for _, e in pairs(equipped) do if e.link == link then if e.cached == false then return nil end return e.level end end end,
	GetItemInfo = function(link) for _, e in pairs(equipped) do if e.link == link then if e.cached == false then return nil end return "n", link, e.quality end end end,
	GetItemQualityColor = function(q) local c = { [0] = { .6, .6, .6 }, [1] = { 1, 1, 1 }, [2] = { .12, 1, 0 }, [3] = { 0, .44, .87 }, [4] = { .64, .21, .93 } } local x = c[q] or c[1] return x[1], x[2], x[3] end,
}

-- the Character window's slot buttons
local SLOTS = {
	{ 1, "CharacterHeadSlot" }, { 2, "CharacterNeckSlot" }, { 3, "CharacterShoulderSlot" }, { 15, "CharacterBackSlot" },
	{ 5, "CharacterChestSlot" }, { 4, "CharacterShirtSlot" }, { 19, "CharacterTabardSlot" }, { 9, "CharacterWristSlot" },
	{ 10, "CharacterHandsSlot" }, { 6, "CharacterWaistSlot" }, { 7, "CharacterLegsSlot" }, { 8, "CharacterFeetSlot" },
	{ 11, "CharacterFinger0Slot" }, { 12, "CharacterFinger1Slot" }, { 13, "CharacterTrinket0Slot" }, { 14, "CharacterTrinket1Slot" },
	{ 16, "CharacterMainHandSlot" }, { 17, "CharacterSecondaryHandSlot" }, { 18, "CharacterRangedSlot" },
}
CharacterFrame = New("Frame")
CharacterFrame._shown = false
for _, s in ipairs(SLOTS) do _G[s[2]] = New("Button", CharacterFrame) end

local mod = { db = {} }
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
function ns:GetModule() return mod end

local chunk, err = loadfile(root .. "Objectives/CharItemLevel.lua")
ok(type(chunk) == "function", "CharItemLevel.lua loads", err)
chunk("Valhalla", ns)
local C = mod.CharItemLevel
ok(type(C) == "table" and type(C.Refresh) == "function" and type(C.SetEnabled) == "function", "module exposes Refresh and SetEnabled")
ok(type(after) == "function", "starts itself after load (C_Timer.After)")
after()
ok(C.events and C.events._events and C.events._events.PLAYER_EQUIPMENT_CHANGED and C.events._events.GET_ITEM_INFO_RECEIVED, "listens for PLAYER_EQUIPMENT_CHANGED and GET_ITEM_INFO_RECEIVED")

local function L(slot) local l = C.labels[slot] return l end
local function Shown(slot) local l = L(slot) return l and l.frame:IsShown() or false end
local function Text(slot) local l = L(slot) return l and l.text:GetText() end
local function Fire(ev) C.events._scripts.OnEvent(C.events, ev) end

print("== 1. slots and placement")
equipped = {
	[1] = { link = "item:1", level = 62, quality = 3 }, [2] = { link = "item:2", level = 58, quality = 2 },
	[3] = { link = "item:3", level = 60, quality = 2 }, [15] = { link = "item:15", level = 63, quality = 3 },
	[5] = { link = "item:5", level = 57, quality = 2 }, [9] = { link = "item:9", level = 59, quality = 3 },
	[10] = { link = "item:10", level = 60, quality = 3 }, [6] = { link = "item:6", level = 58, quality = 3 },
	[7] = { link = "item:7", level = 61, quality = 3 }, [8] = { link = "item:8", level = 56, quality = 3 },
	[11] = { link = "item:11", level = 64, quality = 3 }, [12] = { link = "item:12", level = 62, quality = 3 },
	[13] = { link = "item:13", level = 55, quality = 2 }, [14] = { link = "item:14", level = 57, quality = 2 },
	[16] = { link = "item:16", level = 65, quality = 3 }, [18] = { link = "item:18", level = 60, quality = 3 },
	[4] = { link = "item:4", level = 10, quality = 1 }, [19] = { link = "item:19", level = 10, quality = 1 },
}
C.Refresh()
ok(Text(1) == "62" and Shown(1), "head shows 62", Text(1))
local left = { 1, 2, 3, 15, 5, 9 }
local right = { 10, 6, 7, 8, 11, 12, 13, 14 }
local bottom = { 16, 18 }   -- 17 (off hand) is empty in this setup
local good = true
for _, s in ipairs(left) do local p = L(s).frame._points[1] if not (p[1] == "LEFT" and p[2] == _G[({ [1] = "CharacterHeadSlot", [2] = "CharacterNeckSlot", [3] = "CharacterShoulderSlot", [15] = "CharacterBackSlot", [5] = "CharacterChestSlot", [9] = "CharacterWristSlot" })[s]] and p[3] == "RIGHT" and p[4] > 0) then good = false end end
ok(good, "left column: number just right of the slot (LEFT of label to RIGHT of slot)")
good = true
local rname = { [10] = "CharacterHandsSlot", [6] = "CharacterWaistSlot", [7] = "CharacterLegsSlot", [8] = "CharacterFeetSlot", [11] = "CharacterFinger0Slot", [12] = "CharacterFinger1Slot", [13] = "CharacterTrinket0Slot", [14] = "CharacterTrinket1Slot" }
for _, s in ipairs(right) do local p = L(s).frame._points[1] if not (p[1] == "RIGHT" and p[2] == _G[rname[s]] and p[3] == "LEFT" and p[4] < 0) then good = false end end
ok(good, "right column: number just left of the slot (RIGHT of label to LEFT of slot)")
good = true
local bname = { [16] = "CharacterMainHandSlot", [17] = "CharacterSecondaryHandSlot", [18] = "CharacterRangedSlot" }
for _, s in ipairs(bottom) do local p = L(s).frame._points[1] if not (p[1] == "BOTTOM" and p[2] == _G[bname[s]] and p[3] == "TOP" and p[4] == 0 and p[5] > 0) then good = false end end
ok(good, "weapons: number centred above the slot (BOTTOM of label to TOP of slot)")
ok(Text(16) == "65" and Text(18) == "60", "main hand 65 and ranged 60", tostring(Text(16)) .. "/" .. tostring(Text(18)))
ok(not Shown(17), "empty off hand: no number")
ok(L(4) == nil and L(19) == nil and _G.CharacterAmmoSlot == nil, "shirt, tabard and ammo get no label")
ok(not Shown(17) and Shown(16), "empty slot hidden, filled slot shown")

print("== 2. every label is parented to and anchored to its own slot button")
local names = {}
for _, s in ipairs(C.SLOTS) do names[s[1]] = s[2] end
local n, badParent, badAnchor, badCount = 0, {}, {}, 0
for slot, l in pairs(C.labels) do
	n = n + 1
	local b = _G[names[slot]]
	if l.frame:GetParent() ~= b then badParent[#badParent + 1] = slot end
	if l.text:GetParent() ~= l.frame then badParent[#badParent + 1] = "text" .. slot end
	if l.frame:GetNumPoints() ~= 1 then badCount = badCount + 1 end
	local p = l.frame._points[1]
	if not p or p[2] ~= b then badAnchor[#badAnchor + 1] = slot end
	for _, q in ipairs(l.frame._points) do if q[2] == nil or type(q[2]) ~= "table" then badAnchor[#badAnchor + 1] = "abs" .. slot end end
end
ok(n == 17, "17 labels: 6 left, 8 right, 3 weapons", n)
ok(#badParent == 0, "every label frame is a child of its slot button (and its text a child of the label)", table.concat(badParent, ","))
ok(#badAnchor == 0 and badCount == 0, "every label is anchored only to its slot button, never to the screen or UIParent", table.concat(badAnchor, ","))
local src = read("Objectives/CharItemLevel.lua")
local code = src:gsub("%-%-[^\n]*", "")
ok(not code:find("UIParent", 1, true) and not code:find("SetParent", 1, true), "code never uses UIParent or re-parents a label")
ok(src:find('CreateFrame("Frame", nil, button)', 1, true) ~= nil, "code creates each label with its slot button as parent")
local abs = 0
for line in src:gmatch("[^\n]+") do
	if line:find(":SetPoint(", 1, true) and not line:find("events") and not line:match("^%s*%-%-") then
		-- every SetPoint names a relative frame as its second argument
		-- (1.2.144) also relative: the shared badge's text, the Character average under the level line, Inspect badges
		local rel = line:find('SetPoint%("%u+", b,') or line:find('SetPoint%("CENTER", f,') or line:find('SetPoint%("%u+", sb,')
			or line:find('SetPoint%("%u+", icon,') or line:find('SetPoint%("TOP", host,') or line:find('SetPoint(point or "TOP", rel or host,', 1, true)
			or line:find('SetPoint%("BOTTOM", sb,') or line:find('SetPoint%("TOP", frame,')
		if not rel then abs = abs + 1 end
	end
end
ok(abs == 0, "every SetPoint in the code is relative to the slot button (or centres the text in its label)", abs)

print("== 3. colours, font and backing")
equipped[1].level = 62
C.Refresh()
local tc = L(1).text._tc
ok(tc and math.abs(tc[3] - .87) < 0.01, "rare item: blue quality colour", tc and tc[3])
tc = L(2).text._tc
ok(tc and tc[2] == 1 and tc[1] == .12, "uncommon item: green quality colour")
equipped[3].quality = 4
C.Refresh()
tc = L(3).text._tc
ok(tc and math.abs(tc[1] - .64) < 0.01, "epic item: purple quality colour")
local f = L(1).text._font
ok(f and f[2] == 13 and f[3] == "OUTLINE", "outlined font about 13 px", f and (tostring(f[2]) .. " " .. tostring(f[3])))
ok(L(1).frame.bg and L(1).frame.bg._col and L(1).frame.bg._col[4] > 0 and L(1).frame.bg._col[4] < 1, "a subtle dark backing behind the number")

print("== 4. uncached item info, equipment changes")
equipped[1].cached = false
C.Refresh()
ok(not Shown(1) and C.pending, "item info not cached: no number yet, marked pending")
Fire("GET_ITEM_INFO_RECEIVED")
ok(not Shown(1), "still not cached: still no number")
equipped[1].cached = true
Fire("GET_ITEM_INFO_RECEIVED")
ok(Shown(1) and Text(1) == "62" and not C.pending, "GET_ITEM_INFO_RECEIVED fills the number in", Text(1))
equipped[17] = { link = "item:17", level = 44, quality = 2 }
Fire("PLAYER_EQUIPMENT_CHANGED")
ok(Shown(17) and Text(17) == "44", "PLAYER_EQUIPMENT_CHANGED: newly equipped off hand shows 44", Text(17))
equipped[17] = nil
Fire("PLAYER_EQUIPMENT_CHANGED")
ok(not Shown(17), "unequipped off hand: number goes away")
equipped[1].level = 70.4
Fire("PLAYER_EQUIPMENT_CHANGED")
ok(Text(1) == "70", "item level is rounded to a whole number", Text(1))
equipped[1].level = 62

print("== 5. Character window shows")
ok(CharacterFrame._hooks.OnShow and #CharacterFrame._hooks.OnShow == 1, "hooks the Character window's OnShow")
for _, l in pairs(C.labels) do l.frame:Hide() end
equipped[1].level = 66
CharacterFrame._hooks.OnShow[1](CharacterFrame)
ok(Shown(1) and Text(1) == "66", "opening the Character window refreshes the numbers", Text(1))
CharacterFrame._hooks.OnShow[1](CharacterFrame)
ok(#CharacterFrame._hooks.OnShow == 1, "the OnShow hook is added once")

print("== 6. gem socket display")
local head = _G.CharacterHeadSlot
head.SocketDisplay = New("Frame")
head.SocketDisplay._shown = false
C.Refresh()
local p = L(1).frame._points[1]
local base = p[4]
ok(base == C.GAP, "socket display hidden: number at the normal gap", base)
head.SocketDisplay._shown = true
C.Refresh()
p = L(1).frame._points[1]
ok(p[4] > base + 7 and p[2] == head, "socket display shown: left-column number moves further right, still anchored to the slot", p[4])
local hands = _G.CharacterHandsSlot
hands.SocketDisplay = New("Frame")
C.Refresh()
p = L(10).frame._points[1]
ok(p[4] < -(C.GAP + 7) and p[2] == hands, "socket display shown: right-column number moves further left", p[4])
local mh = _G.CharacterMainHandSlot
mh.SocketDisplay = New("Frame")
C.Refresh()
p = L(16).frame._points[1]
ok(p[5] > C.GAP + 7 and p[2] == mh, "socket display shown: weapon number moves further up", p[5])
head.SocketDisplay._shown = false
hands.SocketDisplay._shown = false
mh.SocketDisplay._shown = false
C.Refresh()
ok(L(1).frame._points[1][4] == C.GAP, "socket display hidden again: back to the normal gap")

print("== 7. the setting")
ok(C.Enabled() == true, "default (no saved value): on")
C.SetEnabled(false)
local any = false
for _, l in pairs(C.labels) do if l.frame:IsShown() then any = true end end
ok(not any and mod.db.charItemLevel == false, "turned off: every number hidden at once, saved as charItemLevel = false")
Fire("PLAYER_EQUIPMENT_CHANGED")
any = false
for _, l in pairs(C.labels) do if l.frame:IsShown() then any = true end end
ok(not any, "still off after an equipment change")
C.SetEnabled(true)
ok(Shown(1) and mod.db.charItemLevel == true, "turned on: numbers come back at once, no reload")
mod.db.charItemLevel = false
ok(C.Enabled() == false, "a saved false is off")
mod.db.charItemLevel = true

print("== 8. wiring, defaults, version")
local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.147", 1, true) ~= nil, "TOC: version 1.2.87")
ok(toc:find("Objectives\\CharItemLevel.lua", 1, true) ~= nil, "TOC loads Objectives\\CharItemLevel.lua")
ok(read("Objectives/Objectives.lua"):find("charItemLevel = true", 1, true) ~= nil, "default charItemLevel = true in Objectives.lua")
local views = read("Investments/Views.lua")
local a = views:find('L["Quest on item tooltips"]', 1, true)
local b = views:find('L["Item levels in Character window"]', 1, true)
local c = views:find("page.questItemList = V.Button", 1, true)
ok(a and b and c and a < b and b < c, "Settings tab: the checkbox is directly under Quest on item tooltips")
ok(views:find("CharItemLevel.SetEnabled", 1, true) ~= nil, "the checkbox calls SetEnabled (shows or hides at once)")
ok(read("Data/Forever/Changelog.lua"):find('version = "1.2.87"', 1, true) ~= nil, "changelog has 1.2.87")
for _, api in ipairs({ "GetDetailedItemLevelInfo", "GetInventoryItemLink", "GetItemQualityColor" }) do ok(src:find(api, 1, true) ~= nil, "uses " .. api) end


print("== 9. (1.2.144) Gear Tracker side badges, scaling, averages, settings, Inspect")
do
	local function badgeOf(owner)
		-- the badge is the child frame created for this owner; find by scanning created frames parented to owner
		for i = #created, 1, -1 do if created[i]._parent == owner and created[i]._kind == "Frame" then return created[i] end end
	end
	ok(C.ScaleFor(37) == 1 and math.abs(C.ScaleFor(16) - 16 / 37) < 1e-9, "scale k = icon size / 37")
	local sb = New("Button", CharacterFrame) sb._w = 36
	sb.GetWidth = function(self) return self._w end
	C.GearSlot(sb, "left", 61, 3, 36)
	local b = badgeOf(sb)
	local p = b and b._points[1]
	ok(p and p[1] == "LEFT" and p[2] == sb and p[3] == "RIGHT" and p[4] > 0, "left-column slot: number to the right of the slot", p and table.concat({tostring(p[1]), tostring(p[3]), tostring(p[4])}, " "))
	ok(b and math.abs((b._scale or 1) - 36 / 37) < 1e-9, "slot badge scaled by SetScale (36/37)", b and b._scale)
	ok(b and b:IsShown() and b.text:GetText() == "61", "slot badge shows 61")
	C.GearSlot(sb, "right", 61, 3, 36)
	p = b._points[1]
	ok(p and p[1] == "RIGHT" and p[2] == sb and p[3] == "LEFT" and p[4] < 0, "right-column slot: number to the left of the slot")
	C.GearSlot(sb, "bottom", 61, 3, 36)
	p = b._points[1]
	ok(p and p[1] == "BOTTOM" and p[2] == sb and p[3] == "TOP" and (p[5] or 0) > 0, "weapon slot: number above the slot")
	C.GearSlot(sb, "left", 61, 3, 36, true)
	ok(not b:IsShown(), "shirt/tabard skipped")
	local row = New("Button", CharacterFrame)
	local icon = New("Texture", row)
	C.GearList(row, icon, 55, 2, 16)
	local lb = badgeOf(row)
	p = lb and lb._points[1]
	ok(p and p[1] == "LEFT" and p[2] == icon and p[3] == "RIGHT" and p[4] > 0, "list: number just right of the icon")
	ok(lb and math.abs((lb._scale or 1) - 16 / 37) < 1e-9, "list badge scaled to 16/37")

	-- settings default on, independent
	ok(C.GearEnabled() and C.InspectEnabled(), "Gear Tracker and Inspect item levels default on")
	C.SetGearEnabled(false)
	ok(not C.GearEnabled() and C.InspectEnabled(), "Gear Tracker toggle off leaves Inspect on")
	C.GearSlot(sb, "left", 61, 3, 36)
	ok(not b:IsShown(), "Gear Tracker toggle off hides slot badges")
	C.SetGearEnabled(true)
	ok(C.GearEnabled(), "Gear Tracker toggle back on")
	local obj = read("Objectives/Objectives.lua")
	ok(obj:find("gearItemLevel = true", 1, true) and obj:find("inspectItemLevel = true", 1, true), "defaults gearItemLevel and inspectItemLevel true")
	local views = read("Investments/Views.lua")
	ok(views:find("Item levels in Gear Tracker", 1, true) and views:find("Item levels in Inspect window", 1, true), "Settings has both new checkboxes")
	ok(not read("Valhalla.toc"):find("ItemLevel", 1, true) or read("Valhalla.toc"):find("CharItemLevel.lua", 1, true), "no new TOC file for item levels")

	-- averaging
	local saved = equipped
	equipped = {}
	for _, s in ipairs({ 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }) do equipped[s] = { link = "item:" .. s, level = 60, quality = 3 } end
	equipped[4] = { link = "item:4", level = 1, quality = 1 }
	equipped[19] = { link = "item:19", level = 1, quality = 1 }
	local avg = C.ComputeAverage("player")
	ok(avg == 60, "average of all 60s is 60, shirt and tabard ignored", avg)
	equipped[17] = nil
	avg = C.ComputeAverage("player")
	ok(avg == math.floor(16 * 60 / 17), "empty off hand counts as 0, divisor 17 with a one-hand main hand", avg)
	C_Item.GetItemInfoInstant = function(link) if link == "item:16" then return 16, "item", "", "INVTYPE_2HWEAPON" end return 16, "item", "", "INVTYPE_WEAPON" end
	avg = C.ComputeAverage("player")
	ok(avg == 60, "two-hander with empty off hand: divisor 16", avg)
	equipped[16].level = 65
	avg = C.ComputeAverage("player")
	ok(avg == math.floor((15 * 60 + 65) / 16), "two-hander with empty off hand uses divisor 16, floored", avg)
	equipped = saved
	GetAverageItemLevel = function() return 50.2, 61.9 end
	ok(C.PlayerAverage() == 61, "player average uses the game's equipped average, floored", C.PlayerAverage())
	GetAverageItemLevel = nil
	C_PaperDollInfo = { GetInspectItemLevel = function() return 62.7 end }
	ok(C.InspectAverage("target") == 62, "inspect average uses GetInspectItemLevel, floored", C.InspectAverage("target"))
	PaperDollLevelInfo = PaperDollLevelInfo or New("FontString", CharacterFrame)
	C.RefreshCharacterAverage()
	ok(C.charAvg ~= nil and C.charAvg:IsShown() and tostring(C.charAvg.text:GetText()):match("^Gear Lvl %d+$") ~= nil, "Character window average badge exists", C.charAvg and C.charAvg.text:GetText())

	-- inspect
	local names = { "InspectHeadSlot", "InspectNeckSlot", "InspectShoulderSlot", "InspectBackSlot", "InspectChestSlot", "InspectWristSlot",
		"InspectHandsSlot", "InspectWaistSlot", "InspectLegsSlot", "InspectFeetSlot", "InspectFinger0Slot", "InspectFinger1Slot",
		"InspectTrinket0Slot", "InspectTrinket1Slot", "InspectMainHandSlot", "InspectSecondaryHandSlot", "InspectRangedSlot" }
	InspectFrame = New("Frame") InspectFrame._shown = true InspectFrame.unit = "target"
	for _, n in ipairs(names) do _G[n] = New("Button", InspectFrame) _G[n].GetWidth = function() return 37 end end
	InspectLevelText = New("FontString", InspectFrame)
	local guids = { target = "Player-A" }
	UnitGUID = function(u) return guids[u] end
	local notify = 0
	NotifyInspect = function() notify = notify + 1 end
	C.HookInspect()
	C.OnInspectEvent("INSPECT_READY", "Player-A")
	local shownN = 0
	for _, l in pairs(C.insp.labels) do if l:IsShown() then shownN = shownN + 1 end end
	ok(shownN > 0, "INSPECT_READY with matching GUID shows inspect item levels", shownN)
	local hp = C.insp.labels[1] and C.insp.labels[1]._points[1]
	ok(hp and hp[1] == "LEFT" and hp[2] == InspectHeadSlot and hp[3] == "RIGHT", "inspect head: number to the right")
	local gp = C.insp.labels[10] and C.insp.labels[10]._points[1]
	ok(gp and gp[1] == "RIGHT" and gp[2] == InspectHandsSlot and gp[3] == "LEFT", "inspect hands: number to the left")
	local mp = C.insp.labels[16] and C.insp.labels[16]._points[1]
	ok(mp and mp[1] == "BOTTOM" and mp[2] == InspectMainHandSlot and mp[3] == "TOP", "inspect main hand: number above")
	ok(C.insp.avg and C.insp.avg:IsShown() and C.insp.avg.text:GetText() == "Gear Lvl 62", "inspect average under the level", C.insp.avg and C.insp.avg.text:GetText())
	C.OnInspectEvent("INSPECT_READY", "Player-B")
	shownN = 0
	for _, l in pairs(C.insp.labels) do if l:IsShown() then shownN = shownN + 1 end end
	ok(shownN == 0 and not C.insp.avg:IsShown(), "INSPECT_READY for another GUID clears the labels")
	C.OnInspectEvent("INSPECT_READY", "Player-A")
	C.OnInspectEvent("PLAYER_TARGET_CHANGED")
	shownN = 0
	for _, l in pairs(C.insp.labels) do if l:IsShown() then shownN = shownN + 1 end end
	ok(shownN == 0, "target change clears inspect labels")
	C.OnInspectEvent("INSPECT_READY", "Player-A")
	InspectFrame._shown = false
	for _, h in ipairs(InspectFrame._hooks.OnHide or {}) do h(InspectFrame) end
	shownN = 0
	for _, l in pairs(C.insp.labels) do if l:IsShown() then shownN = shownN + 1 end end
	ok(shownN == 0, "closing Inspect clears the labels")
	InspectFrame._shown = true
	C.SetInspectEnabled(false)
	C.OnInspectEvent("INSPECT_READY", "Player-A")
	shownN = 0
	for _, l in pairs(C.insp.labels) do if l:IsShown() then shownN = shownN + 1 end end
	ok(shownN == 0 and not C.InspectEnabled(), "Inspect toggle off hides inspect labels")
	C.SetInspectEnabled(true)
	ok(notify == 0, "never calls NotifyInspect", notify)
	local src2 = read("Objectives/CharItemLevel.lua")
	ok(not src2:find("NotifyInspect(", 1, true) and not src2:find("ClearInspectPlayer(", 1, true), "source never calls NotifyInspect or ClearInspectPlayer")
	local view = read("Gear/View.lua")
	ok(not view:find("sb%.ilvl"), "old in-slot Gear Tracker item level labels removed")
	ok(view:find("modelBox:SetSize(166, 284)", 1, true) ~= nil, "Character Gear model narrowed to 166")
	ok(read("Gear/Phase2Views.lua"):find("modelBox:SetSize(164, 272)", 1, true) ~= nil, "Mockup Builder model narrowed to 164")
end

do
	local host = New("Frame", CharacterFrame)
	host._w = 166
	local model = New("Frame", host)
	C.GearAverage(model, "BOTTOM", model, "BOTTOM", 0, 4)
	local gb
	for _, f in ipairs(created) do if f._parent == model and f._kind == "Frame" then gb = f end end
	ok(gb and gb:IsShown() and gb.text:GetText():match("^Gear Lvl %d+$") ~= nil, "Gear Tracker average reads Gear Lvl", gb and gb.text:GetText())
	for _, f in pairs({ gb, C.charAvg, C.insp.avg }) do
		ok(f and f._w >= f.text:GetStringWidth() + 2 * C.PAD_X and f._w < 166, "Gear Lvl badge fits its text and the 166 px model: " .. tostring(f and f.text:GetText()), f and f._w)
	end
	ok(not read("Objectives/CharItemLevel.lua"):find('"Avg ', 1, true), "no Avg label remains")
end

print(("charitemlevel_test: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
