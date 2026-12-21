-- Gear Tracker data & status logic (1.2.124)
-- Reads live equipped gear via GetInventoryItemLink + GetInventorySlotInfo,
-- ownership via C_Item.GetItemCount / IsEquippedItem, and compares against
-- bundled Wowhead Forever BiS lists in ns.GearBiS.

local _, ns = ...
local L = ns.L
local D = {}
ns.GearData = D

local function Call(fn, ...)
	if type(fn) ~= "function" then return nil end
	local ok, a, b, c, d, e, f, g, h, i, j = pcall(fn, ...)
	if not ok then return nil end
	return a, b, c, d, e, f, g, h, i, j
end

-- All 19 slots shown in the Character window (8 left, 8 right, 3 bottom).
-- tracked = true for the 16 combat/equipment slots that participate in BiS tracking.
D.SLOTS = {
	-- Left column (8)
	{ key = "head",     inv = "HeadSlot",          label = L["Head"],      col = "L", idx = 1, tracked = true },
	{ key = "neck",     inv = "NeckSlot",          label = L["Neck"],      col = "L", idx = 2, tracked = true },
	{ key = "shoulder", inv = "ShoulderSlot",      label = L["Shoulders"], col = "L", idx = 3, tracked = true },
	{ key = "back",     inv = "BackSlot",          label = L["Back"],      col = "L", idx = 4, tracked = true },
	{ key = "chest",    inv = "ChestSlot",         label = L["Chest"],     col = "L", idx = 5, tracked = true },
	{ key = "shirt",    inv = "ShirtSlot",         label = L["Shirt"],     col = "L", idx = 6, tracked = false },
	{ key = "tabard",   inv = "TabardSlot",        label = L["Tabard"],    col = "L", idx = 7, tracked = false },
	{ key = "wrist",    inv = "WristSlot",         label = L["Wrist"],     col = "L", idx = 8, tracked = true },
	-- Right column (8)
	{ key = "hands",    inv = "HandsSlot",         label = L["Hands"],     col = "R", idx = 1, tracked = true },
	{ key = "waist",    inv = "WaistSlot",         label = L["Waist"],     col = "R", idx = 2, tracked = true },
	{ key = "legs",     inv = "LegsSlot",          label = L["Legs"],      col = "R", idx = 3, tracked = true },
	{ key = "feet",     inv = "FeetSlot",          label = L["Feet"],      col = "R", idx = 4, tracked = true },
	{ key = "finger1",  inv = "Finger0Slot",       label = L["Ring 1"],    col = "R", idx = 5, tracked = true, pair = "finger1" },
	{ key = "finger2",  inv = "Finger1Slot",       label = L["Ring 2"],    col = "R", idx = 6, tracked = true, pair = "finger1" },
	{ key = "trinket1", inv = "Trinket0Slot",      label = L["Trinket 1"], col = "R", idx = 7, tracked = true, pair = "trinket1" },
	{ key = "trinket2", inv = "Trinket1Slot",      label = L["Trinket 2"], col = "R", idx = 8, tracked = true, pair = "trinket1" },
	-- Bottom row (3)
	{ key = "mainhand", inv = "MainHandSlot",      label = L["Main Hand"], col = "B", idx = 1, tracked = true },
	{ key = "offhand",  inv = "SecondaryHandSlot", label = L["Off Hand"],  col = "B", idx = 2, tracked = true },
	{ key = "ranged",   inv = "RangedSlot",        label = L["Ranged / Relic"], col = "B", idx = 3, tracked = true },
}

D.SLOT_BY_KEY = {}
for _, s in ipairs(D.SLOTS) do D.SLOT_BY_KEY[s.key] = s end

D.QUALITY_COLORS = {
	[0] = { 0.62, 0.62, 0.62 },
	[1] = { 1.00, 1.00, 1.00 },
	[2] = { 0.12, 1.00, 0.00 },
	[3] = { 0.20, 0.60, 1.00 },
	[4] = { 0.76, 0.48, 1.00 },
	[5] = { 1.00, 0.50, 0.00 },
}

D.CAT_LABELS = {
	dungeon = L["Dungeon"],
	raid    = L["Raid"],
	quest   = L["Quest"],
	vendor  = L["Vendor / Rep"],
	crafted = L["Crafted"],
	world   = L["World Drop"],
}

function D.QualityColor(q)
	return D.QUALITY_COLORS[q or 1] or D.QUALITY_COLORS[1]
end

function D.ParseItemID(link)
	if type(link) ~= "string" then return nil end
	local id = link:match("item:(%d+)")
	return id and tonumber(id) or nil
end

function D.SlotInfo(slotKey)
	local s = D.SLOT_BY_KEY[slotKey]
	if not s then return nil, nil end
	local fn = rawget(_G, "GetInventorySlotInfo")
	local slotId, emptyTex = Call(fn, s.inv)
	return slotId, emptyTex
end

function D.GetEquipped(slotKey)
	local slotId, emptyTex = D.SlotInfo(slotKey)
	if not slotId then return { slotKey = slotKey, emptyTex = emptyTex } end
	local link = Call(rawget(_G, "GetInventoryItemLink"), "player", slotId)
	local itemID = D.ParseItemID(link)
	if not itemID then
		return { slotKey = slotKey, slotId = slotId, emptyTex = emptyTex }
	end
	local CI = rawget(_G, "C_Item")
	local name, _, quality, ilvl, _, _, _, _, _, icon
	if CI and CI.GetItemInfo then
		name, _, quality, ilvl, _, _, _, _, _, icon = Call(CI.GetItemInfo, link)
	elseif rawget(_G, "GetItemInfo") then
		name, _, quality, ilvl, _, _, _, _, _, icon = Call(rawget(_G, "GetItemInfo"), link)
	end
	if not icon then
		if CI and CI.GetItemIconByID then icon = Call(CI.GetItemIconByID, itemID)
		elseif rawget(_G, "GetItemIcon") then icon = Call(rawget(_G, "GetItemIcon"), itemID) end
	end
	if CI and CI.GetDetailedItemLevelInfo then
		local dil = Call(CI.GetDetailedItemLevelInfo, link)
		if type(dil) == "number" and dil > 0 then ilvl = dil end
	end
	-- Fall back to bundled item metadata if client cache hasn't loaded yet
	local meta = ns.GearBiS and ns.GearBiS.ITEMS and ns.GearBiS.ITEMS[itemID]
	if meta then
		name = name or meta.n
		quality = quality or meta.q
		ilvl = ilvl or meta.il
	end
	return {
		slotKey = slotKey,
		slotId = slotId,
		emptyTex = emptyTex,
		link = link,
		id = itemID,
		name = name or ("Item #" .. tostring(itemID)),
		quality = quality or 1,
		ilvl = ilvl or 0,
		icon = icon,
	}
end

function D.GetAllEquipped()
	local out = {}
	for _, s in ipairs(D.SLOTS) do
		out[s.key] = D.GetEquipped(s.key)
	end
	return out
end

function D.GetItemMeta(itemID)
	local meta = ns.GearBiS and ns.GearBiS.ITEMS and ns.GearBiS.ITEMS[itemID]
	local CI = rawget(_G, "C_Item")
	local name, link, quality, ilvl, icon
	if CI and CI.GetItemInfo then
		name, link, quality, ilvl, _, _, _, _, _, icon = Call(CI.GetItemInfo, itemID)
	elseif rawget(_G, "GetItemInfo") then
		name, link, quality, ilvl, _, _, _, _, _, icon = Call(rawget(_G, "GetItemInfo"), itemID)
	end
	if not icon then
		if CI and CI.GetItemIconByID then icon = Call(CI.GetItemIconByID, itemID)
		elseif rawget(_G, "GetItemIcon") then icon = Call(rawget(_G, "GetItemIcon"), itemID) end
	end
	if not icon and meta and meta.ic and meta.ic ~= "" then
		icon = "Interface\\Icons\\" .. meta.ic
	end
	return {
		id = itemID,
		name = name or (meta and meta.n) or ("Item #" .. tostring(itemID)),
		link = link or ("item:" .. tostring(itemID)),
		quality = quality or (meta and meta.q) or 1,
		ilvl = ilvl or (meta and meta.il) or 0,
		icon = icon,
		boss = meta and meta.b or nil,
		drop = meta and meta.d or nil,
	}
end

function D.GetOwnership(itemID, equippedMap)
	if not itemID then return "missing" end
	if equippedMap then
		for _, eq in pairs(equippedMap) do
			if eq and eq.id == itemID then return "equipped" end
		end
	end
	local CI = rawget(_G, "C_Item")
	local eqFn = (CI and CI.IsEquippedItem) or rawget(_G, "IsEquippedItem")
	if eqFn and Call(eqFn, itemID) then return "equipped" end
	local cntFn = (CI and CI.GetItemCount) or rawget(_G, "GetItemCount")
	if cntFn then
		local cnt = Call(cntFn, itemID, true)
		if type(cnt) == "number" and cnt > 0 then return "owned" end
	end
	return "missing"
end

-- Async item cache warmer
local listeners = {}
local waiter

function D.OnItemLoaded(fn)
	if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

function D.RequestItem(itemID)
	if not itemID then return end
	local CI = rawget(_G, "C_Item")
	if not CI or not CI.RequestLoadItemDataByID then return end
	if CI.IsItemDataCachedByID and Call(CI.IsItemDataCachedByID, itemID) then return end
	if not waiter and rawget(_G, "CreateFrame") then
		waiter = CreateFrame("Frame")
		waiter:RegisterEvent("GET_ITEM_INFO_RECEIVED")
		waiter:SetScript("OnEvent", function(_, _, id, ok)
			if not ok or not id then return end
			for _, cb in ipairs(listeners) do pcall(cb, id) end
		end)
	end
	Call(CI.RequestLoadItemDataByID, itemID)
end

-- Wowhead Forever BiS query helpers
function D.GetClasses()
	local G = ns.GearBiS
	if not G then return {} end
	local out = {}
	for _, tok in ipairs(G.CLASS_ORDER or {}) do
		if G.SPECS and G.SPECS[tok] then
			out[#out + 1] = { key = tok, label = (G.CLASS_LABELS and G.CLASS_LABELS[tok]) or tok }
		end
	end
	return out
end

function D.GetSpecsForClass(classToken)
	local G = ns.GearBiS
	local specs = G and G.SPECS and G.SPECS[classToken]
	if not specs then return {} end
	local keys = {}
	for k in pairs(specs) do keys[#keys + 1] = k end
	table.sort(keys)
	local out = {}
	for _, k in ipairs(keys) do
		out[#out + 1] = { key = k, label = specs[k].label or k, url = specs[k].url, l30_url = specs[k].l30_url }
	end
	return out
end

function D.GetBracketsForSpec(classToken, specKey)
	local G = ns.GearBiS
	local sd = G and G.SPECS and G.SPECS[classToken] and G.SPECS[classToken][specKey]
	if not sd or not sd.brackets then return {} end
	local out = {}
	for _, br in ipairs(G.BRACKET_ORDER or { "phase1", "preraid", "level30" }) do
		if sd.brackets[br] and next(sd.brackets[br]) ~= nil then
			out[#out + 1] = { key = br, label = (G.BRACKET_LABELS and G.BRACKET_LABELS[br]) or br }
		end
	end
	return out
end

function D.GetSlotEntries(classToken, specKey, bracket, slotKey)
	local G = ns.GearBiS
	local br = G and G.SPECS and G.SPECS[classToken] and G.SPECS[classToken][specKey]
		and G.SPECS[classToken][specKey].brackets and G.SPECS[classToken][specKey].brackets[bracket]
	if not br then return {} end
	local list = br[slotKey]
	if list and #list > 0 then return list end
	-- Paired slots (finger2 -> finger1, trinket2 -> trinket1) fall back cleanly
	local sinfo = D.SLOT_BY_KEY[slotKey]
	if sinfo and sinfo.pair and br[sinfo.pair] and #br[sinfo.pair] > 0 then
		return br[sinfo.pair]
	end
	return {}
end

local function IsTopRank(r)
	return r == "BiS"
end

function D.ComputeSlotStatus(classToken, specKey, bracket, slotKey, favorites, equippedMap)
	local sinfo = D.SLOT_BY_KEY[slotKey]
	local eq = (equippedMap and equippedMap[slotKey]) or D.GetEquipped(slotKey)
	local entries = D.GetSlotEntries(classToken, specKey, bracket, slotKey)
	local hasFav = false
	if favorites then
		for _, e in ipairs(entries) do
			if favorites[e.id] then hasFav = true break end
		end
		if not hasFav then
			for _, f in pairs(favorites) do
				if type(f) == "table" and f.slot == slotKey then hasFav = true break end
			end
		end
	end
	if not sinfo or not sinfo.tracked or #entries == 0 then
		return { slotKey = slotKey, status = "empty", equipped = eq, entries = entries, hasFavorite = hasFav }
	end
	local topBiS = entries[1]
	local hasBiSEquipped = false
	local hasAltEquipped = false
	local hasBiSOwned = false
	for _, e in ipairs(entries) do
		local own = D.GetOwnership(e.id, equippedMap)
		if IsTopRank(e.r) then
			if eq and eq.id == e.id then hasBiSEquipped = true end
			if own == "owned" or own == "equipped" then hasBiSOwned = true end
		else
			if eq and eq.id == e.id then hasAltEquipped = true end
		end
	end
	local status
	if hasBiSEquipped then
		status = "bis_equipped"
	elseif hasBiSOwned or hasAltEquipped or (eq and eq.id ~= nil) then
		-- If player owns the BiS item in bags, wears an Alt BiS/Great/Good/Option item,
		-- or has a non-BiS item equipped in the slot: upgrade available if they have any gear,
		-- otherwise missing. Wait: distinguish "missing" when neither BiS nor any listed option is owned!
		if hasBiSOwned or hasAltEquipped then
			status = "upgrade_available"
		else
			status = "missing"
		end
	else
		status = "missing"
	end
	return {
		slotKey = slotKey,
		status = status,
		equipped = eq,
		topBiS = topBiS,
		entries = entries,
		hasFavorite = hasFav,
	}
end

function D.ComputeProgress(classToken, specKey, bracket, favorites, equippedMap)
	local eqMap = equippedMap or D.GetAllEquipped()
	local totalSlots = 0
	local equippedBiS = 0
	local missingList = {}
	local seenMissing = {}
	local favCount = 0
	if favorites then
		for _ in pairs(favorites) do favCount = favCount + 1 end
	end
	for _, s in ipairs(D.SLOTS) do
		if s.tracked then
			local st = D.ComputeSlotStatus(classToken, specKey, bracket, s.key, favorites, eqMap)
			if st.status ~= "empty" and st.topBiS then
				totalSlots = totalSlots + 1
				if st.status == "bis_equipped" then
					equippedBiS = equippedBiS + 1
				else
					local id = st.topBiS.id
					if not seenMissing[id] then
						seenMissing[id] = true
						missingList[#missingList + 1] = {
							slotKey = s.key,
							slotLabel = s.label,
							entry = st.topBiS,
							meta = D.GetItemMeta(id),
							isFavorite = favorites and favorites[id] ~= nil or false,
						}
					end
				end
			end
		end
	end
	-- Also include any starred Favorite items not currently owned/equipped
	if favorites then
		for itemID, info in pairs(favorites) do
			if not seenMissing[itemID] and D.GetOwnership(itemID, eqMap) == "missing" then
				seenMissing[itemID] = true
				local slotKey = type(info) == "table" and info.slot or nil
				local sinfo = slotKey and D.SLOT_BY_KEY[slotKey]
				missingList[#missingList + 1] = {
					slotKey = slotKey,
					slotLabel = (sinfo and sinfo.label) or L["Favorite"],
					entry = { id = itemID, r = "Favorite", s = (type(info) == "table" and info.src) or "", c = (type(info) == "table" and info.cat) or "world", z = (type(info) == "table" and info.zone) or "" },
					meta = D.GetItemMeta(itemID),
					isFavorite = true,
				}
			end
		end
	end
	return {
		equippedBiS = equippedBiS,
		totalSlots = totalSlots,
		favoriteCount = favCount,
		missingCount = #missingList,
		missingList = missingList,
	}
end
