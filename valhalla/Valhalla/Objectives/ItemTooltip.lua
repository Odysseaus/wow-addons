--------------------------------------------------------------------------------
-- (1.2.63) On a bag (or item) tooltip: whether this item is for a quest you currently have,
-- and which one. Leftover quest items (abandoned, or finished) are marked as such; an item
-- that starts a quest you don't have yet says so. Normal items get no line.
-- Taint-safe: TooltipDataProcessor's post-call for items, else HookScript OnTooltipSetItem
-- on GameTooltip and ItemRefTooltip (the same pattern as Investments/Tooltip.lua). Only
-- AddLine; every game read is pcall'd. Setting: "Quest on item tooltips" (questItemTooltip,
-- on by default).
--------------------------------------------------------------------------------
local _, ns = ...
local L = ns.L
local mod = ns:GetModule("objectives")

local T = {}
mod.ItemTooltip = T

local GREEN_R, GREEN_G, GREEN_B = 0.1, 1, 0.1
local GOLD_R, GOLD_G, GOLD_B = 1, 0.82, 0
local GREY_R, GREY_G, GREY_B = 0.5, 0.5, 0.5

local cache = { byItem = {}, byName = {}, built = false }
local dirty = true

local function Call(fn, ...)
	if type(fn) ~= "function" then return end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if ok then return a, b, c, d, e end
end

function T.On()
	return not mod.db or mod.db.questItemTooltip ~= false
end

local function ItemName(id)
	if not id then return nil end
	local GetItemInfo = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	local name = Call(GetItemInfo, id)
	return type(name) == "string" and name ~= "" and name or nil
end

local function Escape(s)
	return (s:gsub("(%W)", "%%%1"))
end

-- the item's full name as a phrase in the objective text (edges at start/end or a non-letter)
local function NameIn(text, name)
	if type(text) ~= "string" or type(name) ~= "string" or name == "" then return false end
	local a, b = text:lower(), name:lower()
	if a == b then return true end
	local pat = Escape(b)
	local i, j = a:find(pat)
	if not i then return false end
	local before = i == 1 or not a:sub(i - 1, i - 1):find("%a")
	local after = j == #a or not a:sub(j + 1, j + 1):find("%a")
	return before and after
end

local function IsItemObjective(o)
	if type(o) ~= "table" then return false end
	local t = o.type
	if type(t) == "string" and t:lower() == "item" then return true end
	local ot = o.objectiveType
	if ot == "item" or ot == 1 then return true end   -- (1 is item on some clients)
	return false
end

local function Title(id, fallback)
	local Q = rawget(_G, "C_QuestLog")
	local name = Q and Call(Q.GetTitleForQuestID, id)
	if type(name) == "string" and name ~= "" then return name end
	if type(fallback) == "string" and fallback ~= "" then return fallback end
	return nil
end

local function OnQuest(id)
	local Q = rawget(_G, "C_QuestLog")
	return Q and Call(Q.IsOnQuest, id) and true or false
end

local function Finished(id)
	local Q = rawget(_G, "C_QuestLog")
	return Q and Call(Q.IsQuestFlaggedCompleted, id) and true or false
end

function T.Rebuild()
	dirty = false
	cache = { byItem = {}, byName = {}, built = true }
	local Q = rawget(_G, "C_QuestLog")
	if not Q then return cache end
	local n = Call(Q.GetNumQuestLogEntries) or 0
	local special = rawget(_G, "GetQuestLogSpecialItemInfo")
	for i = 1, n do
		local info = Call(Q.GetInfo, i)
		local id = info and not info.isHeader and info.questID
		if not id then id = Call(Q.GetQuestIDForLogIndex, i) end
		local header = info and info.isHeader
		if id and not header then
			local name = (info and info.title) or Title(id)
			local link, item = Call(special, i)
			local itemID = type(link) == "string" and tonumber(link:match("item:(%d+)"))
			if itemID then
				cache.byItem[itemID] = { kind = "active", questID = id, name = name }
			end
			local objs = Call(Q.GetQuestObjectives, id)
			if type(objs) == "table" then
				for _, o in ipairs(objs) do
					if type(o) == "table" and (IsItemObjective(o) or (o.numRequired and o.numRequired > 0)) then
						local text = o.text
						local entry = { kind = "active", questID = id, name = name,
							fulfilled = tonumber(o.numFulfilled), required = tonumber(o.numRequired), text = text }
						-- an item-typed objective: keep it for name matching
						if text or IsItemObjective(o) then
							cache.byName[#cache.byName + 1] = entry
						end
					end
				end
			end
		end
	end
	return cache
end

local function Ensure()
	if dirty or not cache.built then T.Rebuild() end
end

local function Progress(e)
	local f, r = e and e.fulfilled, e and e.required
	if f and r and r > 0 then return (" (%d/%d)"):format(f, r) end
	return ""
end

local function ActiveLine(e)
	local name = e and e.name
	if type(name) ~= "string" or name == "" then name = Title(e and e.questID) end
	if type(name) ~= "string" or name == "" then return nil end
	return (L["Quest: %s"]):format(name) .. Progress(e), GREEN_R, GREEN_G, GREEN_B
end

-- prefer an exact special-item id, else an objective whose text contains the item's name
local function FromLog(id)
	Ensure()
	local hit = id and cache.byItem[id]
	if hit then
		-- attach progress from a matching objective of the same quest, if any
		local iname = ItemName(id)
		if iname then
			for _, e in ipairs(cache.byName) do
				if e.questID == hit.questID and NameIn(e.text, iname) then
					hit = { kind = "active", questID = hit.questID, name = hit.name,
						fulfilled = e.fulfilled, required = e.required }
					break
				end
			end
		end
		return hit
	end
	local iname = ItemName(id)
	if not iname then return nil end
	for _, e in ipairs(cache.byName) do
		if NameIn(e.text, iname) then return e end
	end
	return nil
end

local function QuestInfo(bag, slot)
	if bag == nil or slot == nil then return end
	local C = rawget(_G, "C_Container")
	if C and type(C.GetContainerItemQuestInfo) == "function" then
		local info = Call(C.GetContainerItemQuestInfo, bag, slot)
		if type(info) == "table" then
			return info.isQuestItem and true or false, info.questID, info.isActive and true or false
		end
	end
	local g = rawget(_G, "GetContainerItemQuestInfo")
	if type(g) == "function" then
		local ok, a, b, c = pcall(g, bag, slot)
		if ok then
			if type(a) == "table" then
				return a.isQuestItem and true or false, a.questID, a.isActive and true or false
			end
			return a and true or false, b, c and true or false
		end
	end
end

function T.BagSlot(tip, data)
	if type(data) == "table" then
		if data.bagIndex ~= nil and data.slotIndex ~= nil then return data.bagIndex, data.slotIndex end
		local args = data.getterArgs
		local getter = data.getterName
		if type(args) == "table" and (getter == "GetBagItem" or getter == "GetBagItemChild") then
			return args[1], args[2]
		end
	end
	if not tip or not tip.GetOwner then return end
	local owner = Call(tip.GetOwner, tip)
	if type(owner) ~= "table" then return end
	local bag = (owner.GetBagID and Call(owner.GetBagID, owner)) or owner.bagID or owner.bagIndex
	local slot = (owner.GetID and Call(owner.GetID, owner)) or owner.slot or owner.slotIndex
	return bag, slot
end

function T.Line(id, bag, slot)
	if not T.On() then return end
	id = tonumber(id)
	local log = FromLog(id)
	if log then return ActiveLine(log) end

	local isQuestItem, questID, isActive = QuestInfo(bag, slot)
	if isActive and questID and OnQuest(questID) then
		return ActiveLine({ questID = questID, name = Title(questID) })
	end
	if isActive and questID then
		return ActiveLine({ questID = questID, name = Title(questID) })
	end
	if questID and OnQuest(questID) then
		return ActiveLine({ questID = questID, name = Title(questID) })
	end
	if questID and Finished(questID) then
		return L["Quest finished"], GREY_R, GREY_G, GREY_B
	end
	if questID and not OnQuest(questID) then
		local name = Title(questID)
		if name then return (L["Starts a quest: %s"]):format(name), GOLD_R, GOLD_G, GOLD_B end
		return L["Starts a quest"], GOLD_R, GOLD_G, GOLD_B
	end
	if isQuestItem then
		return L["No active quest"], GREY_R, GREY_G, GREY_B
	end
	return
end

function T.OnItem(tip, data)
	if not T.On() then return end
	if not tip or (tip.IsForbidden and tip:IsForbidden()) then return end
	if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then return end
	local id = type(data) == "table" and data.id
	if not id and tip.GetItem then
		local _, link = Call(tip.GetItem, tip)
		id = type(link) == "string" and tonumber(link:match("item:(%d+)"))
	end
	if not id then return end
	local bag, slot = T.BagSlot(tip, data)
	local ok, text, r, g, b = pcall(T.Line, id, bag, slot)
	if not ok or not text then return end
	if tip.AddLine then
		Call(tip.AddLine, tip, text, r, g, b)
	end
end

function T.Hook()
	if T.hooked then return T.hooked end
	local TDP = rawget(_G, "TooltipDataProcessor")
	local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
	if TDP and TDP.AddTooltipPostCall and kind then
		TDP.AddTooltipPostCall(kind, T.OnItem)
		T.hooked = "processor"
	else
		for _, tip in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
			if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", function(t) T.OnItem(t) end) end
		end
		T.hooked = "script"
	end
	return T.hooked
end

function T.OnQuestLogUpdate()
	dirty = true
end

T.Hook()
if ns.RegisterEvent then
	ns.RegisterEvent(T, "QUEST_LOG_UPDATE", function() T.OnQuestLogUpdate() end)
	ns.RegisterEvent(T, "PLAYER_LOGIN", function() T.Hook() dirty = true end)
end
