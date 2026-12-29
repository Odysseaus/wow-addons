-- Gold Farm view (1.2.131): Concept A, a farm browser (left) and a detail panel (right).
--   top: My Character bar (level, class, professions + ranks, auto-detected)
--   left: search, sort, filter chips (For my level, Matches my professions, Open World, Dungeon,
--         Profession, Weekly, Favorites), level bracket chips, the farm list
--   right: farm title, value badges, facts, target drops (Shift-click links in chat, vendor / AH
--         prices), strategy steps, alternative, class / gathering / selling tips, Pin on Map, Favorite
--   footer: Last verified date of Data/Forever/GoldFarms.lua

local _, ns = ...
local L = ns.L
local C = ns.GoldFarm

local V = {}
ns.GoldFarmView = V

local GOLD   = { 1.00, 0.82, 0.00 }
local BRONZE = { 0.66, 0.49, 0.28 }
local DIM    = { 0.70, 0.62, 0.45 }
local GREEN  = { 0.35, 0.90, 0.35 }
local AMBER  = { 1.00, 0.82, 0.38 }
local WHITE  = { 1.00, 1.00, 1.00 }
local LIGHT  = { 0.95, 0.90, 0.78 }

local function Skin(f, alpha, edge, framed)
	local inv = ns:GetModule("invest")
	local T = inv and inv.I and inv.I.Tabs
	if T and T.Skin then return T.Skin(f, alpha, edge, framed) end
	if f.SetBackdrop then
		f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
		f:SetBackdropColor(0.07, 0.06, 0.05, alpha or 0.92)
		local e = edge or BRONZE
		f:SetBackdropBorderColor(e[1], e[2], e[3], 1)
	end
	return f
end

local function Font(fs, size, color, title)
	if ns.Look and ns.Look.Font then ns.Look:Font(fs, size) end
	if title and ns.Style and ns.Style.Title then ns.Style.Title(fs, size) end
	if color then fs:SetTextColor(color[1], color[2], color[3]) end
	return fs
end

local function Label(parent, size, color, title)
	return Font(parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight"), size or 12, color, title)
end

local function Button(parent, text, w, h, onClick)
	local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
	b:SetSize(w, h)
	b.text = Label(b, 11, GOLD)
	b.text:SetPoint("LEFT", 4, 0)
	b.text:SetPoint("RIGHT", -4, 0)
	b.text:SetJustifyH("CENTER")
	if b.text.SetWordWrap then b.text:SetWordWrap(false) end
	b.text:SetText(text)
	b:SetScript("OnClick", onClick)
	if ns.Style and ns.Style.Button then ns.Style.Button(b, "button", w, h) else Skin(b, 0.9, BRONZE) end
	return b
end

local function Lit(b, on)
	if ns.Style and ns.Style.Select and b.vh then ns.Style.Select(b, on and true or false) end
	if b.text then
		local c = on and { 1, 0.95, 0.72 } or DIM
		b.text:SetTextColor(c[1], c[2], c[3])
	end
end

-- width of a font string's whole text (1.2.132). GetStringWidth can return the width as drawn, cut to the
-- string's own box, and a chip's label is anchored to both sides of its chip: once a chip was made narrower
-- its label measured narrower too, so the chip never grew back. GetUnboundedStringWidth is the full text.
local function TextWidth(fs, size)
	if not fs then return 0 end
	if fs.GetUnboundedStringWidth then
		local ok, w = pcall(fs.GetUnboundedStringWidth, fs)
		if ok and type(w) == "number" and w > 0 then return w end
	end
	if fs.GetStringWidth then
		local ok, w = pcall(fs.GetStringWidth, fs)
		if ok and type(w) == "number" and w > 0 then return w end
	end
	-- no measurement (never in the game): estimate from the plain text
	local t = tostring(fs.GetText and fs:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local coins = 0
	t = t:gsub("|TInterface\\MoneyFrame\\UI%-%a+Icon[^|]*|t", function() coins = coins + 1 return "" end)
	return #t * (size or 11) * 0.6 + coins * 12
end

-- a small rounded-looking filter chip (a short button)
local function Chip(parent, text, onClick)
	local b = Button(parent, text, 60, 22, onClick)
	local w = TextWidth(b.text, 11) + 18
	b:SetWidth(math.max(34, w))
	return b
end

local function Icon(parent, size)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetSize(size, size)
	return t
end

local function ItemIcon(id)
	local it = ns.GoldFarms.ITEMS[id]
	return "Interface\\Icons\\" .. ((it and it.ic) or "inv_misc_questionmark")
end

local function FarmIcon(f)
	if type(f.icon) == "string" then return f.icon end
	if f.icon then return ItemIcon(f.icon) end
	return "Interface\\Icons\\inv_misc_coin_05"
end

local function Tip(owner, title, ...)
	if not GameTooltip then return end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(title, 1, 0.82, 0)
	for i = 1, select("#", ...) do GameTooltip:AddLine((select(i, ...)), 1, 1, 1, true) end
	GameTooltip:Show()
end

local TIER = {
	high = { label = "High", color = { 0.49, 1, 0.49 } },
	medium = { label = "Medium", color = { 1, 0.82, 0.38 } },
	low = { label = "Low", color = { 0.79, 0.71, 0.54 } },
	varies = { label = "Varies", color = { 0.79, 0.71, 0.54 } },
	ah = { label = "AH-dep.", color = { 0.61, 0.78, 1 } },
}
local SALE = {
	ah = "Mostly AH sales",
	vendor = "Vendor gold",
	mixed = "Vendor + AH",
}

local ROW_H = 46

--------------------------------------------------------------------------------
-- Build
--------------------------------------------------------------------------------

function V.Build(parent)
	local root = CreateFrame("Frame", nil, parent)
	root:SetAllPoints()
	V.root = root
	root.filter = { mode = "mine" }
	root.sort = "best"

	-- footer
	local footer = Label(root, 10, { 0.56, 0.49, 0.33 })
	footer:SetPoint("BOTTOMLEFT", 4, 3)
	footer:SetPoint("BOTTOMRIGHT", -4, 3)
	footer:SetJustifyH("LEFT")
	root.footer = footer

	-- My Character bar
	local bar = CreateFrame("Frame", nil, root, "BackdropTemplate")
	bar:SetPoint("TOPLEFT", 0, -2)
	bar:SetPoint("TOPRIGHT", 0, -2)
	bar:SetHeight(40)
	Skin(bar, 0.95, BRONZE)
	local coin = Icon(bar, 28)
	coin:SetPoint("LEFT", 12, 0)
	coin:SetTexture("Interface\\Icons\\inv_misc_coin_05")
	local meTitle = Label(bar, 14, { 0.90, 0.72, 0.36 }, true)
	meTitle:SetPoint("LEFT", coin, "RIGHT", 8, 0)
	meTitle:SetText(L["MY CHARACTER"])
	root.meTitle = meTitle
	local me = Label(bar, 12, DIM)
	me:SetPoint("LEFT", meTitle, "RIGHT", 18, 0)
	me:SetPoint("RIGHT", bar, "RIGHT", -170, 0)
	me:SetJustifyH("LEFT")
	if me.SetWordWrap then me:SetWordWrap(false) end
	root.me = me
	local auto = Label(bar, 10, { 0.56, 0.49, 0.33 })
	auto:SetPoint("RIGHT", -12, 0)
	auto:SetText(L["Character info read from the game"])
	root.auto = auto
	-- (1.2.133) "Farm list updated Dec 21", from GoldFarms.LAST_VERIFIED
	local farmDate = Label(bar, 10, { 0.56, 0.49, 0.33 })
	farmDate:SetPoint("RIGHT", -12, 0)
	root.farmDate = farmDate
	root.bar = bar

	-- left: farm browser
	local left = CreateFrame("Frame", nil, root, "BackdropTemplate")
	left:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -8)
	left:SetPoint("BOTTOMLEFT", root, "BOTTOMLEFT", 0, 18)
	left:SetWidth(470)
	Skin(left, 0.95, BRONZE, true)
	if left.SetClipsChildren then left:SetClipsChildren(true) end   -- (1.2.132) nothing draws past the panel
	root.left = left
	-- short window: wheel over the panel scrolls its controls (the list keeps its own wheel)
	if left.EnableMouseWheel then
		left:EnableMouseWheel(true)
		left:SetScript("OnMouseWheel", function(_, delta) V.ScrollLeft(-delta * 30) end)
	end

	local search = CreateFrame("EditBox", nil, left, "BackdropTemplate")
	search:SetPoint("TOPLEFT", 12, -12)
	search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -190, -12)
	search:SetHeight(24)
	search:SetAutoFocus(false)
	search:SetFontObject("GameFontHighlight")
	if ns.Style and ns.Style.Input then ns.Style.Input(search, 260, 24) else Skin(search, 0.95, BRONZE) end
	if search.SetTextInsets then search:SetTextInsets(8, 8, 0, 0) end
	local hint = Label(search, 11, { 0.56, 0.49, 0.33 })
	hint:SetPoint("LEFT", 8, 0)
	hint:SetText(L["Search farms, zones, items..."])
	search:SetScript("OnTextChanged", function(self)
		local t = self:GetText() or ""
		hint:SetShown(t == "")
		root.filter.search = t
		V.Refresh()
	end)
	search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	root.search = search

	local sortBtn = Button(left, "", 170, 24, function(self)
		local list = C.SORTS
		local idx = 1
		for i, s in ipairs(list) do if s.key == root.sort then idx = i end end
		root.sort = list[(idx % #list) + 1].key
		V.Refresh()
	end)
	sortBtn:SetPoint("TOPRIGHT", -12, -12)
	sortBtn:SetScript("OnEnter", function(self) Tip(self, L["Sort"], L["Click to switch: Best for my level, Value, Name, Level."]) end)
	sortBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	root.sortBtn = sortBtn

	-- 1.2.133: three labelled rows, one choice lit in each, combined with AND:
	--   Show:    For my level (60) | Matches my professions | All farms
	--   Type:    All types | Open World | Dungeon | Profession | Weekly
	--   Bracket: All | 10-20 | 20-30 | 30-40 | 40-50 | 50-60 | 60
	local chips1 = {}
	local function AddChip(list, text, onClick)
		local c = Chip(left, text, onClick)
		list[#list + 1] = c
		return c
	end
	local function BracketHasLevel(key, level)
		if not key or key == "all" then return true end
		for _, b in ipairs(ns.GoldFarms.BRACKETS) do
			if b.key == key then return level >= b.min and level <= b.max end
		end
		return true
	end
	root.BracketHasLevel = BracketHasLevel
	local chipsDefs = {
		{ key = "mine", text = function(p) return L["For my level"] .. " (" .. p.level .. ")" end },
		{ key = "profs", text = function() return L["Matches my professions"] end },
		{ key = "all", text = function() return L["All farms"] end },
	}
	for _, d in ipairs(chipsDefs) do
		local c = AddChip(chips1, "", function()
			local f = root.filter
			f.mode = d.key
			-- picking For my level while a bracket without the player's level is chosen: that bracket goes back to All
			if d.key == "mine" and f.bracket and not BracketHasLevel(f.bracket, C.Player().level) then f.bracket = nil end
			root.shownKey = nil
			V.Refresh()
		end)
		c.def = d
	end
	root.chips1 = chips1

	-- Type row
	local tchips = {}
	local tdefs = {
		{ key = "all", text = function() return L["All types"] end },
		{ key = "open", text = function() return L["Open World"] end },
		{ key = "dungeon", text = function() return L["Dungeon"] end },
		{ key = "profession", text = function() return L["Profession"] end },
		{ key = "weekly", text = function() return L["Weekly"] end },
	}
	for _, d in ipairs(tdefs) do
		local c = AddChip(tchips, d.text(), function()
			local f = root.filter
			if d.key == "all" or f.kind == d.key then f.kind = nil else f.kind = d.key end
			root.shownKey = nil
			V.Refresh()
		end)
		c.def = d
	end
	root.tchips = tchips

	local showLabel = Label(left, 11, DIM)
	showLabel:SetText(L["Show:"])
	root.showLabel = showLabel
	local typeLabel = Label(left, 11, DIM)
	typeLabel:SetText(L["Type:"])
	root.typeLabel = typeLabel

	-- Bracket row
	local bracketLabel = Label(left, 11, DIM)
	bracketLabel:SetText(L["Bracket:"])
	root.bracketLabel = bracketLabel
	local bchips = {}
	local bdefs = { { key = "all", label = L["All"] } }
	for _, b in ipairs(ns.GoldFarms.BRACKETS) do bdefs[#bdefs + 1] = { key = b.key, label = b.label } end
	for _, b in ipairs(bdefs) do
		local c = Chip(left, b.label, function()
			local f = root.filter
			if b.key == "all" or f.bracket == b.key then
				f.bracket = nil
			else
				f.bracket = b.key
				-- a bracket without the player's level while For my level is lit: Show goes to All farms,
				-- so the list isn't needlessly empty
				if (f.mode or "mine") == "mine" and not BracketHasLevel(b.key, C.Player().level) then f.mode = "all" end
			end
			root.shownKey = nil
			V.Refresh()
		end)
		c.bkey = b.key
		bchips[#bchips + 1] = c
	end
	root.bchips = bchips

	local profBtn = Button(left, "", 150, 22, function(self) V.ToggleProfMenu(self) end)
	profBtn:Hide()   -- (Concept A has no profession dropdown on the bracket row)
	root.profBtn = profBtn
	local profMenu = CreateFrame("Frame", nil, root, "BackdropTemplate")
	profMenu:SetFrameStrata("TOOLTIP")
	profMenu:SetSize(170, 8 + 13 * 20)
	Skin(profMenu, 0.97, GOLD)
	profMenu:Hide()
	profMenu.rows = {}
	root.profMenu = profMenu

	local lhead = Label(left, 11, { 0.90, 0.72, 0.36 }, true)
	lhead:SetJustifyH("LEFT")
	root.lhead = lhead
	local rhead = Label(left, 11, { 0.90, 0.72, 0.36 }, true)
	rhead:SetText(L["TYPE / VALUE"])
	root.rhead = rhead
	local hline = left:CreateTexture(nil, "ARTWORK")
	hline:SetHeight(1)
	hline:SetColorTexture(0.35, 0.25, 0.13, 1)
	root.hline = hline

	local scroll = CreateFrame("ScrollFrame", nil, left)
	scroll:EnableMouseWheel(true)
	if scroll.SetClipsChildren then scroll:SetClipsChildren(true) end
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(440, 20)
	scroll:SetScrollChild(child)
	child:ClearAllPoints()
	child:SetPoint("TOPLEFT", scroll, "TOPLEFT", 0, 0)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local cur = self:GetVerticalScroll() or 0
		local maxS = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.max(0, math.min(maxS, cur - delta * ROW_H)))
	end)
	if scroll.HookScript then
		scroll:HookScript("OnMouseWheel", function(_, delta)
			-- short window: also bring the panel's controls back / move on to them
			if delta > 0 and (root.leftScroll or 0) > 0 then V.ScrollLeft(-30) end
		end)
	end
	scroll:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then child:SetWidth(w) end end)
	root.scroll, root.child = scroll, child
	root.rows = {}
	local empty = Label(child, 12, DIM)
	empty:SetPoint("TOPLEFT", 8, -12)
	empty:SetText(L["No farms match these filters."])
	empty:Hide()
	root.empty = empty

	local lfoot = Label(left, 10, { 0.56, 0.49, 0.33 })
	lfoot:SetPoint("BOTTOMLEFT", 12, 8)
	lfoot:SetPoint("BOTTOMRIGHT", -12, 8)
	lfoot:SetJustifyH("LEFT")
	lfoot:SetText(L["Value is a relative guide from guide sources, not a gold/hr promise. AH-dep. = depends on your realm's Auction House."])
	root.lfoot = lfoot

	-- right: detail panel
	local right = CreateFrame("Frame", nil, root, "BackdropTemplate")
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 10, 0)
	right:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 0, 18)
	Skin(right, 0.95, BRONZE, true)
	if right.SetClipsChildren then right:SetClipsChildren(true) end
	root.right = right

	local dscroll = CreateFrame("ScrollFrame", nil, right)
	dscroll:SetPoint("TOPLEFT", 2, -2)
	dscroll:SetPoint("BOTTOMRIGHT", -2, 40)
	dscroll:EnableMouseWheel(true)
	if dscroll.SetClipsChildren then dscroll:SetClipsChildren(true) end
	local dchild = CreateFrame("Frame", nil, dscroll)
	dchild:SetSize(600, 700)
	dscroll:SetScrollChild(dchild)
	-- (1.2.132) pin the detail to the top of its scroll frame: in 1.2.131 the farm icon, title and badges
	-- sat above the panel's top edge in the game and were clipped there
	dchild:ClearAllPoints()
	dchild:SetPoint("TOPLEFT", dscroll, "TOPLEFT", 0, 0)
	dscroll:SetScript("OnMouseWheel", function(self, delta)
		local cur = self:GetVerticalScroll() or 0
		local maxS = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.max(0, math.min(maxS, cur - delta * 30)))
	end)
	dscroll:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then dchild:SetWidth(w) end end)
	root.dscroll, root.detail = dscroll, dchild
	local D = dchild

	local dIcon = Icon(D, 52)
	dIcon:SetPoint("TOPLEFT", 14, -14)
	root.dIcon = dIcon
	local dTitle = Label(D, 19, { 0.90, 0.72, 0.36 }, true)
	dTitle:SetPoint("TOPLEFT", dIcon, "TOPRIGHT", 12, -4)
	dTitle:SetJustifyH("LEFT")
	root.dTitle = dTitle
	local dPlace = Label(D, 12, DIM)
	dPlace:SetPoint("TOPLEFT", dTitle, "BOTTOMLEFT", 0, -4)
	dPlace:SetJustifyH("LEFT")
	root.dPlace = dPlace

	local function Badge(text)
		local b = CreateFrame("Frame", nil, D, "BackdropTemplate")
		b:SetHeight(22)
		Skin(b, 0.9, BRONZE)
		b.text = Label(b, 11, WHITE)
		b.text:SetPoint("CENTER")
		b.text:SetText(text)
		return b
	end
	root.tierBadge = Badge("")
	root.saleBadge = Badge("")
	root.gphBadge = Badge("")
	-- (1.2.134) small lines under the estimate badge: price age / vendor prices only, missing prices, reported figures
	root.estNote = Label(D, 10, DIM)
	root.estNote:SetJustifyH("LEFT")
	if root.estNote.SetWordWrap then root.estNote:SetWordWrap(true) end
	root.gphBadge:EnableMouse(true)
	root.gphBadge:SetScript("OnEnter", function(self)
		local t = V.EstimateText(root.selected and root.selected.key)
		if not t or not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(t.main, 1, 0.85, 0.5, true)
		for _, ln in ipairs(t.lines) do GameTooltip:AddLine(ln, 0.8, 0.75, 0.6, true) end
		local src = t.est and t.est.source
		if src then GameTooltip:AddLine("Source: " .. src, 0.6, 0.55, 0.45, true) end
		GameTooltip:Show()
	end)
	root.gphBadge:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

	-- facts box
	local facts = CreateFrame("Frame", nil, D, "BackdropTemplate")
	facts:SetPoint("TOPLEFT", 14, -84)
	facts:SetSize(230, 150)
	Skin(facts, 0.9, BRONZE)
	root.facts = facts
	root.factRows = {}
	for i = 1, 6 do
		local k = Label(facts, 11, DIM)
		k:SetPoint("TOPLEFT", 10, -6 - (i - 1) * 23)
		local v = Label(facts, 11, LIGHT)
		v:SetPoint("TOPRIGHT", -10, -6 - (i - 1) * 23)
		v:SetJustifyH("RIGHT")
		root.factRows[i] = { k = k, v = v }
	end

	local dropsTitle = Label(D, 12, { 0.90, 0.72, 0.36 }, true)
	dropsTitle:SetPoint("TOPLEFT", facts, "TOPRIGHT", 14, -2)
	dropsTitle:SetText(L["TARGET DROPS"])
	local dropsHint = Label(D, 10, { 0.56, 0.49, 0.33 })
	dropsHint:SetPoint("LEFT", dropsTitle, "RIGHT", 8, 0)
	dropsHint:SetText(L["Shift-click an item to link it in chat"])
	root.dropsTitle = dropsTitle
	root.drops = {}

	local stratTitle = Label(D, 12, { 0.90, 0.72, 0.36 }, true)
	stratTitle:SetText(L["STRATEGY"])
	root.stratTitle = stratTitle
	local strat = Label(D, 12, LIGHT)
	strat:SetJustifyH("LEFT")
	if strat.SetSpacing then strat:SetSpacing(3) end
	root.strat = strat

	local altTitle = Label(D, 12, { 0.90, 0.72, 0.36 }, true)
	altTitle:SetText(L["ALTERNATIVE"])
	root.altTitle = altTitle
	local alt = CreateFrame("Button", nil, D, "BackdropTemplate")
	alt:SetHeight(40)
	Skin(alt, 0.9, BRONZE)
	alt.icon = Icon(alt, 26)
	alt.icon:SetPoint("LEFT", 8, 0)
	alt.text = Label(alt, 11, LIGHT)
	alt.text:SetPoint("LEFT", alt.icon, "RIGHT", 8, 0)
	alt.text:SetPoint("RIGHT", -8, 0)
	alt.text:SetJustifyH("LEFT")
	alt:SetScript("OnClick", function(self)
		if self.farm then root.shownKey = self.farm root.userPicked = true V.Refresh() end
	end)
	root.alt = alt

	root.tips = {}
	for i, key in ipairs({ "class", "gather", "sell" }) do
		local t = CreateFrame("Frame", nil, D, "BackdropTemplate")
		Skin(t, 0.9, BRONZE)
		t.title = Label(t, 11, { 0.90, 0.72, 0.36 }, true)
		t.title:SetPoint("TOPLEFT", 9, -8)
		t.title:SetText(({ class = L["CLASS NOTES"], gather = L["PAIR WITH GATHERING"], sell = L["SELLING TIPS"] })[key])
		t.text = Label(t, 11, { 0.85, 0.80, 0.67 })
		t.text:SetPoint("TOPLEFT", 9, -26)
		t.text:SetPoint("RIGHT", -9, 0)
		t.text:SetJustifyH("LEFT")
		if t.text.SetSpacing then t.text:SetSpacing(2) end
		t.key = key
		root.tips[i] = t
	end

	-- actions
	local pin = Button(right, L["Pin on Map"], 120, 26, function() V.PinSelected() end)
	pin:SetPoint("BOTTOMLEFT", 14, 10)
	pin:SetScript("OnEnter", function(self)
		local f = root.selected
		if f and f.x then Tip(self, L["Pin on Map"], L["Sets the waypoint (and TomTom's, if you use it) at this farm's listed spot and shows it on the map."])
		elseif f and f.map then Tip(self, L["Pin on Map"], L["No spot is listed for this farm: opens its zone on the map."])
		else Tip(self, L["Pin on Map"], L["This farm has no map location."]) end
	end)
	pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	root.pinBtn = pin
	local fav = Button(right, L["Favorite"], 110, 26, function()
		if root.selected then C.ToggleFavorite(root.selected.key) V.Refresh() end
	end)
	-- Concept A shows "Start Session" between Pin on Map and Favorite; session tracking is a later phase,
	-- so the button keeps the mockup's place but is disabled until then
	local sess = Button(right, L["Start Session"], 110, 26, nil)
	sess:SetPoint("LEFT", pin, "RIGHT", 8, 0)
	sess:Disable()
	if sess.text then sess.text:SetTextColor(0.56, 0.49, 0.33) end
	sess:SetScript("OnEnter", function(self) Tip(self, L["Start Session"], L["Session tracking (gold and time per run) comes in a later update."]) end)
	sess:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	root.sessBtn = sess
	fav:SetPoint("LEFT", sess, "RIGHT", 8, 0)
	root.favBtn = fav
	local src = Label(right, 10, { 0.56, 0.49, 0.33 })
	src:SetPoint("BOTTOMRIGHT", -14, 16)
	src:SetText(L["Sources:"] .. " " .. ns.GoldFarms.SOURCES)
	root.src = src

	root:SetScript("OnShow", function() root.listTop = true V.Refresh() end)   -- (1.2.135) the list starts at the top
	-- (the tab's view is shown after the page is built, and a child already shown gets no OnShow then)
	if parent and parent.HookScript then parent:HookScript("OnShow", function() root.listTop = true V.Refresh() end) end
	root:SetScript("OnSizeChanged", function() V.Layout() end)
	C.OnChanged(function(event)
		if event == "GET_ITEM_INFO_RECEIVED" and not root:IsVisible() then return end
		if root:IsVisible() then
			-- a level or profession change goes back to "For my level" unless a bracket was picked
			if event == "PLAYER_LEVEL_UP" and not root.userPicked then root.shownKey = nil end
			V.Refresh()
		end
	end)
	-- (1.2.134) a finished Auction House scan (or any Investments change) refreshes the estimates while the tab shows
	local inv = ns.Invest
	if inv and inv.OnChanged and not root.estScanHook then
		root.estScanHook = true
		inv.OnChanged(function()
			-- always refresh: a hidden tab is redrawn anyway, and opening it refreshes again
			V.Refresh()
		end)
	end
	V.Layout()
	V.Refresh()
	return root
end

--------------------------------------------------------------------------------
-- Layout (fits the window's size)
--------------------------------------------------------------------------------

-- natural width of a chip: its whole label plus side padding, never less than 34
local function ChipWidth(c)
	return math.max(34, math.ceil(TextWidth(c.text, 11) + 18))
end

local CHIP_H, CHIP_GAP, ROW_GAP = 22, 5, 4

-- lay chips left to right from x0, wrapping to a new row when the row is full. Chips keep their full
-- label width. Returns the y of the bottom of the last row (negative, from the panel top).
local function FlowChips(left, chips, x0, y, availRight)
	local x = x0
	for _, c in ipairs(chips) do
		local w = ChipWidth(c)
		c:SetWidth(w)
		if x > x0 and x + w > availRight then
			x = x0
			y = y - CHIP_H - ROW_GAP
		end
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", left, "TOPLEFT", x, y)
		x = x + w + CHIP_GAP
	end
	return y - CHIP_H
end

-- how many lines a wrapped font string takes at a width (from its own full text width)
local function LinesAt(fs, width, size)
	local w = TextWidth(fs, size)
	if width <= 0 then return 1 end
	return math.max(1, math.ceil(w / width - 0.02))
end

-- shift the left panel's controls by root.leftScroll (0 unless the panel is too short for them).
-- Each control keeps its laid-out points in _gfPts; the shift is added to their y offsets.
local function LeftControls(root)
	local list = { root.search, root.sortBtn, root.showLabel, root.typeLabel, root.bracketLabel, root.profBtn, root.lhead, root.rhead, root.hline, root.scroll, root.lfoot }
	for _, c in ipairs(root.chips1) do list[#list + 1] = c end
	for _, c in ipairs(root.tchips) do list[#list + 1] = c end
	for _, c in ipairs(root.bchips) do list[#list + 1] = c end
	return list
end

local function ShiftPoints(f, dy, remember)
	if not f then return end
	if remember or not f._gfPts then
		local pts = {}
		local nPts = f.GetNumPoints and f:GetNumPoints()
		if type(nPts) == "number" and f.GetPoint then
			for i = 1, nPts do
				local p, rel, rp, x, y = f:GetPoint(i)
				pts[i] = { p = p, rel = rel, rp = rp, x = x, y = y }
			end
		else
			for i, q in ipairs(f._points or {}) do
				if #q >= 5 or type(q[2]) == "table" then pts[i] = { p = q[1], rel = q[2], rp = q[3], x = q[4], y = q[5] }
				elseif #q == 4 then pts[i] = { p = q[1], rel = q[2], rp = q[1], x = q[3], y = q[4] }
				else pts[i] = { p = q[1], x = q[2], y = q[3], short = true } end
			end
		end
		f._gfPts = pts
	end
	if dy == 0 and not remember then
		-- nothing to shift; still restore base points in case a previous shift moved them
	end
	f:ClearAllPoints()
	for _, q in ipairs(f._gfPts) do
		if q.short then
			f:SetPoint(q.p, q.x or 0, (q.y or 0) + dy)
		elseif type(q.rel) == "number" then
			f:SetPoint(q.p, q.rel, (q.rp or 0) + dy)
		elseif q.rel ~= nil then
			f:SetPoint(q.p, q.rel, q.rp or q.p, q.x or 0, (q.y or 0) + dy)
		else
			f:SetPoint(q.p, q.x or 0, (q.y or 0) + dy)
		end
	end
end

function V.ScrollLeft(dy)
	local root = V.root
	if not root or (root.leftOverflow or 0) <= 0 then return end
	root.leftScroll = math.max(0, math.min(root.leftOverflow, (root.leftScroll or 0) + dy))
	V.ApplyLeftScroll()
end

function V.ApplyLeftScroll()
	local root = V.root
	if not root then return end
	local dy = root.leftScroll or 0
	for _, f in ipairs(LeftControls(root)) do ShiftPoints(f, dy, false) end
end

-- (1.2.133) every width-dependent placement in the detail panel, in one place. It runs at the end of
-- V.Layout, so both a refresh and a resize on its own (V.Layout only) put everything in the right place.
-- Before, V.Layout gave the tip boxes new widths but only the refresh moved them, so after a resize they
-- kept old positions at new widths and overlapped.
local function StringH(fs, width, size)
	if not fs then return 0 end
	local t = tostring(fs.GetText and fs:GetText() or "")
	if t == "" then return 0 end
	if width and fs.SetWidth then fs:SetWidth(math.max(10, width)) end
	local h = fs.GetStringHeight and fs:GetStringHeight() or 0
	if type(h) ~= "number" or h <= 0 then
		h = LinesAt(fs, width or 400, size or 12) * ((size or 12) + 3)
	end
	return h
end

-- lines a wrapped text takes, from its full width (never the clipped width)
local function WrapLines(fs, width, size)
	local w = TextWidth(fs, size)
	if width <= 0 then return 1 end
	local lines = math.max(1, math.ceil(w / width - 0.02))
	-- the game's own wrapped height, when it reports one (word breaks can add a line)
	if fs and fs.GetStringHeight and fs.SetWidth and width > 10 then
		local oldW = fs.GetWidth and fs:GetWidth()
		fs:SetWidth(width)
		local ok, h = pcall(fs.GetStringHeight, fs)
		if oldW and oldW > 0 then fs:SetWidth(oldW) end
		if ok and type(h) == "number" and h > 0 then
			local spacing = (fs.GetSpacing and fs:GetSpacing()) or 0
			lines = math.max(lines, math.floor((h + spacing) / ((size or 12) + spacing) + 0.3))
		end
	end
	return lines
end

-- (1.2.134) estimate text for a farm, cached for one refresh pass
function V.EstimateText(key)
	if not key or not C.EstimateText then return nil end
	local ok, t = pcall(C.EstimateText, key)
	return ok and t or nil
end

function V.LayoutDetail()
	local root = V.root
	if not root or not root.detail then return end
	local D = root.detail
	local f = root.selected
	local player = root.player or C.Player()
	if not f then return end
	local dw = D:GetWidth() or root.detailW or 600
	if dw < 100 then dw = root.detailW or 600 end

	-- header badges: own row under the title when they would run over it
	local tb, sb, gb = root.tierBadge, root.saleBadge, root.gphBadge
	sb:ClearAllPoints()
	sb:SetPoint("TOPRIGHT", D, "TOPRIGHT", -14, -16)
	tb:ClearAllPoints()
	tb:SetPoint("RIGHT", sb, "LEFT", -6, 0)
	local badgesW = (tb:GetWidth() or 60) + (sb:GetWidth() or 60) + 6
	local titleW = math.max(TextWidth(root.dTitle, 19), TextWidth(root.dPlace, 12))
	local badgesBelow = 78 + titleW + 10 + badgesW + 14 > dw
	local estShown = gb:IsShown()
	if estShown then badgesW = math.max(badgesW, (gb:GetWidth() or 60)) end
	-- subtitle too long for the space beside the badges: keep it clear of them
	root.dTitle:ClearAllPoints()
	root.dTitle:SetPoint("TOPLEFT", root.dIcon, "TOPRIGHT", 12, -4)
	root.dPlace:ClearAllPoints()
	root.dPlace:SetPoint("TOPLEFT", root.dTitle, "BOTTOMLEFT", 0, -4)
	if not badgesBelow then
		root.dTitle:SetPoint("RIGHT", D, "RIGHT", -(14 + badgesW + 10), 0)
		root.dPlace:SetPoint("RIGHT", D, "RIGHT", -(14 + badgesW + 10), 0)
	else
		root.dTitle:SetPoint("RIGHT", D, "RIGHT", -14, 0)
		root.dPlace:SetPoint("RIGHT", D, "RIGHT", -14, 0)
	end
	if root.dTitle.SetWordWrap then root.dTitle:SetWordWrap(false) end
	if root.dPlace.SetWordWrap then root.dPlace:SetWordWrap(false) end
	root.badgesBelow = badgesBelow
	if badgesBelow then
		sb:ClearAllPoints()
		sb:SetPoint("TOPRIGHT", D, "TOPRIGHT", -14, -72)
	end
	if estShown then
		gb:ClearAllPoints()
		gb:SetPoint("TOPRIGHT", sb, "BOTTOMRIGHT", 0, -4)
	end
	local factsTop = badgesBelow and -100 or -84
	-- (1.2.133) badges on their own row plus the gold/hr badge under them: the facts start below that badge
	if badgesBelow and estShown then factsTop = factsTop - ((gb:GetHeight() or 18) + 6) end
	-- (1.2.134) the small lines under the estimate: the facts start below them too
	local en = root.estNote
	if estShown and en and en:IsShown() then
		local estTop = -62
		if badgesBelow then estTop = -100 - ((gb:GetHeight() or 18) + 6) end
		estTop = math.min(estTop, factsTop)
		en:ClearAllPoints()
		en:SetPoint("TOPLEFT", D, "TOPLEFT", 16, estTop)
		factsTop = estTop
		local enW = math.max(160, dw - 32)
		en:SetWidth(enW)
		en:SetPoint("RIGHT", D, "RIGHT", -16, 0)
		local nLines = 0
		for part in (tostring(en:GetText() or "") .. "\n"):gmatch("([^\n]*)\n") do
			-- GetUnboundedStringWidth measures the whole text, newlines included, so each line is measured from its length
			local pw = #part * 10 * 0.62
			nLines = nLines + math.max(1, math.ceil(pw / math.max(1, enW) - 0.02))
		end
		local eh = math.max(1, nLines) * 13
		factsTop = factsTop - (eh + 4)
		root.estNoteH = eh
	end
	root.factsTop = factsTop

	-- facts and drops
	local facts = root.facts
	local stack = dw < 520
	root.stackDrops = stack
	if stack then facts:SetWidth(math.max(120, dw - 28)) else facts:SetWidth(math.floor(math.max(200, math.min(270, dw * 0.31)))) end
	facts:ClearAllPoints()
	facts:SetPoint("TOPLEFT", D, "TOPLEFT", 14, factsTop)
	-- facts rows: key left, value right; if they would meet, the value wraps onto more lines
	local fw = facts:GetWidth() or 230
	local fy = 6
	for i, r in ipairs(root.factRows) do
		local kw = TextWidth(r.k, 11)
		local avail = fw - 20 - kw - 8
		r.k:ClearAllPoints()
		r.k:SetPoint("TOPLEFT", facts, "TOPLEFT", 10, -fy)
		r.v:ClearAllPoints()
		r.v:SetPoint("TOPRIGHT", facts, "TOPRIGHT", -10, -fy)
		local lines = 1
		if TextWidth(r.v, 11) > avail then
			lines = WrapLines(r.v, math.max(40, fw - 20 - 8 - math.min(kw, fw * 0.4)), 11)
			r.v:SetWidth(math.max(40, avail))
			if r.v.SetWordWrap then r.v:SetWordWrap(true) end
		else
			r.v:SetWidth(math.max(10, TextWidth(r.v, 11) + 2))
		end
		fy = fy + math.max(23, lines * 14 + 9)
	end
	local factsH = math.max(150, fy + 4)
	facts:SetHeight(factsH)

	local n = root.dropCount or 0
	local dropsTop
	root.dropsTitle:ClearAllPoints()
	if stack then
		root.dropsTitle:SetPoint("TOPLEFT", facts, "BOTTOMLEFT", 0, -6)
	else
		root.dropsTitle:SetPoint("TOPLEFT", facts, "TOPRIGHT", 14, -2)
	end
	local rowW = stack and (dw - 28) or (dw - 14 - 14 - fw - 14)
	local y = 0   -- offset from the first row's top
	local rowTops = {}
	for i = 1, n do
		local row = root.drops[i]
		row:SetWidth(rowW)
		local priceW = (row.price:GetText() or "") ~= "" and (TextWidth(row.price, 10) + 2) or 0
		local textL = 6 + 28 + 8
		local side = rowW - textL - 8 - (priceW > 0 and (priceW + 12) or 0)
		local below = false
		if side < 150 and priceW > 0 then below = true side = rowW - textL - 8 end
		row.name:ClearAllPoints()
		-- (1.2.133) from the row's top, not the icon: the icon is centred, so in a taller row it moves down
		row.name:SetPoint("TOPLEFT", row, "TOPLEFT", 42, -4)
		row.name:SetWidth(math.max(20, side))
		if row.name.SetWordWrap then row.name:SetWordWrap(true) end
		row.note:ClearAllPoints()
		row.note:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
		row.note:SetWidth(math.max(20, side))
		if row.note.SetWordWrap then row.note:SetWordWrap(true) end
		local nameL = (row.name:GetText() or "") ~= "" and WrapLines(row.name, side, 12) or 0
		local noteL = (row.note:GetText() or "") ~= "" and WrapLines(row.note, side, 10) or 0
		local textH = 4 + nameL * 15 + (noteL > 0 and (2 + noteL * 13) or 0)
		local h = math.max(38, textH + 10)
		row.price:ClearAllPoints()
		if below then
			row.price:SetPoint("TOPRIGHT", row, "TOPRIGHT", -8, -(textH + 3))
			h = math.max(h, textH + 3 + 13 + 5)
		else
			row.price:SetPoint("RIGHT", row, "RIGHT", -8, 0)
		end
		row.priceBelow = below
		row:SetHeight(h)
		rowTops[i] = y
		y = y + h + 4
	end
	for i = 1, n do
		local row = root.drops[i]
		row:ClearAllPoints()
		if stack then
			row:SetPoint("TOPLEFT", facts, "BOTTOMLEFT", 0, -26 - rowTops[i])
		else
			row:SetPoint("TOPLEFT", facts, "TOPRIGHT", 14, -20 - rowTops[i])
		end
	end
	local dropsBottom
	if stack then
		dropsBottom = factsTop - factsH - 26 - y
	else
		dropsBottom = factsTop - math.max(factsH, 20 + y)
	end

	-- strategy: its real text height, so Alternative follows right under it
	local sy = dropsBottom - 6
	root.stratTitle:ClearAllPoints()
	root.stratTitle:SetPoint("TOPLEFT", D, "TOPLEFT", 14, sy)
	root.strat:ClearAllPoints()
	root.strat:SetPoint("TOPLEFT", D, "TOPLEFT", 20, sy - 18)
	root.strat:SetPoint("RIGHT", D, "RIGHT", -14, 0)
	local stratH = StringH(root.strat, dw - 34, 12)
	local lines = root.stratLines or 1
	stratH = math.max(stratH, lines * 14)
	y = sy - 18 - stratH - 12

	-- alternative
	if f.alt then
		root.altTitle:ClearAllPoints()
		root.altTitle:SetPoint("TOPLEFT", D, "TOPLEFT", 14, y)
		local a = root.alt
		a:ClearAllPoints()
		a:SetPoint("TOPLEFT", D, "TOPLEFT", 14, y - 18)
		a:SetPoint("RIGHT", D, "RIGHT", -14, 0)
		local ah = math.max(40, StringH(a.text, dw - 28 - 50, 12) + 12)
		a:SetHeight(ah)
		y = y - 18 - ah - 12
	end

	-- tips: sized to their wrapped text, all the same height; stacked when too narrow to read
	local tips = root.tips
	local tipW = math.floor((dw - 28 - 20) / 3)
	local stacked = tipW < 170
	if stacked then tipW = dw - 28 end
	local tipH = 0
	for _, tip in ipairs(tips) do
		tip:SetWidth(tipW)
		tip.text:SetWidth(math.max(20, tipW - 18))
		local tl = WrapLines(tip.text, tipW - 18, 11)
		tipH = math.max(tipH, 26 + tl * 15 + 8)
	end
	for i, tip in ipairs(tips) do
		tip:ClearAllPoints()
		if stacked then
			tip:SetPoint("TOPLEFT", D, "TOPLEFT", 14, y - (i - 1) * (tipH + 8))
		else
			tip:SetPoint("TOPLEFT", D, "TOPLEFT", 14 + (i - 1) * (tipW + 10), y)
		end
		tip:SetHeight(tipH)
	end
	if stacked then y = y - 3 * tipH - 2 * 8 - 10 else y = y - tipH - 10 end
	D:SetHeight(math.max(100, -y))
	root.detailContentH = -y
end

-- (1.2.133) top right of the character bar: "Character info read from the game" and "Farm list updated
-- Dec 21" (the date from GoldFarms.LAST_VERIFIED). When space is tight the character-info part goes first
-- and the farm-list date stays; both hide only if neither fits. Returns whether the date is shown.
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
function V.FarmListDate()
	local d = ns.GoldFarms and ns.GoldFarms.LAST_VERIFIED or ""
	local y, m, day = tostring(d):match("^(%d+)-(%d+)-(%d+)$")
	if not y then return tostring(d) end
	return (MONTHS[tonumber(m)] or m) .. " " .. tostring(tonumber(day))
end
function V.LayoutCharacterBar()
	local root = V.root
	if not root or not root.auto or not root.farmDate then return false end
	local auto, fd, me = root.auto, root.farmDate, root.me
	fd:SetText(L["Farm list updated"] .. " " .. V.FarmListDate())
	auto:SetText(L["Character info read from the game"])
	local barW = root:GetWidth() or root.bar:GetWidth() or 1000
	-- where the professions text ends (its left edge plus its full text width)
	local startX = 12 + 28 + 8
	if root.meTitleW then startX = startX + root.meTitleW + 18 else startX = startX + 118 end
	-- profession icons (|T...|t, 16 px each) aren't letters: count them as 16 px
	local orig = tostring(me:GetText() or "")
	local _, nIcons = orig:gsub("|T.-|t", "")
	me:SetText((orig:gsub("|T.-|t", "")))
	local meW = TextWidth(me, 12) + nIcons * 17
	me:SetText(orig)
	local textEnd = startX + meW
	local room = barW - 12 - textEnd - 16
	local aw, fw = TextWidth(auto, 10), TextWidth(fd, 10)
	fd:ClearAllPoints()
	fd:SetPoint("RIGHT", root.bar, "RIGHT", -12, 0)
	auto:ClearAllPoints()
	auto:SetPoint("RIGHT", fd, "LEFT", -14, 0)
	local dateShown
	if aw + 14 + fw <= room then
		auto:Show() fd:Show() dateShown = true
	elseif fw <= room then
		auto:Hide() fd:Show() dateShown = true
	else
		auto:Hide() fd:Hide() dateShown = false
	end
	root.farmDateShown = dateShown
	return dateShown
end

function V.Layout()
	local root = V.root
	if not root then return end
	local w = root:GetWidth() or 1000
	if w < 100 then w = 1000 end
	local h = root:GetHeight() or 600
	local left = root.left
	local lw = math.floor(math.max(380, math.min(560, w * 0.415)))
	local pinW = math.max(120, math.ceil(TextWidth(root.pinBtn.text, 11) + 24))
	local sessW = math.max(110, math.ceil(TextWidth(root.sessBtn.text, 11) + 24))
	local favW = math.max(110, math.ceil(TextWidth(root.favBtn.text, 11) + 24))
	local buttonsW = pinW + sessW + favW + 2 * 8
	-- narrow window: leave the detail panel room for its three buttons
	if w - lw - 10 < buttonsW + 28 then lw = math.max(200, math.floor(w - 10 - buttonsW - 28)) end
	if lw > w - 10 - 180 then lw = math.max(160, math.floor(w - 10 - 180)) end
	left:SetWidth(lw)

	-- search and sort: side by side, unless the panel is too narrow for both; then sort goes under search
	local search, sortBtn = root.search, root.sortBtn
	search:ClearAllPoints()
	sortBtn:ClearAllPoints()
	local chipsTop = -44
	if lw - 12 - 190 - 12 >= 150 then
		search:SetPoint("TOPLEFT", 12, -12)
		search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -190, -12)
		sortBtn:SetPoint("TOPRIGHT", -12, -12)
		sortBtn:SetWidth(170)
		root.searchStacked = false
	else
		search:SetPoint("TOPLEFT", 12, -12)
		search:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -12)
		sortBtn:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -40)
		sortBtn:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -40)
		chipsTop = -70
		root.searchStacked = true
	end

	-- three labelled rows: the labels share one column, and each row's buttons wrap under its first button
	local labelW = 0
	for _, lab in ipairs({ root.showLabel, root.typeLabel, root.bracketLabel }) do labelW = math.max(labelW, math.ceil(TextWidth(lab, 11))) end
	local bx0 = 12 + labelW + 8
	local bottom = chipsTop
	for _, row in ipairs({ { root.showLabel, root.chips1 }, { root.typeLabel, root.tchips }, { root.bracketLabel, root.bchips } }) do
		local y = bottom - 6
		row[1]:ClearAllPoints()
		row[1]:SetPoint("TOPLEFT", left, "TOPLEFT", 12, y - 4)
		bottom = FlowChips(left, row[2], bx0, y, lw - 12)
	end
	root.profBtn:ClearAllPoints()
	root.profBtn:SetPoint("TOPLEFT", left, "TOPLEFT", bx0, bottom)

	local headY = bottom - 10
	root.headY = headY
	root.lhead:ClearAllPoints()
	root.lhead:SetPoint("TOPLEFT", left, "TOPLEFT", 14, headY)
	root.rhead:ClearAllPoints()
	root.rhead:SetPoint("TOPRIGHT", left, "TOPRIGHT", -14, headY)
	root.hline:ClearAllPoints()
	root.hline:SetPoint("TOPLEFT", left, "TOPLEFT", 12, headY - 16)
	root.hline:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, headY - 16)

	-- the list ends above the footnote, which can wrap onto two lines in a narrow panel
	local footLines = LinesAt(root.lfoot, lw - 24, 10)
	local footTop = 8 + footLines * 13
	local scrollBottom = footTop + 6
	-- (from the root: the stub and a frame not laid out yet can report a stale height for the panel)
	local lh = h - 50 - 18
	if (lh + headY - 20) - scrollBottom < 44 then
		-- short window: no room for the list and the footnote; the footnote gives way
		root.lfoot:Hide()
		scrollBottom = 8
	else
		root.lfoot:Show()
	end
	root.scroll:ClearAllPoints()
	root.scroll:SetPoint("TOPLEFT", left, "TOPLEFT", 8, headY - 20)
	root.scroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -8, scrollBottom)
	root.listBottomInset = scrollBottom
	root.footTop = footTop
	-- short window: the controls and list can be taller than the panel. The panel clips them, and the
	-- mouse wheel over the panel (outside the list) scrolls them up into view.
	local contentBottom = -(headY - 20) + 132 + scrollBottom   -- list top, 3 rows, gap under the list
	if not root.lfoot:IsShown() then contentBottom = -(headY - 20) + 132 + 8 end
	local over = math.max(0, contentBottom - lh)
	if (lh + headY - 20) - scrollBottom < 132 and over > 0 then
		-- give the list its 3 rows by letting it run past the panel bottom (clipped)
		scrollBottom = lh + headY - 20 - 132
		root.scroll:ClearAllPoints()
		root.scroll:SetPoint("TOPLEFT", left, "TOPLEFT", 8, headY - 20)
		root.scroll:SetPoint("BOTTOMRIGHT", left, "BOTTOMRIGHT", -8, scrollBottom)
		root.listBottomInset = scrollBottom
		over = math.max(over, 132 - ((lh + headY - 20) - 8))
		-- (1.2.133) the list now runs past the footnote's place: the footnote gives way (it comes back when
		-- the panel is scrolled or the window grows)
		if scrollBottom < footTop then root.lfoot:Hide() end
	end
	root.leftOverflow = over
	root.leftScroll = math.min(root.leftScroll or 0, over)
	for _, f in ipairs(LeftControls(root)) do f._gfPts = nil end
	V.ApplyLeftScroll()

	-- detail: facts width follows
	local D = root.detail
	local dw = math.max(100, w - lw - 10 - 4)
	D:SetWidth(dw)
	root.facts:SetWidth(math.floor(math.max(200, math.min(270, dw * 0.31))))
	-- narrow detail: the facts take the full width and the target drops go under them
	root.stackDrops = dw < 520
	if root.stackDrops then root.facts:SetWidth(math.max(120, dw - 28)) end
	local fw = root.facts:GetWidth()
	local tipW = math.floor((dw - 28 - 20) / 3)
	for i, t in ipairs(root.tips) do
		t:SetWidth(tipW)
	end
	root.detailW = dw
	root.factsW = fw
	-- scroll children take their scroll frame's width (OnSizeChanged may not have fired yet)
	root.child:SetWidth(math.max(100, lw - 16))

	-- bottom actions: Pin on Map, Start Session, Favorite, then Sources in what is left
	local right = root.right
	local rw = w - lw - 10
	local pin, sess, fav, src = root.pinBtn, root.sessBtn, root.favBtn, root.src
	local gap = 8
	pin:SetWidth(pinW) sess:SetWidth(sessW) fav:SetWidth(favW)
	-- buttons keep their full labels: when the detail is too narrow for one row, they go on two rows
	local btnRows = 1
	sess:ClearAllPoints()
	fav:ClearAllPoints()
	if rw - 28 >= buttonsW then
		sess:SetPoint("LEFT", pin, "RIGHT", gap, 0)
		fav:SetPoint("LEFT", sess, "RIGHT", gap, 0)
	else
		btnRows = 2
		if rw - 28 >= pinW + sessW + gap then
			sess:SetPoint("LEFT", pin, "RIGHT", gap, 0)
			fav:SetPoint("BOTTOMLEFT", pin, "TOPLEFT", 0, 6)
		else
			btnRows = 3
			sess:SetPoint("BOTTOMLEFT", pin, "TOPLEFT", 0, 6)
			fav:SetPoint("BOTTOMLEFT", sess, "TOPLEFT", 0, 6)
		end
	end
	root.btnRows = btnRows
	local btnTop = 10 + btnRows * 26 + (btnRows - 1) * 6

	local srcW = TextWidth(src, 10)
	local srcLeft = 14 + buttonsW + 12
	local avail = rw - 14 - srcLeft
	src:ClearAllPoints()
	if srcW <= avail and btnRows == 1 then
		src:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -14, 16)
		src:SetPoint("LEFT", right, "LEFT", srcLeft, 0)
		src:SetJustifyH("RIGHT")
		root.srcWrapped = false
		root.actionBarH = 40
	else
		-- not enough room beside the buttons: Sources goes on its own line above them
		-- anchor the top, so wrapped lines grow downward but stay above the buttons
		local srcLines = LinesAt(src, rw - 28, 10)
		src:SetPoint("TOPLEFT", right, "BOTTOMLEFT", 14, btnTop + 4 + srcLines * 13)
		src:SetPoint("RIGHT", right, "RIGHT", -14, 0)
		src:SetJustifyH("RIGHT")
		root.srcWrapped = true
		root.actionBarH = btnTop + 4 + LinesAt(src, rw - 28, 10) * 13 + 4
	end
	root.dscroll:ClearAllPoints()
	root.dscroll:SetPoint("TOPLEFT", right, "TOPLEFT", 2, -2)
	root.dscroll:SetPoint("BOTTOMRIGHT", right, "BOTTOMRIGHT", -2, root.actionBarH)
	-- keep the detail pinned to the top (scroll position stays 0 unless the player scrolled)
	if root.dscroll.GetVerticalScroll and (root.dscroll:GetVerticalScroll() or 0) < 0 then root.dscroll:SetVerticalScroll(0) end
	if root.list then V.Heading() end
	V.LayoutCharacterBar()
	V.FooterText()
	V.LayoutDetail()
end

--------------------------------------------------------------------------------
-- Profession menu
--------------------------------------------------------------------------------

function V.ToggleProfMenu(anchor)
	local root = V.root
	local menu = root.profMenu
	if menu:IsShown() then menu:Hide() return end
	local player = C.Player()
	local opts = { { key = nil, label = L["Any profession"] } }
	local mine, others = {}, {}
	for _, p in ipairs(ns.GoldFarms.PROFESSIONS) do
		if player.profs[p.key] then mine[#mine + 1] = p else others[#others + 1] = p end
	end
	for _, p in ipairs(mine) do opts[#opts + 1] = { key = p.key, label = p.name .. " (" .. L["yours"] .. ")" } end
	for _, p in ipairs(others) do opts[#opts + 1] = { key = p.key, label = p.name } end
	for i, o in ipairs(opts) do
		local row = menu.rows[i]
		if not row then
			row = CreateFrame("Button", nil, menu)
			row:SetHeight(20)
			row.text = Label(row, 11, WHITE)
			row.text:SetPoint("LEFT", 8, 0)
			local hl = row:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.82, 0.3, 0.16)
			menu.rows[i] = row
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
		row:SetPoint("RIGHT", -4, 0)
		row.text:SetText(o.label)
		row:SetScript("OnClick", function()
			root.filter.profession = o.key
			menu:Hide()
			root.shownKey = nil
			V.Refresh()
		end)
		row:Show()
	end
	for i = #opts + 1, #menu.rows do menu.rows[i]:Hide() end
	menu:SetHeight(8 + #opts * 20)
	menu:ClearAllPoints()
	menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
	menu:Show()
end

--------------------------------------------------------------------------------
-- Refresh
--------------------------------------------------------------------------------

local function Row(root, i)
	local row = root.rows[i]
	if row then return row end
	local child = root.child
	row = CreateFrame("Button", nil, child, "BackdropTemplate")
	row:SetHeight(ROW_H - 2)
	row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
	row:SetPoint("RIGHT", child, "RIGHT", 0, 0)
	row.bg = row:CreateTexture(nil, "BACKGROUND")
	row.bg:SetAllPoints()
	row.line = row:CreateTexture(nil, "ARTWORK")
	row.line:SetPoint("BOTTOMLEFT", 4, 0)
	row.line:SetPoint("BOTTOMRIGHT", -4, 0)
	row.line:SetHeight(1)
	row.line:SetColorTexture(0.17, 0.14, 0.09, 1)
	row.icon = Icon(row, 32)
	row.icon:SetPoint("LEFT", 8, 0)
	row.name = Label(row, 13, LIGHT)
	row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, -1)
	row.name:SetJustifyH("LEFT")
	row.name:SetPoint("RIGHT", row, "RIGHT", -84, 0)
	if row.name.SetWordWrap then row.name:SetWordWrap(false) end
	row.sub = Label(row, 11, DIM)
	row.sub:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
	row.sub:SetPoint("RIGHT", row, "RIGHT", -84, 0)
	row.sub:SetJustifyH("LEFT")
	if row.sub.SetWordWrap then row.sub:SetWordWrap(false) end
	row.kind = Label(row, 10, DIM)
	row.kind:SetPoint("TOPRIGHT", -8, -6)
	row.badge = Label(row, 11, WHITE)
	row.badge:SetPoint("BOTTOMRIGHT", -8, 6)
	-- (1.2.134) compact estimate on the same line, left of the High/Medium/Low rating
	row.est = Label(row, 10, { 1, 0.85, 0.5 })
	row.est:SetPoint("RIGHT", row.badge, "LEFT", -8, 0)
	row.est:SetJustifyH("RIGHT")
	row:SetScript("OnClick", function(self)
		if self.key then root.shownKey = self.key root.userPicked = true V.Refresh() end
	end)
	row:SetScript("OnEnter", function(self)
		if self.bg and not self.selected then self.bg:SetColorTexture(0.85, 0.6, 0.3, 0.10) end
	end)
	row:SetScript("OnLeave", function(self)
		if self.bg and not self.selected then self.bg:SetColorTexture(0, 0, 0, 0) end
	end)
	root.rows[i] = row
	return row
end

local function DropRow(root, i)
	local d = root.drops[i]
	if d then return d end
	local D = root.detail
	d = CreateFrame("Button", nil, D, "BackdropTemplate")
	d:SetHeight(38)
	Skin(d, 0.9, BRONZE)
	d.icon = Icon(d, 28)
	d.icon:SetPoint("LEFT", 6, 0)
	d.name = Label(d, 12, WHITE)
	d.name:SetPoint("TOPLEFT", d.icon, "TOPRIGHT", 8, 0)
	d.name:SetJustifyH("LEFT")
	d.note = Label(d, 10, DIM)
	d.note:SetPoint("TOPLEFT", d.name, "BOTTOMLEFT", 0, -2)
	d.note:SetJustifyH("LEFT")
	d.price = Label(d, 10, LIGHT)
	d.price:SetPoint("RIGHT", -8, 0)
	d.price:SetJustifyH("RIGHT")
	d:RegisterForClicks("LeftButtonUp")
	d:SetScript("OnClick", function(self)
		if self.id then C.HandleShiftClick(self.id) end
	end)
	d:SetScript("OnEnter", function(self)
		if not self.id or not GameTooltip then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if GameTooltip.SetItemByID then pcall(GameTooltip.SetItemByID, GameTooltip, self.id)
		elseif GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. self.id) end
		GameTooltip:AddLine(L["Shift-click to link in chat"], 0.7, 0.62, 0.45)
		GameTooltip:Show()
	end)
	d:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	root.drops[i] = d
	return d
end

local function ProfNames(list, player)
	local out = {}
	for _, k in ipairs(list or {}) do
		local p = C.ProfessionInfo(k)
		local s = p and p.name or k
		if player and player.profs[k] then s = s .. " " .. player.profs[k] end
		out[#out + 1] = s
	end
	return table.concat(out, ", ")
end

-- the list heading in plain words: "FARM  9 shown: for my level, Open World, bracket 50-60".
-- Narrow panel: the "FARM" label goes first, then the choices are shortened to a count.
function V.Heading(list, f, player)
	local root = V.root
	list = list or root.list or {}
	f = f or root.filter
	player = player or root.player or C.Player()
	local mode = f.mode or "mine"
	local show = mode == "profs" and L["matching my professions"] or (mode == "all" and L["all farms"] or L["for my level"])
	local parts = { show }
	if f.kind then parts[#parts + 1] = L[C.KINDS[f.kind] or f.kind] end
	if f.bracket then parts[#parts + 1] = L["bracket"] .. " " .. f.bracket end
	local n = #list
	local full = ("%s  |cffb39e73%d %s: %s|r"):format(L["FARM"], n, L["shown"], table.concat(parts, ", "))
	local mid = ("|cffb39e73%d %s: %s|r"):format(n, L["shown"], table.concat(parts, ", "))
	local short = #parts > 1 and ("|cffb39e73%d %s: %s +%d|r"):format(n, L["shown"], parts[1], #parts - 1)
		or ("|cffb39e73%d %s|r"):format(n, L["shown"])
	local lw = root.left:GetWidth() or 400
	local room = lw - 28 - TextWidth(root.rhead, 11) - 10
	root.lhead:SetText(full)
	if TextWidth(root.lhead, 11) > room then root.lhead:SetText(mid) end
	if TextWidth(root.lhead, 11) > room then root.lhead:SetText(short) end
	root.lhead:ClearAllPoints()
	root.lhead:SetPoint("TOPLEFT", root.left, "TOPLEFT", 14, root.headY or -150)
	root.lhead:SetPoint("RIGHT", root.rhead, "LEFT", -8, 0)
	if root.lhead.SetWordWrap then root.lhead:SetWordWrap(false) end
end

function V.FooterText()
	local root = V.root
	local G = ns.GoldFarms
	if not root or not G then return end
	local dateShown = V.LayoutCharacterBar()
	if dateShown then
		-- (1.2.133) the date is at the top right, so it isn't repeated here
		root.footer:SetText(("|cff8f7c55%s|r"):format(
			L["Drop rates are from Wowhead Forever loot data as quoted by Forever gold-farming guides; Auction House prices are from your own Valhalla scans."]))
	else
		root.footer:SetText(("|cff8f7c55%s %s|r  |cff6b5a3a-|r  |cff8f7c55%s|r"):format(L["Last verified"], G.LAST_VERIFIED,
		L["Drop rates are from Wowhead Forever loot data as quoted by Forever gold-farming guides; Auction House prices are from your own Valhalla scans."]))
	end
end

function V.RefreshDetail(f, player)
	local root = V.root
	local G = ns.GoldFarms
	local D = root.detail
	local show = f ~= nil
	for _, k in ipairs({ "dIcon", "dTitle", "dPlace", "facts", "stratTitle", "strat", "altTitle", "alt", "tierBadge", "saleBadge", "gphBadge", "estNote" }) do
		if root[k] then root[k]:SetShown(show) end
	end
	for _, t in ipairs(root.tips) do t:SetShown(show) end
	if not show then
		for _, d in ipairs(root.drops) do d:Hide() end
		root.pinBtn:Disable()
		return
	end
	root.pinBtn:Enable()
	root.dIcon:SetTexture(FarmIcon(f))
	root.dTitle:SetText(f.name:upper())
	root.dPlace:SetText(f.place or f.zone)

	local t = TIER[f.tier] or TIER.medium
	local tb = root.tierBadge
	tb.text:SetText(f.tier == "ah" and L["AH-dependent"] or (L["Value:"] .. " " .. L[t.label]))
	tb.text:SetTextColor(t.color[1], t.color[2], t.color[3])
	tb:SetWidth(TextWidth(tb.text, 11) + 16)
	local sb = root.saleBadge
	sb.text:SetText(L[SALE[f.sale or "ah"] or ""])
	sb.text:SetTextColor(0.61, 0.78, 1)
	sb:SetWidth(TextWidth(sb.text, 11) + 16)
	sb:ClearAllPoints()
	sb:SetPoint("TOPRIGHT", D, "TOPRIGHT", -14, -16)
	tb:ClearAllPoints()
	tb:SetPoint("RIGHT", sb, "LEFT", -6, 0)
	local gb = root.gphBadge
	-- (1.2.132) narrow detail: badges that would run over the title / place go on their own row under them
	local badgesW = (tb:GetWidth() or 60) + (sb:GetWidth() or 60) + 6
	local titleW = math.max(TextWidth(root.dTitle, 19), TextWidth(root.dPlace, 12))
	local dwNow = root.detailW or (D:GetWidth() or 600)
	local badgesBelow = 78 + titleW + 10 + badgesW + 14 > dwNow
	root.badgesBelow = badgesBelow
	if badgesBelow then
		sb:ClearAllPoints()
		sb:SetPoint("TOPRIGHT", D, "TOPRIGHT", -14, -72)
	end
	local factsTop = badgesBelow and -100 or -84
	root.factsTop = factsTop
	root.facts:ClearAllPoints()
	root.facts:SetPoint("TOPLEFT", D, "TOPLEFT", 14, factsTop)
	local et = V.EstimateText(f.key)
	if et then
		gb.text:SetText(et.main)
		if et.kind == "none" then gb.text:SetTextColor(0.7, 0.62, 0.45) else gb.text:SetTextColor(1, 0.85, 0.5) end
		gb:SetWidth(TextWidth(gb.text, 11) + 16)
		gb:ClearAllPoints()
		gb:SetPoint("TOPRIGHT", sb, "BOTTOMRIGHT", 0, -4)
		gb:Show()
		local en = root.estNote
		if en then
			if #et.lines > 0 then
				en:SetText(table.concat(et.lines, "\n"))
				en:Show()
			else
				en:SetText("")
				en:Hide()
			end
		end
	else
		gb:Hide()
		if root.estNote then root.estNote:Hide() end
	end

	-- facts
	local helps = {}
	for _, k in ipairs(f.profs or {}) do local p = C.ProfessionInfo(k) helps[#helps + 1] = p and p.name or k end
	if f.gathering then
		for _, k in ipairs({ "herbalism", "mining", "skinning" }) do
			local p = C.ProfessionInfo(k)
			helps[#helps + 1] = p.name
		end
	end
	local goodFor
	if f.pmin and f.pmax then goodFor = (f.pmin == f.pmax) and (L["Level"] .. " " .. f.pmin) or (L["Level"] .. " " .. f.pmin .. "-" .. f.pmax)
	elseif f.skill then goodFor = L["Skill"] .. " " .. f.skill .. "+"
	else goodFor = L["Any level"] end
	local profLine = #helps > 0 and table.concat(helps, ", ") or "-"
	if f.profReq then
		local p = C.ProfessionInfo(f.profReq)
		profLine = (p and p.name or f.profReq) .. (f.skill and (" " .. f.skill) or "")
		if not player.profs[f.profReq] then profLine = profLine .. " (" .. L["not learned"] .. ")" end
	end
	local can = C.CanDo(f, player)
	local rows = {
		{ f.kind == "profession" and L["Skill"] or L["Mob levels"], f.mobs or (f.skill and tostring(f.skill)) or "-" },
		{ L["Good for"], goodFor },
		{ L["Type"], f.cooldown and L["Profession cooldown"] or (f.kind == "open" and L["Open World camp"] or L[C.KINDS[f.kind] or ""]) },
		{ L["Faction"], f.faction or L["Any"] },
		{ f.profReq and L["Needs"] or L["Helps"], profLine },
		{ L["Can you do it now?"], can and L["Yes"] or L["Not yet"], can },
	}
	for i, r in ipairs(root.factRows) do
		r.k:SetText(rows[i][1])
		r.v:SetText(rows[i][2])
		local c = rows[i][3] == nil and LIGHT or (rows[i][3] and GREEN or AMBER)
		r.v:SetTextColor(c[1], c[2], c[3])
	end

	-- drops
	local facts = root.facts
	local n = 0
	for i, d in ipairs(f.drops or {}) do
		local it = G.ITEMS[d[1]]
		if it then
			n = n + 1
			local row = DropRow(root, n)
			row.id = d[1]
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", facts, "TOPRIGHT", 14, -20 - (n - 1) * 42)
			row:SetPoint("RIGHT", D, "RIGHT", -14, 0)
			row.icon:SetTexture(ItemIcon(d[1]))
			local hex = ({ [1] = "ffffffff", [2] = "ff1eff00", [3] = "ff0070dd" })[it.q or 1] or "ffffffff"
			row.name:SetText("|c" .. hex .. it.n .. "|r")
			row.note:SetText(d[2] or "")
			local vendor = C.VendorPrice(d[1])
			local ah = C.AHPrice(d[1])
			local parts = {}
			if vendor then parts[#parts + 1] = "|cffb39e73" .. L["Vendor"] .. "|r " .. C.MoneyCoins(vendor) end
			if ah then parts[#parts + 1] = "|cffb39e73" .. L["AH"] .. "|r " .. C.MoneyCoins(ah) end
			row.price:SetText(table.concat(parts, "   "))
			row:Show()
		end
	end
	if n == 0 and f.dropsText then
		n = 1
		local row = DropRow(root, 1)
		row.id = nil
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", facts, "TOPRIGHT", 14, -20)
		row:SetPoint("RIGHT", D, "RIGHT", -14, 0)
		row.icon:SetTexture("Interface\\Icons\\inv_misc_coin_05")
		row.name:SetText(f.dropsText)
		row.note:SetText(f.gph and f.gph.note or "")
		row.price:SetText("")
		row:Show()
	end
	for i = n + 1, #root.drops do root.drops[i]:Hide() end
	root.dropCount = n
	local dropsH = math.max(150, 20 + n * 42)
	if root.stackDrops then
		-- drops under the facts box
		for i = 1, n do
			local row = root.drops[i]
			row:ClearAllPoints()
			row:SetPoint("TOPLEFT", facts, "BOTTOMLEFT", 0, -26 - (i - 1) * 42)
			row:SetPoint("RIGHT", D, "RIGHT", -14, 0)
		end
		dropsH = 150 + 26 + 20 + n * 42
	end
	root.dropsTitle:ClearAllPoints()
	if root.stackDrops then
		root.dropsTitle:SetPoint("TOPLEFT", facts, "BOTTOMLEFT", 0, -6)
	else
		root.dropsTitle:SetPoint("TOPLEFT", facts, "TOPRIGHT", 14, -2)
	end

	-- strategy
	local y = (root.factsTop or -84) - dropsH - 6
	root.stratTitle:ClearAllPoints()
	root.stratTitle:SetPoint("TOPLEFT", D, "TOPLEFT", 14, y)
	local lines = {}
	for i, s in ipairs(f.steps or {}) do lines[#lines + 1] = i .. ". " .. s end
	if f.req then lines[#lines + 1] = "|cffffd161" .. L["Needs:"] .. "|r " .. f.req end
	if f.gphNote then lines[#lines + 1] = "|cffb39e73" .. f.gphNote .. "|r" end
	root.strat:SetText(table.concat(lines, "\n"))
	root.strat:ClearAllPoints()
	root.strat:SetPoint("TOPLEFT", D, "TOPLEFT", 20, y - 18)
	root.strat:SetPoint("RIGHT", D, "RIGHT", -14, 0)
	-- height from the lines themselves (newlines and wrapping), not only GetStringHeight
	local availW = math.max(100, (D:GetWidth() or 600) - 34)
	local nLines = 0
	for _, ln in ipairs(lines) do
		local plain = ln:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
		local lw = #plain * 6.2
		nLines = nLines + math.max(1, math.ceil((lw or 0) / availW))
	end
	local stratH = math.max(nLines * 16, (root.strat.GetStringHeight and root.strat:GetStringHeight()) or 0)
	root.stratLines = nLines
	y = y - 18 - stratH - 12

	-- alternative
	if f.alt then
		root.altTitle:ClearAllPoints()
		root.altTitle:SetPoint("TOPLEFT", D, "TOPLEFT", 14, y)
		root.altTitle:Show()
		local a = root.alt
		a:ClearAllPoints()
		a:SetPoint("TOPLEFT", D, "TOPLEFT", 14, y - 18)
		a:SetPoint("RIGHT", D, "RIGHT", -14, 0)
		local af = f.alt.farm and C.Farm(f.alt.farm)
		a.icon:SetTexture(af and FarmIcon(af) or FarmIcon(f))
		a.text:SetText("|cffffffff" .. f.alt.name .. "|r |cffb39e73- " .. f.alt.text .. "|r")
		a.farm = f.alt.farm
		a:Show()
		y = y - 18 - 40 - 12
	else
		root.altTitle:Hide()
		root.alt:Hide()
	end

	-- tips
	local tipH = 118
	for i, tip in ipairs(root.tips) do
		tip:ClearAllPoints()
		tip:SetPoint("TOPLEFT", D, "TOPLEFT", 14 + (i - 1) * (tip:GetWidth() + 10), y)
		tip:SetHeight(tipH)
		local text = G.TIPS[tip.key] or ""
		if tip.key == "gather" then
			local mine = {}
			for _, k in ipairs({ "herbalism", "mining", "skinning" }) do
				if player.profs[k] then local p = C.ProfessionInfo(k) mine[#mine + 1] = p.name .. " " .. player.profs[k] end
			end
			if #mine > 0 then text = text .. " " .. L["Yours:"] .. " " .. table.concat(mine, ", ") .. "." end
		end
		if tip.key == "class" and player.class ~= "" then text = "|cffffd161" .. L["Your class:"] .. " " .. player.class .. ".|r " .. text end
		tip.text:SetText(text)
	end
	y = y - tipH - 10
	D:SetHeight(math.max(400, -y))

	root.favBtn.text:SetText(C.IsFavorite(f.key) and L["Favorited"] or L["Favorite"])
	Lit(root.favBtn, C.IsFavorite(f.key))
	if f.map then root.pinBtn.text:SetText(L["Pin on Map"]) else root.pinBtn.text:SetText(L["No Map Spot"]) end
	if f.map then root.pinBtn:Enable() else root.pinBtn:Disable() end
end

function V.Refresh()
	local root = V.root
	if not root or not ns.GoldFarms then return end
	local G = ns.GoldFarms
	local player = C.Player()
	root.player = player
	V.Layout()

	-- character bar
	local profs = {}
	for _, p in ipairs(G.PROFESSIONS) do
		local r = player.profs[p.key]
		if r then
			profs[#profs + 1] = ("|T%s:16|t |cfff0e2c0%s %d|r"):format(p.icon, p.name, r)
		end
	end
	root.me:SetText(("|cffb39e73%s|r |cffffd100%d|r    |cffb39e73%s|r |cfff0e2c0%s|r    |cffb39e73%s|r %s"):format(
		L["Level"], player.level, L["Class"], player.class or "", L["Professions"],
		#profs > 0 and table.concat(profs, "   ") or ("|cffb39e73" .. L["none"] .. "|r")))

	-- chips: exactly one lit in each row
	local f = root.filter
	for _, c in ipairs(root.chips1) do
		local d = c.def
		c.text:SetText(d.text(player))
		c:SetWidth(math.max(34, math.ceil(TextWidth(c.text, 11) + 18)))
		Lit(c, (f.mode or "mine") == d.key)
	end
	for _, c in ipairs(root.tchips) do
		c:SetWidth(math.max(34, math.ceil(TextWidth(c.text, 11) + 18)))
		Lit(c, (f.kind or "all") == c.def.key)
	end
	for _, c in ipairs(root.bchips) do
		Lit(c, (f.bracket or "all") == c.bkey)
	end
	local pk = f.profession and C.ProfessionInfo(f.profession)
	root.profBtn.text:SetText((pk and pk.name or L["Any profession"]) .. "  v")
	Lit(root.profBtn, pk ~= nil)
	V.Layout()
	local sortLabel = "Best for my level"
	for _, s in ipairs(C.SORTS) do if s.key == root.sort then sortLabel = s.label end end
	root.sortBtn.text:SetText(L["Sort:"] .. " " .. L[sortLabel] .. "  v")

	-- list
	local list = C.List(f, player, root.sort)
	root.list = list
	V.Heading(list, f, player)

	local selected
	for _, farm in ipairs(list) do if farm.key == root.shownKey then selected = farm end end
	if not selected then selected = list[1] root.shownKey = selected and selected.key or nil end
	root.selected = selected

	for i, farm in ipairs(list) do
		local row = Row(root, i)
		row.key = farm.key
		row.icon:SetTexture(FarmIcon(farm))
		row.name:SetText(farm.name)
		local sub = farm.zone .. "  |cff8f7c55-|r  " .. (farm.mobs and ((farm.kind == "profession" and farm.skill) and (L["Skill"] .. " " .. farm.skill) or (L["Mobs"] .. " " .. farm.mobs)) or (farm.skill and (L["Skill"] .. " " .. farm.skill) or ""))
		if farm.profReq then
			local p = C.ProfessionInfo(farm.profReq)
			sub = sub .. "  |cff8f7c55-|r  |cffffd161" .. (p and p.name or farm.profReq) .. "|r"
		elseif farm.note then
			sub = sub .. "  |cff8f7c55-|r  |cffffd161" .. farm.note .. "|r"
		end
		if not C.CanDo(farm, player) and farm.profReq and not player.profs[farm.profReq] then
			sub = sub .. " |cffb39e73(" .. L["not learned"] .. ")|r"
		end
		row.sub:SetText(sub)
		row.kind:SetText(L[C.KINDS[farm.kind] or farm.kind])
		local t = TIER[farm.tier] or TIER.medium
		row.badge:SetText(L[t.label])
		row.badge:SetTextColor(t.color[1], t.color[2], t.color[3])
		local ret = V.EstimateText(farm.key)
		row.est:SetText(ret and ret.short or "")
		if ret and ret.kind == "none" then row.est:SetTextColor(0.6, 0.53, 0.38) else row.est:SetTextColor(1, 0.85, 0.5) end
		local rightW = 84 + TextWidth(row.est, 10) + 10
		-- the name shares its line with the type (top right), the subtitle with the estimate and rating
		row.name:SetPoint("RIGHT", row, "RIGHT", -math.max(84, TextWidth(row.kind, 10) + 18), 0)
		row.sub:SetPoint("RIGHT", row, "RIGHT", -rightW, 0)
		row.selected = farm == selected
		if row.selected then
			row.bg:SetColorTexture(0.30, 0.22, 0.10, 0.85)
		else
			row.bg:SetColorTexture(0, 0, 0, 0)
		end
		row:Show()
	end
	for i = #list + 1, #root.rows do root.rows[i]:Hide() end
	root.empty:SetShown(#list == 0)
	root.child:SetHeight(math.max(20, #list * ROW_H))
	-- (1.2.135) the list scroll used to stay where it was when the search or a filter changed the list. After
	-- scrolling down the full list, a search with only a few matches left them scrolled out of view, so the list
	-- looked empty or missed farms. A new search, filter or sort, or opening the tab, starts the list at the top;
	-- any other refresh only pulls the scroll back if it is past the end of a shorter list.
	if root.scroll and root.scroll.SetVerticalScroll then
		local sig = table.concat({ tostring(f.mode or "mine"), tostring(f.kind), tostring(f.bracket), tostring(f.search or ""),
			tostring(f.profession), tostring(f.favorites), tostring(root.sort) }, "|")
		local off = (root.scroll.GetVerticalScroll and root.scroll:GetVerticalScroll()) or 0
		local viewH = root.scroll:GetHeight() or 0
		local maxOff = math.max(0, (root.child:GetHeight() or 0) - viewH)
		if root.listSig ~= sig or root.listTop then
			if off ~= 0 then root.scroll:SetVerticalScroll(0) end
		elseif off > maxOff then
			root.scroll:SetVerticalScroll(maxOff)
		end
		root.listSig, root.listTop = sig, nil
	end

	V.RefreshDetail(selected, player)
	V.LayoutDetail()

	V.FooterText()
end

function V.PinSelected()
	local root = V.root
	local f = root and root.selected
	if not f then return end
	local ok, how = C.Pin(f)
	if not ok and how == "nomap" and ns.Print then ns:Print(L["Gold Farm:"] .. " " .. L["This farm has no map location."]) end
	return ok, how
end
