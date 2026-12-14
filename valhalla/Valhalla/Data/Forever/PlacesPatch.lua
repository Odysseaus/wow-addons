-- Valhalla 1.2.89: Valhalla-only patch to Data/Forever/Places.lua (Forever raids).
-- Loaded right after Places.lua (see Valhalla.toc). Places.lua is generated and may be synced from
-- OpenMap again; this file keeps Valhalla's raid list whatever that file says, and does nothing that
-- is already done, so it is safe to run on data that has the changes already.
--   - not in WoW Forever: Zul'Gurub (309), Ruins of Ahn'Qiraj (509), Ahn'Qiraj Temple (531),
--     Molten Core (409) and Blackwing Lair (469). A pin left with no instances is dropped.
--     Blackrock Mountain keeps Lower and Upper Blackrock Spire. Onyxia's Lair (249) stays.
--   - The Barrow Deeps (3052, raid) is added to the Blackmaw Hold pin (2974) as its second entry:
--     its third way in is inside Blackmaw Hold. The pin keeps the dungeon icon (not all raids).
--   WoW Forever's raids: Onyxia's Lair, Hyjal Summit (2981) and The Barrow Deeps (3052).

local _, ns = ...

local REMOVE = { [309] = true, [509] = true, [531] = true, [409] = true, [469] = true }

function ns.ApplyPlacesPatch(places)
	places = places or ns.MapPlaces
	if not places or type(places.instances) ~= "table" then return end
	local list, out = places.instances, {}
	for _, g in ipairs(list) do
		local kept, blackmaw, hasDeeps = {}, false, false
		for _, inst in ipairs(g[4] or {}) do
			if inst[1] == 2974 then blackmaw = true end
			if inst[1] == 3052 then hasDeeps = true end
			if not REMOVE[inst[1]] then kept[#kept + 1] = inst end
		end
		if blackmaw and not hasDeeps then
			kept[#kept + 1] = { 3052, "The Barrow Deeps", true, nil, nil }
		end
		if #kept > 0 then
			g[4] = kept
			out[#out + 1] = g
		end
	end
	for i = #list, 1, -1 do list[i] = nil end
	for i, g in ipairs(out) do list[i] = g end
end

ns.ApplyPlacesPatch()
