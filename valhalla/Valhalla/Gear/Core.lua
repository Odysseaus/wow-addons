-- Gear Tracker core module & per-character persistence (1.2.124)
-- Stores favorites, selected class/spec/bracket, and Phase 2 loadouts in ValhallaCharDB.gear.
-- Provides /vgear (open tab) and /vgear diag (persist diagnostic snapshot to ValhallaDB.gearDiag).

local _, ns = ...
local L = ns.L
local D = ns.GearData

local spec = {
	defaults = { enabled = true },
	charDefaults = {
		favorites = {},
		class = nil,
		spec = nil,
		bracket = "preraid",
		loadouts = {},
	},
}
local mod = ns:NewModule("gear", spec)

local G = {}
ns.Gear = G
G.modelFrameType = "uninitialized"

local listeners = {}
function G.OnChanged(fn)
	if type(fn) == "function" then listeners[#listeners + 1] = fn end
end
local function Notify()
	for _, fn in ipairs(listeners) do pcall(fn) end
end

function G.DB()
	if not mod.char then
		ValhallaCharDB = ValhallaCharDB or {}
		ValhallaCharDB.gear = ValhallaCharDB.gear or {}
		mod.char = ValhallaCharDB.gear
	end
	local c = mod.char
	if type(c.favorites) ~= "table" then c.favorites = {} end
	if type(c.loadouts) ~= "table" then c.loadouts = {} end
	if type(c.bracket) ~= "string" then c.bracket = "preraid" end
	return c
end

local function PlayerClassToken()
	if rawget(_G, "UnitClass") then
		local ok, _, tok = pcall(UnitClass, "player")
		if ok and tok and ns.GearBiS and ns.GearBiS.SPECS and ns.GearBiS.SPECS[tok] then
			return tok
		end
	end
	return (ns.GearBiS and ns.GearBiS.CLASS_ORDER and ns.GearBiS.CLASS_ORDER[1]) or "DRUID"
end

function G.GetSelection()
	local db = G.DB()
	local cls = db.class
	if not cls or not (ns.GearBiS and ns.GearBiS.SPECS and ns.GearBiS.SPECS[cls]) then
		cls = PlayerClassToken()
	end
	local specs = D.GetSpecsForClass(cls)
	local spec = db.spec
	local validSpec = false
	for _, s in ipairs(specs) do if s.key == spec then validSpec = true break end end
	if not validSpec then spec = specs[1] and specs[1].key or nil end

	local brackets = spec and D.GetBracketsForSpec(cls, spec) or {}
	local bracket = db.bracket or "preraid"
	local validBr = false
	for _, b in ipairs(brackets) do if b.key == bracket then validBr = true break end end
	if not validBr then bracket = brackets[1] and brackets[1].key or "preraid" end

	return cls, spec, bracket
end

function G.SetSelection(cls, spec, bracket)
	local db = G.DB()
	if cls then db.class = cls end
	if spec then db.spec = spec end
	if bracket then db.bracket = bracket end
	-- Re-validate so spec/bracket stay consistent with chosen class
	local c, s, b = G.GetSelection()
	db.class, db.spec, db.bracket = c, s, b
	Notify()
	return c, s, b
end

function G.IsFavorite(itemID)
	if not itemID then return false end
	return G.DB().favorites[itemID] ~= nil
end

function G.GetFavorites()
	return G.DB().favorites
end

function G.ToggleFavorite(itemID, slotKey, entry)
	if not itemID then return false end
	local favs = G.DB().favorites
	if favs[itemID] then
		favs[itemID] = nil
		Notify()
		return false
	end
	favs[itemID] = {
		slot = slotKey,
		src = entry and entry.s or nil,
		cat = entry and entry.c or nil,
		zone = entry and entry.z or nil,
		added = rawget(_G, "time") and time() or 0,
	}
	Notify()
	return true
end

function G.BuildDiag()
	local cls, spec, bracket = G.GetSelection()
	local eq = D.GetAllEquipped()
	local eqCount = 0
	local eqSummary = {}
	for _, s in ipairs(D.SLOTS) do
		local e = eq[s.key]
		if e and e.id then
			eqCount = eqCount + 1
			eqSummary[s.key] = { id = e.id, name = e.name, ilvl = e.ilvl, q = e.quality }
		end
	end
	local favCount = 0
	for _ in pairs(G.GetFavorites()) do favCount = favCount + 1 end
	local prog = D.ComputeProgress(cls, spec, bracket, G.GetFavorites(), eq)
	return {
		at = rawget(_G, "date") and date("%Y-%m-%d %H:%M:%S") or "",
		version = ns.version or "1.2.124",
		modelFrameType = G.modelFrameType,
		class = cls,
		spec = spec,
		bracket = bracket,
		equippedCount = eqCount,
		equippedSlots = eqSummary,
		favoriteCount = favCount,
		progress = { equippedBiS = prog.equippedBiS, totalSlots = prog.totalSlots, missingCount = prog.missingCount },
		bundled = ns.GearBiS and ns.GearBiS.META or nil,
	}
end

function G.RunDiag()
	local snap = G.BuildDiag()
	ValhallaDB = ValhallaDB or {}
	ValhallaDB.gearDiag = snap
	ns:Print(L["Gear Tracker diag saved to ValhallaDB.gearDiag (%s / %s / %s, model=%s, equipped=%d, BiS=%d/%d). Run /reload to write it to disk."],
		tostring(snap.class), tostring(snap.spec), tostring(snap.bracket),
		tostring(snap.modelFrameType), snap.equippedCount or 0,
		snap.progress and snap.progress.equippedBiS or 0,
		snap.progress and snap.progress.totalSlots or 0)
	return snap
end

function G.Open()
	local inv = ns:GetModule("invest")
	if inv and inv.I and inv.I.Tabs and inv.I.Tabs.Open then
		return inv.I.Tabs.Open("gear")
	end
	ns:Print(L["Gear Tracker needs the Valhalla window tabs to be enabled."])
	return false
end

function mod:OnEnable()
	G.DB()
	if rawget(_G, "SlashCmdList") then
		SLASH_VALHALLAGEAR1 = "/vgear"
		SlashCmdList.VALHALLAGEAR = function(msg)
			local cmd = (msg or ""):match("^%s*(%S+)")
			cmd = cmd and cmd:lower() or ""
			if cmd == "diag" then
				G.RunDiag()
			else
				G.Open()
			end
		end
	end
end
