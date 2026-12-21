-- Gear Tracker item tooltips: BiS lists and Tier sets (1.2.128)
-- Adds lines at the bottom of item tooltips (GameTooltip and ItemRefTooltip), following the hook pattern of
-- Investments/Tooltip.lua and Objectives/ItemTooltip.lua:
--   TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn), else HookScript("OnTooltipSetItem").
-- Lines (per the per-character settings in ValhallaCharDB.gear.tooltip):
--   T0 item: Druid (Wildheart)
--   T0.5 item: Druid Feral DPS
--   T1.0 item: Druid Balance
--   BiS item: Hunter Beast Mastery (Phase 1, Pre-raid)
--   Alt BiS item: ...
-- Data: ns.GearBiS (BiS lists) and ns.GearSets (T0, T0.5, T1). The item index is built once, on the first hover.

local _, ns = ...
local L = ns.L

local TT = {}
ns.GearTooltip = TT

TT.BRACKET_ORDER = { "phase1", "preraid", "level30" }
TT.BRACKET_SHORT = { phase1 = "Phase 1", preraid = "Pre-raid", level30 = "Level 30" }
TT.TIER_ORDER = { "t0", "t05", "t1" }
TT.RANK_MODES = { bis = true, all = true }

--------------------------------------------------------------------------------
-- Settings (per character: ValhallaCharDB.gear.tooltip)
--------------------------------------------------------------------------------
local function GearDB()
	local G = ns.Gear
	if G and G.DB then return G.DB() end
	ValhallaCharDB = ValhallaCharDB or {}
	ValhallaCharDB.gear = ValhallaCharDB.gear or {}
	return ValhallaCharDB.gear
end

local function PlayerClass()
	if rawget(_G, "UnitClass") then
		local ok, _, tok = pcall(UnitClass, "player")
		if ok and tok and ns.GearBiS and ns.GearBiS.SPECS and ns.GearBiS.SPECS[tok] then return tok end
	end
	return (ns.GearBiS and ns.GearBiS.CLASS_ORDER and ns.GearBiS.CLASS_ORDER[1]) or "DRUID"
end
TT.PlayerClass = PlayerClass

local function CurrentSpec()
	local G = ns.Gear
	if G and G.GetSelection then
		local _, spec = G.GetSelection()
		if spec then return spec end
	end
	local D = ns.GearData
	local specs = D and D.GetSpecsForClass and D.GetSpecsForClass(PlayerClass()) or {}
	return specs[1] and specs[1].key or nil
end

function TT.DB()
	local g = GearDB()
	local t = g.tooltip
	if type(t) ~= "table" then t = {}; g.tooltip = t end
	if type(t.enabled) ~= "boolean" then t.enabled = true end
	if not TT.RANK_MODES[t.rankMode] then t.rankMode = "bis" end
	if type(t.brackets) ~= "table" then t.brackets = {} end
	if t.brackets.phase1 == nil then t.brackets.phase1 = true end
	if t.brackets.preraid == nil then t.brackets.preraid = true end
	if t.brackets.level30 == nil then t.brackets.level30 = false end
	if type(t.tiers) ~= "table" then t.tiers = {} end
	for _, k in ipairs(TT.TIER_ORDER) do
		if t.tiers[k] == nil then t.tiers[k] = true end
	end
	if type(t.ownSpecs) ~= "table" or t.ownSpecsClass ~= PlayerClass() then
		t.ownSpecs = {}
		local spec = CurrentSpec()
		if spec then t.ownSpecs[spec] = true end
		t.ownSpecsClass = PlayerClass()
	end
	if type(t.showOtherClasses) ~= "boolean" then t.showOtherClasses = false end
	if type(t.otherClasses) ~= "table" then t.otherClasses = {} end
	for _, c in ipairs((ns.GearBiS and ns.GearBiS.CLASS_ORDER) or {}) do
		if c ~= PlayerClass() and t.otherClasses[c] == nil then t.otherClasses[c] = true end
	end
	return t
end

local function Notify()
	TT.revision = (TT.revision or 0) + 1
	for _, fn in ipairs(TT.listeners or {}) do pcall(fn) end
end
function TT.OnChanged(fn)
	TT.listeners = TT.listeners or {}
	TT.listeners[#TT.listeners + 1] = fn
end

function TT.Set(key, value)
	local t = TT.DB()
	if key == "enabled" or key == "showOtherClasses" then
		t[key] = value and true or false
	elseif key == "rankMode" then
		if TT.RANK_MODES[value] then t.rankMode = value end
	end
	Notify()
	return t[key]
end

function TT.SetBracket(bracket, on)
	local t = TT.DB()
	if TT.BRACKET_SHORT[bracket] then t.brackets[bracket] = on and true or false end
	Notify()
end

function TT.SetTier(tier, on)
	local t = TT.DB()
	for _, k in ipairs(TT.TIER_ORDER) do
		if k == tier then t.tiers[k] = on and true or false end
	end
	Notify()
end

function TT.SetOwnSpec(spec, on)
	local t = TT.DB()
	if spec then t.ownSpecs[spec] = on and true or nil end
	Notify()
end

function TT.SetOtherClass(cls, on)
	local t = TT.DB()
	if cls and cls ~= PlayerClass() then t.otherClasses[cls] = on and true or false end
	Notify()
end

function TT.SetAllOtherClasses(on)
	local t = TT.DB()
	for _, c in ipairs((ns.GearBiS and ns.GearBiS.CLASS_ORDER) or {}) do
		if c ~= PlayerClass() then t.otherClasses[c] = on and true or false end
	end
	Notify()
end

-- snapshot for /vgear diag
function TT.Snapshot()
	local t = TT.DB()
	local function copy(src)
		local o = {}
		for k, v in pairs(src or {}) do o[k] = v end
		return o
	end
	return {
		enabled = t.enabled, rankMode = t.rankMode, brackets = copy(t.brackets), tiers = copy(t.tiers),
		ownSpecs = copy(t.ownSpecs), showOtherClasses = t.showOtherClasses, otherClasses = copy(t.otherClasses),
		hooked = TT.hooked, indexItems = TT.indexCount,
	}
end

--------------------------------------------------------------------------------
-- Index: itemID -> { bis = {...}, t0 = {...}, t05 = {...}, t1 = {...} }
--------------------------------------------------------------------------------
local function ClassLabel(cls)
	local G = ns.GearBiS
	return (G and G.CLASS_LABELS and G.CLASS_LABELS[cls]) or cls
end

local function SpecLabel(cls, spec)
	local G = ns.GearBiS
	local sd = G and G.SPECS and G.SPECS[cls] and G.SPECS[cls][spec]
	return (sd and sd.label) or spec
end

local function SpecsOf(cls)
	local D = ns.GearData
	if D and D.GetSpecsForClass then return D.GetSpecsForClass(cls) end
	return {}
end

local function ShortSetName(name)
	if type(name) ~= "string" then return nil end
	local s = name:gsub("^The ", "")
	s = s:gsub("^Battlegear of ", ""):gsub("^Vestments of the ", ""):gsub("^Vestments of ", "")
	s = s:gsub(" Raiment$", ""):gsub(" Armor$", ""):gsub(" Regalia$", "")
	s = s:gsub("'s$", "'s")
	return s
end
TT.ShortSetName = ShortSetName

function TT.BuildIndex()
	if TT.index then return TT.index end
	local G = ns.GearBiS
	local S = ns.GearSets
	if not G then return nil end
	local idx = {}
	local count = 0
	local function Slot(id)
		local e = idx[id]
		if not e then e = {}; idx[id] = e; count = count + 1 end
		return e
	end
	local classes = G.CLASS_ORDER or {}
	-- BiS lists
	for _, cls in ipairs(classes) do
		for _, sp in ipairs(SpecsOf(cls)) do
			local sd = G.SPECS[cls] and G.SPECS[cls][sp.key]
			for _, br in ipairs(TT.BRACKET_ORDER) do
				local b = sd and sd.brackets and sd.brackets[br]
				if b then
					for _, list in pairs(b) do
						if type(list) == "table" then
							for _, ent in ipairs(list) do
								if type(ent) == "table" and ent.id then
									local e = Slot(ent.id)
									e.bis = e.bis or {}
									local dup = false
									for _, x in ipairs(e.bis) do
										if x.cls == cls and x.spec == sp.key and x.bracket == br and x.rank == ent.r then dup = true break end
									end
									if not dup then
										e.bis[#e.bis + 1] = { cls = cls, spec = sp.key, bracket = br, rank = ent.r or "BiS" }
									end
								end
							end
						end
					end
				end
			end
		end
	end
	if S then
		-- Tier 0: one set per class
		for _, cls in ipairs(classes) do
			local t = S.T0 and S.T0[cls]
			for _, p in pairs(t and t.pieces or {}) do
				if p.id then
					local e = Slot(p.id)
					e.t0 = e.t0 or {}
					e.t0[#e.t0 + 1] = { cls = cls, set = t.name }
				end
			end
		end
		-- Tier 0.5 and Tier 1.0: variants mapped to the specs that use them
		local function AddVariants(tbl, map, key)
			for _, cls in ipairs(classes) do
				local t = tbl and tbl[cls]
				local vm = map and map[cls]
				if t and t.variants and vm then
					local specsFor = {}
					for _, sp in ipairs(SpecsOf(cls)) do
						local vk = vm[sp.key]
						if vk then specsFor[vk] = specsFor[vk] or {}; table.insert(specsFor[vk], sp.key) end
					end
					local variantCount = 0
					for _ in pairs(t.variants) do variantCount = variantCount + 1 end
					for vk, v in pairs(t.variants) do
						for _, id in pairs(v.pieces or {}) do
							local e = Slot(id)
							e[key] = e[key] or {}
							local dup = false
							for _, x in ipairs(e[key]) do if x.cls == cls and x.variant == vk then dup = true break end end
							if not dup then
								e[key][#e[key] + 1] = { cls = cls, variant = vk, specs = specsFor[vk] or {}, label = v.label,
									set = v.name or t.name, shared = variantCount == 1 }
							end
						end
					end
				end
			end
		end
		AddVariants(S.T05, S.SPEC_VARIANT, "t05")
		AddVariants(S.T1, S.T1_SPEC_VARIANT, "t1")
	end
	TT.index = idx
	TT.indexCount = count
	return idx
end

function TT.Lookup(itemID)
	local idx = TT.BuildIndex()
	return idx and itemID and idx[itemID] or nil
end

--------------------------------------------------------------------------------
-- Lines
--------------------------------------------------------------------------------
local function ClassColor(cls)
	local c = (rawget(_G, "C_ClassColor") and C_ClassColor.GetClassColor and C_ClassColor.GetClassColor(cls))
		or (rawget(_G, "RAID_CLASS_COLORS") and RAID_CLASS_COLORS[cls])
	if c and c.r then return c.r, c.g, c.b end
	return 1, 0.82, 0
end

local CLASS_INDEX = {}
local function ClassOrder(cls)
	if not next(CLASS_INDEX) then
		for i, c in ipairs((ns.GearBiS and ns.GearBiS.CLASS_ORDER) or {}) do CLASS_INDEX[c] = i end
	end
	return CLASS_INDEX[cls] or 99
end

-- which specs of a class are shown: own class -> ownSpecs; other classes -> showOtherClasses and otherClasses
local function SpecShown(t, own, cls, spec)
	if cls == own then return t.ownSpecs[spec] == true end
	return t.showOtherClasses and t.otherClasses[cls] ~= false
end

local function ClassShown(t, own, cls)
	if cls == own then
		for _, v in pairs(t.ownSpecs) do if v then return true end end
		return false
	end
	return t.showOtherClasses and t.otherClasses[cls] ~= false
end

-- returns a list of { text, r, g, b } for the item, honoring settings
function TT.Lines(itemID)
	local t = TT.DB()
	if not t.enabled then return {} end
	local e = TT.Lookup(itemID)
	if not e then return {} end
	local own = PlayerClass()
	local out = {}
	local function Add(text, cls)
		local r, g, b = ClassColor(cls)
		out[#out + 1] = { text = text, r = r, g = g, b = b }
	end
	local function ByClass(a, b)
		local ia, ib = ClassOrder(a.cls), ClassOrder(b.cls)
		if ia ~= ib then
			-- own class first
			if a.cls == own then return true end
			if b.cls == own then return false end
			return ia < ib
		end
		return tostring(a.spec or a.variant or "") < tostring(b.spec or b.variant or "")
	end

	-- Tier 0: class only
	if t.tiers.t0 and e.t0 then
		local list = {}
		for _, x in ipairs(e.t0) do if ClassShown(t, own, x.cls) then list[#list + 1] = x end end
		table.sort(list, ByClass)
		for _, x in ipairs(list) do
			local short = ShortSetName(x.set)
			Add(L["T0 item: %s"]:format(ClassLabel(x.cls)) .. (short and (" (" .. short .. ")") or ""), x.cls)
		end
	end
	-- Tier 0.5 and Tier 1.0: one line per shown spec of the variant (class only when the class has one set)
	for _, tier in ipairs({ { key = "t05", label = L["T0.5 item: %s"] }, { key = "t1", label = L["T1.0 item: %s"] } }) do
		if t.tiers[tier.key] and e[tier.key] then
			local list = {}
			for _, x in ipairs(e[tier.key]) do
				if x.shared or #x.specs == 0 then
					if ClassShown(t, own, x.cls) then list[#list + 1] = { cls = x.cls, text = ClassLabel(x.cls), variant = x.variant } end
				else
					for _, spec in ipairs(x.specs) do
						if SpecShown(t, own, x.cls, spec) then
							list[#list + 1] = { cls = x.cls, spec = spec, text = ClassLabel(x.cls) .. " " .. SpecLabel(x.cls, spec), variant = x.variant }
						end
					end
				end
			end
			table.sort(list, ByClass)
			for _, x in ipairs(list) do Add(tier.label:format(x.text), x.cls) end
		end
	end

	-- BiS lists: merge brackets for the same class + spec + rank kind
	if e.bis then
		local groups, order = {}, {}
		for _, x in ipairs(e.bis) do
			if t.brackets[x.bracket] and SpecShown(t, own, x.cls, x.spec) then
				local kind
				if x.rank == "BiS" then kind = "BiS"
				elseif x.rank == "Alt BiS" then kind = "Alt BiS"
				elseif t.rankMode == "all" then kind = x.rank end
				if kind then
					local gk = x.cls .. "/" .. x.spec .. "/" .. kind
					local g = groups[gk]
					if not g then
						g = { cls = x.cls, spec = x.spec, kind = kind, brackets = {} }
						groups[gk] = g
						order[#order + 1] = g
					end
					g.brackets[x.bracket] = true
				end
			end
		end
		local kindRank = { ["BiS"] = 1, ["Alt BiS"] = 2 }
		table.sort(order, function(a, b)
			if a.cls ~= b.cls then return ByClass(a, b) end
			if a.spec ~= b.spec then return a.spec < b.spec end
			local ka, kb = kindRank[a.kind] or 3, kindRank[b.kind] or 3
			if ka ~= kb then return ka < kb end
			return a.kind < b.kind
		end)
		for _, g in ipairs(order) do
			local brs = {}
			for _, br in ipairs(TT.BRACKET_ORDER) do
				if g.brackets[br] then brs[#brs + 1] = TT.BRACKET_SHORT[br] end
			end
			local prefix = (g.kind == "BiS") and L["BiS item: %s"] or (g.kind == "Alt BiS") and L["Alt BiS item: %s"]
				or L["%s item: %s"]:format(g.kind, "%s")
			Add(prefix:format(ClassLabel(g.cls) .. " " .. SpecLabel(g.cls, g.spec) .. " (" .. table.concat(brs, ", ") .. ")"), g.cls)
		end
	end
	return out
end

--------------------------------------------------------------------------------
-- Tooltip hooks
--------------------------------------------------------------------------------
local function TipItemID(tip, data)
	local id = type(data) == "table" and tonumber(data.id)
	if not id and tip and tip.GetItem then
		local ok, _, link = pcall(tip.GetItem, tip)
		id = ok and link and tonumber(link:match("item:(%d+)")) or nil
	end
	return id
end

local function AlreadyThere(tip, text)
	local n = tip.NumLines and tip:NumLines() or 0
	local name = tip.GetName and tip:GetName()
	if not name then return false end
	for i = 1, n do
		local fs = _G[name .. "TextLeft" .. i]
		if fs and fs.GetText and fs:GetText() == text then return true end
	end
	return false
end

function TT.OnItem(tip, data)
	if not tip or (tip.IsForbidden and tip:IsForbidden()) then return end
	if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then return end
	local id = TipItemID(tip, data)
	if not id then return end
	local ok, lines = pcall(TT.Lines, id)
	if not ok or #lines == 0 then return end
	-- duplicate guard: the same item already has our lines on this tooltip pass
	local n = tip.NumLines and tip:NumLines() or 0
	-- (a rebuilt tooltip starts over with fewer lines, so a new pass adds the lines again)
	if tip._vhGearTipID == id and tip._vhGearTipLines and n >= tip._vhGearTipLines then
		return
	end
	local present = AlreadyThere(tip, lines[1].text)
	local added = 0
	for _, l in ipairs(lines) do
		if not present and not AlreadyThere(tip, l.text) then
			tip:AddLine(l.text, l.r, l.g, l.b)
			added = added + 1
		end
	end
	tip._vhGearTipID = id
	tip._vhGearTipLines = tip.NumLines and tip:NumLines() or (n + added)
	if tip.Show and added > 0 then tip:Show() end
	TT.added = (TT.added or 0) + added
end

function TT.Hook()
	if TT.hooked then return TT.hooked end
	local TDP = rawget(_G, "TooltipDataProcessor")
	local kind = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
	if TDP and TDP.AddTooltipPostCall and kind then
		TDP.AddTooltipPostCall(kind, TT.OnItem)
		TT.hooked = "processor"
	else
		for _, tip in ipairs({ rawget(_G, "GameTooltip"), rawget(_G, "ItemRefTooltip") }) do
			if tip and tip.HookScript then tip:HookScript("OnTooltipSetItem", function(t) TT.OnItem(t) end) end
		end
		TT.hooked = "script"
	end
	return TT.hooked
end

--------------------------------------------------------------------------------
-- Settings tab section: "Item Tooltips — BiS & Tier Sets"
--------------------------------------------------------------------------------
-- ctx: { body, Section, Place, Note, Row, V, Reflow }
function TT.BuildSettingsSection(ctx)
	local V = ctx.V
	local body = ctx.body
	local page = ctx.page
	local sec = ctx.Section(L["Item Tooltips — BiS & Tier Sets"])
	page.gearTooltipSection = sec
	local ui = {}
	page.gearTooltip = ui

	ui.enabled = ctx.Place(V.Check(body, L["Show BiS & Tier Set info on item tooltips"],
		function() return TT.DB().enabled end, function(v) TT.Set("enabled", v) end))
	ui.rankMode = ctx.Place(V.Radio(body, L["Ranks:"], { { "bis", L["BiS & Alt BiS only"] }, { "all", L["All listed ranks"] } },
		function() return TT.DB().rankMode end, function(v) TT.Set("rankMode", v) end))

	ctx.Note(L["BiS lists"])
	local brRow = CreateFrame("Frame", nil, body)
	brRow:SetSize(560, 20)
	ui.brackets = {}
	local x = 0
	for _, br in ipairs(TT.BRACKET_ORDER) do
		local labels = { phase1 = L["Phase 1 Raid"], preraid = L["Pre-raid BiS"], level30 = L["Level 30"] }
		local b = V.Check(brRow, labels[br], function() return TT.DB().brackets[br] == true end, function(v) TT.SetBracket(br, v) end)
		b:SetPoint("LEFT", x, 0)
		x = x + 150
		ui.brackets[br] = b
	end
	ctx.Place(brRow, 22)

	ctx.Note(L["Tier Set drops"])
	local tRow = CreateFrame("Frame", nil, body)
	tRow:SetSize(560, 20)
	ui.tiers = {}
	x = 0
	for _, tr in ipairs(TT.TIER_ORDER) do
		local labels = { t0 = L["Dungeon T0"], t05 = L["Dungeon T0.5"], t1 = L["Raid T1.0"] }
		local b = V.Check(tRow, labels[tr], function() return TT.DB().tiers[tr] == true end, function(v) TT.SetTier(tr, v) end)
		b:SetPoint("LEFT", x, 0)
		x = x + 150
		ui.tiers[tr] = b
	end
	ctx.Place(tRow, 22)

	ctx.Note(L["Your Class Specs"])
	local own = PlayerClass()
	ui.ownSpecs = {}
	local specRow = CreateFrame("Frame", nil, body)
	specRow:SetSize(600, 20)
	x = 0
	for _, sp in ipairs(SpecsOf(own)) do
		local key = sp.key
		local b = V.Check(specRow, sp.label, function() return TT.DB().ownSpecs[key] == true end, function(v) TT.SetOwnSpec(key, v) end)
		b:SetPoint("LEFT", x, 0)
		x = x + 140
		ui.ownSpecs[key] = b
	end
	ctx.Place(specRow, 22)

	ui.other = ctx.Place(V.Check(body, L["Show BiS & Tier Sets for other classes"],
		function() return TT.DB().showOtherClasses end, function(v) TT.Set("showOtherClasses", v) if page.Refresh then page:Refresh() end end))
	local ocRow = CreateFrame("Frame", nil, body)
	ocRow:SetSize(640, 44)
	ui.otherClasses = {}
	local i = 0
	for _, cls in ipairs((ns.GearBiS and ns.GearBiS.CLASS_ORDER) or {}) do
		if cls ~= own then
			local c = cls
			local b = V.Check(ocRow, ClassLabel(cls), function() return TT.DB().otherClasses[c] ~= false end, function(v) TT.SetOtherClass(c, v) end)
			b:SetPoint("TOPLEFT", (i % 4) * 140, -math.floor(i / 4) * 22)
			ui.otherClasses[cls] = b
			i = i + 1
		end
	end
	local all = V.Button(ocRow, L["All"], 50, 20, function() TT.SetAllOtherClasses(true) if page.Refresh then page:Refresh() end end)
	all:SetPoint("TOPLEFT", 4 * 140, 0)
	local none = V.Button(ocRow, L["None"], 50, 20, function() TT.SetAllOtherClasses(false) if page.Refresh then page:Refresh() end end)
	none:SetPoint("LEFT", all, "RIGHT", 6, 0)
	ui.allBtn, ui.noneBtn = all, none
	ctx.Place(ocRow, 46)
	ctx.Note(L["Lines appear at the bottom of item tooltips, in the class color. Saved for this character."])

	function ui.Update()
		for _, b in pairs(ui.brackets) do b.Update() end
		for _, b in pairs(ui.tiers) do b.Update() end
		for _, b in pairs(ui.ownSpecs) do b.Update() end
		for _, b in pairs(ui.otherClasses) do b.Update() end
		ui.enabled.Update()
		ui.rankMode.Update()
		ui.other.Update()
		local on = TT.DB().showOtherClasses
		for _, b in pairs(ui.otherClasses) do b:SetAlpha(on and 1 or 0.45) end
	end
	ui.Update()
	return ui
end

-- jump from Gear Tracker: open the Settings tab and scroll to this section
function TT.OpenSettings()
	local inv = ns:GetModule("invest")
	local T = inv and inv.I and inv.I.Tabs
	if not (T and T.Open) then return false end
	T.Open("settings")
	local views = T.Views and T.Views()
	local v = views and views.settings
	local page = v and (v.page or v)
	if page and page.gearTooltipSection and page.rows and page.Reflow then
		page.Reflow()
		for _, r in ipairs(page.rows) do
			if r.w == page.gearTooltipSection then
				page.scrollTo = -(r.y or 0)
				break
			end
		end
		if page.ScrollTo then page.ScrollTo(page.scrollTo or 0) end
	end
	return true
end

local mod = ns:GetModule("gear")
if mod then
	local prev = mod.OnEnable
	function mod:OnEnable(...)
		if prev then prev(self, ...) end
		TT.DB()
		pcall(TT.Hook)
	end
end
