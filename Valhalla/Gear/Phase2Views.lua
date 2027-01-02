-- Gear Tracker Phase 2 views (1.2.126):
--   1. Mockup Builder (matches mockup-2-mockup-builder.png)
--   2. Where to Farm checklist (matches mockup-3-farm-checklist.png)

local _, ns = ...
local L = ns.L
local D = ns.GearData
local V = ns.GearView

--------------------------------------------------------------------------------
-- 1. Mockup Builder sub-tab
--------------------------------------------------------------------------------
function V.BuildMockup(parent, root)
	local U = V.UI
	local pane = CreateFrame("Frame", nil, parent)
	pane:SetAllPoints()
	pane:Hide()

	pane.selectedSlot = root.selectedSlot or "head"
	pane.filterMode = "bis" -- "bis" | "alt" | "favorites" | "owned"
	pane.searchQuery = ""
	pane.selectedCandidateID = nil

	-- Left column: 19 gear slots around 3D character preview + Saved Loadouts
	local left = CreateFrame("Frame", nil, pane, "BackdropTemplate")
	left:SetPoint("TOPLEFT", 0, 0)
	left:SetPoint("BOTTOMLEFT", 0, 0)
	left:SetWidth(332)
	U.Skin(left, 0.92, U.BRONZE, true)
	pane.leftPanel = left

	local hdr = U.Label(left, 13, U.GOLD, true)
	hdr:SetPoint("TOP", 0, -10)
	pane.header = hdr

	local modelBox = CreateFrame("Frame", nil, left, "BackdropTemplate")
	modelBox:SetPoint("TOP", 0, -32)
	-- (1.2.144) narrower and shorter, so the item level numbers fit beside the slots and above the weapons
	modelBox:SetSize(164, 272)
	U.Skin(modelBox, 0.96, { 0.30, 0.22, 0.12 })
	local model = U.CreateCharacterModel(modelBox)
	if model then
		model:SetAllPoints()
	else
		local fb = U.Label(modelBox, 11, U.DIM)
		fb:SetPoint("CENTER")
		fb:SetText(L["3D preview unavailable"])
	end
	pane.model = model

	local modeTag = U.Label(modelBox, 9, U.BLUE)
	modeTag:SetPoint("TOPLEFT", 6, -6)
	modeTag:SetText(L["MOCKUP MODE"])

	-- 19 gear slot buttons around the 3D preview
	pane.slotButtons = {}
	local SLOT_SZ, SLOT_STEP = 34, 37
	for _, s in ipairs(D.SLOTS) do
		local sb = CreateFrame("Button", nil, left, "BackdropTemplate")
		sb:SetSize(SLOT_SZ, SLOT_SZ)
		U.Elevate(sb, left, 4)
		sb.slotKey = s.key
		U.Skin(sb, 0.95, U.BRONZE)
		if s.col == "L" then
			sb:SetPoint("TOPLEFT", left, "TOPLEFT", 12, -32 - (s.idx - 1) * SLOT_STEP)
		elseif s.col == "R" then
			sb:SetPoint("TOPRIGHT", left, "TOPRIGHT", -12, -32 - (s.idx - 1) * SLOT_STEP)
		else
			local bx = (s.idx - 2) * (SLOT_SZ + 10)
			sb:SetPoint("TOP", modelBox, "BOTTOM", bx, -22)
		end
		sb.icon = sb:CreateTexture(nil, "ARTWORK")
		sb.icon:SetPoint("TOPLEFT", 2, -2)
		sb.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		if sb.icon.SetTexCoord then sb.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		sb.selGlow = sb:CreateTexture(nil, "OVERLAY")
		sb.selGlow:SetAllPoints()
		sb.selGlow:SetColorTexture(1, 0.84, 0.25, 0.26)
		sb.selGlow:Hide()
		sb.mkTag = U.Label(sb, 9, U.BLUE)
		sb.mkTag:SetPoint("TOPRIGHT", 1, 2)
		sb.mkTag:SetText("M")
		sb.mkTag:Hide()
		sb:SetScript("OnClick", function(self)
			-- (1.2.129) Shift-click links the mockup item (or the equipped item) in chat
			if D.IsChatLinkClick() then
				local mk = ns.Gear.GetMockupSlots()[self.slotKey]
				local eq = (not mk) and D.GetEquipped(self.slotKey) or nil
				if mk then D.HandleItemModifiedClick(mk)
				elseif eq and eq.id then D.HandleItemModifiedClick(eq.id, eq.link)
				else D.HandleItemModifiedClick(nil) end
				return
			end
			pane.selectedSlot = self.slotKey
			pane.selectedCandidateID = nil
			pane:Refresh()
		end)
		sb:SetScript("OnEnter", function(self)
			if not GameTooltip then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			local mk = ns.Gear.GetMockupSlots()[self.slotKey]
			if mk and GameTooltip.SetHyperlink then
				pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(mk))
			else
				local slotId = D.SlotInfo(self.slotKey)
				if slotId and GameTooltip.SetInventoryItem then
					pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", slotId)
				else
					GameTooltip:AddLine(s.label, 1, 0.82, 0)
				end
			end
			GameTooltip:Show()
		end)
		sb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
		pane.slotButtons[s.key] = sb
	end

	-- Saved Loadouts section below 3D preview
	local loTitle = U.Label(left, 11, U.GOLD, true)
	loTitle:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -366)
	loTitle:SetText(L["Saved Loadouts"])

	pane.loadoutRows = {}
	for i = 1, 4 do
		local row = CreateFrame("Button", nil, left, "BackdropTemplate")
		row:SetHeight(22)
		U.Elevate(row, left, 4)
		row:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -384 - (i - 1) * 24)
		row:SetPoint("RIGHT", left, "RIGHT", -14, 0)
		U.Skin(row, 0.85, U.BRONZE)
		row.name = U.Label(row, 11, U.WHITE)
		row.name:SetPoint("LEFT", 8, 0)
		row.name:SetWidth(185)
		row.name:SetJustifyH("LEFT")
		if row.name.SetWordWrap then row.name:SetWordWrap(false) end
		row.meta = U.Label(row, 10, U.DIM)
		row.meta:SetPoint("RIGHT", -8, 0)
		row.meta:SetJustifyH("RIGHT")
		row:Hide()
		pane.loadoutRows[i] = row
	end

	pane.noLoadoutsTxt = U.Label(left, 10, U.DIM)
	pane.noLoadoutsTxt:SetPoint("TOPLEFT", left, "TOPLEFT", 14, -388)
	pane.noLoadoutsTxt:SetText(L["No saved loadouts yet."])

	pane.saveLoBtn = U.MakeButton(left, L["+ Save loadout"], 114, 24, function()
		U.ShowNameDialog(L["Save New Loadout"], "", function(val)
			ns.Gear.SaveLoadout(val)
			pane:Refresh()
		end)
	end)
	pane.saveLoBtn:SetPoint("BOTTOMLEFT", 14, 14)

	pane.renameLoBtn = U.MakeButton(left, L["Rename"], 76, 24, function()
		local id = ns.Gear.GetActiveLoadoutID()
		if not id then return end
		local cur = ""
		for _, r in ipairs(ns.Gear.GetLoadouts()) do if r.id == id then cur = r.name break end end
		U.ShowNameDialog(L["Rename Loadout"], cur, function(val)
			ns.Gear.RenameLoadout(id, val)
			pane:Refresh()
		end)
	end)
	pane.renameLoBtn:SetPoint("LEFT", pane.saveLoBtn, "RIGHT", 6, 0)

	pane.deleteLoBtn = U.MakeButton(left, L["Delete"], 70, 24, function()
		local id = ns.Gear.GetActiveLoadoutID()
		if not id then return end
		ns.Gear.DeleteLoadout(id)
		pane:Refresh()
	end)
	pane.deleteLoBtn:SetPoint("LEFT", pane.renameLoBtn, "RIGHT", 6, 0)

	-- Right column: Top action bar + split (Loadout Contents | Stat Change + Add Item)
	local right = CreateFrame("Frame", nil, pane)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT", 12, 0)
	right:SetPoint("BOTTOMRIGHT", 0, 0)
	pane.rightPanel = right

	local topBar = CreateFrame("Frame", nil, right)
	topBar:SetPoint("TOPLEFT", 0, 0)
	topBar:SetPoint("TOPRIGHT", 0, 0)
	topBar:SetHeight(30)
	U.Elevate(topBar, right, 8)

	pane.fromEqBtn = U.MakeButton(topBar, L["Start from equipped"], 134, 24, function()
		ns.Gear.StartMockupFromEquipped()
		pane:Refresh()
	end)
	pane.fromEqBtn:SetPoint("LEFT", 0, 0)

	pane.fromBisBtn = U.MakeButton(topBar, L["Start from BiS list"], 130, 24, function()
		ns.Gear.StartMockupFromBiS()
		pane:Refresh()
	end)
	pane.fromBisBtn:SetPoint("LEFT", pane.fromEqBtn, "RIGHT", 8, 0)

	pane.resetBtn = U.MakeButton(topBar, L["Reset mockup"], 104, 24, function()
		ns.Gear.ResetMockup()
		pane:Refresh()
	end)
	pane.resetBtn:SetPoint("LEFT", pane.fromBisBtn, "RIGHT", 8, 0)

	local body = CreateFrame("Frame", nil, right)
	body:SetPoint("TOPLEFT", 0, -36)
	body:SetPoint("BOTTOMRIGHT", 0, 0)

	-- Loadout Contents table (left side of body)
	local contCard = CreateFrame("Frame", nil, body, "BackdropTemplate")
	contCard:SetPoint("TOPLEFT", 0, 0)
	contCard:SetPoint("BOTTOMLEFT", 0, 0)
	U.Skin(contCard, 0.90, U.BRONZE, true)
	pane.contCard = contCard

	local cHdr = U.Label(contCard, 12, U.GOLD, true)
	cHdr:SetPoint("TOPLEFT", 14, -12)
	cHdr:SetText(L["Loadout Contents"])

	local cScroll = CreateFrame("ScrollFrame", nil, contCard)
	cScroll:SetPoint("TOPLEFT", 12, -34)
	cScroll:SetPoint("BOTTOMRIGHT", -12, 12)
	cScroll:EnableMouseWheel(true)
	local cChild = CreateFrame("Frame", nil, cScroll)
	cChild:SetSize(280, 420)
	cScroll:SetScrollChild(cChild)
	cScroll:SetScript("OnMouseWheel", function(self, delta)
		local cur = self:GetVerticalScroll() or 0
		local maxS = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
		self:SetVerticalScroll(math.max(0, math.min(maxS, cur - delta * 24)))
	end)

	pane.contentRows = {}
	local trackedSlots = {}
	for _, s in ipairs(D.SLOTS) do if s.tracked then trackedSlots[#trackedSlots + 1] = s end end
	for i, s in ipairs(trackedSlots) do
		local row = CreateFrame("Button", nil, cChild)
		row:SetHeight(24)
		row:SetPoint("TOPLEFT", 0, -(i - 1) * 25)
		row:SetPoint("TOPRIGHT", 0, -(i - 1) * 25)
		row.slotKey = s.key
		row.sel = row:CreateTexture(nil, "BORDER")
		row.sel:SetAllPoints()
		row.sel:SetColorTexture(0.95, 0.72, 0.25, 0.16)
		row.sel:Hide()
		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.85, 0.45, 0.10)
		row.slotTxt = U.Label(row, 10, U.DIM)
		row.slotTxt:SetPoint("LEFT", 4, 0)
		row.slotTxt:SetWidth(64)
		row.slotTxt:SetJustifyH("LEFT")
		row.slotTxt:SetText(s.label)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(18, 18)
		row.icon:SetPoint("LEFT", 70, 0)
		row.name = U.Label(row, 10, U.WHITE)
		row.name:SetPoint("LEFT", 92, 0)
		row.name:SetPoint("RIGHT", -76, 0)
		row.name:SetJustifyH("LEFT")
		if row.name.SetWordWrap then row.name:SetWordWrap(false) end
		row.tag = U.Label(row, 9, U.DIM)
		row.tag:SetPoint("RIGHT", -24, 0)
		row.tag:SetWidth(48)
		row.tag:SetJustifyH("CENTER")
		row.favBtn = CreateFrame("Button", nil, row)
		row.favBtn:SetSize(20, 20)
		row.favBtn:SetPoint("RIGHT", -2, 0)
		row.favTxt = U.Label(row.favBtn, 12, U.GOLD)
		row.favTxt:SetPoint("CENTER")
		row:SetScript("OnClick", function()
			pane.selectedSlot = s.key
			pane.selectedCandidateID = nil
			pane:Refresh()
		end)
		pane.contentRows[i] = row
	end
	cChild:SetHeight(#trackedSlots * 25 + 8)

	-- Right side of body: Stat Change vs Equipped (top) + Add Item to [Slot] (bottom)
	local rCol = CreateFrame("Frame", nil, body)
	rCol:SetPoint("TOPRIGHT", 0, 0)
	rCol:SetPoint("BOTTOMRIGHT", 0, 0)
	pane.rCol = rCol

	local statCard = CreateFrame("Frame", nil, rCol, "BackdropTemplate")
	statCard:SetPoint("TOPLEFT", 0, 0)
	statCard:SetPoint("TOPRIGHT", 0, 0)
	statCard:SetHeight(196)
	U.Skin(statCard, 0.90, U.BRONZE, true)
	pane.statCard = statCard

	local stHdr = U.Label(statCard, 12, U.GOLD, true)
	stHdr:SetPoint("TOPLEFT", 14, -12)
	stHdr:SetText(L["Stat Change vs Equipped"])

	local stNote = U.Label(statCard, 9, U.DIM)
	stNote:SetPoint("BOTTOMLEFT", 14, 10)
	stNote:SetPoint("BOTTOMRIGHT", -14, 10)
	stNote:SetJustifyH("LEFT")
	stNote:SetText(L["Raw item stats only (GetItemStats)."])
	pane.statNote = stNote

	pane.statRows = {}
	for i = 1, 7 do
		local r = CreateFrame("Frame", nil, statCard)
		r:SetHeight(18)
		r:SetPoint("TOPLEFT", 14, -34 - (i - 1) * 19)
		r:SetPoint("TOPRIGHT", -14, -34 - (i - 1) * 19)
		r.lbl = U.Label(r, 10, U.WHITE) r.lbl:SetPoint("LEFT", 0, 0) r.lbl:SetWidth(98) r.lbl:SetJustifyH("LEFT")
		r.eq  = U.Label(r, 10, U.DIM)   r.eq:SetPoint("RIGHT", -96, 0) r.eq:SetWidth(38) r.eq:SetJustifyH("RIGHT")
		r.mk  = U.Label(r, 10, U.WHITE) r.mk:SetPoint("RIGHT", -52, 0) r.mk:SetWidth(38) r.mk:SetJustifyH("RIGHT")
		r.chg = U.Label(r, 10, U.GREEN) r.chg:SetPoint("RIGHT", 0, 0)   r.chg:SetWidth(46) r.chg:SetJustifyH("RIGHT")
		r:Hide()
		pane.statRows[i] = r
	end

	-- Add Item to [Slot] card
	local addCard = CreateFrame("Frame", nil, rCol, "BackdropTemplate")
	addCard:SetPoint("TOPLEFT", statCard, "BOTTOMLEFT", 0, -10)
	addCard:SetPoint("BOTTOMRIGHT", 0, 0)
	U.Skin(addCard, 0.90, U.BRONZE, true)
	pane.addCard = addCard

	pane.addHdr = U.Label(addCard, 12, U.GOLD, true)
	pane.addHdr:SetPoint("TOPLEFT", 14, -12)

	local search = CreateFrame("EditBox", nil, addCard, "BackdropTemplate")
	search:SetHeight(22)
	search:SetPoint("TOPLEFT", 14, -34)
	search:SetPoint("TOPRIGHT", -14, -34)
	search:SetAutoFocus(false)
	search:SetFontObject("GameFontHighlight")
	if ns.Style and ns.Style.Input then ns.Style.Input(search, 200, 22) else U.Skin(search, 0.95, U.BRONZE) end
	if search.SetTextInsets then search:SetTextInsets(6, 6, 0, 0) end
	search:SetScript("OnEscapePressed", function(self) if self.ClearFocus then self:ClearFocus() end end)
	search:SetScript("OnTextChanged", function(self)
		pane.searchQuery = self:GetText() or ""
		pane:RefreshCandidates()
	end)
	pane.searchBox = search

	-- Filter pills
	local pillDefs = {
		{ key = "bis",       label = L["BiS"] },
		{ key = "alt",       label = L["Alts"] },
		{ key = "favorites", label = L["Favs"] },
		{ key = "owned",     label = L["Owned"] },
	}
	pane.filterBtns = {}
	for i, pd in ipairs(pillDefs) do
		local pb = U.MakeButton(addCard, pd.label, 52, 20, function()
			pane.filterMode = pd.key
			pane:RefreshCandidates()
		end)
		pb.key = pd.key
		pb:SetPoint("TOPLEFT", 14 + (i - 1) * 56, -62)
		pane.filterBtns[i] = pb
	end

	pane.candRows = {}
	for i = 1, 4 do
		local row = CreateFrame("Button", nil, addCard)
		row:SetHeight(22)
		row:SetPoint("TOPLEFT", 14, -88 - (i - 1) * 23)
		row:SetPoint("TOPRIGHT", -14, -88 - (i - 1) * 23)
		row.sel = row:CreateTexture(nil, "BORDER")
		row.sel:SetAllPoints()
		row.sel:SetColorTexture(0.95, 0.72, 0.25, 0.18)
		row.sel:Hide()
		local hl = row:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 0.85, 0.45, 0.10)
		row.icon = row:CreateTexture(nil, "ARTWORK")
		row.icon:SetSize(18, 18)
		row.icon:SetPoint("LEFT", 2, 0)
		row.name = U.Label(row, 10, U.WHITE)
		row.name:SetPoint("LEFT", 24, 0)
		row.name:SetPoint("RIGHT", -50, 0)
		row.name:SetJustifyH("LEFT")
		if row.name.SetWordWrap then row.name:SetWordWrap(false) end
		row.rank = U.Label(row, 9, U.AMBER)
		row.rank:SetPoint("RIGHT", -2, 0)
		row.rank:SetWidth(46)
		row.rank:SetJustifyH("RIGHT")
		row:Hide()
		pane.candRows[i] = row
	end

	pane.putBtn = U.MakeButton(addCard, L["Put in mockup"], 104, 24, function()
		if not pane.selectedCandidateID then return end
		ns.Gear.SetMockupSlot(pane.selectedSlot, pane.selectedCandidateID)
		pane:Refresh()
	end)
	pane.putBtn:SetPoint("BOTTOMLEFT", 14, 14)

	pane.clearSlotBtn = U.MakeButton(addCard, L["Use equipped"], 96, 24, function()
		ns.Gear.ClearMockupSlot(pane.selectedSlot)
		pane:Refresh()
	end)
	pane.clearSlotBtn:SetPoint("LEFT", pane.putBtn, "RIGHT", 6, 0)

	local function LayoutBody()
		local w = body.GetWidth and body:GetWidth() or 560
		if w <= 0 then w = 560 end
		local rW = math.max(246, math.min(286, math.floor(w * 0.46)))
		local lW = math.max(220, w - rW - 10)
		contCard:SetWidth(lW)
		rCol:SetWidth(rW)
		cChild:SetWidth(math.max(200, lW - 24))
	end
	body:SetScript("OnSizeChanged", LayoutBody)
	LayoutBody()

	function pane:RefreshCandidates()
		local cls, spec, bracket = ns.Gear.GetSelection()
		local favs = ns.Gear.GetFavorites()
		local eqMap = D.GetAllEquipped()
		local sinfo = D.SLOT_BY_KEY[pane.selectedSlot] or D.SLOTS[1]
		pane.addHdr:SetText(string.format(L["Add Item to %s"], sinfo.label))

		for _, pb in ipairs(pane.filterBtns) do
			local on = pb.key == pane.filterMode
			if ns.Style and ns.Style.Select and pb.vh then ns.Style.Select(pb, on) end
			pb.text:SetTextColor(on and U.GOLD[1] or U.DIM[1], on and U.GOLD[2] or U.DIM[2], on and U.GOLD[3] or U.DIM[3])
		end

		local cands = D.SearchSlotItems(cls, spec, bracket, sinfo.key, pane.filterMode, pane.searchQuery, favs, eqMap)
		if not pane.selectedCandidateID and cands[1] then
			pane.selectedCandidateID = cands[1].id
		end
		for i = 1, #pane.candRows do
			local row = pane.candRows[i]
			local c = cands[i]
			if c then
				local qc = D.QualityColor(c.meta.quality)
				row.icon:SetTexture(c.meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				row.name:SetText(c.meta.name)
				row.name:SetTextColor(qc[1], qc[2], qc[3])
				V.ListBadge(row, row.icon, row.name, 18, c.id, c.meta.ilvl, c.meta.quality, 24 - 2 - 18)
				row.rank:SetText(c.r or "")
				if pane.selectedCandidateID == c.id then row.sel:Show() else row.sel:Hide() end
				row:SetScript("OnClick", function()
					-- (1.2.129) Shift-click links the item in chat instead of selecting it
					if D.HandleItemModifiedClick(c.id) then return end
					pane.selectedCandidateID = c.id
					pane:RefreshCandidates()
				end)
				row:SetScript("OnEnter", function(self)
					if not GameTooltip then return end
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					if GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(c.id)) end
					GameTooltip:Show()
				end)
				row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
				row:Show()
			else
				row:Hide()
			end
		end
	end

	function pane:Refresh()
		local cls, spec, bracket = ns.Gear.GetSelection()
		local mkSlots = ns.Gear.GetMockupSlots()
		local eqMap = D.GetAllEquipped()
		local favs = ns.Gear.GetFavorites()

		-- Header
		local activeId = ns.Gear.GetActiveLoadoutID()
		local activeName
		for _, r in ipairs(ns.Gear.GetLoadouts()) do
			if r.id == activeId then activeName = r.name break end
		end
		local specLabel = (ns.GearBiS and ns.GearBiS.SPECS and ns.GearBiS.SPECS[cls] and ns.GearBiS.SPECS[cls][spec] and ns.GearBiS.SPECS[cls][spec].label) or tostring(spec)
		pane.header:SetText(L["Mockup"] .. ": " .. (activeName or specLabel))

		-- 3D preview: reset to player, then TryOn each mockup item safely
		if model then
			if model.SetUnit then pcall(model.SetUnit, model, "player") end
			if model.Dress then pcall(model.Dress, model) end
			if model.TryOn then
				for _, s in ipairs(D.SLOTS) do
					local mkID = mkSlots[s.key]
					if mkID then pcall(model.TryOn, model, "item:" .. tostring(mkID)) end
				end
			end
		end

		-- 19 gear slot buttons
		for _, s in ipairs(D.SLOTS) do
			local sb = pane.slotButtons[s.key]
			local mkID = mkSlots[s.key]
			local eq = eqMap[s.key]
			if mkID then
				local meta = D.GetItemMeta(mkID)
				sb.icon:SetTexture(meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				if sb.SetBackdropBorderColor then sb:SetBackdropBorderColor(U.BLUE[1], U.BLUE[2], U.BLUE[3], 1) end
				sb.mkTag:Show()
			elseif eq and eq.id then
				local qc = D.QualityColor(eq.quality)
				sb.icon:SetTexture(eq.icon or eq.emptyTex or "Interface\\Icons\\INV_Misc_QuestionMark")
				if sb.SetBackdropBorderColor then sb:SetBackdropBorderColor(qc[1], qc[2], qc[3], 1) end
				sb.mkTag:Hide()
			else
				sb.icon:SetTexture((eq and eq.emptyTex) or "Interface\\Buttons\\UI-Quickslot2")
				if sb.SetBackdropBorderColor then sb:SetBackdropBorderColor(0.35, 0.28, 0.18, 0.9) end
				sb.mkTag:Hide()
			end
			if pane.selectedSlot == s.key then sb.selGlow:Show() else sb.selGlow:Hide() end
		end

		-- (1.2.144) item level badges beside the slots: the mockup item, else the equipped one
		do
			local IL = V.IL()
			if IL then
				for _, s in ipairs(D.SLOTS) do
					local sb = pane.slotButtons[s.key]
					local mkID = mkSlots[s.key]
					local eq = eqMap[s.key]
					local side = s.col == "L" and "left" or (s.col == "R" and "right" or "bottom")
					local lvl, q
					if mkID then
						local meta = D.GetItemMeta(mkID)
						lvl, q = IL.GearItemLevel(mkID, nil, meta.ilvl, meta.quality)
					elseif eq and eq.id then
						lvl, q = IL.GearItemLevel(eq.id, eq.link, eq.ilvl, eq.quality)
					end
					IL.GearSlot(sb, side, lvl, q, SLOT_SZ, s.key == "shirt" or s.key == "tabard")
				end
			end
		end

		-- Saved loadouts list
		local loadouts = ns.Gear.GetLoadouts()
		if #loadouts == 0 then pane.noLoadoutsTxt:Show() else pane.noLoadoutsTxt:Hide() end
		for i = 1, #pane.loadoutRows do
			local row = pane.loadoutRows[i]
			local rec = loadouts[i]
			if rec then
				row.name:SetText(rec.name)
				row.name:SetTextColor(rec.id == activeId and U.GOLD[1] or U.WHITE[1], rec.id == activeId and U.GOLD[2] or U.WHITE[2], rec.id == activeId and U.GOLD[3] or U.WHITE[3])
				row.meta:SetText(string.format("%d %s", rec.count or 0, L["slots"]))
				row:SetScript("OnClick", function()
					ns.Gear.LoadLoadout(rec.id)
					pane:Refresh()
				end)
				row:Show()
			else
				row:Hide()
			end
		end

		-- Loadout Contents rows
		for i, row in ipairs(pane.contentRows) do
			local sk = row.slotKey
			local mkID = mkSlots[sk]
			local eq = eqMap[sk]
			local id = mkID or (eq and eq.id)
			if id then
				local meta = D.GetItemMeta(id)
				local qc = D.QualityColor(meta.quality)
				row.icon:SetTexture(meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
				row.name:SetText(meta.name)
				row.name:SetTextColor(qc[1], qc[2], qc[3])
				V.ListBadge(row, row.icon, row.name, 18, id, meta.ilvl, meta.quality, 92 - 70 - 18)
				row.favTxt:SetText(isFav and "*" or "o")
				row.favTxt:SetTextColor(isFav and U.GOLD[1] or U.DIM[1], isFav and U.GOLD[2] or U.DIM[2], isFav and U.GOLD[3] or U.DIM[3])
				row.favBtn:SetScript("OnClick", function()
					ns.Gear.ToggleFavorite(id, sk)
					pane:Refresh()
				end)
				row:SetScript("OnEnter", function(self)
					if not GameTooltip then return end
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					if GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(id)) end
					GameTooltip:Show()
				end)
				row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
			else
				row.icon:SetTexture("Interface\\Buttons\\UI-Quickslot2")
				V.ListBadge(row, row.icon, row.name, 18, nil, nil, nil, 4)
				row.name:SetText(L["Empty slot"])
				row.name:SetTextColor(U.DIM[1], U.DIM[2], U.DIM[3])
				row.favTxt:SetText("")
				row.favBtn:SetScript("OnClick", nil)
				row:SetScript("OnEnter", nil)
			end
			if mkID then
				row.tag:SetText(L["mockup"])
				row.tag:SetTextColor(U.BLUE[1], U.BLUE[2], U.BLUE[3])
			else
				row.tag:SetText(L["equipped"])
				row.tag:SetTextColor(U.DIM[1], U.DIM[2], U.DIM[3])
			end
			if pane.selectedSlot == sk then row.sel:Show() else row.sel:Hide() end
		end

		-- Stat Change vs Equipped
		local diff = D.ComputeStatDiff(mkSlots, eqMap)
		for i = 1, #pane.statRows do
			local r = pane.statRows[i]
			local st = diff.rows[i]
			if st then
				r.lbl:SetText(st.label)
				r.eq:SetText(tostring(st.equipped))
				r.mk:SetText(tostring(st.mockup))
				if st.delta > 0 then
					r.chg:SetText("+" .. tostring(st.delta))
					r.chg:SetTextColor(U.GREEN[1], U.GREEN[2], U.GREEN[3])
				elseif st.delta < 0 then
					r.chg:SetText(tostring(st.delta))
					r.chg:SetTextColor(U.RED[1], U.RED[2], U.RED[3])
				else
					r.chg:SetText("0")
					r.chg:SetTextColor(U.DIM[1], U.DIM[2], U.DIM[3])
				end
				r:Show()
			else
				r:Hide()
			end
		end
		if diff.pendingCount > 0 then
			pane.statNote:SetText(string.format(L["Loading item stats (%d pending)..."], diff.pendingCount))
		elseif #diff.rows == 0 then
			pane.statNote:SetText(L["Select mockup items to compare raw item stats."])
		else
			pane.statNote:SetText(L["Raw item stats only (GetItemStats)."])
		end

		pane:RefreshCandidates()
	end

	return pane
end

--------------------------------------------------------------------------------
-- 2. Where to Farm sub-tab
--------------------------------------------------------------------------------
local FARM_FILTERS = {
	{ key = "both",      label = L["BiS + Favorites"] },
	{ key = "bis",       label = L["BiS only"] },
	{ key = "favorites", label = L["Favorites only"] },
}

function V.BuildFarm(parent, root)
	local U = V.UI
	local pane = CreateFrame("Frame", nil, parent)
	pane:SetAllPoints()
	pane:Hide()

	-- Top filter bar
	local topBar = CreateFrame("Frame", nil, pane)
	topBar:SetPoint("TOPLEFT", 0, 0)
	topBar:SetPoint("TOPRIGHT", 0, 0)
	topBar:SetHeight(30)
	U.Elevate(topBar, pane, 8)

	local showLbl = U.Label(topBar, 10, U.DIM)
	showLbl:SetPoint("LEFT", 0, 0)
	showLbl:SetText(L["SHOW"])

	pane.filterDD = U.MakeDropdown(topBar, 132, 24, function()
		local cur = ns.Gear.GetFarmFilter()
		local out = {}
		for _, f in ipairs(FARM_FILTERS) do
			out[#out + 1] = { key = f.key, label = f.label, selected = f.key == cur }
		end
		return out
	end, function(k)
		ns.Gear.SetFarmFilter(k)
		pane:Refresh()
	end)
	pane.filterDD:SetPoint("LEFT", showLbl, "RIGHT", 8, 0)

	pane.classDD = U.MakeDropdown(topBar, 104, 24, function()
		local curCls = ns.Gear.GetSelection()
		local out = {}
		for _, c in ipairs(D.GetClasses()) do
			out[#out + 1] = { key = c.key, label = c.label, selected = c.key == curCls }
		end
		return out
	end, function(clsKey)
		ns.Gear.SetSelection(clsKey, nil, nil)
		pane:Refresh()
	end)
	pane.classDD:SetPoint("LEFT", pane.filterDD, "RIGHT", 8, 0)

	pane.specDD = U.MakeDropdown(topBar, 132, 24, function()
		local curCls, curSpec = ns.Gear.GetSelection()
		local out = {}
		for _, s in ipairs(D.GetSpecsForClass(curCls)) do
			out[#out + 1] = { key = s.key, label = s.label, selected = s.key == curSpec }
		end
		return out
	end, function(specKey)
		local curCls, _, curBr = ns.Gear.GetSelection()
		ns.Gear.SetSelection(curCls, specKey, curBr)
		pane:Refresh()
	end)
	pane.specDD:SetPoint("LEFT", pane.classDD, "RIGHT", 8, 0)

	pane.bracketDD = U.MakeDropdown(topBar, 176, 24, function()
		local curCls, curSpec, curBr = ns.Gear.GetSelection()
		local out = {}
		for _, b in ipairs(D.GetBracketsForSpec(curCls, curSpec)) do
			out[#out + 1] = { key = b.key, label = b.label, selected = b.key == curBr }
		end
		return out
	end, function(brKey)
		local curCls, curSpec = ns.Gear.GetSelection()
		ns.Gear.SetSelection(curCls, curSpec, brKey)
		pane:Refresh()
	end)
	pane.bracketDD:SetPoint("LEFT", pane.specDD, "RIGHT", 8, 0)

	pane.hideOwnedBtn = U.MakeButton(topBar, L["Hide owned"], 96, 24, function()
		ns.Gear.SetFarmHideOwned(not ns.Gear.GetFarmHideOwned())
		pane:Refresh()
	end)
	pane.hideOwnedBtn:SetPoint("RIGHT", 0, 0)

	-- Summary strip
	local sum = CreateFrame("Frame", nil, pane, "BackdropTemplate")
	sum:SetPoint("TOPLEFT", 0, -36)
	sum:SetPoint("TOPRIGHT", 0, -36)
	sum:SetHeight(44)
	U.Skin(sum, 0.90, U.BRONZE)
	pane.sumCard = sum

	pane.sumTotal = U.Label(sum, 11, U.GOLD)  pane.sumTotal:SetPoint("LEFT", 12, 0)
	pane.sumEq    = U.Label(sum, 11, U.GREEN) pane.sumEq:SetPoint("LEFT", 136, 0)
	pane.sumOwned = U.Label(sum, 11, U.AMBER) pane.sumOwned:SetPoint("LEFT", 232, 0)
	pane.sumMiss  = U.Label(sum, 11, U.RED)   pane.sumMiss:SetPoint("LEFT", 346, 0)

	pane.progBg = CreateFrame("Frame", nil, sum, "BackdropTemplate")
	pane.progBg:SetPoint("LEFT", 446, 0)
	pane.progBg:SetPoint("RIGHT", -14, 0)
	pane.progBg:SetHeight(10)
	U.Skin(pane.progBg, 0.98, U.BRONZE)
	pane.progFill = pane.progBg:CreateTexture(nil, "ARTWORK")
	pane.progFill:SetPoint("TOPLEFT", 1, -1)
	pane.progFill:SetPoint("BOTTOMLEFT", 1, 1)
	pane.progFill:SetWidth(1)
	pane.progFill:SetColorTexture(0.35, 0.85, 0.40, 0.95)

	-- Scrollable grouped checklist body (2 columns: Dungeons & Raids | Vendors, Crafted, Quests & World)
	local body = CreateFrame("Frame", nil, pane)
	body:SetPoint("TOPLEFT", 0, -88)
	body:SetPoint("BOTTOMRIGHT", 0, 0)

	local function MakeScrollCol(parentCol)
		local card = CreateFrame("Frame", nil, parentCol, "BackdropTemplate")
		U.Skin(card, 0.90, U.BRONZE, true)
		local sf = CreateFrame("ScrollFrame", nil, card)
		sf:SetPoint("TOPLEFT", 14, -14)
		sf:SetPoint("BOTTOMRIGHT", -14, 14)
		sf:EnableMouseWheel(true)
		local child = CreateFrame("Frame", nil, sf)
		child:SetSize(360, 400)
		sf:SetScrollChild(child)
		sf:SetScript("OnMouseWheel", function(self, delta)
			local cur = self:GetVerticalScroll() or 0
			local maxS = self.GetVerticalScrollRange and self:GetVerticalScrollRange() or 0
			self:SetVerticalScroll(math.max(0, math.min(maxS, cur - delta * 28)))
		end)
		card.scroll = sf
		card.child = child
		card.lines = {}
		return card
	end

	local leftCol = MakeScrollCol(body)
	leftCol:SetPoint("TOPLEFT", 0, 0)
	leftCol:SetPoint("BOTTOMLEFT", 0, 0)
	pane.leftCol = leftCol

	local rightCol = MakeScrollCol(body)
	rightCol:SetPoint("TOPRIGHT", 0, 0)
	rightCol:SetPoint("BOTTOMRIGHT", 0, 0)
	pane.rightCol = rightCol

	local function LayoutCols()
		local w = body.GetWidth and body:GetWidth() or 860
		if w <= 0 then w = 860 end
		local half = math.max(260, math.floor((w - 12) / 2))
		leftCol:SetWidth(half)
		rightCol:SetWidth(w - half - 12)
		leftCol.child:SetWidth(math.max(220, half - 28))
		rightCol.child:SetWidth(math.max(220, (w - half - 12) - 28))
	end
	body:SetScript("OnSizeChanged", LayoutCols)
	LayoutCols()

	local function AcquireLine(col, idx)
		local row = col.lines[idx]
		if not row then
			row = CreateFrame("Button", nil, col.child)
			row:SetHeight(22)
			local hl = row:CreateTexture(nil, "HIGHLIGHT")
			hl:SetAllPoints()
			hl:SetColorTexture(1, 0.85, 0.45, 0.10)
			row.hdr = U.Label(row, 11, U.GOLD, true)
			row.hdr:SetPoint("LEFT", 2, 0)
			row.hdr:SetPoint("RIGHT", -60, 0)
			row.hdr:SetJustifyH("LEFT")
			row.hdrCnt = U.Label(row, 10, U.DIM)
			row.hdrCnt:SetPoint("RIGHT", -2, 0)
			row.hdrCnt:SetJustifyH("RIGHT")

			row.icon = row:CreateTexture(nil, "ARTWORK")
			row.icon:SetSize(16, 16)
			row.icon:SetPoint("LEFT", 6, 0)
			row.slot = U.Label(row, 9, U.DIM)
			row.slot:SetPoint("LEFT", 26, 0)
			row.slot:SetWidth(54)
			row.slot:SetJustifyH("LEFT")
			row.name = U.Label(row, 10, U.WHITE)
			row.name:SetPoint("LEFT", 82, 0)
			row.name:SetWidth(134)
			row.name:SetJustifyH("LEFT")
			if row.name.SetWordWrap then row.name:SetWordWrap(false) end
			row.src = U.Label(row, 9, U.DIM)
			row.src:SetPoint("LEFT", 220, 0)
			row.src:SetPoint("RIGHT", -58, 0)
			row.src:SetJustifyH("LEFT")
			if row.src.SetWordWrap then row.src:SetWordWrap(false) end
			row.status = U.Label(row, 9, U.RED)
			row.status:SetPoint("RIGHT", -2, 0)
			row.status:SetWidth(52)
			row.status:SetJustifyH("RIGHT")
			col.lines[idx] = row
		end
		return row
	end

	local function RenderSections(col, sections)
		local idx, y = 0, 0
		for _, sec in ipairs(sections) do
			local totalInSec = 0
			for _, g in ipairs(sec.groups) do totalInSec = totalInSec + #g.items end
			idx = idx + 1
			local sh = AcquireLine(col, idx)
			sh:SetPoint("TOPLEFT", 0, -y)
			sh:SetPoint("TOPRIGHT", 0, -y)
			sh.hdr:SetText(sec.title)
			sh.hdr:SetTextColor(U.GOLD[1], U.GOLD[2], U.GOLD[3])
			sh.hdr:Show()
			sh.hdrCnt:SetText(string.format("%d %s", totalInSec, L["items"]))
			sh.hdrCnt:Show()
			sh.icon:Hide() sh.slot:Hide() sh.name:Hide() sh.src:Hide() sh.status:Hide()
			sh:SetScript("OnClick", nil) sh:SetScript("OnEnter", nil) sh:SetScript("OnLeave", nil)
			sh:Show()
			y = y + 24

			if totalInSec == 0 then
				idx = idx + 1
				local emp = AcquireLine(col, idx)
				emp:SetPoint("TOPLEFT", 0, -y)
				emp:SetPoint("TOPRIGHT", 0, -y)
				emp.hdr:SetText("  " .. L["None matching current filter."])
				emp.hdr:SetTextColor(U.DIM[1], U.DIM[2], U.DIM[3])
				emp.hdr:Show()
				emp.hdrCnt:Hide() emp.icon:Hide() emp.slot:Hide() emp.name:Hide() emp.src:Hide() emp.status:Hide()
				emp:SetScript("OnClick", nil) emp:SetScript("OnEnter", nil) emp:SetScript("OnLeave", nil)
				emp:Show()
				y = y + 20
			else
				for _, g in ipairs(sec.groups) do
					idx = idx + 1
					local gh = AcquireLine(col, idx)
					gh:SetPoint("TOPLEFT", 0, -y)
					gh:SetPoint("TOPRIGHT", 0, -y)
					gh.hdr:SetText("  " .. g.name)
					gh.hdr:SetTextColor(U.AMBER[1], U.AMBER[2], U.AMBER[3])
					gh.hdr:Show()
					gh.hdrCnt:SetText(string.format("%d", #g.items))
					gh.hdrCnt:Show()
					gh.icon:Hide() gh.slot:Hide() gh.name:Hide() gh.src:Hide() gh.status:Hide()
					V.ListBadge(gh, gh.icon, gh.name, 16, nil, nil, nil, 4, gh.slot)
					gh:SetScript("OnClick", nil) gh:SetScript("OnEnter", nil) gh:SetScript("OnLeave", nil)
					gh:Show()
					y = y + 20

					for _, it in ipairs(g.items) do
						idx = idx + 1
						local row = AcquireLine(col, idx)
						row:SetPoint("TOPLEFT", 0, -y)
						row:SetPoint("TOPRIGHT", 0, -y)
						row.hdr:Hide() row.hdrCnt:Hide()
						local qc = D.QualityColor(it.meta.quality)
						row.icon:SetTexture(it.meta.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
						row.icon:Show()
						row.slot:SetText(it.slotLabel)
						row.slot:Show()
						row.name:SetText(it.meta.name .. (it.isFavorite and " *" or ""))
						V.ListBadge(row, row.icon, row.name, 16, it.meta.id, it.meta.ilvl, it.meta.quality, 26 - 6 - 16, row.slot)
						row.name:SetTextColor(qc[1], qc[2], qc[3])
						row.name:Show()
						local detail = (it.entry.npc and it.entry.npc ~= "" and it.entry.npc or it.entry.s or "")
						if it.entry.d and it.entry.d ~= "" then
							detail = detail ~= "" and (detail .. " (" .. it.entry.d .. ")") or it.entry.d
						end
						row.src:SetText(detail)
						row.src:Show()
						if it.ownership == "equipped" then
							row.status:SetText(L["Equipped"])
							row.status:SetTextColor(U.GREEN[1], U.GREEN[2], U.GREEN[3])
						elseif it.ownership == "owned" then
							row.status:SetText(L["In bags"])
							row.status:SetTextColor(U.AMBER[1], U.AMBER[2], U.AMBER[3])
						else
							row.status:SetText(L["Missing"])
							row.status:SetTextColor(U.RED[1], U.RED[2], U.RED[3])
						end
						row.status:Show()
						row:SetScript("OnClick", function()
							-- (1.2.129) Shift-click links the item in chat instead of jumping to Character Gear
							if D.HandleItemModifiedClick(it.id) then return end
							if it.slotKey then root.selectedSlot = it.slotKey end
							root.selectedItemID = it.id
							if root.SelectSub then root.SelectSub("gear") end
						end)
						row:SetScript("OnEnter", function(self)
							if not GameTooltip then return end
							GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
							if GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. tostring(it.id)) end
							GameTooltip:Show()
						end)
						row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
						row:Show()
						y = y + 22
					end
				end
			end
			y = y + 8
		end
		for i = idx + 1, #col.lines do col.lines[i]:Hide() end
		col.child:SetHeight(math.max(100, y))
	end

	function pane:Refresh()
		local cls, spec, bracket = ns.Gear.GetSelection()
		local fmode = ns.Gear.GetFarmFilter()
		local hideOwned = ns.Gear.GetFarmHideOwned()
		local favs = ns.Gear.GetFavorites()
		local eqMap = D.GetAllEquipped()

		local flbl = L["BiS + Favorites"]
		for _, f in ipairs(FARM_FILTERS) do if f.key == fmode then flbl = f.label break end end
		pane.filterDD.text:SetText(flbl)
		pane.classDD.text:SetText((ns.GearBiS and ns.GearBiS.CLASS_LABELS and ns.GearBiS.CLASS_LABELS[cls]) or cls)
		pane.specDD.text:SetText((ns.GearBiS and ns.GearBiS.SPECS and ns.GearBiS.SPECS[cls] and ns.GearBiS.SPECS[cls][spec] and ns.GearBiS.SPECS[cls][spec].label) or tostring(spec))
		pane.bracketDD.text:SetText((ns.GearBiS and ns.GearBiS.BRACKET_LABELS and ns.GearBiS.BRACKET_LABELS[bracket]) or tostring(bracket))

		if ns.Style and ns.Style.Select and pane.hideOwnedBtn.vh then
			ns.Style.Select(pane.hideOwnedBtn, hideOwned)
		end
		pane.hideOwnedBtn.text:SetText(hideOwned and L["Showing missing"] or L["Hide owned"])

		local data = D.BuildFarmChecklist(cls, spec, bracket, fmode, hideOwned, favs, eqMap)
		local sm = data.summary
		pane.sumTotal:SetText(string.format(L["Tracked: %d"], sm.total))
		pane.sumEq:SetText(string.format(L["Equipped: %d"], sm.equipped))
		pane.sumOwned:SetText(string.format(L["In bags: %d"], sm.owned))
		pane.sumMiss:SetText(string.format(L["Missing: %d"], sm.missing))

		local barW = (pane.progBg.GetWidth and pane.progBg:GetWidth()) or 160
		local pct = sm.total > 0 and ((sm.equipped + sm.owned) / sm.total) or 0
		pane.progFill:SetWidth(math.max(1, math.floor((barW - 2) * pct)))

		RenderSections(leftCol, {
			{ title = L["Dungeon & Raid Runs"], groups = data.buckets.instances },
		})
		RenderSections(rightCol, {
			{ title = L["Vendors, Currency & Reputation"], groups = data.buckets.vendors },
			{ title = L["Crafted"], groups = data.buckets.crafted },
			{ title = L["Quests & World Drop / Rare"], groups = data.buckets.other },
		})
	end

	return pane
end
