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

function D.IsSetBracket(bracket)
	local G = ns.GearBiS
	return (G and G.SET_BRACKETS and G.SET_BRACKETS[bracket]) == true
end

-- Tier 0 / Tier 0.5 set lists for a class + spec (1.2.127). Returns { setName, slots = { [slot] = { entries } } } or nil.
local setCache = {}
local function Tier05Source(slotKey)
	local S = ns.GearSets
	local st = S and S.STAGE and S.STAGE[slotKey]
	local part = st and string.format("Part %d: %s", st.n, st.name) or "quest chain"
	return "Tier 0.5 quest chain, " .. part .. " - Deliana (Ironforge) or Mokvar (Orgrimmar); other variants sold by the vendor after the chain"
end

function D.GetSetBracket(classToken, specKey, bracket)
	if not D.IsSetBracket(bracket) then return nil end
	local S = ns.GearSets
	if not S then return nil end
	local ck = tostring(classToken) .. "/" .. tostring(specKey) .. "/" .. bracket
	if setCache[ck] then return setCache[ck] end
	local out
	if bracket == "tier0" then
		local t = S.T0 and S.T0[classToken]
		if t then
			out = { setName = t.name, slots = {} }
			for slot, p in pairs(t.pieces) do
				out.slots[slot] = { { id = p.id, r = "Tier 0", c = "dungeon", s = p.s, npc = p.npc, z = p.z, bind = p.bind, set = t.name } }
			end
		end
	elseif bracket == "tier05" then
		local t = S.T05 and S.T05[classToken]
		local vk = t and S.SPEC_VARIANT and S.SPEC_VARIANT[classToken] and S.SPEC_VARIANT[classToken][specKey]
		local v = vk and t.variants[vk]
		if v then
			out = { setName = t.name, variant = vk, variantLabel = v.label, slots = {} }
			for slot, id in pairs(v.pieces) do
				local list = { { id = id, r = "Tier 0.5", c = "quest", s = Tier05Source(slot), npc = "Deliana / Mokvar", z = "Ironforge / Orgrimmar", set = t.name, variant = v.label } }
				-- Option A: the spec-matched piece first, then this class's other spec variants for the same slot
				for ok2, ov in pairs(t.variants) do
					if ok2 ~= vk and ov.pieces[slot] and ov.pieces[slot] ~= id then
						list[#list + 1] = { id = ov.pieces[slot], r = "Other spec", c = "quest", s = Tier05Source(slot), npc = "Deliana / Mokvar", z = "Ironforge / Orgrimmar", set = t.name, variant = ov.label }
					end
				end
				if #list > 2 then
					table.sort(list, function(a, b)
						if a.r ~= b.r then return a.r == "Tier 0.5" end
						return tostring(a.variant) < tostring(b.variant)
					end)
				end
				out.slots[slot] = list
			end
		end
	end
	if out then setCache[ck] = out end
	return out
end

function D.GetBracketsForSpec(classToken, specKey)
	local G = ns.GearBiS
	local sd = G and G.SPECS and G.SPECS[classToken] and G.SPECS[classToken][specKey]
	if not sd or not sd.brackets then return {} end
	local out = {}
	for _, br in ipairs(G.BRACKET_ORDER or { "phase1", "preraid", "level30" }) do
		if D.IsSetBracket(br) then
			if D.GetSetBracket(classToken, specKey, br) then
				out[#out + 1] = { key = br, label = (G.BRACKET_LABELS and G.BRACKET_LABELS[br]) or br }
			end
		elseif sd.brackets[br] and next(sd.brackets[br]) ~= nil then
			out[#out + 1] = { key = br, label = (G.BRACKET_LABELS and G.BRACKET_LABELS[br]) or br }
		end
	end
	return out
end

function D.GetSlotEntries(classToken, specKey, bracket, slotKey)
	local G = ns.GearBiS
	local br
	if D.IsSetBracket(bracket) then
		local sb = D.GetSetBracket(classToken, specKey, bracket)
		br = sb and sb.slots or nil
	else
		br = G and G.SPECS and G.SPECS[classToken] and G.SPECS[classToken][specKey]
			and G.SPECS[classToken][specKey].brackets and G.SPECS[classToken][specKey].brackets[bracket]
	end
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
	return r == "BiS" or r == "Tier 0" or r == "Tier 0.5"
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

-- Phase 2: raw item stats, stat diff, slot search, and Where to Farm grouping
D.STAT_ORDER = {
	"ITEM_MOD_STRENGTH_SHORT",
	"ITEM_MOD_AGILITY_SHORT",
	"ITEM_MOD_STAMINA_SHORT",
	"ITEM_MOD_INTELLECT_SHORT",
	"ITEM_MOD_SPIRIT_SHORT",
	"RESISTANCE0_NAME",
	"ITEM_MOD_ATTACK_POWER_SHORT",
	"ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
	"ITEM_MOD_FERAL_ATTACK_POWER_SHORT",
	"ITEM_MOD_SPELL_POWER_SHORT",
	"ITEM_MOD_SPELL_DAMAGE_DONE_SHORT",
	"ITEM_MOD_SPELL_HEALING_DONE_SHORT",
	"ITEM_MOD_HIT_RATING_SHORT",
	"ITEM_MOD_HIT_SPELL_RATING_SHORT",
	"ITEM_MOD_CRIT_RATING_SHORT",
	"ITEM_MOD_CRIT_SPELL_RATING_SHORT",
	"ITEM_MOD_HASTE_RATING_SHORT",
	"ITEM_MOD_HASTE_SPELL_RATING_SHORT",
	"ITEM_MOD_DEFENSE_SKILL_RATING_SHORT",
	"ITEM_MOD_DODGE_RATING_SHORT",
	"ITEM_MOD_PARRY_RATING_SHORT",
	"ITEM_MOD_BLOCK_RATING_SHORT",
	"ITEM_MOD_BLOCK_VALUE_SHORT",
	"ITEM_MOD_POWER_REGEN0_SHORT",
	"ITEM_MOD_DAMAGE_PER_SECOND_SHORT",
}

D.STAT_LABELS = {
	ITEM_MOD_STRENGTH_SHORT            = L["Strength"],
	ITEM_MOD_AGILITY_SHORT             = L["Agility"],
	ITEM_MOD_STAMINA_SHORT             = L["Stamina"],
	ITEM_MOD_INTELLECT_SHORT           = L["Intellect"],
	ITEM_MOD_SPIRIT_SHORT              = L["Spirit"],
	RESISTANCE0_NAME                   = L["Armor"],
	ITEM_MOD_ATTACK_POWER_SHORT        = L["Attack Power"],
	ITEM_MOD_RANGED_ATTACK_POWER_SHORT = L["Ranged AP"],
	ITEM_MOD_FERAL_ATTACK_POWER_SHORT  = L["Feral AP"],
	ITEM_MOD_SPELL_POWER_SHORT         = L["Spell Power"],
	ITEM_MOD_SPELL_DAMAGE_DONE_SHORT   = L["Spell Damage"],
	ITEM_MOD_SPELL_HEALING_DONE_SHORT  = L["Healing"],
	ITEM_MOD_HIT_RATING_SHORT          = L["Hit"],
	ITEM_MOD_HIT_SPELL_RATING_SHORT    = L["Spell Hit"],
	ITEM_MOD_CRIT_RATING_SHORT         = L["Critical Strike"],
	ITEM_MOD_CRIT_SPELL_RATING_SHORT   = L["Spell Crit"],
	ITEM_MOD_HASTE_RATING_SHORT        = L["Haste"],
	ITEM_MOD_HASTE_SPELL_RATING_SHORT  = L["Spell Haste"],
	ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = L["Defense"],
	ITEM_MOD_DODGE_RATING_SHORT        = L["Dodge"],
	ITEM_MOD_PARRY_RATING_SHORT        = L["Parry"],
	ITEM_MOD_BLOCK_RATING_SHORT        = L["Block"],
	ITEM_MOD_BLOCK_VALUE_SHORT         = L["Block Value"],
	ITEM_MOD_POWER_REGEN0_SHORT        = L["MP5"],
	ITEM_MOD_DAMAGE_PER_SECOND_SHORT   = L["Weapon DPS"],
}

function D.StatLabel(key)
	if D.STAT_LABELS[key] then return D.STAT_LABELS[key] end
	local g = rawget(_G, key)
	if type(g) == "string" and g ~= "" then return g end
	return tostring(key):gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " ")
end

function D.GetItemStats(linkOrID)
	if not linkOrID then return nil end
	local link = linkOrID
	if type(linkOrID) == "number" then
		local meta = D.GetItemMeta(linkOrID)
		link = (meta and meta.link) or ("item:" .. tostring(linkOrID))
		D.RequestItem(linkOrID)
	end
	local CI = rawget(_G, "C_Item")
	local fn = (CI and CI.GetItemStats) or rawget(_G, "GetItemStats")
	if type(fn) ~= "function" then return nil end
	local ok, tbl = pcall(fn, link)
	if not ok or type(tbl) ~= "table" then return nil end
	return tbl
end

function D.ComputeStatDiff(mockupSlots, equippedMap)
	local eqMap = equippedMap or D.GetAllEquipped()
	local eqTotals, mkTotals = {}, {}
	local pending = 0
	local keysSeen = {}

	local function AddStats(dst, linkOrID)
		if not linkOrID then return end
		local st = D.GetItemStats(linkOrID)
		if not st then
			pending = pending + 1
			return
		end
		for k, v in pairs(st) do
			if type(v) == "number" and v ~= 0 then
				dst[k] = (dst[k] or 0) + v
				keysSeen[k] = true
			end
		end
	end

	for _, s in ipairs(D.SLOTS) do
		if s.tracked then
			local eq = eqMap[s.key]
			local eqRef = eq and (eq.link or eq.id) or nil
			local mkID = mockupSlots and mockupSlots[s.key] or nil
			if eqRef then AddStats(eqTotals, eqRef) end
			if mkID then
				AddStats(mkTotals, mkID)
			elseif eqRef then
				AddStats(mkTotals, eqRef)
			end
		end
	end

	local orderIdx = {}
	for i, k in ipairs(D.STAT_ORDER) do orderIdx[k] = i end
	local allKeys = {}
	for k in pairs(keysSeen) do allKeys[#allKeys + 1] = k end
	table.sort(allKeys, function(a, b)
		local ia, ib = orderIdx[a] or 999, orderIdx[b] or 999
		if ia ~= ib then return ia < ib end
		return tostring(a) < tostring(b)
	end)

	local rows = {}
	for _, k in ipairs(allKeys) do
		local ev = eqTotals[k] or 0
		local mv = mkTotals[k] or 0
		local dv = mv - ev
		if ev ~= 0 or mv ~= 0 or dv ~= 0 then
			rows[#rows + 1] = {
				key = k,
				label = D.StatLabel(k),
				equipped = math.floor(ev + 0.5),
				mockup = math.floor(mv + 0.5),
				delta = math.floor(dv + 0.5),
			}
		end
	end
	return { rows = rows, pendingCount = pending }
end

function D.SearchSlotItems(classToken, specKey, bracket, slotKey, filterMode, query, favorites, equippedMap)
	local entries = D.GetSlotEntries(classToken, specKey, bracket, slotKey)
	local eqMap = equippedMap or D.GetAllEquipped()
	local q = query and query:lower():gsub("^%s+", ""):gsub("%s+$", "") or ""
	local out = {}
	local seen = {}

	local function MatchQuery(meta, src)
		if q == "" then return true end
		if meta and meta.name and meta.name:lower():find(q, 1, true) then return true end
		if src and src:lower():find(q, 1, true) then return true end
		return false
	end

	local function Push(id, rank, src, cat, zone)
		if not id or seen[id] then return end
		local meta = D.GetItemMeta(id)
		if not MatchQuery(meta, src) then return end
		local own = D.GetOwnership(id, eqMap)
		if filterMode == "bis" and rank ~= "BiS" and rank ~= "Alt BiS" and rank ~= "Tier 0" and rank ~= "Tier 0.5" then return end
		if filterMode == "alt" and (rank == "BiS" or rank == "Tier 0" or rank == "Tier 0.5") then return end
		if filterMode == "favorites" and not (favorites and favorites[id]) then return end
		if filterMode == "owned" and own == "missing" then return end
		seen[id] = true
		out[#out + 1] = {
			id = id,
			r = rank or "Option",
			s = src or "",
			c = cat or "world",
			z = zone or "",
			meta = meta,
			ownership = own,
			isFavorite = favorites and favorites[id] ~= nil or false,
		}
	end

	for _, e in ipairs(entries) do
		Push(e.id, e.r, e.s, e.c, e.z)
	end
	-- Also include favorites explicitly tagged for this slot (or matching query when filterMode == "favorites")
	if favorites then
		for id, info in pairs(favorites) do
			if type(id) == "number" and not seen[id] then
				local fslot = type(info) == "table" and info.slot or nil
				if fslot == slotKey or filterMode == "favorites" then
					Push(id, "Favorite", type(info) == "table" and info.src or "", type(info) == "table" and info.cat or "world", type(info) == "table" and info.zone or "")
				end
			end
		end
	end
	-- Include currently equipped item if filterMode == "owned" or "all"
	local eq = eqMap[slotKey]
	if eq and eq.id and not seen[eq.id] and (filterMode == "owned" or filterMode == "all" or q ~= "") then
		Push(eq.id, L["Equipped"], L["Currently equipped"], "world", "")
	end
	return out
end

local PROFESSIONS = {
	"Leatherworking", "Tailoring", "Blacksmithing", "Engineering",
	"Enchanting", "Alchemy", "Cooking", "First Aid", "Fishing",
}

local function DetectProfession(src)
	if type(src) ~= "string" then return L["Crafted"] end
	for _, p in ipairs(PROFESSIONS) do
		if src:find(p, 1, true) then return p end
	end
	return L["Crafted"]
end

function D.BuildFarmChecklist(classToken, specKey, bracket, filterMode, hideOwned, favorites, equippedMap)
	local eqMap = equippedMap or D.GetAllEquipped()
	local mode = filterMode or "both" -- "both" | "bis" | "favorites"
	local items = {}
	local seen = {}

	local function AddItem(slotKey, slotLabel, e, isFav)
		if not e or not e.id or seen[e.id] then return end
		seen[e.id] = true
		local own = D.GetOwnership(e.id, eqMap)
		items[#items + 1] = {
			id = e.id,
			slotKey = slotKey,
			slotLabel = slotLabel or L["Gear"],
			entry = e,
			meta = D.GetItemMeta(e.id),
			ownership = own,
			isFavorite = isFav and true or false,
		}
	end

	if mode == "both" or mode == "bis" then
		for _, s in ipairs(D.SLOTS) do
			if s.tracked then
				local entries = D.GetSlotEntries(classToken, specKey, bracket, s.key)
				if entries and entries[1] then
					local top = entries[1]
					AddItem(s.key, s.label, top, favorites and favorites[top.id] ~= nil)
				end
			end
		end
	end
	if (mode == "both" or mode == "favorites") and favorites then
		for itemID, info in pairs(favorites) do
			if type(itemID) == "number" and not seen[itemID] then
				local sk = type(info) == "table" and info.slot or nil
				local sinfo = sk and D.SLOT_BY_KEY[sk]
				local e = {
					id = itemID,
					r = "Favorite",
					s = type(info) == "table" and info.src or "",
					c = type(info) == "table" and info.cat or "world",
					z = type(info) == "table" and info.zone or "",
				}
				-- Enrich from current bracket if present
				if sk then
					for _, cand in ipairs(D.GetSlotEntries(classToken, specKey, bracket, sk)) do
						if cand.id == itemID then e = cand break end
					end
				end
				AddItem(sk or "head", (sinfo and sinfo.label) or L["Favorite"], e, true)
			end
		end
	end

	local summary = { total = #items, equipped = 0, owned = 0, missing = 0 }
	local buckets = {
		instances = {},
		vendors   = {},
		crafted   = {},
		other     = {},
	}
	local bucketMaps = {
		instances = {},
		vendors   = {},
		crafted   = {},
		other     = {},
	}

	local function AddToGroup(bucketKey, groupName, item)
		local gname = (type(groupName) == "string" and groupName ~= "") and groupName or L["Other"]
		local g = bucketMaps[bucketKey][gname]
		if not g then
			g = { name = gname, items = {} }
			bucketMaps[bucketKey][gname] = g
			buckets[bucketKey][#buckets[bucketKey] + 1] = g
		end
		g.items[#g.items + 1] = item
	end

	for _, it in ipairs(items) do
		if it.ownership == "equipped" then
			summary.equipped = summary.equipped + 1
		elseif it.ownership == "owned" then
			summary.owned = summary.owned + 1
		else
			summary.missing = summary.missing + 1
		end
		if not (hideOwned and it.ownership ~= "missing") then
			local c = it.entry.c or "world"
			if c == "raid" or c == "dungeon" then
				AddToGroup("instances", it.entry.z or it.entry.npc or L["Dungeon / Raid"], it)
			elseif c == "vendor" then
				local grp = (it.entry.npc and it.entry.npc ~= "" and it.entry.z and it.entry.z ~= "" and (it.entry.npc .. ", " .. it.entry.z))
					or (it.entry.npc and it.entry.npc ~= "" and it.entry.npc)
					or (it.entry.z and it.entry.z ~= "" and it.entry.z)
					or L["Vendors & Reputation"]
				AddToGroup("vendors", grp, it)
			elseif c == "crafted" then
				AddToGroup("crafted", DetectProfession(it.entry.s), it)
			elseif c == "quest" then
				AddToGroup("other", (it.entry.z and it.entry.z ~= "" and (L["Quest"] .. " - " .. it.entry.z)) or L["Quests"], it)
			else
				AddToGroup("other", (it.entry.npc and it.entry.npc ~= "" and it.entry.npc) or (it.entry.z and it.entry.z ~= "" and it.entry.z) or L["World Drop / Rare"], it)
			end
		end
	end

	for _, list in pairs(buckets) do
		table.sort(list, function(a, b)
			if #a.items ~= #b.items then return #a.items > #b.items end
			return a.name < b.name
		end)
	end

	return { summary = summary, buckets = buckets }
end

--------------------------------------------------------------------------------
-- Shift-click item linking into chat (1.2.129), the game's own way: Shift-click an item in Gear Tracker
-- puts its link in the open chat line. Valhalla's Links.lua post-hooks the chat's link function, so a
-- focused Valhalla text box takes the link the same way.
--------------------------------------------------------------------------------
D.LINK_QUALITY_HEX = {
	[0] = "ff9d9d9d", -- poor
	[1] = "ffffffff", -- common
	[2] = "ff1eff00", -- uncommon
	[3] = "ff0070dd", -- rare
	[4] = "ffa335ee", -- epic
	[5] = "ffff8000", -- legendary
	[6] = "ffe6cc80", -- artifact
	[7] = "ff00ccff", -- heirloom
}

local function IsItemHyperlink(link)
	return type(link) == "string" and link:find("|Hitem:", 1, true) ~= nil and link:find("|h[", 1, true) ~= nil
end

function D.GetItemChatLink(itemID, fallbackLink)
	if IsItemHyperlink(fallbackLink) then return fallbackLink end
	itemID = tonumber(itemID) or (type(fallbackLink) == "string" and D.ParseItemID(fallbackLink)) or nil
	if not itemID then return nil end
	local CI = rawget(_G, "C_Item")
	local link
	if CI and CI.GetItemInfo then
		local ok, _, l = pcall(CI.GetItemInfo, itemID)
		if ok then link = l end
	end
	if not IsItemHyperlink(link) and rawget(_G, "GetItemInfo") then
		local ok, _, l = pcall(GetItemInfo, itemID)
		if ok then link = l end
	end
	if IsItemHyperlink(link) then return link end
	-- not cached yet: build the link from the bundled item data
	local meta = ns.GearBiS and ns.GearBiS.ITEMS and ns.GearBiS.ITEMS[itemID]
	if not (meta and meta.n) then return nil end
	local hex = D.LINK_QUALITY_HEX[meta.q or 1] or D.LINK_QUALITY_HEX[1]
	return "|c" .. hex .. "|Hitem:" .. tostring(itemID) .. "::::::::|h[" .. meta.n .. "]|h|r"
end

local function ShiftHeld()
	local imc = rawget(_G, "IsModifiedClick")
	if type(imc) == "function" then
		local ok, v = pcall(imc, "CHATLINK")
		if ok and v then return true end
	end
	local sk = rawget(_G, "IsShiftKeyDown")
	if type(sk) == "function" then
		local ok, v = pcall(sk)
		if ok and v then return true end
	end
	return false
end
D.IsChatLinkClick = ShiftHeld

-- returns true when Shift was held for a chat link: the caller then skips its normal click action,
-- even if no chat line was open to take the link (so a Shift-click never selects or slots an item)
function D.HandleItemModifiedClick(itemID, fallbackLink)
	if not ShiftHeld() then return false end
	if not itemID and not fallbackLink then return true end
	local link = D.GetItemChatLink(itemID, fallbackLink)
	if not link then return true end
	local insert = (rawget(_G, "ChatFrameUtil") and ChatFrameUtil.InsertLink) or rawget(_G, "ChatEdit_InsertLink")
	if type(insert) == "function" then
		local ok, took = pcall(insert, link)
		if ok and took then return true end
	end
	local hmi = rawget(_G, "HandleModifiedItemClick")
	if type(hmi) == "function" then pcall(hmi, link) end
	return true
end
