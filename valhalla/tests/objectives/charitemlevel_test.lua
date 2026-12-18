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
	if line:find(":SetPoint(", 1, true) and not line:find("events") then
		-- every SetPoint names a relative frame as its second argument
		if not (line:find('SetPoint%("%u+", b,') or line:find('SetPoint%("CENTER", f,')) then abs = abs + 1 end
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
ok(toc:find("## Version: 1.2.120", 1, true) ~= nil, "TOC: version 1.2.87")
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

print(("charitemlevel_test: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
