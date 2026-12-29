--------------------------------------------------------------------------------
-- Investments > AH Market (v0.4.0): what your scans at the Auction House saw (Scan.lua), as four views:
-- Top 10 (rising and falling over 7 days), My items (bags and bank: vendor or AH), History (one item's
-- lowest price over a day or a week), Scan results (every item of the last full scan), Craft (v0.4.1: crafts per
-- profession by profit, Craft.lua; v0.4.1.1: all the priced ones, paged, a profession dropdown, Harvest, Total).
-- v0.4.1.1: Top 10 counts the hours with a full scan (history keeps one point an hour), says when the next counts.
-- Every item is an item cell (Views.lua): its icon, name and the game's tooltip, with AH lines under it.
-- My items and Scan results page (v0.4.0.1): as many rows as the window fits (6-20), page buttons under them.
-- Each view is built once and listed before it's built; a resize lays out only its own rows (v0.4.0.2).
-- Prices are the raw lowest buyout per unit (the 1c-dump filter is a setting, off). The AH can't be open
-- while this window is: scanning is on Valhalla's list beside the Auction House.
--------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local mod = ns:GetModule("invest")
local I = mod.I
local V, T = I.Views, I.Tabs
local M = {}
I.Market = M

-- (1.2.6) tip: what the tab shows, on its button's hover
M.SUBS = {
	{ key = "top", label = L["Top 10"], tip = "The ten items moving most at this Auction House over 7 days of your full scans. Price movers: lowest price rising and falling. Trending: most units and most gold sold per day (estimated from listings leaving the AH). Filter by Crafted or Harvested, profession and skill level. Click an item for its history." },
	{ key = "mine", label = L["My items"], tip = "What you have in your bags (and bank, as last seen): each item's vendor price, its AH price after the cut, which is better, and what they're all worth. Click a row for its history." },
	{ key = "history", label = L["History"], tip = "One item's lowest AH price at each of your scans (one point an hour at most), over a Day or a Week, as lines or bars. Hover a point for its price, time, units listed and scan type. Click an item on any other tab to show it here." },
	{ key = "results", label = L["Scan results"], tip = "Every item in your last full scan of this Auction House: lowest price, quantity, auctions and 7-day change. Click a column to sort, search by name, click a row for its history." },
	{ key = "craft", label = L["Craft"], tip = "What a profession makes (or gathers, with Harvest), priced from your last full scan: cost per item, sell price, profit per item, margin, units listed, and how many you can make with the total profit. Hover a row for its reagents." },
	-- (1.2.14) Watch.lua builds it: your own buy and sell targets, like limit orders, checked after every scan
	{ key = "watch", label = L["Watchlist"], tip = "Items you watch, each with a buy target (BUY when the AH's lowest is at or below it) and a sell target (SELL when the lowest is at or above it). Checked after every scan at the Auction House; a popup lists what's met. Add an item by name here, alt-click any item, or right-click one > Set target..." },
}
M.TOP = 10
M.ROWS = 12   -- (Top 10's columns; My items and Scan results fit their rows to the window: M.FitRows)
M.ROW_H, M.MIN_ROWS, M.MAX_ROWS = 25, 6, 20
M.BELOW = 52  -- (under the rows: the page buttons, then the totals or the count line)
M.SPARK, M.SPARK_STEP = 8, 4   -- (v0.4.2.6: bars 3 px on a 4 px step, 32 px: room for the numbers)
M.RANGES = { { "day", L["1 day"] }, { "week", L["7 days"] } }

local GOLD, GREY = T.GOLD, { 0.6, 0.6, 0.6 }
local GREEN, RED = { 0.3, 0.9, 0.3 }, { 1, 0.45, 0.3 }
local function S() return I.Scan end
local Now = ns.Util.Time
local Text = function(...) return V.Text(...) end

-- the house shown: the one chosen, else the last one visited, else any with data
function M.House()
	local houses = S().HouseNames()
	-- (v0.4.2.7) the house picked with the buttons, kept in the settings; Alliance until one is picked
	-- (M.house: one set for a moment by code, never saved)
	return M.house or I.S.marketHouse or "Alliance", houses
end

-- under every item's tooltip: what the AH said
function M.Lines(id)
	local house = M.House()
	local low, c, dumped = S().Lowest(house, id)
	local out = {}
	if not c then
		out[1] = L["Valhalla AH (%s): not seen in your scans."]:format(house)
	elseif not low then
		out[1] = L["Valhalla AH (%s): none listed (%s)."]:format(house, S().Age(c.t))
	else
		out[1] = L["Valhalla AH (%s): lowest %s each"]:format(house, S().Money(low)) .. (dumped and L[" (a dump ignored)"] or "")
		out[2] = c.quick and L["%d units listed, quick scan %s"]:format(c.units, S().Age(c.t))
			or L["%d units in %d auctions, full scan %s"]:format(c.units, c.auctions or 0, S().Age(c.t))
	end
	return out
end

-- one item's change over 7 days (the two halves of the window from its first point)
-- a search box's shift-click (v0.4.2.1, as the game's own search boxes): the item's name, in place of what was typed
function M.TakeName(box, link)
	local name = type(link) == "string" and link:match("|h%[(.-)%]|h")
	if not name or name == "" then return false end
	box:SetText(name)
	if box.SetCursorPosition then box:SetCursorPosition(#name) end
	return true
end

function M.Change(house, id)
	local pts = {}
	local from = Now() - 7 * 86400
	for _, p in ipairs(S().Points(house, id)) do if not p.quick and p.t >= from and p.min > 0 then pts[#pts + 1] = p end end
	if #pts < 3 then return nil end
	local mid = (pts[1].t + Now()) / 2
	local a, b = {}, {}
	for _, p in ipairs(pts) do if p.t < mid then a[#a + 1] = p.min else b[#b + 1] = p.min end end
	if #a == 0 or #b == 0 then return nil end
	local ma, mb = S().Median(a), S().Median(b)
	return (mb - ma) / ma
end

local function Pct(x)
	if not x then return "-" end
	return ("%s%d%%"):format(x > 0 and "+" or "", math.floor(x * 100 + (x > 0 and 0.5 or -0.5)))
end

-- a sparkline: the item's last points (lowest price), as small bars
local function Spark(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(M.SPARK * M.SPARK_STEP, 16)
	f.bars = {}
	for i = 1, M.SPARK do
		local b = f:CreateTexture(nil, "ARTWORK")
		b:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
		b:SetWidth(M.SPARK_STEP - 1)
		b:SetPoint("BOTTOMLEFT", (i - 1) * M.SPARK_STEP, 0)
		f.bars[i] = b
	end
	-- (1.2.0) the last SPARK values, scaled to the highest of those shown (not of every point kept)
	function f.Set(values)
		local max = 0
		local first = #values - M.SPARK
		for i = math.max(1, first + 1), #values do if values[i] > max then max = values[i] end end
		f.max = max
		for i, b in ipairs(f.bars) do
			local v = values[first + i]
			if v and max > 0 then b:SetHeight(math.max(1, 16 * v / max)) b:Show() else b:Hide() end
		end
	end
	return f
end

local function Column(parent, text, x, w, justify)
	local fs = Text(parent, 11)
	fs:SetPoint("LEFT", x, 0)
	fs:SetWidth(w)
	fs:SetJustifyH(justify or "RIGHT")
	fs:SetText(text or "")
	return fs
end

--------------------------------------------------------------------------------
-- Columns and sorting (v0.4.2.6): one spec per list for its headers and its rows (the two can't drift apart);
-- every header a button that sorts by its column (again: the other way), the chosen one gold with an arrow;
-- empty values last either way, ties by the list's default column then by id; kept per list in the settings
--------------------------------------------------------------------------------

M.LIST_X, M.HEAD_H, M.HEAD_H2, M.HEAD_FONT = 4, 20, 30, 10   -- (rows and header strips start LIST_X into their view)
local function NameOf(id) local n = id and V.ItemData(id) return n and n:lower() or nil end
local function Pos(v) return v and v > 0 and v or nil end
-- { key, label, x, w, justify (RIGHT), item (the row's item cell), first (a first click's direction: desc), value(e) }
M.COLS = {
	results = {
		{ key = "name", label = L["Name"], x = 2, w = 220, justify = "LEFT", item = true, first = "asc", value = function(e) return e.name and e.name:lower() end },
		{ key = "min", label = L["Lowest"], x = 226, w = 96, first = "asc", value = function(e) return Pos(e.min) end },
		{ key = "units", label = L["Quantity"], x = 326, w = 70, value = function(e) return e.units end },
		{ key = "auctions", label = L["Auctions"], x = 400, w = 70, value = function(e) return e.auctions end },
		{ key = "change", label = L["7-day change"], x = 474, w = 90, value = function(e) return e.change end },
	},
	mine = {
		{ key = "name", label = L["Item"], x = 2, w = 184, justify = "LEFT", item = true, first = "asc", value = function(e) return NameOf(e.id) end },
		{ key = "n", label = L["Have"], x = 190, w = 44, value = function(e) return e.n end },
		{ key = "vendor", label = L["Vendor"], x = 238, w = 80, value = function(e) return Pos(e.vendor) end },
		{ key = "ah", label = L["AH (after cut)"], x = 322, w = 96, value = function(e) return e.ah end },
		{ key = "best", label = L["Best"], x = 422, w = 60, value = function(e) return e.best == "ah" and 2 or e.best == "vendor" and 1 or nil end },
		{ key = "total", label = L["Total"], x = 486, w = 100, value = function(e) return Pos(e.total) end },
	},
	craft = {
		{ key = "name", label = L["Craft (makes)"], x = 2, w = 176, justify = "LEFT", item = true, first = "asc", value = function(e) return NameOf(e.out) end },
		{ key = "cost", label = L["Cost/item"], x = 182, w = 72, value = function(e) return e.costEach end },   -- (1.2.32: per item, was per craft)
		{ key = "sell", label = L["Sell at"], x = 258, w = 72, value = function(e) return e.sell end },
		{ key = "each", label = L["Profit/item"], x = 334, w = 80, value = function(e) return e.each end },
		{ key = "margin", label = L["Margin"], x = 418, w = 46, value = function(e) return e.margin end },
		{ key = "listed", label = L["Listed"], x = 468, w = 42, value = function(e) return e.listed end },
		{ key = "can", label = L["Can Make"], alt = L["Can Make/Own"], x = 554, w = 56, value = function(e) return M.CanOwn(e) end },   -- (1.2.76: Can make only; Incl. owned: Own + Can make)
		{ key = "total", label = L["Total"], alt = L["Total (stack)"], x = 614, w = 90, value = function(e) if M.PerStack() then return M.CraftStackTotal(e) end return M.CraftCountTotal(e) end },   -- (1.2.72 / 1.2.76: off = the Can Make column's count; on = 20 items)
		{ key = "best", label = L["Best"], x = 708, w = 120, first = "desc", value = function(e) return M.CraftBestGap(e) end },   -- (1.2.73: craft net vs mats net, same quantity as Total)
		{ key = "addsl", label = L["Add SL"], x = 832, w = 34, button = true },   -- (1.2.7: a + per row, no sort)
	},
	-- (Crafts' columns for a gathered item, no Cost: Sell at the AH's lowest, Profit/item after the cut, Have, Total)
	harvest = {
		{ key = "name", label = L["Item"], x = 2, w = 252, justify = "LEFT", item = true, first = "asc", value = function(e) return NameOf(e.id) end },
		{ key = "sell", label = L["Sell at"], x = 258, w = 72, value = function(e) return e.low end },
		{ key = "each", label = L["Profit/item"], x = 334, w = 80, value = function(e) return e.each end },
		{ key = "listed", label = L["Listed"], x = 468, w = 42, value = function(e) return e.low and e.units or nil end },
		{ key = "have", label = L["Have"], x = 554, w = 56, value = function(e) return e.have end },
		{ key = "total", label = L["Total"], alt = L["Total (stack)"], x = 614, w = 90, value = function(e) if M.PerStack() then return M.StackTotal(e.each, e.id) end return e.total end },
		{ key = "addsl", label = L["Add SL"], x = 708, w = 34, button = true },   -- (1.2.7)
	},
}
M.SORT_DEFAULT = { results = "name:asc", mine = "total:desc", craft = "each:desc", harvest = "sell:desc" }
M.SORT_SETTING = { results = "sortResults", mine = "sortMine", craft = "sortCraft", harvest = "sortHarvest" }
local function ColOf(cols, key) for _, c in ipairs(cols) do if c.key == key then return c end end end
M.ColOf = ColOf
local function ParseSort(v)
	local k, d = tostring(v or ""):match("^([%w_]+):(%a+)$")
	if d == "asc" or d == "desc" then return k, d == "desc" end
end
-- list's column and direction (desc: true); a saved column the list no longer has: its default
function M.GetSort(list)
	local key, desc = ParseSort(I.S and I.S[M.SORT_SETTING[list]])
	if not (key and ColOf(M.COLS[list], key)) then key, desc = ParseSort(M.SORT_DEFAULT[list]) end
	return key, desc
end
-- a header clicked: its column (the column's own first direction), or the other way when it's the one sorted
function M.SetSort(list, key)
	local c = ColOf(M.COLS[list], key)
	if not c then return end
	local cur, desc = M.GetSort(list)
	if cur == key then desc = not desc else desc = (c.first or "desc") == "desc" end
	I.S[M.SORT_SETTING[list]] = key .. ":" .. (desc and "desc" or "asc")
end
function M.SortTag(list) local k, d = M.GetSort(list) return k .. ":" .. (d and "desc" or "asc") end
-- rows sorted in place by list's column: empty values (nil) last either way; ties by the default column, then id
function M.SortList(rows, list)
	local key, desc = M.GetSort(list)
	return M.SortBy(rows, list, key, desc)
end
-- (1.2.0) the order for the other direction from a sorted one, without sorting again: the groups of equal values
-- in reverse, each group's own order (by id) kept; empty values last either way. The same as M.SortBy's.
function M.Flip(sorted, list, key)
	local c = ColOf(M.COLS[list], key)
	local out, vals = {}, {}
	local last = 0
	for i, e in ipairs(sorted) do vals[i] = c.value(e) if vals[i] ~= nil then last = i end end
	local i = last
	while i >= 1 do
		local j = i
		while j > 1 and vals[j - 1] == vals[i] do j = j - 1 end
		for k = j, i do out[#out + 1] = sorted[k] end
		i = j - 1
	end
	for k = last + 1, #sorted do out[#out + 1] = sorted[k] end
	return out
end
-- (1.2.82) the comparator of M.SortBy, over the values v[row] (empty values last either way; ties by id): one
-- order for the full sort and for Scan results' sliced sort, so both give the same list
function M.SortLess(v, desc)
	local function Cmp(x, y, down)
		if x == y then return nil end
		if x == nil then return false end
		if y == nil then return true end
		if down then return x > y end
		return x < y
	end
	return function(a, b)
		local r = Cmp(v[a], v[b], desc)
		if r ~= nil then return r end
		-- (v0.4.2.7) equal values: no other column decides; a fixed hidden order, the item's ID number (then the recipe's)
		local ia, ib = a.out or a.id or 0, b.out or b.id or 0
		if ia ~= ib then return ia < ib end
		return (a.id or 0) < (b.id or 0)
	end
end
function M.SortBy(rows, list, key, desc)
	local cols = M.COLS[list]
	local c = ColOf(cols, key)
	local v = {}
	for _, e in ipairs(rows) do v[e] = c.value(e) end
	table.sort(rows, M.SortLess(v, desc))
	return rows
end

-- the sort arrow: the look's small scroll arrows (Profession's art), else the game's plain ones
local ARROWS = { up = { "minimal-scrollbar-small-arrow-top-c60", "Interface\\Buttons\\Arrow-Up-Up" },
	down = { "minimal-scrollbar-small-arrow-bottom-c60", "Interface\\Buttons\\Arrow-Down-Up" } }
local function Arrow(tex, dir)
	local a = ARROWS[dir]
	local atlas = ns.Style and ns.Style.Atlas and ns.Style.Atlas(a[1])
	if atlas and tex.SetAtlas then tex:SetAtlas(atlas) else tex:SetTexture(a[2]) end
	tex.dir = dir
end
-- (v0.4.2.7) the widths measured with the game's own font: a column as wide as the wider of its title (one line, or two
-- when the row's too narrow for all on one) plus the arrow, and its widest value; the name column takes what's left
M.ROW_W = { results = 700, mine = 700, craft = 920, harvest = 800 }   -- (1.2.73: craft +120 for Best)
M.NAME_MIN = 190
M.ARROW_W, M.HEAD_PAD, M.CELL_PAD, M.COL_GAP = 12, 9, 8, 4
M.ADD_W = 20   -- (1.2.7: Add SL's + button)
local MONEY, SMONEY, BIG = "99g 99s 99c", "-99g 99s 99c", "999g 99s 99c"
M.SAMPLE = { cost = MONEY, sell = MONEY, each = SMONEY, total = SMONEY, min = BIG, vendor = MONEY, ah = MONEY, margin = "9999%",
	listed = "9999", units = "99999", auctions = "9999", can = "9999", have = "9999", n = "9999", known = "*", best = "Vendor", change = "+1234%" }
M.SAMPLE_LIST = { mine = { total = BIG } }
local function Halves(label)
	local best
	for i in label:gmatch("() ") do
		local a, b = label:sub(1, i - 1), label:sub(i + 1)
		if not best or math.max(#a, #b) < math.max(#best[1], #best[2]) then best = { a, b } end
	end
	return best
end
function M.FitCols(list, parent, samples, oneLine)
	local cols = M.COLS[list]
	parent._fitfs = parent._fitfs or parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	local fs = parent._fitfs
	local function W(t, size) T.Font(fs, size) fs:SetText(t) return V.TextWidth(fs, t) end
	local need, two = {}, {}
	for i, c in ipairs(cols) do
		if c.button then
			-- (1.2.7) a button column (Add SL): the button's width, its title without a sort arrow
			local v = (c.bw or M.ADD_W) + M.CELL_PAD   -- (1.2.14: c.bw, a wider button: Watchlist's Edit)
			local one = W(c.label, M.HEAD_FONT) + M.HEAD_PAD
			local h = Halves(c.label)
			local t = h and math.max(W(h[1], M.HEAD_FONT), W(h[2], M.HEAD_FONT)) + M.HEAD_PAD
			need[i] = { one = math.ceil(math.max(v, one)), two = t and math.ceil(math.max(v, t)) }
		elseif not c.item then
			local sample = (samples and samples[c.key]) or (M.SAMPLE_LIST[list] or {})[c.key] or M.SAMPLE[c.key] or "9999"
			local v = W(sample, 11) + M.CELL_PAD
			-- (1.2.6) a title that changes (alt: Total (stack)): room for the longer one
			local one, t = 0, nil
			for _, lab in ipairs({ c.label, c.alt }) do
				one = math.max(one, W(lab, M.HEAD_FONT) + M.ARROW_W + M.HEAD_PAD)
				local h = Halves(lab)
				local th = h and math.max(W(h[1], M.HEAD_FONT), W(h[2], M.HEAD_FONT)) + M.ARROW_W + M.HEAD_PAD
				if th then t = math.max(t or 0, th) end
			end
			need[i] = { one = math.ceil(math.max(v, one)), two = t and math.ceil(math.max(v, t)) }
		end
	end
	local function Sum()
		local n = 0
		for i, c in ipairs(cols) do if need[i] then n = n + (two[i] and need[i].two or need[i].one) + M.COL_GAP end end
		return n
	end
	local rowW = M.ROW_W[list]
	-- (too wide on one line: the titles with the most to gain go to two lines, one at a time)
	-- (1.0.1: a strip built one line high stays one line: its titles never go to two lines it can't show; the name gives way)
	while not oneLine and rowW - 2 - Sum() < M.NAME_MIN do
		local gain, at = 0, nil
		for i in pairs(need) do
			local g = (not two[i] and need[i].two) and (need[i].one - need[i].two) or 0
			if g > gain then gain, at = g, i end
		end
		if not at then break end
		two[at] = true
	end
	local x = 2
	local anyTwo = false
	for i, c in ipairs(cols) do
		if c.item then c.x, c.w = x, rowW - 2 - Sum() - 2 x = x + c.w + 2
		else
			c.two = two[i] or nil
			if c.two then anyTwo = true end
			c.x, c.w = x, two[i] and need[i].two or need[i].one
			x = x + c.w + M.COL_GAP
		end
	end
	fs:Hide()
	if samples then return end   -- (a relayout: the strip keeps the height it was built with)
	M.HEAD_OF = M.HEAD_OF or {}
	M.HEAD_OF[list] = anyTwo and M.HEAD_H2 or M.HEAD_H
	return M.HEAD_OF[list]
end
local DIM = { 0.72, 0.63, 0.45 }
-- list's header strip, y down in f: a button per column at the column's own x and width (the rows': LIST_X in),
-- its label aligned as the column's values are; onSort(key) after a click has set the sort
function M.Headers(f, y, list, onSort)
	local hh = M.FitCols(list, f)
	local cols = M.COLS[list]
	local last = cols[#cols]
	local head = CreateFrame("Frame", nil, f)
	head:SetPoint("TOPLEFT", M.LIST_X, y)
	head:SetSize(last.x + last.w, hh)
	head.list, head.buttons, head.h = list, {}, hh
	for i, c in ipairs(cols) do
		local b = V.Button(head, c.label, c.w, hh, function() if c.button then return end M.SetSort(list, c.key) if onSort then onSort(c.key) end end)
		b:SetPoint("TOPLEFT", c.x, 0)
		b.key, b.col = c.key, c
		T.Font(b.text, M.HEAD_FONT)
		b.text:ClearAllPoints()
		b.text:SetWidth(c.w - (c.button and 0 or M.ARROW_W) - M.HEAD_PAD + 2)
		if b.text.SetWordWrap then b.text:SetWordWrap(c.two and true or false) end
		if b.text.SetMaxLines then b.text:SetMaxLines(c.two and 2 or 1) end
		b.arrow = b:CreateTexture(nil, "OVERLAY")
		b.arrow:SetSize(9, 9)
		-- (the arrow in its own place, never over the title: the far side from the title's)
		local j = c.justify or "RIGHT"
		if j == "LEFT" then b.text:SetPoint("LEFT", 6, 0) b.arrow:SetPoint("RIGHT", -5, 0)
		else b.text:SetPoint("RIGHT", -5, 0) b.arrow:SetPoint("LEFT", 4, 0) end
		b.text:SetJustifyH(j == "CENTER" and "RIGHT" or j)
		if c.button then b.text:ClearAllPoints() b.text:SetPoint("CENTER", 0, 0) b.text:SetJustifyH("CENTER") end
		if b.vh then b.vh.keepText = true end   -- (the title's colour is the sort's alone: hovering doesn't light it)
		V.Tip(b, c.label, function() return M.HeadTip(list, c.key) end)   -- (v0.4.2.8: what the column means)
		b.arrow:Hide()
		head.buttons[i] = b
	end
	-- labels: { [key] = text } for a label that changes (Scan results' Lowest / Highest)
	function head.Update(labels)
		local key, desc = M.GetSort(list)
		for _, b in ipairs(head.buttons) do
			local on = b.key == key
			b.text:SetText(labels and labels[b.key] or b.col.label)
			if b.tip then b.tip.title = labels and labels[b.key] or b.col.label end   -- (1.2.6: Total (stack))
			T.Skin(b, 0.9, on and GOLD or T.BRONZE)
			local c = on and ((ns.Style and ns.Style.WHITE) or { 1, 1, 1 }) or DIM
			b.text:SetTextColor(c[1], c[2], c[3])
			if on then Arrow(b.arrow, desc and "down" or "up") end
			b.arrow:SetShown(on)
		end
	end
	return head
end
-- (v0.4.2.7) the widths again from the widest value in the WHOLE list shown (not one page), so columns
-- are only as wide as this list needs and the name gets the rest; laid out again only when that changes
M.MONEY_KEYS = { cost = true, sell = true, each = true, total = true, min = true, vendor = true, ah = true }
function M.Samples(rows, list)
	local out = {}
	for _, c in ipairs(M.COLS[list]) do
		if not c.item and not c.button then
			local max, neg = nil, false
			for _, e in ipairs(rows) do
				local v = c.value(e)
				if type(v) == "number" then
					if v < 0 then neg = true end
					if not max or math.abs(v) > max then max = math.abs(v) end
				end
			end
			if max then
				if c.key == "best" and list == "craft" then
					out[c.key] = (neg and "Mats +" or "Craft +") .. I.Scan.Money(max)
				elseif M.MONEY_KEYS[c.key] then out[c.key] = (neg and "-" or "") .. I.Scan.Money(max)
				elseif c.key == "margin" then out[c.key] = ("%d%%"):format(math.floor(max * 100 + 0.5))
				elseif c.key == "known" then out[c.key] = "*"
				else out[c.key] = tostring(math.floor(max)) end
			else out[c.key] = "-" end
		end
	end
	return out
end
function M.Relayout(f, head, list, rowsKey, samples)
	local sig = {}
	for _, c in ipairs(M.COLS[list]) do sig[#sig + 1] = samples[c.key] or "" end
	sig = table.concat(sig, "|")
	if head.sig == sig then return false end
	head.sig = sig
	M.FitCols(list, f, samples, head.h < M.HEAD_H2)
	for _, b in ipairs(head.buttons) do
		local c = b.col
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", c.x, 0)
		b:SetSize(c.w, head.h)
		b.text:SetWidth(c.w - (c.button and 0 or M.ARROW_W) - M.HEAD_PAD + 2)
		if b.text.SetWordWrap then b.text:SetWordWrap(c.two and true or false) end
		if b.text.SetMaxLines then b.text:SetMaxLines(c.two and 2 or 1) end
	end
	local item = M.COLS[list][1]
	for _, r in ipairs(f.rows) do
		r.cell:SetWidth(item.w)
		for _, fs in pairs(r[rowsKey]) do
			fs:ClearAllPoints()
			fs:SetPoint("LEFT", fs.col.x, 0)
			fs:SetWidth(fs.col.w)
		end
	end
	return true
end
-- (v0.4.2.7) a sort that needs the game's item data (a name, a vendor price) waits for all of the list's items, not
-- only the page shown: the missing ones asked for (30 at a time, V.LoadItem), then sorted again (again()) once all
-- are in. Until then: a note says how many are still coming; the missing ones sort last (never by a placeholder).
M.NEEDS = { results = { name = true }, mine = { name = true, vendor = true, best = true, total = true }, craft = { name = true }, harvest = { name = true } }
function M.NeedsData(list) return M.NEEDS[list][(M.GetSort(list))] and true or false end
-- (1.2.0) the names a sort or a search needs, asked for (at most V.LOAD_MAX at a time). Each arrival checks only its
-- own item (no pass over the whole list) and asks for the next; the list is redrawn (again) at most once a second
-- while names arrive, and at once when the last is in. onName(id): each arrival, for a cache to take its name.
M.FETCH_EVERY = 1
function M.Fetch(f, ids, again, y, onName)
	f.fetchGen = (f.fetchGen or 0) + 1
	local gen = f.fetchGen
	local want, queue = {}, {}
	for _, id in ipairs(ids) do if not want[id] and not V.ItemData(id) then want[id] = true queue[#queue + 1] = id end end
	f.want, f.wantN = want, #queue
	if not f.loadNote then
		f.loadNote = Text(f, 11, GREY)
		f.loadNote:SetPoint("TOPRIGHT", -8, y or -6)
		f.loadNote:SetJustifyH("RIGHT")
	end
	local function Note()
		if gen ~= f.fetchGen then return end
		local n = f.wantN
		f.loadNote:SetText(n > 0 and L["Sorting: %d items still coming from the game..."]:format(n) or "")
		f.loadNote:SetShown(n > 0)
	end
	local later = false
	local function Fire()
		later = false
		if gen ~= f.fetchGen then return end
		f.againAt = GetTime and GetTime() or 0
		f.redraws = (f.redraws or 0) + 1
		again()
	end
	local function Soon()
		if f.wantN == 0 and not f.inFetch then Fire() return end
		if later or not (C_Timer and C_Timer.After) then return end
		later = true
		C_Timer.After(f.wantN == 0 and 0.01 or M.FETCH_EVERY, function() if later then Fire() end end)
	end
	local function Done(id)
		want[id] = nil
		f.wantN = f.wantN - 1
		if onName then onName(id) end
	end
	local Ask
	local function Got(id)
		if gen ~= f.fetchGen or not want[id] or not V.ItemData(id) then return end
		f.checked = (f.checked or 0) + 1
		Done(id) Note() Ask() Soon()
	end
	local pos, asking, retry = 1, false, false
	Ask = function()
		if asking then return end
		asking = true
		while pos <= #queue do
			local id = queue[pos]
			if not want[id] then pos = pos + 1
			elseif V.LoadItem(id, Got) then pos = pos + 1
			else
				-- (LOAD_MAX already asked for: the rest in a second; any that came meanwhile taken then)
				if not retry and C_Timer and C_Timer.After then
					retry = true
					C_Timer.After(1, function()
						retry = false
						if gen ~= f.fetchGen then return end
						local any = false
						for id2 in pairs(want) do if V.ItemData(id2) then Done(id2) any = true end end
						Note() Ask()
						if any then Soon() end
					end)
				end
				break
			end
		end
		asking = false
	end
	f.inFetch = true
	Ask()
	f.inFetch = nil
	Note()
	return f.wantN
end
-- a row's cells for list's columns (not the item column: the row's item cell): { [key] = font string }
-- (1.2.7) a row's Add SL button, centred in list's Add SL column (wherever the columns were fitted)
function M.PlaceAdd(r, list)
	local c = ColOf(M.COLS[list], "addsl")
	if not (c and r.addsl) then return end
	r.addsl:ClearAllPoints()
	r.addsl:SetPoint("LEFT", r, "LEFT", c.x + math.floor((c.w - M.ADD_W) / 2), 0)
	r.addsl.col = c
end
function M.Cells(r, list)
	local cells = {}
	for _, c in ipairs(M.COLS[list]) do
		if not c.item and not c.button then cells[c.key] = Column(r, "", c.x, c.w, c.justify) cells[c.key].col = c end
	end
	return cells
end

--------------------------------------------------------------------------------
-- Pages (v0.4.0.1): a list view's rows fit its height, and page buttons go through all of it
--------------------------------------------------------------------------------

-- the rows that fit a view h high whose rows start top px down
function M.FitRows(h, top)
	local n = math.floor(((h or 0) - top - M.BELOW) / M.ROW_H)
	return math.max(M.MIN_ROWS, math.min(M.MAX_ROWS, n))
end

-- f.list, f.offset (always a whole page), f.per rows; newRow(i) makes row i when the view first needs it.
-- (v0.4.0.2) No size is asked while the view is built: in the game, asking a new frame its size lays it out
-- there and then and fires OnSizeChanged. And a resize redraws only this view's own list, never the page.
local function Paged(f, page, top, newRow)
	local key = f.view
	f.offset, f.rows, f.per = 0, {}, nil
	-- the rows for a view h high (no h: as it is, 12 at first)
	function f.Fit(h)
		local per = h and M.FitRows(h, top) or f.per or M.ROWS
		for i = #f.rows + 1, per do f.rows[i] = newRow(i) end
		if per == f.per then return false end
		f.per = per
		f.offset = math.floor(f.offset / per) * per   -- (the page with the first item shown on it)
		return true
	end
	function f.Pages()
		local n = #(f.list or {})
		return math.max(1, math.ceil(n / f.per)), math.floor(f.offset / f.per) + 1, n
	end
	-- a list that shrank: back onto its last page
	function f.Clamp()
		local pages = f.Pages()
		f.offset = math.max(0, math.min(f.offset, (pages - 1) * f.per))
	end
	-- this view's list drawn again (the same list; S.shown: what a quick scan asks about)
	function f.Redraw()
		S().shown = f.Refresh(true) or {}
	end
	function f.Page(k)
		local pages, cur = f.Pages()
		k = math.max(1, math.min(pages, k))
		if k == cur then return end
		f.offset = (k - 1) * f.per
		f.Redraw()
	end
	-- (v0.4.2.1: the pager only, no wheel: one page built at a time)
	local p = V.Pager(f, function(k)
		local pages, cur = f.Pages()
		f.Page(k == "first" and 1 or k == "prev" and cur - 1 or k == "next" and cur + 1 or pages)
	end)
	p:SetPoint("BOTTOMLEFT", 8, 26)
	f.pager = p
	function f.UpdatePager()
		local pages, cur, n = f.Pages()
		p:SetShown(n > f.per)
		p.Set(cur, pages, L["Page %d of %d · items %d-%d of %d"]:format(cur, pages, math.min(n, f.offset + 1), math.min(n, f.offset + f.per), n))
	end
	f:SetScript("OnSizeChanged", function(self, _, h)
		if f.building or f.fitting or page.current ~= key or not f:IsShown() then return end
		f.fitting = true
		local ok, changed = pcall(f.Fit, h or self:GetHeight())
		if ok and changed then ok, changed = pcall(f.Redraw) end
		f.fitting = nil
		if not ok then error(changed, 0) end
	end)
	f.Fit()
end

--------------------------------------------------------------------------------
-- Top 10
--------------------------------------------------------------------------------

-- (v0.4.2.3) the filter: All | Crafted | Harvested, a profession, and (one profession picked) its level bracket.
-- The levels: Data/Forever/TopSkills.lua (Wowhead Forever; an item with no known level is hidden from a bracket and
-- counted). Mining is Harvested only. Kept in the settings (topKind, topProf, topBracket). Filter first, then the top 10.
M.TOP_KINDS = { { "all", L["All"] }, { "craft", L["Crafted"] }, { "harvest", L["Harvested"] } }
M.TOP_BRACKETS = { { "all", L["All levels"] }, { "1", "1-150", 1, 150 }, { "151", "151-225", 151, 225 }, { "226", "226-300", 226, 300 }, { "301", "301-375+", 301, math.huge } }
M.TOP_CRAFT = { 171, 164, 333, 202, 165, 197, 185, 129 }   -- (Mining: Harvested only)
M.TOP_HARVEST = { 182, 186, 393, 356 }
-- the item's skill for a profession: a number, false (made or gathered by it, skill unknown), nil (not its)
-- (1.2.0) a skill recorded at a trainer of the profession (Trainer.lua) before the bundled one
function M.TopSkill(kind, prof, id)
	if kind == "craft" and I.Trainer then
		local rec = I.Trainer.Skill(prof, id)
		if rec then return rec end
	end
	local C = I.Craft
	local map = C and C.TopMap and C.TopMap(kind)
	local t = map and map[prof]
	if not t then return nil end
	return t[id]
end
-- (1.2.0) an item with no known skill level shows at every level, marked "?" (unknown[id]); returns the list, the
-- count of those unknown, and unknown
function M.TopFilter(list, kind, prof, bracket)
	if kind ~= "craft" and kind ~= "harvest" then return list, 0, {} end
	local out, hidden, unknown = {}, 0, {}
	local profs = {}
	if prof then profs[1] = prof else for _, p in ipairs(kind == "craft" and M.TOP_CRAFT or M.TOP_HARVEST) do profs[#profs + 1] = p end end
	local b
	for _, x in ipairs(M.TOP_BRACKETS) do if x[1] == bracket then b = x end end
	for _, e in ipairs(list) do
		local best, member
		for _, p in ipairs(profs) do
			local sk = M.TopSkill(kind, p, e.id)
			if sk ~= nil then member = true if sk and (not best or sk < best) then best = sk end end
		end
		if member then
			if not prof or not b or b[1] == "all" then out[#out + 1] = e
			elseif not best then hidden = hidden + 1 unknown[e.id] = true out[#out + 1] = e
			elseif best >= b[3] and best <= b[4] then out[#out + 1] = e end
		end
	end
	return out, hidden, unknown
end

M.TOP_COLS_W = 660   -- (Rising and Falling: two columns of 330)
-- (v0.4.2.6) a Top 10 row, 320 wide: the item, the change, the price, the sparkline. The change and the price are as
-- wide as their widest shown text needs (measured: the game's own string widths, so never cut short, never wrapped;
-- +1234% and 9999g 99s 99c fit), at least TOP_CHANGE_W and TOP_PRICE_W; the item's name gets the rest
M.TOP_ROW_W, M.TOP_CHANGE_W, M.TOP_PRICE_W, M.TOP_GAP, M.TOP_PAD = 320, 48, 72, 4, 4
-- one column's numbers fitted (shown rows): the widths, right to left from the sparkline; the name what's left
-- (atLeast: the other column's widths, so Rising and Falling line up alike)
function M.FitTop(col, atLeast)
	local cw = math.max(M.TOP_CHANGE_W, atLeast and atLeast.change or 0)
	local pw = math.max(M.TOP_PRICE_W, atLeast and atLeast.price or 0)
	for _, r in ipairs(col.rows) do
		if r:IsShown() then
			cw = math.max(cw, math.ceil(V.TextWidth(r.change) + M.TOP_PAD))
			pw = math.max(pw, math.ceil(V.TextWidth(r.price) + M.TOP_PAD))
		end
	end
	local sx = M.TOP_ROW_W - M.SPARK * M.SPARK_STEP
	local px = sx - M.TOP_GAP - pw
	local cx = px - M.TOP_GAP - cw
	for _, r in ipairs(col.rows) do
		r.price:ClearAllPoints() r.price:SetPoint("LEFT", px, 0) r.price:SetWidth(pw)
		r.change:ClearAllPoints() r.change:SetPoint("LEFT", cx, 0) r.change:SetWidth(cw)
		r.spark:ClearAllPoints() r.spark:SetPoint("LEFT", sx, -2)
		r.cell:SetWidth(cx - M.TOP_GAP - 2)
	end
	col.fit = { change = cw, price = pw, changeX = cx, priceX = px, sparkX = sx, name = cx - M.TOP_GAP - 2 }
	-- (v0.4.2.8) the column titles over their columns
	if col.heads then
		col.heads[2]:ClearAllPoints() col.heads[2]:SetPoint("TOPLEFT", cx, -2) col.heads[2]:SetWidth(cw)
		col.heads[3]:ClearAllPoints() col.heads[3]:SetPoint("TOPLEFT", px, -2) col.heads[3]:SetWidth(pw)
		col.heads[4]:ClearAllPoints() col.heads[4]:SetPoint("TOPLEFT", sx, -2) col.heads[4]:SetWidth(M.SPARK * M.SPARK_STEP + 8)
	end
	return col.fit
end
-- the saved filter, made sane: (kind, profession or nil, bracket)
function M.TopState()
	local kind = I.S.topKind
	if kind ~= "craft" and kind ~= "harvest" then kind = "all" end
	local prof = I.S.topProf
	local okProf = false
	if kind ~= "all" then for _, p in ipairs(kind == "craft" and M.TOP_CRAFT or M.TOP_HARVEST) do if p == prof then okProf = true end end end
	prof = okProf and prof or nil
	local bracket = "all"
	if prof then for _, x in ipairs(M.TOP_BRACKETS) do if x[1] == I.S.topBracket then bracket = x[1] end end end
	return kind, prof, bracket
end

local function DropMenu(f, w, n, onPick)
	local drop = V.Button(f, "", w, 20)
	local menu = CreateFrame("Frame", nil, drop, "BackdropTemplate")
	menu:SetPoint("TOPLEFT", drop, "BOTTOMLEFT", 0, -2)
	menu:SetWidth(w)
	menu:SetFrameStrata("DIALOG")
	if ns.Style then ns.Style.Dropdown(drop, menu, w, 20) else T.Skin(menu, 0.98) end
	menu:EnableMouse(true)
	menu.items = {}
	for i = 1, n do
		local it = V.Button(menu, "", w - 8, 20, function(self) menu:Hide() onPick(self.value) end, "item")
		it:SetPoint("TOPLEFT", 4, -10 - (i - 1) * 22)   -- (inside the menu art: its edge and shadow take about 10 above, 20 below)
		it:Hide()
		menu.items[i] = it
	end
	menu:Hide()
	drop.menu = menu
	function drop.Fill(entries, cur)
		for i, it in ipairs(menu.items) do
			local e = entries[i]
			it.value = e and e[1]
			if e then it.text:SetText((e[1] == cur and "> " or "") .. e[2]) it:Show() else it:Hide() end
		end
		menu:SetHeight(10 + math.min(#entries, n) * 22 + 20)
	end
	drop:SetScript("OnClick", function() if menu:IsShown() then menu:Hide() else drop.Open() end end)
	f:HookScript("OnHide", function() menu:Hide() end)
	return drop
end

M.HOUSES = { "Alliance", "Horde", "Neutral" }
M.INVEST_WAIT = 0.3   -- (seconds after the last key before the rows update)

-- (v0.4.2.8) what each column means (its header's tooltip); a function: worded for the settings now
local function CutPct() return ("%d%%"):format(math.floor(S().Cut(M.House()) * 100 + 0.5)) end
local REAGENTS = {
	market = "Market: each at the AH's lowest, or a merchant's price you've seen if cheaper.",
	free = "Owned: yours (per Count) count 0; the rest at the AH's lowest, or a merchant's if cheaper.",
}
M.HEAD_TIPS = {
	results = {
		name = "The item's name. Click a row for its price history.",
		min = "The lowest buyout per unit in your last full scan. \"bid only\": no auction with a buyout.",
		units = "Units listed, all auctions added up (bid-only ones too).",
		auctions = "How many auctions are listed.",
		change = "The lowest price's move over 7 days: the median of the recent half of your full scans against the earlier half's. \"-\": fewer than 3 full scans of it in 7 days.",
	},
	mine = {
		name = "What you have. Click a row for its price history.",
		n = "How many you have: bags, or bags + bank (as last seen), per Count.",
		vendor = "What a vendor pays you for one.",
		ah = function() return "The AH's lowest buyout for one, less its " .. CutPct() .. " cut." end,
		best = "Where one is worth more: the AH (after its cut) or a vendor.",
		total = "Have x the better of the two prices.",
	},
	craft = {
		name = "The recipe, by what it makes (x2 after the name: one craft makes 2). Hover a row for its reagents and costs.",
		cost = function() return "What one item costs to make: one craft's reagents, divided by how many it makes (x2 after the name). The tooltip has the craft's whole cost. " .. (REAGENTS[I.S.craftOwned or "market"] or REAGENTS.market) end,
		sell = "The AH's lowest buyout for one of what it makes.",
		each = function() return "Per item made: Sell at less the AH's " .. CutPct() .. " cut, less Cost/item." end,
		margin = "Profit as a share of the cost to make (per item or per craft: the same). \"-\": the reagents cost nothing.",
		listed = "Units of it on the AH now.",
		can = function() local col = M.CanLabel(); local how = M.InclOwned() and "Own + Can make." or "Can make only (Incl. owned off: the profession window's count)." return col .. ": " .. how .. " Own: how many of the item you already have (per Count: None 0, Bags only, Bags + bank). Can make: with Owned, how many crafts your reagents make; with Market, how many the Invest Amount buys (0 without one). Hover a number for its split: Own N + Can make M. Total and Best use the number in this column." end,
		total = function() return "Profit/item x the number in the Can Make (or Can Make/Own) column. Market: Profit/item x that count. Owned: Sell at x that count, less the AH's " .. CutPct() .. " cut. \"-\": the count is 0, or there's no price. Per stack on: Total is for 20 of the item." end,
		best = function() return "Crafting the item vs selling its materials, after the AH's " .. CutPct() .. " cut, for the same quantity as Total (Per stack: 20 of the item; off: the Can Make or Can Make/Own count, or one craft if that is 0). Craft +: the crafted item sells for more. Mats +: the materials do. Even: the same. \"-\": no sell price, or a material has no price. Deposits and sell speed aren't counted." end,
		addsl = "Add SL: the + adds the item this craft makes to a shopping list. Pick which list (the active one is first), or New list... It adds 1; the chat says so, and Undo takes it back.",
	},
	harvest = {
		name = "What this profession gathers.",
		sell = "The AH's lowest buyout for one.",
		each = function() return "Sell at, less the AH's " .. CutPct() .. " cut. (You gathered it: no cost.)" end,
		listed = "Units of it on the AH now.",
		have = "How many you have: bags, or bags + bank, per Count (None: 0).",
		total = "Have x Profit/item.",
		addsl = "Add SL: the + adds this item to a shopping list. Pick which list (the active one is first), or New list... It adds 1; the chat says so, and Undo takes it back.",
	},
}
function M.HeadTip(list, key)
	if M.PerStack() then
		if key == "total" and list == "craft" then local t = M.CRAFT_STACK_TIP; if type(t) == "function" then t = t() end; return L[t] end
		if key == "total" and list == "harvest" then return L[M.STACK_TIP] end
		if list == "craft" then
			if key == "cost" then
				return L["What one craft costs: the reagents for one craft (x2 after the name: that craft makes 2). The tooltip has the cost per item too. " .. (REAGENTS[I.S.craftOwned or "market"] or REAGENTS.market)]
			end
			if key == "sell" then return L["The AH's lowest buyout for what one craft makes (x2: two of the item). Before the AH's cut."] end
			if key == "each" then return L["One craft: Sell at less the AH's " .. CutPct() .. " cut, less Cost."] end
		end
	end
	local t = (M.HEAD_TIPS[list] or {})[key]
	if type(t) == "function" then t = t() end
	return t and L[t] or ""
end

-- (v0.4.2.8) Top 10's two views, their titles over each column (no sorting) and what each means:
-- { list title, the number column, Price, the bars } per side
M.TOP_VIEWS = { { "movers", "Price movers" }, { "sold", "Trending" } }
local CHANGE = { "Change", "The lowest price's move: the median of the recent half of your full scans in 7 days against the earlier half's." }
local LAST8 = { "Last 8", "The last 8 full-scan lowest prices (one an hour at most), oldest left; bar height against the highest kept." }
local LISTED8 = { "Listed", "Units listed in each of your last 8 full scans, oldest left." }
local NOWPRICE = { "Price", "The lowest buyout in your last full scan." }
M.TOP_HEADS = {
	movers = {
		{ { "Rising", "Items whose lowest price went up over 7 days. Click one for its price history." }, CHANGE,
		  { "Price", "The recent half's median lowest buyout." }, LAST8 },
		{ { "Falling", "Items whose lowest price went down over 7 days. Click one for its price history." }, CHANGE,
		  { "Price", "The recent half's median lowest buyout." }, LAST8 },
	},
	sold = {
		{ { "Most units sold", "Estimated: the units that left the AH between your full scans, per day. Bought, expired and cancelled look the same." },
		  { "Sold/day", "Units gone per day: every drop in units listed between two full scans (12 h apart at most), added up, over the hours those scans cover." },
		  NOWPRICE, LISTED8 },
		{ { "Most gold sold", "Estimated: units gone per day x their lowest price at the time." },
		  { "Gold/day", "Each drop in units x the lowest price before it, added up, per day." },
		  NOWPRICE, LISTED8 },
	},
}
M.TOP_VIEW_TIPS = { movers = "Items whose lowest price moved most over 7 days.",
	sold = "Items selling the most, estimated from units leaving the AH between your full scans." }
M.UNKNOWN_MARK = " |cffaaaaaa?|r"
M.UNKNOWN_NOTE = "? %d shown with no known %s skill level yet: they show at every level. Open a %s trainer once to record the levels it teaches; a recipe you find or buy (not taught by trainers) stays ? until its level is in Valhalla's data."
M.SOLD_NOTE = "Estimate: units that left the AH between your full scans. Bought, expired and cancelled look the same; new listings hide some. More full scans, closer together: a better estimate."
function M.TopView() return I.S.topView == "sold" and "sold" or "movers" end

-- (v0.4.2.8) Craft's Count (None | Bags only | Bags + bank): its own setting, first from My items' (mineBank)
M.COUNTS = { { "none", "None" }, { "bags", "Bags only" }, { "bank", "Bags + bank" } }
function M.CraftCount()
	local c = I.S.craftCount
	if c ~= "none" and c ~= "bags" and c ~= "bank" then
		c = I.S.mineBank and "bank" or "bags"
		I.S.craftCount = c
	end
	return c
end
-- what C.Have / C.Rank take for it: "none", true (bags + bank) or false (bags)
-- (v0.4.2.9) Reagents = Market (crafts): Count greyed and None (Market prices every reagent, yours too); the choice kept
-- for Owned. Harvest has no reagents: Count works there as chosen
function M.CountLocked() return (I.S.craftOwned or "market") == "market" and M.craftMode ~= "harvest" end
-- (1.0.1) the Invest Amount counts with Reagents: Market only (Owned: greyed; Harvest: greyed)
function M.InvestOn() return (I.S.craftOwned or "market") == "market" and M.craftMode ~= "harvest" end
function M.CountNow() if M.CountLocked() then return "none" end return M.CraftCount() end
function M.CountArg() local c = M.CountNow() return c == "none" and "none" or c == "bank" end

-- (v0.4.2.8) the Invest Amount (one box over the Craft table, for every row; this session only): copper or nil
M.investAmount = nil
function M.ParseMoney(t)
	t = tostring(t or ""):lower():gsub("%s+", "")
	if t == "" then return nil end
	if t:match("^%d+%.?%d*$") or t:match("^%.%d+$") then
		local n = math.floor(tonumber(t) * 10000 + 0.5)
		return n > 0 and n or nil
	end
	if not t:match("^[%dgsc]+$") or not t:match("%d[gsc]") then return nil end
	local g, s, c = tonumber(t:match("(%d+)g") or 0), tonumber(t:match("(%d+)s") or 0), tonumber(t:match("(%d+)c") or 0)
	local n = g * 10000 + s * 100 + c
	return n > 0 and n or nil
end
-- how many crafts amount buys (v0.4.2.9): yours (per Count) used first, the rest bought at the AH with the amount: the
-- largest n whose gold fits. Returns n, the gold spent, and the cost taken off Total (the gold). (1.0.1: the amount is
-- Market's only, where Count is None: nothing of yours used; Owned shows what yours make, no amount.)
M.INVEST_MAX = 9999
function M.Afford(e, amount, have, owned)
	have = owned == "market" and {} or have or {}
	local function Gold(n)
		local gold, ownValue = 0, 0
		for _, p in ipairs(e.parts or {}) do
			local need = n * p.n
			local own = math.min(need, have[p.id] or 0)
			local buy = need - own
			if buy > 0 then
				if not p.unit then return math.huge, 0 end
				gold = gold + buy * p.unit
			end
		end
		return gold, ownValue
	end
	local function Out(n) local g, v = Gold(n) return n, g, g + v end
	if Gold(1) > amount then return 0, 0, 0 end
	if Gold(M.INVEST_MAX) <= amount then return Out(M.INVEST_MAX) end
	local lo, hi = 1, M.INVEST_MAX   -- (Gold(lo) fits, Gold(hi) doesn't)
	while hi - lo > 1 do
		local mid = math.floor((lo + hi) / 2)
		if Gold(mid) <= amount then lo = mid else hi = mid end
	end
	return Out(lo)
end
-- a craft row's Can make and Total as shown (and sorted): from the Invest Amount when there is one
-- (1.2.6) Harvest's Per stack: Total = Profit/item x one full stack of the item, the game's own stack size
-- (GetItemInfo's max stack: 20 for most herbs and cloth, 5 or 10 for some, 1 for what doesn't stack). An item the
-- game hasn't sent yet: no size (a blank cell), asked for, the list redrawn when it comes (M.Fetch).
-- (1.2.70 / 1.2.71) Craft's Per stack: Cost, Sell at and Profit are one craft (xN: that many items); Total (stack)
-- is for 20 of the item (crafts = 20 / qty). Market: Sell at x crafts, less the house's AH cut (S.Cut), less the
-- market reagent cost of those crafts. Owned: the sale after the cut only (no reagent cost). Reagents is a radio
-- (one always ticked; unknown values fall back to Market).
M.STACK_TIP = "Per stack: Profit/item x one full stack of the item (the game's stack size, e.g. 20). An item that doesn't stack counts 1 (doesn't stack (1)). Blank until the game has sent the item. Have and Can Make/Own stay as they are."
M.CRAFT_STACK_N = 20
M.CRAFT_STACK_TIP = function()
	return "Per stack: Total is for 20 of the item (Sell at for one craft x 20 / how many it makes; x2: Sell at x 10). Market: that sale less the AH's " .. CutPct() .. " cut, less the market reagent cost of those crafts. Owned: the sale less the cut only (no reagent cost). Can Make/Own stay as they are."
end
-- (1.2.26) a list filtered by name (q: lower case, trimmed): the rows that match, and the ids whose names the
-- game hasn't sent yet (left out for now, to be asked for: 1.2.25 never asked, so they never showed)
-- (1.2.27) partsField (Craft: "parts"): q's words, each in the item's name or any of e[partsField]'s (reagents')
-- names, any order (I.MatchAll); names lower case from I.SortKey (remembered ones too). No partsField (Harvest):
-- the whole text in the item's name, as before
function M.NameFilter(all, field, q, partsField)
	local list, nameless = {}, {}
	local words = partsField and q ~= "" and I.SearchWords(q)
	for _, e in ipairs(all) do
		if q == "" then
			list[#list + 1] = e
		elseif not words then
			local name = V.ItemData(e[field])
			if (name or ""):lower():find(q, 1, true) then list[#list + 1] = e
			elseif not name then nameless[#nameless + 1] = e[field] end
		else
			local own = I.SortKey(e[field])
			local more, unknown = {}, own == nil
			for _, p in ipairs(e[partsField] or {}) do
				local k = I.SortKey(p.id)
				if k then more[#more + 1] = k else unknown = true end
			end
			if I.MatchAll(own or "", words, more) then list[#list + 1] = e
			elseif unknown then
				if not own then nameless[#nameless + 1] = e[field] end
				for _, p in ipairs(e[partsField] or {}) do if not I.SortKey(p.id) then nameless[#nameless + 1] = p.id end end
			end
		end
	end
	return list, nameless
end
-- (1.2.27) Craft's filter: a reagent whose name has one of its words (the row's tooltip marks it)
function M.ReagentHit(q)
	local words = I.SearchWords(q)
	if #words == 0 then return nil end
	return function(id)
		local k = I.SortKey(id)
		if not k then return false end
		for _, w in ipairs(words) do if k:find(w, 1, true) then return true end end
		return false
	end
end
-- (1.2.28) what Craft's search looks in: "name" (Item Name: the text as one phrase in the item's name, as before
-- 1.2.27; Harvest's own match) | "all" (1.2.27: every word, in the name or a reagent's); the boxes right of the search box
M.SEARCH_IN = { { "all", L["All"] }, { "name", L["Item Name"] } }
function M.SearchIn() return I.S and I.S.craftSearch == "all" and "all" or "name" end
function M.PerStack() return I.S and I.S.craftPerStack and true or false end
-- (1.2.70 / 1.2.71) Craft with Per stack: Sell at for one craft; Total for 20 items after the house's AH cut,
-- minus market reagent cost only when Reagents: Market is ticked (Owned: the cut only).
function M.CraftSell(e)
	if not e or not e.sell then return nil end
	local q = tonumber(e.qty) or 1
	if q <= 0 then q = 1 end
	return e.sell * q
end
function M.CraftStackCrafts(e)
	local q = tonumber(e and e.qty) or 1
	if q <= 0 then q = 1 end
	return M.CRAFT_STACK_N / q
end
-- Reagents is a radio (Market | Owned); unknown or missing falls back to Market, as I.S already does
function M.CraftUsesMarket()
	return not (I.S and I.S.craftOwned == "free")
end
function M.CraftStackTotal(e)
	local sell = M.CraftSell(e)
	if not sell then return nil end
	local crafts = M.CraftStackCrafts(e)
	local sale = sell * crafts * (1 - S().Cut(M.House()))
	if M.CraftUsesMarket() then
		return sale - (e.cost or 0) * crafts
	end
	return sale
end
function M.CraftStackLine(e)
	local total = M.CraftStackTotal(e)
	if not total then return L["Per stack: not listed."] end
	local v = S().Money(math.abs(total))
	if total < 0 then v = "-" .. v end
	if M.CraftUsesMarket() then
		return L["Per stack: 20 items, sale after the cut less reagent cost = %s"]:format(v)
	end
	return L["Per stack: 20 items, sale after the AH's cut = %s"]:format(v)
end
-- (1.2.72 / 1.2.76) Craft with Per stack off: Total uses the Can Make column's count (Can make only, or Own + Can make with Incl. owned).
-- Market: Profit/item (e.each) x count. Owned: Sell at x count, less the house's AH cut (S.Cut).
-- nil ("-") when the count is 0 or there's no price. Per stack on stays CraftStackTotal (20 items).
function M.CraftCountTotal(e)
	local n = e and (M.CanOwn(e)) or 0
	if not n or n <= 0 then return nil end
	if M.CraftUsesMarket() then
		if not e.each then return nil end
		return e.each * n
	end
	if not e.sell then return nil end
	return e.sell * n * (1 - S().Cut(M.House()))
end
-- (1.2.73) Best: craft the item vs sell the materials, after the house's AH cut (S.Cut), for the same
-- quantity as Total. Craft net = Sell x items x (1-cut). Mats net = the materials' market prices (the
-- same unit prices the Cost column uses: AH or vendor, for every reagent, not Owned-free cost) x (1-cut).
-- Gap = craft net - mats net. Per stack on: 20 items. Off: the Can Make column's count, or one craft if that is 0
-- (so the decision still shows). nil ("-") when the sell price or any material price is missing.
function M.CraftMatsMarket(e)
	if not e or not e.parts or #e.parts == 0 then return nil end
	local sum = 0
	for _, p in ipairs(e.parts) do
		if not p.unit then return nil end
		sum = sum + p.n * p.unit
	end
	return sum
end
function M.CraftBestItems(e)
	if M.PerStack() then return M.CRAFT_STACK_N, "stack" end
	local n = (e and M.CanOwn(e)) or 0
	if n > 0 then return n, "count" end
	local q = tonumber(e and e.qty) or 1
	if q <= 0 then q = 1 end
	return q, "craft"
end
function M.CraftBest(e)
	if not e or not e.sell then return nil end
	local matsCraft = M.CraftMatsMarket(e)
	if not matsCraft then return nil end
	local q = tonumber(e.qty) or 1
	if q <= 0 then q = 1 end
	local items, basis = M.CraftBestItems(e)
	local cut = S().Cut(M.House())
	local craftNet = e.sell * items * (1 - cut)
	local matsNet = matsCraft * (items / q) * (1 - cut)
	return craftNet, matsNet, craftNet - matsNet, items, basis, cut
end
function M.CraftBestGap(e)
	local _, _, gap = M.CraftBest(e)
	return gap
end
function M.CraftBestText(e)
	local _, _, gap = M.CraftBest(e)
	if gap == nil then return nil end
	local c = math.floor(gap + 0.5)
	if c == 0 then return L["Even"] end
	if c > 0 then return L["Craft +%s"]:format(S().Money(c)) end
	return L["Mats +%s"]:format(S().Money(-c))
end
function M.CraftBestCell(fs, e)
	local text = M.CraftBestText(e)
	if not text then fs:SetText("-") fs._loss = nil fs:SetTextColor(unpack(GREY)) return end
	local _, _, gap = M.CraftBest(e)
	local c = math.floor((gap or 0) + 0.5)
	fs:SetText(text)
	if c > 0 then fs._loss = nil fs:SetTextColor(unpack(GREEN))
	elseif c < 0 then fs._loss = true fs:SetTextColor(unpack(RED))
	else fs._loss = nil fs:SetTextColor(1, 1, 1) end
end
function M.CraftBestLines(e)
	local craftNet, matsNet, gap, items, basis, cut = M.CraftBest(e)
	if not craftNet then return { L["Best: - (no sell price, or a material has no price)."] } end
	local Money = S().Money
	local qty
	if basis == "stack" then qty = L["for 20 of the item"]
	elseif basis == "count" then qty = L["for %s %d"]:format(M.CanLabel(), items)
	else qty = L["for one craft (%s is 0)"]:format(M.CanLabel()) end
	local pct = math.floor(cut * 100 + 0.5)
	local c = math.floor(gap + 0.5)
	local which
	if c > 0 then which = L["Craft +%s"]:format(Money(c))
	elseif c < 0 then which = L["Mats +%s"]:format(Money(-c))
	else which = L["Even"] end
	local out = {
		L["Best %s, after the %d%% AH cut: %s"]:format(qty, pct, which),
		L["  Craft net: %s"]:format(Money(craftNet)),
		L["  Mats net: %s"]:format(Money(matsNet)),
	}
	local q = tonumber(e.qty) or 1
	if q <= 0 then q = 1 end
	local crafts = items / q
	for _, p in ipairs(e.parts or {}) do
		local name = (I.ItemName and I.ItemName(p.id)) or (I.Views and I.Views.ItemData(p.id)) or L["Item #%d"]:format(p.id)
		local n = p.n * crafts
		local raw = n * p.unit
		out[#out + 1] = L["    %s: %s x %s = %s"]:format(name, tostring(n == math.floor(n) and math.floor(n) or n), Money(p.unit), Money(raw))
	end
	out[#out + 1] = L["Deposits and sell speed aren't counted."]
	return out
end
-- (1.2.26) Harvest's tooltip with Per stack: the AH lines (unless the tooltip already has them) and the stack line
function M.StackTip(id, each)
	local t = {}
	if not V.AHLinesInTooltip() then for _, line in ipairs(M.Lines(id) or {}) do t[#t + 1] = line end end
	t[#t + 1] = M.StackLine(id, each)
	return t
end
function M.Stack(id)
	if not id then return nil end
	local GetItemInfo = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo
	local ok, name, _, _, _, _, _, _, max = pcall(GetItemInfo, id)
	if not (ok and name) then
		if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
		return nil
	end
	max = tonumber(max)
	return (max and max >= 1) and math.floor(max) or 1
end
function M.StackTotal(each, id)
	if not each then return nil end
	local n = M.Stack(id)
	return n and each * n or nil
end
-- the row tooltip's line for it
function M.StackLine(id, each)
	local n = M.Stack(id)
	if not n then return L["Stack size: still coming from the game."] end
	local v = each and S().Money(math.abs(each * n)) or "-"
	if each and each < 0 then v = "-" .. v end
	if n == 1 then return L["Per stack: doesn't stack (1): %s"]:format(v) end
	return L["Per stack: %d x Profit/item = %s"]:format(n, v)
end

-- (1.2.6 / 1.2.76) Own: how many of the crafted item you have (per Count as shown: None, or Reagents: Market, 0;
-- Bags only; Bags + bank). Can make: M.Shown's (the Invest Amount's with one).
-- Incl. owned off (default): the column, Total and Best use Can make only. On: Own + Can make (as before 1.2.76).
-- Hover and the row tip still say Own N + Can make M either way. Sorted by the number shown.
function M.InclOwned()
	return I.S and I.S.craftInclOwned and true or false
end
function M.CanLabel()
	return M.InclOwned() and L["Can Make/Own"] or L["Can Make"]
end
function M.Own(id)
	local c = M.CountNow()
	if c == "none" or not id or not I.char then return 0 end
	local n = (I.char.bags or {})[id] or 0
	if c == "bank" then n = n + ((I.char.bank or {})[id] or 0) end
	return n
end
function M.CanOwn(e)
	local own, can = M.Own(e and e.out), (e and M.Shown(e)) or 0
	local n = (M.InclOwned() and own or 0) + can
	return n, own, can
end
function M.CanOwnLine(e)
	local _, own, can = M.CanOwn(e)
	return L["Own %d + Can make %d"]:format(own, can)
end

function M.Shown(e)
	local amount = M.investAmount
	local cnt = M.CountNow()
	if not M.InvestOn() then amount = nil end   -- (1.0.1: Owned: what yours make; the amount is kept, not used)
	if amount and e.sell and e.parts then
		local owned = I.S.craftOwned or "market"
		local house = M.House()
		local tag = ("%s|%s|%s|%s|%s|%s"):format(S().N(amount), cnt, owned, house, tostring(I.char and I.char.bagsSeen), tostring(I.char and I.char.bankSeen))
		if e._shownTag ~= tag then
			if M._haveTag ~= tag then M._have, M._haveTag = I.Craft.Have(M.CountArg()), tag end
			local n, _, cost = M.Afford(e, amount, M._have, owned)
			e._shownN = n
			e._shownTotal = n > 0 and (n * e.sell * e.qty * (1 - S().Cut(house)) - cost) or nil
			e._shownTag = tag
		end
		return e._shownN, e._shownTotal
	end
	return e.can, e.total
end

local function BuildTop(f, page)
	local TOPY = -34
	local C = I.Craft
	-- the filter row: All | Crafted | Harvested, a profession, a level
	f.kinds = {}
	for k, kd in ipairs(M.TOP_KINDS) do
		local b = V.Button(f, kd[2], 76, 20, function() I.S.topKind = kd[1] I.S.topProf = 0 I.S.topBracket = "all" f.Redraw() end)
		b:SetPoint("TOPLEFT", 8 + (k - 1) * 80, -6)
		b.kind = kd[1]
		f.kinds[k] = b
	end
	local function ProfName(p) return C and C.SKILL and C.SKILL[p] or tostring(p) end
	local function ProfEntries()
		local out = { { false, L["Any profession"] } }
		local mine = C and C.Mine and C.Mine() or {}
		local list = {}
		for _, p in ipairs(I.S.topKind == "harvest" and M.TOP_HARVEST or M.TOP_CRAFT) do list[#list + 1] = p end
		table.sort(list, function(a, b) if (mine[a] and 1 or 0) ~= (mine[b] and 1 or 0) then return mine[a] and true or false end return ProfName(a) < ProfName(b) end)
		for _, p in ipairs(list) do out[#out + 1] = { p, (mine[p] and "|cffffd100*|r " or "") .. ProfName(p) } end
		return out
	end
	f.prof = DropMenu(f, 190, 10, function(v) I.S.topProf = v or 0 I.S.topBracket = "all" f.Redraw() end)
	f.prof:SetPoint("TOPLEFT", 252, -6)
	function f.prof.Open() f.prof.Fill(ProfEntries(), select(2, M.TopState()) or false) f.prof.menu:Show() end
	-- the level: right of the columns, so its menu opens over no prices (columns end at M.TOP_COLS_W)
	-- (v0.4.2.8) Price movers | Trending at the top right; the Level under them (right of the columns: no overlap)
	f.views = {}
	for k, vw in ipairs(M.TOP_VIEWS) do
		local b = V.Button(f, L[vw[2]], 100, 20, function() I.S.topView = vw[1] f.Redraw() end)
		b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8 - (#M.TOP_VIEWS - k) * 104, -6)
		b.view = vw[1]
		V.Tip(b, L[vw[2]], L[M.TOP_VIEW_TIPS[vw[1]]])
		f.views[k] = b
	end
	f.levelTitle = Text(f, 12)
	f.levelTitle:SetPoint("TOPLEFT", M.TOP_COLS_W + 8, -35)
	f.levelTitle:SetText(L["Level:"])
	f.level = DropMenu(f, 130, 5, function(v) I.S.topBracket = v f.Redraw() end)
	f.level:SetPoint("TOPLEFT", M.TOP_COLS_W + 8, -52)   -- (under its title: the title never runs into it at the game's font)
	function f.level.Open() f.level.Fill(M.TOP_BRACKETS, I.S.topBracket or "all") f.level.menu:Show() end
	f.empty = Text(f, 12, GREY)
	f.empty:SetPoint("TOPLEFT", 8, TOPY - 4)
	f.empty:SetPoint("RIGHT", f, "LEFT", M.TOP_COLS_W - 8, 0)   -- (left of the Level dropdown and its menu)
	f.empty:SetJustifyH("LEFT")
	f.note = Text(f, 11, GREY)
	f.note:SetPoint("TOPLEFT", 8, TOPY - 30 - M.TOP * 26 - 6)
	f.note:SetJustifyH("LEFT")
	f.cols = {}
	for c, title in ipairs({ L["Rising"], L["Falling"] }) do
		local col = CreateFrame("Frame", nil, f)
		col:SetPoint("TOPLEFT", (c - 1) * 330 + 4, TOPY)
		col:SetSize(320, 30 + M.TOP * 26)
		col.title = Text(col, 13, c == 1 and GREEN or RED)
		col.title:SetPoint("TOPLEFT", 4, 0)
		col.title:SetText(title)
		-- (v0.4.2.8) the column titles (no sorting), each with what it means
		col.titleHit = CreateFrame("Frame", nil, col)
		col.titleHit:SetPoint("TOPLEFT", 0, 0)
		col.titleHit:SetSize(150, 16)
		if col.titleHit.EnableMouse then col.titleHit:EnableMouse(true) end
		V.Tip(col.titleHit, "", "")
		col.heads = {}
		for k = 2, 4 do
			local h = CreateFrame("Frame", nil, col)
			h:SetSize(60, 16)
			h.text = Text(h, 10, DIM)
			h.text:SetAllPoints()
			h.text:SetJustifyH(k == 4 and "LEFT" or "RIGHT")
			if h.EnableMouse then h:EnableMouse(true) end
			V.Tip(h, "", "")
			col.heads[k] = h
		end
		col.rows = {}
		for i = 1, M.TOP do
			local r = CreateFrame("Frame", nil, col)
			r:SetSize(320, 24)
			r:SetPoint("TOPLEFT", 0, -20 - (i - 1) * 26)
			r.cell = V.ItemCell(r, 160)
			r.cell:SetPoint("LEFT", 2, 0)
			if r.cell.name.SetWordWrap then r.cell.name:SetWordWrap(true) end   -- (Top 10 keeps its two-line names)
			if r.cell.name.SetMaxLines then r.cell.name:SetMaxLines(2) end   -- (v0.4.2.6: a long name, two lines at most)
			r.cell.onClick = function(id) M.ShowHistory(page, id) end
			r.change = Column(r, "", 164, M.TOP_CHANGE_W)
			r.price = Column(r, "", 216, M.TOP_PRICE_W)
			for _, fs in ipairs({ r.change, r.price }) do if fs.SetWordWrap then fs:SetWordWrap(false) end end   -- (one line, always)
			r.spark = Spark(r)
			r.spark:SetPoint("LEFT", M.TOP_ROW_W - M.SPARK * M.SPARK_STEP, -2)
			r:Hide()
			col.rows[i] = r
		end
		f.cols[c] = col
	end
	function f.Redraw() f.Refresh() end
	function f.Refresh()
		local kind, prof, bracket = M.TopState()
		for _, b in ipairs(f.kinds) do T.Skin(b, 0.9, b.kind == kind and GOLD or T.BRONZE) end
		f.prof:SetShown(kind ~= "all")
		f.prof.text:SetText(prof and ProfName(prof) or L["Any profession"])
		f.levelTitle:SetShown(prof ~= nil) f.level:SetShown(prof ~= nil)
		local bl for _, x in ipairs(M.TOP_BRACKETS) do if x[1] == bracket then bl = x[2] end end
		f.level.text:SetText(bl or L["All levels"])
		local house = M.House()
		local view = M.TopView()
		for _, b in ipairs(f.views) do T.Skin(b, 0.9, b.view == view and GOLD or T.BRONZE) end
		local rising, falling, fulls, nextAt
		if view == "sold" then rising, falling, fulls, nextAt = S().SoldAll(house)
		else rising, falling, fulls, nextAt = S().TrendingAll(house) end
		for c, col in ipairs(f.cols) do
			local H = M.TOP_HEADS[view][c]
			col.title:SetText(L[H[1][1]])
			col.title:SetTextColor(unpack(view == "sold" and GOLD or (c == 1 and GREEN or RED)))
			col.titleHit.tip.title, col.titleHit.tip.text = L[H[1][1]], L[H[1][2]]
			for k = 2, 4 do
				col.heads[k].text:SetText(L[H[k][1]])
				col.heads[k].tip.title, col.heads[k].tip.text = L[H[k][1]], L[H[k][2]]
			end
		end
		local unkR, unkF, _
		rising, _, unkR = M.TopFilter(rising, kind, prof, bracket)
		falling, _, unkF = M.TopFilter(falling, kind, prof, bracket)
		local shown = {}
		local any = fulls >= 3 and (#rising > 0 or #falling > 0)
		f.empty:SetShown(not any)
		local when = (not nextAt or nextAt <= Now()) and L["now"] or (date and date("%H:%M", nextAt) or tostring(nextAt))
		local what = kind == "all" and "" or ((prof and ProfName(prof) or (kind == "craft" and L["crafted"] or L["harvested"])) .. (bracket ~= "all" and (" (" .. bl .. ")") or "") .. " ")
		if fulls < 3 then
			f.empty:SetText(L["Top 10 needs full scans in 3 different hours within 7 days (you have %d). History keeps one point an hour, so two scans in the same hour count once; your next full scan counts from %s. Scan at the Auction House: the Scan button is on Valhalla's list beside it."]:format(fulls, when))
		elseif view == "sold" then
			f.empty:SetText(L["Nothing left the AH between your full scans of the last 7 days (12 h apart at most). Your next full scan counts from %s."]:format(when))
		elseif kind == "all" then
			f.empty:SetText(L["No price moved in your scans of the last 7 days (full scans in %d different hours). Your next full scan counts from %s."]:format(fulls, when))
		else
			f.empty:SetText(L["No %sitem moved in your scans of the last 7 days (full scans in %d different hours). Your next full scan counts from %s."]:format(what, fulls, when))
		end
		-- (1.2.0) the rows marked "?" shown (an unknown skill level shows at every level)
		local marked = 0
		for c, list in ipairs({ rising, falling }) do
			local unk = c == 1 and unkR or unkF
			for i = 1, math.min(M.TOP, #list) do if unk[list[i].id] then marked = marked + 1 end end
		end
		local notes = {}
		if view == "sold" and any then notes[#notes + 1] = L[M.SOLD_NOTE] end
		if marked > 0 and any then notes[#notes + 1] = L[M.UNKNOWN_NOTE]:format(marked, prof and ProfName(prof) or "", prof and ProfName(prof) or "") end
		f.marked = marked
		f.note:SetShown(#notes > 0)
		f.note:SetText(table.concat(notes, " "))
		if not any then f.note:ClearAllPoints() f.note:SetPoint("TOPLEFT", 8, TOPY - 50)
		else f.note:ClearAllPoints() f.note:SetPoint("TOPLEFT", 8, TOPY - 30 - M.TOP * 26 - 6) end
		f.note:SetPoint("RIGHT", f, "RIGHT", -8, 0)   -- (v0.4.2.8: wraps inside the page)
		if f.note.SetWordWrap then f.note:SetWordWrap(true) end
		f.nextAt = nextAt
		for c, list in ipairs({ rising, falling }) do
			local col = f.cols[c]
			col:SetShown(any)
			for i, r in ipairs(col.rows) do
				local e = list[i]
				if e and any then
					r.cell.suffix = (c == 1 and unkR or unkF)[e.id] and M.UNKNOWN_MARK or nil
					r.cell:SetItem(e.id, M.Lines)
					if view == "sold" then
						r.change:SetText(c == 1 and tostring(math.floor(e.perDay + 0.5)) or (S().Money(e.goldDay):gsub(" %d+c$", "")))
						r.change:SetTextColor(1, 1, 1)
						r.price:SetText(e.now and e.now > 0 and S().Money(e.now) or "-")
						local units = {}
						for _, p in ipairs(S().Points(house, e.id)) do if not p.quick then units[#units + 1] = p.units end end
						r.spark.Set(units)
					else
						r.change:SetText(Pct(e.change))
						r.change:SetTextColor(unpack(e.change > 0 and GREEN or RED))
						r.price:SetText(S().Money(e.now))
						local mins = {}
						for _, p in ipairs(S().Points(house, e.id)) do if not p.quick and p.min > 0 then mins[#mins + 1] = p.min end end
						r.spark.Set(mins)
					end
					r.id = e.id
					shown[#shown + 1] = e.id
					r:Show()
				else
					r.id = nil
					r.cell:SetItem(nil)
					r:Hide()
				end
			end
		end
		-- (v0.4.2.6) the numbers' columns as wide as the widest of both lists needs, the same in both
		local a, b = M.FitTop(f.cols[1]), M.FitTop(f.cols[2])
		M.FitTop(f.cols[1], b) M.FitTop(f.cols[2], a)
		f.rising, f.falling, f.fulls = rising, falling, fulls
		return shown
	end
end

--------------------------------------------------------------------------------
-- My items: bags (+ bank), vendor vs the AH (after its cut)
--------------------------------------------------------------------------------

-- (v0.4.2.7) every filter row's boxes start at the same x: after the widest of all the filter titles
M.FILTER_TITLES = { L["Reagents:"], L["Show:"], L["Count:"] }
function M.FilterStart(parent)
	local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	T.Font(fs, 12)
	local w = 0
	for _, t in ipairs(M.FILTER_TITLES) do fs:SetText(t) w = math.max(w, V.TextWidth(fs, t)) end
	fs:Hide()
	return math.floor(w + 16 + 0.5)
end

local function BuildMine(f, page)
	f.offset = 0
	f.scope = V.Radio(f, L["Count:"], { { false, L["Bags only"] }, { true, L["Bags + bank"] } },
		function() return I.S.mineBank and true or false end, function(v) I.S.mineBank = v f.offset, f.list = 0, nil f.Refresh() end)
	f.scope:SetPoint("TOPLEFT", 8, -4)
	V.Grid({ { frame = f.scope, title = f.scope.title, boxes = f.scope.boxes } }, M.FilterStart(f))   -- (Craft's filter columns)
	-- (1.2.74) Gear tick next to Count (Bags only / Bags + bank). Off (default): hide weapons and armor, and leave them out of the totals.
	f.gear = V.Check(f, L["Gear"], function() return I.S.mineGear and true or false end, function(v)
		I.S.mineGear = v and true or false
		f.offset, f.list = 0, nil
		f.Refresh()
	end)
	f.gear:SetPoint("LEFT", f.scope, "LEFT", (f.scope.right or 0) + 8, 0)
	-- (v0.4.2.6) the headers sort (M.COLS.mine: the rows' own columns)
	f.head = M.Headers(f, -28, "mine", function() f.offset = 0 f.Refresh() end)
	f.sortButtons = f.head.buttons
	local item = M.COLS.mine[1]
	local top = 28 + f.head.h
	Paged(f, page, top, function(i)
		local r = CreateFrame("Frame", nil, f)
		r:SetSize(M.ROW_W.mine, 24)
		r:SetPoint("TOPLEFT", M.LIST_X, -top - (i - 1) * M.ROW_H)
		r.cell = V.ItemCell(r, item.w)
		r.cell:SetPoint("LEFT", item.x, 0)
		r.cell.onClick = function(id) M.ShowHistory(page, id) end
		r.cells = M.Cells(r, "mine")
		for k, fs in pairs(r.cells) do r[k] = fs end   -- (r.n, r.vendor, r.ah, r.best, r.total)
		r:Hide()
		return r
	end)
	f.totals = Text(f, 11, GOLD)
	f.totals:SetPoint("BOTTOMLEFT", 8, 6)
	f.totals:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.totals:SetJustifyH("LEFT")
	f.empty = Text(f, 12, GREY)
	f.empty:SetPoint("TOPLEFT", 8, -52)
	function f.Refresh(keep)
		local house = M.House()
		if house ~= f.house then f.offset, f.house = 0, house end   -- (another house: page 1)
		local tag = M.SortTag("mine") .. "|" .. tostring(I.S.mineBank and true or false) .. "|" .. tostring(I.S.mineGear and true or false)
		if not keep or not f.list or f.sortTag ~= tag then
			f.list, f.sums, f.hidden = S().Mine(house, I.S.mineBank, I.S.mineGear and true or false)
			M.SortList(f.list, "mine")
			local ids = {}
			if M.NeedsData("mine") then for _, e in ipairs(f.list) do ids[#ids + 1] = e.id end end
			M.Fetch(f, ids, function() f.list = nil f.Refresh(true) end, -6)
			f.sortTag = tag
		end
		f.scope.Update()
		f.gear.Update()
		f.head.Update()
		f.Clamp()
		local list, shown = f.list, {}
		f.empty:SetShown(#list == 0)
		f.empty:SetText((f.hidden or 0) > 0 and L["Nothing in your bags yet (gear is hidden)."] or L["Nothing in your bags yet."])
		for i, r in ipairs(f.rows) do
			local e = i <= f.per and list[f.offset + i]
			if e then
				r.cell:SetItem(e.id, M.Lines)
				r.n:SetText(tostring(e.n))
				r.vendor:SetText(e.vendor and e.vendor > 0 and S().Money(e.vendor) or "-")
				r.ah:SetText(e.ah and S().Money(e.ah) or "-")
				r.best:SetText(e.best == "ah" and L["AH"] or e.best == "vendor" and L["Vendor"] or "-")
				r.best:SetTextColor(1, 1, 1)   -- (plain: green is for profit only)
				r.total:SetText(e.total > 0 and S().Money(e.total) or "-")
				shown[#shown + 1] = e.id
				r:Show()
			else
				r.cell:SetItem(nil)
				r:Hide()
			end
		end
		local s = f.sums
		f.totals:SetText(L["All at a vendor: %s.  All on the AH (after its %d%% cut): %s.  The better of each: %s."]:format(
			S().Money(s.vendor), math.floor(S().Cut(house) * 100 + 0.5), S().Money(s.ah), S().Money(s.best)))
		f.UpdatePager()
		return shown
	end
end

--------------------------------------------------------------------------------
-- History: one item's lowest price over a day or a week (lines or bars, Settings' graph style)
--------------------------------------------------------------------------------

M.PLOT_W, M.PLOT_H = 560, 170
M.POINTS = 200   -- (7 days of hourly points: 168)

local function BuildHistory(f, page)
	f.cell = V.ItemCell(f, 300)
	f.cell:SetPoint("TOPLEFT", 8, -4)
	-- (1.2.7) the item shown, onto a shopping list: the list chooser under the button
	f.addsl = V.Button(f, L["Add to shopping list"], 160, 20, function(self) if M.historyID then V.ChooseList(self, M.historyID) end end)
	f.addsl:SetPoint("TOPLEFT", 316, -4)
	V.Tip(f.addsl, L["Add to shopping list"], function()
		return M.historyID and L["Add %s to a shopping list: choose which (or New list...). Adds 1."]:format(I.ItemName(M.historyID)) or L["Click an item on any other tab first."]
	end)
	f.range = V.Radio(f, L["Range:"], M.RANGES, function() return M.range or "week" end, function(v) M.range = v f.Refresh() end)
	f.range:SetPoint("TOPLEFT", 8, -30)
	f.plot = CreateFrame("Frame", nil, f, "BackdropTemplate")
	f.plot:SetPoint("TOPLEFT", 60, -56)
	f.plot:SetSize(M.PLOT_W, M.PLOT_H)
	T.Skin(f.plot, 0.5)
	f.top = Text(f, 10, GREY)
	f.top:SetPoint("TOPRIGHT", f.plot, "TOPLEFT", -4, 0)
	f.bottom = Text(f, 10, GREY)
	f.bottom:SetPoint("BOTTOMRIGHT", f.plot, "BOTTOMLEFT", -4, 0)
	f.note = Text(f, 11, GREY)
	f.note:SetPoint("TOPLEFT", f.plot, "BOTTOMLEFT", 0, -6)
	f.note:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.note:SetJustifyH("LEFT")
	f.empty = Text(f, 12, GREY)
	f.empty:SetPoint("CENTER", f.plot, "CENTER")
	f.marks, f.lines = {}, {}
	-- (1.2.0) hovering: one overlay over the plot; the nearest point's price, time, units and scan; a dot on it
	f.hover = CreateFrame("Frame", nil, f.plot)
	f.hover:SetAllPoints(f.plot)
	if f.hover.SetFrameLevel and f.plot.GetFrameLevel then f.hover:SetFrameLevel((f.plot:GetFrameLevel() or 1) + 5) end
	if f.hover.EnableMouse then f.hover:EnableMouse(true) end
	f.dot = f.hover:CreateTexture(nil, "OVERLAY")
	f.dot:SetSize(9, 9)
	f.dot:SetColorTexture(1, 1, 1, 1)
	f.dot:Hide()
	function f.HoverAt(x)
		local i = M.Nearest(f.xy, x)
		if not i then f.HoverOff() return nil end
		if i == f.hovered then return i end
		f.hovered = i
		local p, xy = f.pts[i], f.xy[i]
		f.dot:ClearAllPoints()
		f.dot:SetPoint("CENTER", f.plot, "BOTTOMLEFT", xy[1], xy[2])
		f.dot:Show()
		if GameTooltip then
			GameTooltip:SetOwner(f.hover, "ANCHOR_CURSOR")
			local lines = M.PointLines(p)
			GameTooltip:AddLine(lines[1], 1, 1, 1)
			for k = 2, #lines do GameTooltip:AddLine(lines[k], 0.8, 0.8, 0.8) end
			GameTooltip:Show()
		end
		return i
	end
	function f.HoverOff()
		f.hovered = nil
		f.dot:Hide()
		if GameTooltip and GameTooltip.GetOwner and GameTooltip:GetOwner() == f.hover then GameTooltip:Hide() end
	end
	local function CursorX()
		local x = GetCursorPosition and GetCursorPosition()
		local left = f.plot.GetLeft and f.plot:GetLeft()
		if not (x and left) then return nil end
		local scale = f.plot.GetEffectiveScale and f.plot:GetEffectiveScale() or 1
		return x / (scale or 1) - left
	end
	f.hover:SetScript("OnEnter", function(self)
		self:SetScript("OnUpdate", function() local x = CursorX() if x then f.HoverAt(x) end end)
	end)
	f.hover:SetScript("OnLeave", function(self) self:SetScript("OnUpdate", nil) f.HoverOff() end)
	local function Mark(i)
		local t = f.marks[i]
		if not t then t = f.plot:CreateTexture(nil, "OVERLAY") f.marks[i] = t end
		return t
	end
	local function Line(i)
		if not f.plot.CreateLine then return nil end
		local l = f.lines[i]
		if not l then l = f.plot:CreateLine(nil, "ARTWORK") l:SetThickness(2) l:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.9) f.lines[i] = l end
		return l
	end
	function f.Points()
		local house = M.House()
		local id = M.historyID
		if not id then return {}, 0, 0 end
		local span = (M.range or "week") == "day" and 86400 or 7 * 86400
		local now = Now()
		local pts = {}
		for _, p in ipairs(S().Points(house, id)) do if p.t >= now - span and p.min > 0 then pts[#pts + 1] = p end end
		while #pts > M.POINTS do table.remove(pts, 1) end
		return pts, now - span, now
	end
	function f.Refresh()
		local id = M.historyID
		f.range.Update()
		f.HoverOff()
		f.pts, f.xy = {}, {}
		for _, t in ipairs(f.marks) do t:Hide() end
		for _, l in ipairs(f.lines) do l:Hide() end
		f.cell:SetItem(id, M.Lines)
		f.addsl:SetAlpha(id and 1 or 0.45)
		if f.addsl.EnableMouse then f.addsl:EnableMouse(id and true or false) end
		if not id then
			f.empty:SetText(L["Click any item in AH Market to see its history here."])
			f.empty:Show() f.top:SetText("") f.bottom:SetText("") f.note:SetText("")
			f.drawn = 0
			return {}
		end
		local pts, from, to = f.Points()
		local bars = I.S.graphStyle == "bars"
		local max = 0
		for _, p in ipairs(pts) do if p.min > max then max = p.min end end
		f.empty:SetShown(#pts == 0)
		f.empty:SetText(L["No listing of this item in your scans of this range. One point per scan, at most one an hour; no minimum."])
		f.top:SetText(max > 0 and S().Money(max) or "")
		f.bottom:SetText(max > 0 and "0" or "")
		local W, H = M.PLOT_W - 8, M.PLOT_H - 8
		local span = math.max(1, to - from)
		local prev
		f.xy, f.pts = {}, pts
		for i, p in ipairs(pts) do
			local x = 4 + W * (p.t - from) / span
			local y = 4 + (max > 0 and H * p.min / max or 0)
			if x ~= x then x = 4 end
			if y ~= y then y = 4 end
			f.xy[i] = { x, y }
			local t = Mark(i)
			t:ClearAllPoints()
			if bars then
				t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], p.quick and 0.4 or 0.9)
				t:SetSize(math.max(2, math.min(10, W / math.max(1, #pts) - 1)), math.max(1, y - 4))
				t:SetPoint("BOTTOM", f.plot, "BOTTOMLEFT", x, 4)
			else
				t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], p.quick and 0.4 or 1)   -- (quick points: hollow-looking, faint)
				t:SetSize(p.quick and 4 or 5, p.quick and 4 or 5)
				t:SetPoint("CENTER", f.plot, "BOTTOMLEFT", x, y)
				local l = prev and Line(i - 1)
				if l then
					l:SetStartPoint("BOTTOMLEFT", f.plot, prev[1], prev[2])
					l:SetEndPoint("BOTTOMLEFT", f.plot, x, y)
					l:Show()
				end
			end
			t:Show()
			prev = { x, y }
		end
		f.drawn = #pts
		local last = pts[#pts]
		if #pts == 1 then
			f.note:SetText(L["One point so far: %s (%s). Each scan adds one (one an hour at most)."]:format(S().Money(last.min), S().Age(last.t)))
		elseif last then
			local units = {}
			for _, p in ipairs(pts) do units[#units + 1] = p.units end
			f.note:SetText(L["%d points. Now %s, %s units listed. Faint points: quick scans."]:format(#pts, S().Money(last.min), S().N(last.units)))
		else
			f.note:SetText("")
		end
		return { id }
	end
end

-- (1.2.0) the point nearest x (the plot's own x), and what its tooltip says
function M.Nearest(xy, x)
	local best, bd
	for i, p in ipairs(xy or {}) do
		local d = math.abs(p[1] - x)
		if not bd or d < bd then best, bd = i, d end
	end
	return best
end
function M.PointLines(p)
	return {
		S().Money(p.min),
		(date and date("%a %d %b, %H:%M", p.t) or tostring(p.t)) .. " (" .. S().Age(p.t) .. ")",
		p.quick and L["%d units listed"]:format(p.units or 0) or L["%d units in %d auctions"]:format(p.units or 0, p.auctions or 0),
		p.quick and L["Quick scan"] or L["Full scan"],
	}
end

function M.ShowHistory(page, id)
	M.historyID = id
	page:ShowSub("history")
end

--------------------------------------------------------------------------------
-- Scan results: every item of the last full scan, searchable and sortable
--------------------------------------------------------------------------------

-- (1.2.82) A house's last full scan, prepared a little each frame (about M.RESULTS_BUDGET ms) instead of all at once
-- when Scan results is opened: the scan's rows read, then the column asked for sorted (and the other way flipped
-- from it). One cache per house, kept for the session (M.resultCaches[house]); a new scan makes a new one, and
-- the older one's list stays on screen until the new one is ready. The work runs as a coroutine that yields
-- when the frame's time is spent, so it resumes where it stopped; after a full scan, and at login when Scan
-- results was the tab last used, it is prepared before anyone opens the view.
M.RESULTS_BUDGET = 4     -- ms of work a frame
M.RESULTS_CHUNK = 512    -- rows sorted at a time (table.sort), then merged
M.RESULTS_CHECK = 64     -- rows between two looks at the clock
M.RESULTS_SYNC = false   -- true: all work at once (the box's tests; also what a job that failed twice falls back to)
M.resultCaches = {}      -- [house] = cache
M.resultsBuilds = 0      -- caches made (the tests count them)
local RQ, rframe = {}, nil
local function MS() return ns.Util.MS() end
local function LName(e)
	local l = e.lname
	if l == nil and e.name then l = e.name:lower() e.lname = l end
	return l
end
M.LName = LName

-- the house's cache for its last full scan: made (empty) when there is a new scan; { key, house, all, byId, orders,
-- desc, want, wanted, on, prev }. prev: the older scan's cache while this one is not ready (its list stays shown)
function M.ResultsFor(house)
	local m = S().Market(house)
	local _, at = S().LastScan(house, "full")
	local key = ("%s:%d:%s"):format(house, m and m.scans and #m.scans or 0, tostring(at or ""))
	local old = M.resultCaches[house]
	if old and old.key == key then return old end
	local prev
	if old then
		old.dead = true
		prev = next(old.orders) and old or old.prev
		old.prev = nil
	end
	local C = { key = key, house = house, all = {}, byId = {}, orders = {}, desc = {}, want = {}, wanted = {}, on = {}, prev = prev }
	M.resultCaches[house] = C
	M.resultsBuilds = M.resultsBuilds + 1
	return C
end
-- every house's cache dropped (a cold start: the tests; the caches are made again when asked for)
function M.ResultsDrop()
	for h, C in pairs(M.resultCaches) do C.dead = true M.resultCaches[h] = nil end
	RQ = {}
	if rframe then rframe:Hide() end
end

-- a row's 7-day change, worked out once a scan (nil: none)
function M.ResultChange(C, e)
	if not e then return nil end
	if not e.changed then e.change, e.changed = M.Change(C and C.house or M.House(), e.id), true end
	return e.change
end

-- the job (a coroutine body): read the rows, then each column asked for. Check() yields when the time is spent.
-- (1.2.83) an item's name for Scan results: C_Item.GetItemNameByID (no link string made per row), else GetItemInfo
-- (V.ItemData), else the name the scans remembered (I.KnownName)
function M.RowName(id)
	local NameOf = C_Item and C_Item.GetItemNameByID
	if NameOf then
		local okn, nm = pcall(NameOf, id)
		if okn and type(nm) == "string" and nm ~= "" then return nm end
	end
	local n = V.ItemData(id)
	if n then return n end
	n = I.KnownName and I.KnownName(id)
	if type(n) == "string" and n ~= "" then return n end
	return nil
end

local function ReadRows(C, Check)
	local m = S().Market(C.house)
	local cur = m and m.cur or {}
	local ids = {}
	for id in pairs(cur) do ids[#ids + 1] = id end
	C.phase, C.n, C.total = "read", 0, #ids
	local all, byId, every = C.all, C.byId, M.RESULTS_CHECK
	local RowName = M.RowName
	for i = 1, #ids do
		local id = ids[i]
		local s = cur[id]
		if type(s) == "string" then
			-- (S.Cur's line, read straight into the row: no table for it). (1.2.83) a quick-only line ("q") is left out;
			-- a full-scan member a quick scan updated (",q") is in, with the quick min and units
			local min, units, auctions, _, kind = S().ParseCur(s)
			if min and kind ~= "quick" then
				local e = { id = id, name = RowName(id), min = min, units = units, auctions = tonumber(auctions) or 0 }
				all[#all + 1] = e
				byId[id] = e
			end
		end
		if i % every == 0 then C.n = i Check() end
	end
	C.n = #ids
	C.read = true
end
local function SortColumn(C, key, Check)
	local col = ColOf(M.COLS.results, key)
	if not col then return end
	local gen = C.nameGen
	local all, n, every = C.all, #C.all, M.RESULTS_CHECK
	-- the column's value of every row (7-day change: worked out here, a little each frame)
	C.phase, C.n, C.total = "values", 0, n
	local v = {}
	for i = 1, n do
		local e = all[i]
		if key == "change" then M.ResultChange(C, e) end
		v[e] = col.value(e)
		if i % every == 0 then C.n = i Check() end
	end
	-- runs sorted by table.sort, then merged
	C.phase, C.n = "sort", 0
	local less = M.SortLess(v, false)
	local runs, size = {}, M.RESULTS_CHUNK
	local i = 1
	while i <= n do
		local part, k = {}, 0
		for j = i, math.min(n, i + size - 1) do k = k + 1 part[k] = all[j] end
		table.sort(part, less)
		runs[#runs + 1] = part
		i = i + size
		C.n = math.min(n, i - 1)
		Check()
	end
	while #runs > 1 do
		local nxt = {}
		for r = 1, #runs, 2 do
			local a, b = runs[r], runs[r + 1]
			if not b then nxt[#nxt + 1] = a
			else
				local out, ia, ib, na, nb, k = {}, 1, 1, #a, #b, 0
				while ia <= na and ib <= nb do
					local x, y = a[ia], b[ib]
					k = k + 1
					if less(y, x) then out[k] = y ib = ib + 1 else out[k] = x ia = ia + 1 end
					if k % 256 == 0 then Check() end
				end
				while ia <= na do k = k + 1 out[k] = a[ia] ia = ia + 1 end
				while ib <= nb do k = k + 1 out[k] = b[ib] ib = ib + 1 end
				nxt[#nxt + 1] = out
				Check()
			end
		end
		runs = nxt
	end
	local asc = runs[1] or {}
	-- the other way: the groups of equal values in reverse, each group's own order kept, empty last (M.Flip's)
	local vals, last = {}, 0
	for k = 1, n do vals[k] = v[asc[k]] if vals[k] ~= nil then last = k end if k % every == 0 then Check() end end
	local flip, k = {}, last
	while k >= 1 do
		local j = k
		while j > 1 and vals[j - 1] == vals[k] do j = j - 1 end
		for q = j, k do flip[#flip + 1] = asc[q] end
		k = j - 1
		Check()
	end
	for q = last + 1, n do flip[#flip + 1] = asc[q] end
	C.orders[key], C.desc[key] = asc, flip
	C.sorts = (C.sorts or 0) + 1
	-- (names that came in while it ran: sorted again when next asked for; this order serves meanwhile)
	if key == "name" and C.nameGen ~= gen then C.nameStale = true end
end
local function Job(C)
	local function Check() if MS() >= C.deadline then coroutine.yield() end end
	if not C.read then ReadRows(C, Check) end
	while C.want[1] do
		local key = table.remove(C.want, 1)
		SortColumn(C, key, Check)
		C.wanted[key] = nil
	end
	C.phase = nil
end

local function Fire(C, done)
	for f, fn in pairs(C.on) do
		local ok, err = pcall(fn, C, done)
		if not ok and geterrorhandler then geterrorhandler()(err) end
	end
end
local function Dequeue(C)
	for i = #RQ, 1, -1 do if RQ[i] == C then table.remove(RQ, i) end end
	C.queued = nil
end
-- one resume of C's job; true when it has finished all it was asked for
local function Step(C)
	if not C.co or coroutine.status(C.co) == "dead" then C.co = coroutine.create(function() Job(C) end) end
	local ok, err = coroutine.resume(C.co)
	if not ok then
		C.co, C.failures = nil, (C.failures or 0) + 1
		C.want, C.wanted = {}, {}
		if C.failures >= 2 then C.broken = true end
		Dequeue(C)
		if geterrorhandler then geterrorhandler()(err) end
		return true, err
	end
	if coroutine.status(C.co) == "dead" then
		C.co, C.prev = nil, nil
		Dequeue(C)
		return true
	end
	return false
end

-- the frames' share: runs from an OnUpdate on a frame that is shown only while there is work
function M.ResultsPump(budget)
	local deadline = MS() + (budget or M.RESULTS_BUDGET)
	while RQ[1] do
		local C = RQ[1]
		if C.dead or M.resultCaches[C.house] ~= C then Dequeue(C)
		else
			C.deadline = deadline
			local finished, err = Step(C)
			if not err then Fire(C, finished) end   -- (a failed job is reported once; the view is drawn again by its next ask)
			if not finished and MS() >= deadline then break end
		end
		if MS() >= deadline then break end
	end
	if not RQ[1] and rframe then rframe:Hide() end
end
local function Enqueue(C)
	if C.queued then return end
	C.queued = true
	RQ[#RQ + 1] = C
	if not rframe then
		rframe = CreateFrame("Frame")
		rframe:SetScript("OnUpdate", function() M.ResultsPump() end)
	end
	rframe:Show()
end
function M.ResultsDriver() return rframe end   -- (the tests)
-- C's work all done now (the tests; a job that failed twice)
function M.ResultsFinish(C)
	C.deadline = math.huge
	local guard = 0
	while C.want[1] or (C.co and coroutine.status(C.co) ~= "dead") or not C.read do
		guard = guard + 1
		if guard > 100 then break end
		local finished, err = Step(C)
		if err then error(err, 0) end
		if finished and not C.want[1] and C.read then break end
	end
	Dequeue(C)
	C.prev = nil
	if not RQ[1] and rframe then rframe:Hide() end
	Fire(C, true)
end
-- ask for column key's order (and the other way's); queued, or done now when M.RESULTS_SYNC
function M.ResultsWant(C, key, force)
	if C.dead then return end
	if C.orders[key] and not force then return end
	if not C.wanted[key] then
		C.wanted[key] = true
		C.want[#C.want + 1] = key
	end
	if M.RESULTS_SYNC or C.broken then M.ResultsFinish(C) else Enqueue(C) end
end
-- the order for column key, either way, if it is ready (else nil: asked for, a callback fires when it is in)
function M.ResultsGet(C, key, desc)
	if key == "name" and C.nameStale and C.orders.name then
		C.nameStale = nil
		if M.RESULTS_SYNC or C.broken then C.orders.name, C.desc.name = nil, nil end
		M.ResultsWant(C, key, true)
	end
	if not C.orders[key] then M.ResultsWant(C, key) end
	if not C.orders[key] then return nil end
	return desc and C.desc[key] or C.orders[key]
end
-- (the box's tests, and any caller that needs it now) a column's order, made now if need be
function M.ResultsOrder(C, key, desc)
	if not C.orders[key] then M.ResultsWant(C, key) if not C.orders[key] then M.ResultsFinish(C) end end
	return desc and C.desc[key] or C.orders[key]
end
-- the older scan's list for column key, while the new one is prepared (nil: there is none)
function M.ResultsStale(C, key, desc)
	local p = C.prev
	if p and p.orders[key] then return desc and p.desc[key] or p.orders[key] end
end
-- a name arrived: on its row; the name order made again when next asked
function M.ResultsName(C, id)
	local e = C.byId[id]
	if not e then return end
	e.name, e.lname = M.RowName(id), nil
	C.nameGen = (C.nameGen or 0) + 1
	C.nameStale = true
end
-- prepared before anyone opens the view: after a full scan (and a quick one, once the view has been used this
-- session), and at login when Scan results was the tab last used
function M.ResultsPrepare(house)
	house = house or M.House()
	local m = S().Market(house)
	if not (m and next(m.cur or {})) then return end
	local C = M.ResultsFor(house)
	M.ResultsWant(C, (M.GetSort("results")))
	return C
end
function M.ResultsAfterScan(house, kind)
	if kind == "full" or M.resultCaches[house] then return M.ResultsPrepare(house) end
end
function M.ResultsAtLogin()
	if I.S and I.S.marketSub == "results" then return M.ResultsPrepare() end
end

local function BuildResults(f, page)
	f.search = V.EditBox(f, 200)
	f.search:SetPoint("TOPLEFT", 8, -4)
	f.search:SetScript("OnTextChanged", function() f.offset = 0 f.dirty = true f.Refresh() end)
	f.searchHint = Text(f, 10, GREY)
	f.searchHint:SetPoint("LEFT", f.search, "RIGHT", 8, 0)
	f.searchHint:SetText(L["search by name"])
	if ns.LinkBox then ns.LinkBox(f.search, M.TakeName) end   -- (v0.4.2.1: shift-click an item: its name searched)
	-- (v0.4.2.6) the sort buttons are the column headers, each over its own column (M.COLS.results; they were a
	-- row of equal buttons, off their columns); the price's reads Lowest, or Highest sorted high to low
	f.head = M.Headers(f, -30, "results", function() f.offset = 0 f.dirty = true f.Refresh() end)
	f.sortButtons = f.head.buttons
	local item = M.COLS.results[1]
	local top = 30 + f.head.h + 6
	Paged(f, page, top, function(i)
		local r = CreateFrame("Frame", nil, f)
		r:SetSize(M.ROW_W.results, 24)
		r:SetPoint("TOPLEFT", M.LIST_X, -top - (i - 1) * M.ROW_H)
		r.cell = V.ItemCell(r, item.w)
		r.cell:SetPoint("LEFT", item.x, 0)
		r.cell.onClick = function(id) M.ShowHistory(page, id) end
		r.cells = M.Cells(r, "results")
		for k, fs in pairs(r.cells) do r[k] = fs end   -- (r.min, r.units, r.auctions, r.change)
		r:Hide()
		return r
	end)
	f.count = Text(f, 11, GREY)
	f.count:SetPoint("BOTTOMLEFT", 8, 6)
	-- (1.2.0 / 1.2.82) one scan read once into the house's cache (M.ResultsFor), each column's order sorted once, the
	-- other way flipped from it; a search filters that order; names asked for once a scan, each arrival taken into
	-- the cache alone. (1.2.82) The cache and the order are prepared a little each frame (M.ResultsGet): until the
	-- order is ready the view keeps the list it had (the older scan's, or the one before the sort changed), or is empty;
	-- a note says how far it is, and the view is drawn again when it is in.
	f.prepNote = Text(f, 11, GREY)
	f.prepNote:SetPoint("TOPRIGHT", -8, -6)
	f.prepNote:SetJustifyH("RIGHT")
	f.prepNote:Hide()
	local function Prep(C)
		if f.preparing and C == f.cache then
			if f.loadNote and f.loadNote:IsShown() then f.prepNote:Hide() return end   -- (the names' note has this place)
			f.prepNote:SetText((C.total and C.total > 0) and L["Preparing Scan results... %d of %d"]:format(C.n or 0, C.total) or L["Preparing Scan results..."])
			f.prepNote:Show()
		end
	end
	function f.OnJob(C, done)
		if C ~= f.cache or f.inBuild then return end   -- (a job finished inside Build: Build goes on itself)
		if not done then Prep(C) return end
		f.dirty = true
		if f:IsVisible() and page.current == f.view then f.Redraw() end
	end
	function f.Build()
		f.inBuild = true
		local house = M.House()
		local C = M.ResultsFor(house)
		if f.cache ~= C then f.cache = C f.cacheBuilds = (f.cacheBuilds or 0) + 1 end
		C.on[f] = f.OnJob
		local key, desc = M.GetSort("results")
		local order = M.ResultsGet(C, key, desc)
		f.preparing = order == nil
		local base = order
		if order then f.order, f.orderHouse = order, house
		else base = (f.orderHouse == house and f.order) or M.ResultsStale(C, key, desc) end
		local q = (f.search:GetText() or ""):lower()
		local list
		if q == "" then list = base or {}
		else
			list = {}
			for _, e in ipairs(base or {}) do
				local ln = M.LName(e)
				if ln and ln:find(q, 1, true) then list[#list + 1] = e end
			end
		end
		if (M.NeedsData("results") or q ~= "") and C.read and not C.fetched then
			C.fetched = true
			local ids = {}
			for _, e in ipairs(C.all) do if not e.name then ids[#ids + 1] = e.id end end
			M.Fetch(f, ids, function() f.dirty = true f.Refresh(true) end, -6, function(id) M.ResultsName(C, id) end)
		end
		f.list, f.house = list, house
		f.inBuild = nil
	end
	function f.Refresh(keep)
		local house = M.House()
		local m = S().Market(house)
		local key = ("%s:%d:%s:%s:%s"):format(house, m and #m.scans or 0, f.search:GetText() or "", M.SortTag("results"), "")
		if not f.list or (not keep and key ~= f.key) or f.dirty then
			if key ~= f.key then f.offset = 0 end   -- (another house, search, sort or scan: page 1)
			f.Build() f.key, f.dirty = key, nil
		end
		f.Clamp()
		local list, shown = f.list, {}
		local skey, sdesc = M.GetSort("results")
		f.head.Update({ min = (skey == "min" and sdesc) and L["Highest"] or L["Lowest"] })
		for i, r in ipairs(f.rows) do
			local e = i <= f.per and list[f.offset + i]
			if e then
				r.cell:SetItem(e.id, M.Lines)
				r.min:SetText(e.min > 0 and S().Money(e.min) or L["bid only"])
				r.units:SetText(tostring(e.units))
				r.auctions:SetText(tostring(e.auctions))
				local ch = M.ResultChange(f.cache, e)
				r.change:SetText(Pct(ch))
				r.change:SetTextColor(unpack(not ch and GREY or ch > 0 and GREEN or ch < 0 and RED or GREY))
				shown[#shown + 1] = e.id
				r:Show()
			else
				r.cell:SetItem(nil)
				r:Hide()
			end
		end
		local sc, at = S().LastScan(f.house, "full")
		f.prepNote:SetShown(f.preparing and true or false)
		if f.preparing then Prep(f.cache) end
		f.count:SetText(#list == 0 and f.preparing and "" or #list == 0 and L["No full scan of this house yet."]
			or L["%d items (showing %d-%d). Full scan %s, %d auctions."]:format(#list, f.offset + 1, math.min(#list, f.offset + f.per), S().Age(at), sc and sc.n or 0))
		f.UpdatePager()
		return shown
	end
end

--------------------------------------------------------------------------------
-- Craft (v0.4.1, v0.4.1.1): every priced craft of a profession by profit at the house shown (Craft.lua works it
-- out), paged like My items; a dropdown of all the professions (yours starred, first); Crafts | Harvest on the
-- gathering ones. Built once (rows made by Paged as the view first needs them); a resize lays out only its own
-- rows (Paged's guarded OnSizeChanged); nothing asks a size while building.
--------------------------------------------------------------------------------

M.PROF_MAX = 16
M.CRAFT_TOP = 150          -- (the rows start here; the status above may take two lines)
M.CRAFT_STRIPS = 18        -- (a second line under the rows: Can't price and Not listed each have one)
M.OWNED = { { "market", L["Market"] }, { "free", L["Owned"] } }   -- (1.0.1: "Owned free" is Owned; Owned: vendor gone)
-- Craft's status line, short enough for one line (v0.4.2.7)
function M.CraftStatus(name, recipes, live, priced, cut, age, unknown, skipped)
	local t = L["%s: %d recipes (%s), %d priced; %d%% AH cut; scan %s"]:format(name, recipes, live and L["live"] or L["client data"],
		priced, math.floor(cut * 100 + 0.5), age)
	if (unknown or 0) > 0 then t = t .. L["; %d not loaded"]:format(unknown) end
	if (skipped or 0) > 0 then t = t .. L["; %d skipped"]:format(skipped) end
	return t .. "."
end
M.CRAFT_W = 920            -- (1.2.73: room for Best; harvest stays 800. v0.4.2.7 was 800, then 706)
M.COUNT_GAP, M.INVEST_W, M.INVEST_Y = 14, 100, -53   -- (1.2.6: the Count dropdown after Per stack; the Invest Amount box on the Reagents row)
local STAR = "|cffffd100*|r"

local function BuildCraft(f, page)
	local C = I.Craft
	f.status = Text(f, 11, GREY)
	f.status:SetPoint("TOPLEFT", 8, -2)
	f.status:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.status:SetJustifyH("LEFT")
	f.status:SetJustifyV("TOP")
	f.status:SetHeight(26)
	if f.status.SetMaxLines then f.status:SetMaxLines(2) end   -- (two lines at most: never over the controls)
	-- the profession: a dropdown (v0.4.1.1; was a row of buttons)
	f.drop = V.Button(f, "", 230, 20)
	f.drop:SetPoint("TOPLEFT", 8, -30)
	local menu = CreateFrame("Frame", nil, f.drop, "BackdropTemplate")
	menu:SetPoint("TOPLEFT", f.drop, "BOTTOMLEFT", 0, -2)
	menu:SetWidth(230)
	menu:SetFrameStrata("DIALOG")
	if ns.Style then ns.Style.Dropdown(f.drop, menu, 230, 20) else T.Skin(menu, 0.98) end   -- (v0.4.2: the look's dropdown)
	menu:EnableMouse(true)
	menu.items = {}
	for i = 1, M.PROF_MAX do
		local it = V.Button(menu, "", 222, 20, function(self)
			menu:Hide()
			M.craftProf = self.prof
			page:Refresh()
		end, "item")
		it:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22)
		it:Hide()
		menu.items[i] = it
	end
	menu:Hide()
	f.menu = menu
	f:HookScript("OnHide", function() menu:Hide() end)   -- (another view, the window closed: the menu goes too)
	function f.FillMenu()
		local profs = f.profs or {}
		for i, it in ipairs(menu.items) do
			local p = profs[i]
			it.prof = p and p.key
			if p then
				it.text:SetText((p.key == M.craftProf and "> " or "") .. (p.mine and STAR .. " " or "") .. p.name
					.. (p.secondary and " |cff999999" .. L["(secondary)"] .. "|r" or ""))
				it:Show()
			else
				it:Hide()
			end
		end
		menu:SetHeight(8 + math.min(#profs, M.PROF_MAX) * 22)
	end
	f.drop:SetScript("OnClick", function()
		if menu:IsShown() then menu:Hide() else f.FillMenu() menu:Show() end
	end)
	-- Crafts | Harvest (Herbalism, Mining, Skinning, Fishing)
	f.modeCrafts = V.Button(f, L["Crafts"], 70, 20, function() M.craftMode = "crafts" f.offset = 0 page:Refresh() end)
	f.modeCrafts:SetPoint("TOPLEFT", 246, -30)
	f.modeHarvest = V.Button(f, L["Harvest"], 70, 20, function() M.craftMode = "harvest" f.offset = 0 page:Refresh() end)
	f.modeHarvest:SetPoint("TOPLEFT", 320, -30)
	f.owned = V.Radio(f, L["Reagents:"], M.OWNED, function() return I.S.craftOwned or "market" end,
		function(v) I.S.craftOwned = v page:Refresh() end)
	f.owned:SetPoint("TOPLEFT", 8, -54)
	-- (v0.4.2.1) the second row, Show:, its boxes in the same columns as Reagents' (measured: no label over a box)
	f.showRow = CreateFrame("Frame", nil, f)
	f.showRow:SetSize(560, 18)
	f.showRow:SetPoint("TOPLEFT", 8, -76)
	f.showTitle = Text(f.showRow, 12)
	f.showTitle:SetPoint("LEFT")
	f.showTitle:SetText(L["Show:"])
	f.known = V.Check(f.showRow, L["Known only"], function() return I.S.craftKnownOnly end, function(v) I.S.craftKnownOnly = v page:Refresh() end)
	-- (1.2.6 / 1.2.71 / 1.2.72) Per stack on: Craft Total = 20 items after the cut (Market also less cost); off: the Can Make column
	f.perStack = V.Check(f.showRow, L["Per stack"], function() return I.S.craftPerStack end, function(v) I.S.craftPerStack = v and true or false f.offset = 0 page:Refresh() end)
	-- (1.2.76) Incl. owned, next to Per stack: off (default): Can Make is Can make only; on: Own + Can make, as before
	f.inclOwned = V.Check(f.showRow, L["Incl. owned"], function() return I.S.craftInclOwned and true or false end, function(v)
		I.S.craftInclOwned = v and true or false
		f.offset = 0
		page:Refresh()
	end)
	V.Grid({
		{ frame = f.owned, title = f.owned.title, boxes = f.owned.boxes },
		{ frame = f.showRow, title = f.showTitle, boxes = { f.known, f.perStack, f.inclOwned } },
	}, M.FilterStart(f))
	-- (v0.4.2.8) Count: None | Bags only | Bags + bank, a dropdown (Craft's own setting); (1.2.6 / 1.2.76) on the Show row after
	-- Incl. owned (next to Per stack; its label measured)
	f.countDrop = DropMenu(f, 200, #M.COUNTS, function(v) I.S.craftCount = v f.offset = 0 page:Refresh() end)
	f.countX = math.ceil(f.inclOwned.col + 16 + 6 + (f.inclOwned.labelW or 0) + M.COUNT_GAP)
	f.countDrop:SetPoint("LEFT", f.showRow, "LEFT", f.countX, 0)
	f.countDrop:SetPoint("TOP", f.showRow, "TOP", 0, 1)
	local function CountEntries() local out = {} for i, x in ipairs(M.COUNTS) do out[i] = { x[1], L[x[2]] } end return out end
	function f.countDrop.Open() if f.countDrop.locked then return end f.countDrop.Fill(CountEntries(), M.CraftCount()) f.countDrop.menu:Show() end
	f.count = f.countDrop
	function f.count.Update()
		-- (v0.4.2.9) Reagents = Market: greyed, None (the choice kept for the Owned modes)
		local locked = M.CountLocked()
		f.countDrop.locked = locked
		if locked and f.countDrop.menu:IsShown() then f.countDrop.menu:Hide() end
		if f.countDrop.EnableMouse then f.countDrop:EnableMouse(not locked) end
		f.countDrop:SetAlpha(locked and 0.45 or 1)
		local c = M.CountNow()
		for _, x in ipairs(M.COUNTS) do if x[1] == c then f.countDrop.text:SetText(L["Count: %s"]:format(L[x[2]])) end end
	end
	-- (v0.4.2.8) Invest Amount: one box for every row, live as you type (this session only); (1.2.6) on the Reagents
	-- row, its right edge at the Total column's (what it changes), its title before it: f.PlaceInvest after a relayout
	f.investTitle = Text(f, 12)
	f.investTitle:SetText(L["Invest Amount:"])
	f.invest = V.EditBox(f, M.INVEST_W)
	function f.PlaceInvest()
		local tc = ColOf(M.COLS.craft, "total")   -- (1.2.7: Total's, not the last column's: Add SL is after it)
		local right = M.LIST_X + tc.x + tc.w
		f.investRight = right
		f.invest:ClearAllPoints()
		f.invest:SetPoint("TOPLEFT", f, "TOPLEFT", right - M.INVEST_W, M.INVEST_Y)
		f.investTitle:ClearAllPoints()
		f.investTitle:SetPoint("RIGHT", f.invest, "LEFT", -6, 0)
	end
	f.PlaceInvest()
	f.investHint = Text(f.invest, 10, GREY)
	f.investHint:SetPoint("LEFT", 8, 0)
	f.investHint:SetText(L["e.g. 50g"])
	local InvestSoon = V.Debounce(function() return M.INVEST_WAIT end, function()
		local amount = M.ParseMoney(f.invest:GetText() or "")
		if amount ~= M.investAmount then M.investAmount = amount page:Refresh() end
	end)
	f.invest:SetScript("OnTextChanged", function(box)
		f.investHint:SetShown((box:GetText() or "") == "")
		InvestSoon()
	end)
	-- (Harvest: Reagents greyed, it's for crafts only)
	f.ownedNote = Text(f, 10, GREY)
	f.ownedNote:SetPoint("LEFT", f.owned, "LEFT", (f.owned.right or 380) + 8, 0)
	f.ownedNote:SetText(L["(crafts only)"])
	f.ownedNote:Hide()
	-- (v0.4.2.1) a name filter: this profession's crafts (or harvest) whose item's name has it; shift-click an item: its name
	-- (1.2.27) Crafts: every word typed, in the item's name or a required reagent's (M.NameFilter); the list redrawn
	-- 0.3 s after the last key (the Shopping List's wait, V.Debounce); (1.2.28) that with All ticked, the name alone
	-- (one phrase, as before 1.2.27) with Item Name (f.searchIn)
	f.filter = V.EditBox(f, 150)
	f.filter:SetPoint("TOPLEFT", 400, -29)
	f.filterHint = Text(f.filter, 10, GREY)
	f.filterHint:SetPoint("LEFT", 8, 0)
	f.filterHint:SetText(L["name or reagent"])
	-- (1.2.28) All | Item Name: one always ticked (V.Radio), kept (I.S.craftSearch); Crafts only (hidden in Harvest)
	f.searchIn = V.Radio(f, "", M.SEARCH_IN, M.SearchIn, function(v) I.S.craftSearch = v f.offset = 0 page:Refresh() end, 0)
	f.searchIn:SetWidth(f.searchIn.right)
	f.searchIn:SetPoint("LEFT", f.filter, "RIGHT", 10, 0)
	f.filterCount = Text(f, 10, GREY)
	function f.PlaceCount(crafts)   -- after the boxes' last label (Crafts), after the search box (Harvest)
		local last = f.searchIn.boxes[#f.searchIn.boxes]
		f.filterCount:ClearAllPoints()
		if crafts then f.filterCount:SetPoint("LEFT", last.label, "RIGHT", 10, 0)
		else f.filterCount:SetPoint("LEFT", f.filter, "RIGHT", 8, 0) end
	end
	f.PlaceCount(true)
	local FilterSoon = V.Debounce(function() return V.SEARCH_DELAY end, function() if f.Redraw then f.Redraw() end end)
	f.filter:SetScript("OnTextChanged", function(box)
		f.filterHint:SetShown((box:GetText() or "") == "")
		FilterSoon()
	end)
	if ns.LinkBox then ns.LinkBox(f.filter, M.TakeName) end
	-- the two header strips (v0.4.2.6: buttons that sort, from M.COLS.craft and M.COLS.harvest, the rows' own)
	local function Resort() f.offset = 0 page:Refresh() end
	f.head = { craftStrip = M.Headers(f, -98, "craft", Resort), harvestStrip = M.Headers(f, -98, "harvest", Resort) }
	M.CRAFT_TOP = 98 + math.max(f.head.craftStrip.h, f.head.harvestStrip.h) + 2
	f.head.craft, f.head.harvest = f.head.craftStrip.buttons, f.head.harvestStrip.buttons
	f.PlaceInvest()   -- (the columns as fitted)
	Paged(f, page, M.CRAFT_TOP + M.CRAFT_STRIPS, function(i)
		local r = CreateFrame("Frame", nil, f)
		r:SetSize(M.CRAFT_W, 24)
		r:SetPoint("TOPLEFT", M.LIST_X, -M.CRAFT_TOP - (i - 1) * M.ROW_H)
		r.cell = V.ItemCell(r, M.COLS.craft[1].w)
		r.cell:SetPoint("LEFT", M.COLS.craft[1].x, 0)
		r.cell.onClick = function(id) M.ShowHistory(page, id) end
		r.Lines = function()
			if not r.e then return {} end
			local out = C.Lines(r.e, r.house, M.SearchIn() == "all" and M.ReagentHit(f.filter:GetText()) or nil) or {}   -- (1.2.27: the reagents the filter matched, marked)
			if M.PerStack() then out[#out + 1] = M.CraftStackLine(r.e) end   -- (1.2.70: 20 items of Sell at)
			out[#out + 1] = L["Can Make/Own: "] .. M.CanOwnLine(r.e)   -- (1.2.6)
			for _, line in ipairs(M.CraftBestLines(r.e)) do out[#out + 1] = line end   -- (1.2.73)
			return out
		end
		r.craft = M.Cells(r, "craft")
		for k, fs in pairs(r.craft) do r[k] = fs end   -- (r.cost, r.sell, r.each, r.margin, r.listed, r.can, r.total, r.best)
		-- (1.2.6) Can Make/Own's number: hover for Own N + Can make M
		r.canHit = CreateFrame("Frame", nil, r)
		r.canHit:SetAllPoints(r.can)
		if r.canHit.EnableMouse then r.canHit:EnableMouse(true) end
		V.Tip(r.canHit, L["Can Make/Own"], function() return r.e and M.CanOwnLine(r.e) or "" end)
		r.harvest = M.Cells(r, "harvest")
		-- (1.2.7) Add SL: a + that adds this row's item to a shopping list (the list chooser)
		r.addsl = V.Button(r, "+", M.ADD_W, 18, function(self) if r.addID then V.ChooseList(self, r.addID) end end)
		V.Tip(r.addsl, L["Add SL"], function() return r.addID and L["Add %s to a shopping list: choose which (or New list...). Adds 1."]:format(I.ItemName(r.addID)) or "" end)
		r:Hide()
		return r
	end)
	f.pager:ClearAllPoints()
	f.pager:SetPoint("BOTTOMLEFT", 8, 44)   -- (above the two strips)
	f.missing = Text(f, 11, GREY)
	f.missing:SetPoint("BOTTOMLEFT", 8, 24)
	f.missing:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.missing:SetJustifyH("LEFT")
	f.unlisted = Text(f, 11, GREY)
	f.unlisted:SetPoint("BOTTOMLEFT", 8, 6)
	f.unlisted:SetPoint("RIGHT", f, "RIGHT", -8, 0)
	f.unlisted:SetJustifyH("LEFT")
	local function Names(list, field, most)
		local out, seen = {}, {}
		for _, e in ipairs(list) do
			for _, id in ipairs(field == "missing" and e.missing or { e.out }) do
				if not seen[id] then seen[id] = true out[#out + 1] = V.ItemData(id) or L["Item #%d"]:format(id) end
			end
		end
		local n = #out
		while #out > most do table.remove(out) end
		return table.concat(out, ", ") .. (n > most and L[", and %d more"]:format(n - most) or "")
	end
	local function Mode(mode)
		local crafts = mode == "crafts"
		f.head.craftStrip:SetShown(crafts)
		f.head.harvestStrip:SetShown(not crafts)
		local item = M.COLS[crafts and "craft" or "harvest"][1]
		for _, r in ipairs(f.rows) do
			for _, fs in pairs(r.craft) do fs:SetShown(crafts) end
			for _, fs in pairs(r.harvest) do fs:SetShown(not crafts) end
			r.cell:SetWidth(item.w)
			M.PlaceAdd(r, crafts and "craft" or "harvest")
		end
		-- (v0.4.2.6) the same filters in Harvest: Reagents greyed there (crafts only); Known only and Count work
		f.owned:SetAlpha(crafts and 1 or 0.45)
		for _, box in ipairs(f.owned.boxes) do if box.EnableMouse then box:EnableMouse(crafts) end end
		f.ownedNote:SetShown(not crafts)
		-- (1.2.28) All | Item Name: Crafts only; the hint says where the search looks
		f.searchIn:SetShown(crafts) f.searchIn.Update() f.PlaceCount(crafts)
		f.filterHint:SetText((crafts and M.SearchIn() == "all") and L["name or reagent"] or L["item name"])
		-- (v0.4.2.9) the Invest Amount is for crafts: greyed and off in Harvest; (1.0.1) and with Owned (what's typed is kept)
		local on = M.InvestOn()
		f.investTitle:SetAlpha(on and 1 or 0.45) f.invest:SetAlpha(on and 1 or 0.45)
		if f.invest.EnableMouse then f.invest:EnableMouse(on) end
		if not on and f.invest.ClearFocus then f.invest:ClearFocus() end
		f.invest.off = not on
	end

	-- the list shown: another list (profession, house, scan, setting) starts on page 1
	-- (v0.4.2.6: a copy, sorted by sortList's column: the ranking and its cache stay as they are)
	local function SetList(list, key, field, sortList, partsField)
		local q = ns.Util.Trim(f.filter:GetText()):lower()
		local all = list
		local nameless
		list, nameless = M.NameFilter(all, field, q, partsField)
		f.filterCount:SetText(q ~= "" and L["%d of %d"]:format(#list, #all) or "")
		M.SortList(list, sortList)
		local ids = {}
		-- (1.2.6) Per stack: every item's stack size (the game's item data), asked for; redrawn as they come
		if M.NeedsData(sortList) or M.PerStack() then for _, e in ipairs(list) do ids[#ids + 1] = e[field] end end
		for _, id in ipairs(nameless) do ids[#ids + 1] = id end   -- (1.2.26: names not in yet, asked for: matched once in)
		M.Fetch(f, ids, function() page:Refresh(true) end, -34)
		key = key .. "|" .. q .. "|" .. tostring(partsField) .. "|" .. M.SortTag(sortList)
		if key ~= f.listKey then f.offset, f.listKey = 0, key end
		f.list = list
		f.Clamp()
	end
	local function Clear()
		f.list = {}
		for _, r in ipairs(f.rows) do r.e = nil r.cell:SetItem(nil) r:Hide() end
		f.missing:SetText("") f.unlisted:SetText("")
		f.UpdatePager()
	end
	local function Money(v) return v and S().Money(v) or "-" end
	local function Signed(fs, v)
		if not v then fs:SetText("-") fs._loss = nil fs:SetTextColor(unpack(GREY)) return end
		fs:SetText((v < 0 and "-" or "") .. S().Money(math.abs(v)))
		fs._loss = v < 0 or nil
		fs:SetTextColor(unpack(v >= 0 and GREEN or RED))
	end
	-- (1.2.6) Total: per stack (blank while the item's size isn't in), else as before
	local function StackCell(fs, each, id, total)
		if not M.PerStack() then return Signed(fs, total) end
		if not each then return Signed(fs, nil) end
		local n = M.Stack(id)
		if not n then fs:SetText("") fs._loss = nil return end
		Signed(fs, each * n)
	end
	function f.Refresh(keep)
		local house = M.House()
		f.owned.Update() f.known.Update() f.count.Update()
		-- (1.2.6 / 1.2.70) Craft: Total (stack), Cost and Profit (one craft); Harvest: only Total (stack)
		local craftLabs = { can = M.CanLabel() }
		if M.PerStack() then craftLabs.total, craftLabs.cost, craftLabs.each = L["Total (stack)"], L["Cost"], L["Profit"] end
		f.head.craftStrip.Update(craftLabs)
		f.head.harvestStrip.Update(M.PerStack() and { total = L["Total (stack)"] } or nil)
		if f.perStack then f.perStack.Update() end
		if f.inclOwned then f.inclOwned.Update() end
		local profs = C.Professions()
		f.profs = profs
		if #profs == 0 then
			Clear()
			f.drop.text:SetText(L["Profession"] .. (ns.Style and "" or "  v"))
			f.modeCrafts:Hide() f.modeHarvest:Hide()
			f.status:SetText(L["No recipes yet: open a profession window once (any character); Valhalla reads its whole list for every character."])
			return {}
		end
		local p
		for _, q in ipairs(profs) do if q.key == M.craftProf then p = q end end
		p = p or profs[1]
		M.craftProf = p.key
		f.drop.text:SetText((p.mine and STAR .. " " or "") .. p.name .. (ns.Style and "" or "  v"))   -- (v0.4.2: the look's arrow says it)
		if f.menu:IsShown() then f.FillMenu() end
		local gather = C.GATHER[p.key] and C.GatherInfo(p.key)
		local mode = (gather and M.craftMode == "harvest") and "harvest" or "crafts"
		f.modeCrafts:SetShown(gather and true or false) f.modeHarvest:SetShown(gather and true or false)
		T.Skin(f.modeCrafts, 0.9, mode == "crafts" and GOLD or T.BRONZE)
		T.Skin(f.modeHarvest, 0.9, mode == "harvest" and GOLD or T.BRONZE)
		Mode(mode)
		local sc, at = S().LastScan(house, "full")
		if not sc then
			Clear()
			f.status:SetText(L["No full scan of %s yet: scan at its Auction House (the Scan button is on Valhalla's list beside it)."]:format(house))
			return {}
		end
		local bank = M.CountArg()   -- (v0.4.2.8: Craft's own Count; "none": nothing counted)
		local shown = {}
		if mode == "harvest" then
			local knownOnly = I.S.craftKnownOnly and true or false
			local h = C.Harvest(house, p.key, bank, knownOnly)
			local m = S().Market(house)
			SetList(h.list, ("harvest|%s|%s|%d|%s|%s"):format(house, tostring(p.key), m and #m.scans or 0, tostring(bank), tostring(knownOnly)), "id", "harvest")
			M.Relayout(f, f.head.harvestStrip, "harvest", "harvest", M.Samples(f.list, "harvest"))
			for i, r in ipairs(f.rows) do
				local e = i <= f.per and f.list[f.offset + i]
				r.e = nil
				if e then
					local c = r.harvest
					r.addID = e.id M.PlaceAdd(r, "harvest")   -- (1.2.7)
					r.cell.suffix = nil   -- (the craft rows' " xN")
					r.cell:SetItem(e.id, M.PerStack() and function(id) return M.StackTip(id, e.each) end or M.Lines)
					c.sell:SetText(Money(e.low))
					Signed(c.each, e.each)
					c.listed:SetText(e.low and tostring(e.units) or "-")
					c.have:SetText(tostring(e.have))
					StackCell(c.total, e.each, e.id, e.total)
					shown[#shown + 1] = e.id
					r:Show()
				else
					r.cell:SetItem(nil)
					r:Hide()
				end
			end
			f.missing:SetText("") f.unlisted:SetText("")
			-- (v0.4.2.7: one short line, never into the dropdown's row; what the columns mean: the Harvest button's tooltip)
			f.status:SetText(L["%s: %d %s%s, %d listed; %d%% AH cut; full scan %s."]:format(p.name, #h.list, h.label:lower(),
				knownOnly and L[" (%d above your skill hidden)"]:format(h.above) or "", h.listed, math.floor(S().Cut(house) * 100 + 0.5), S().Age(at)))
			f.UpdatePager()
			return shown
		end
		local opts = { owned = I.S.craftOwned or "market", bank = bank, knownOnly = I.S.craftKnownOnly and true or false }
		local res, done, of = C.Get(house, p.key, opts)
		if not res then
			Clear()
			f.status:SetText(L["%s: reading %d recipes... %d/%d"]:format(p.name, #p.ids, done or 0, of or #p.ids))
			return {}
		end
		SetList(res.list or res.rows, C.CacheKey(house, p.key, opts), "out", "craft", M.SearchIn() == "all" and "parts" or nil)
		if M.Relayout(f, f.head.craftStrip, "craft", "craft", M.Samples(f.list, "craft")) ~= false then f.PlaceInvest() end
		for i, r in ipairs(f.rows) do
			local e = i <= f.per and f.list[f.offset + i]
			r.e, r.house = e or nil, house
			if e then
				r.cell.suffix = I.Craft.MakesMark(e)   -- (1.2.32: " x2" when a craft makes more than 1)
				r.cell:SetItem(e.out, r.Lines)
				r.addID = e.out M.PlaceAdd(r, "craft")   -- (1.2.7)
				if M.PerStack() then   -- (1.2.70 / 1.2.71: one craft; Total = 20 items after the cut)
					r.cost:SetText(S().Money(e.cost))
					r.sell:SetText(Money(M.CraftSell(e)))
					Signed(r.each, e.profit)
				else
					r.cost:SetText(S().Money(e.costEach))
					r.sell:SetText(S().Money(e.sell))
					Signed(r.each, e.each)
				end
				r.margin:SetText(e.margin and ("%d%%"):format(math.floor(e.margin * 100 + 0.5)) or "-")
				r.listed:SetText(tostring(e.listed))
				r.can:SetText(tostring((M.CanOwn(e))))   -- (1.2.76: Can make only, or Own + Can make with Incl. owned)
			if r.canHit and r.canHit.tip then r.canHit.tip.title = M.CanLabel() end
				if M.PerStack() then Signed(r.total, M.CraftStackTotal(e)) else Signed(r.total, M.CraftCountTotal(e)) end   -- (1.2.72: off uses the Can Make/Own count)
				M.CraftBestCell(r.best, e)   -- (1.2.73)
				shown[#shown + 1] = e.out
				for _, part in ipairs(e.parts) do shown[#shown + 1] = part.id end
				r:Show()
			else
				r.cell:SetItem(nil)
				r:Hide()
			end
		end
		for _, e in ipairs(res.missing) do for _, id in ipairs(e.missing) do shown[#shown + 1] = id end end
		for _, e in ipairs(res.unlisted) do shown[#shown + 1] = e.out end
		f.missing:SetText(#res.missing > 0 and L["Can't price (%d): no price for %s."]:format(#res.missing, Names(res.missing, "missing", 4)) or "")
		f.unlisted:SetText(#res.unlisted > 0 and L["Not listed (%d): %s."]:format(#res.unlisted, Names(res.unlisted, "out", 4)) or "")
		-- (v0.4.2.7: kept to one line, above the profession dropdown)
		f.status:SetText(M.CraftStatus(p.name, #p.ids, p.source == "live", res.ranked or #f.list, S().Cut(house), S().Age(at), res.unknown, res.skipped))
		f.UpdatePager()
		return shown
	end
end

-- (v0.4.2.7) the filters' tooltips: every text in one place
M.TIPS = {
	all = { L["All"], L["Every item in your last full scan."] },
	crafted = { L["Crafted"], L["Only items a profession makes."] },
	harvested = { L["Harvested"], L["Only herbs, ore, skins and fish you gather."] },
	topProf = { L["Profession"], L["Only this profession's items. * = yours."] },
	topLevel = { L["Level"], L["Only items needing skill in this range. Items with no known level stay listed, marked \"?\"."] },
	search = { L["Search"], L["Show only names containing this text. Shift-click an item to fill it in."] },
	bags = { L["Bags only"], L["Count only what's in your bags."] },
	bank = { L["Bags + bank"], L["Count your bags and your bank (as you last saw it)."] },
	gear = { L["Gear"], L["When ticked, weapons and armor (including rings, trinkets, cloaks, shields and off-hands) are included in the list and the totals at the bottom. Off (the default): they're hidden, and the totals leave them out. Bags are not gear."] },
	day = { L["1 day"], L["Prices over the last 24 hours."] },
	week = { L["7 days"], L["Prices over the last 7 days."] },
	craftProf = { L["Profession"], L["Pick a profession. * = yours."] },
	crafts = { L["Crafts"], L["What this profession makes, with cost and profit."] },
	harvest = { L["Harvest"], L["What this profession gathers. Sell at: the AH's lowest; profit: that less the AH's cut (no cost)."] },
	filter = { L["Search"], L["Crafts: where it looks is the ticked box to the right, Item Name or All. Harvest: the item's name contains the text. Shift-click an item to fill in its name."] },
	search_all = { L["All"], L["Every word you type, in any order, in the item's name or one of its reagents' names. Hover a row: the reagents that matched are marked."] },
	search_name = { L["Item Name"], L["Only the item's name: the text as you type it (as before 1.2.27)."] },
	market = { L["Market"], L["Price every reagent at the AH's lowest, or a vendor's if cheaper."] },
	free = { L["Owned"], L["Reagents you have (per Count) cost nothing; the rest at market price. Can make: what yours make. The Invest Amount is off (greyed)."] },
	knownCrafts = { L["Known only"], L["Only recipes you have learned."] },
	perStack = { L["Per stack"], L["Crafts: Cost, Sell at and Profit are for one craft (x2: two of the item). Total (stack) is 20 items: Market subtracts the AH's cut and the market reagent cost; Owned subtracts only the AH's cut. Harvest: Total is still Profit/item x the game's stack size. Can Make and Have stay as they are."] },
	inclOwned = { L["Incl. owned"], L["When ticked, Can Make/Own is Own + Can make (as before 1.2.76), and Total and Best use that number. Off (the default): the column is Can make only, matching the profession window; Total and Best use that. Hover the number for Own N + Can make M either way. Own is 0 with Count: None and with Reagents: Market."] },
	knownHarvest = { L["Known only"], L["Hide what's above your skill. Items with no level data stay."] },
	craftCount = { L["Count"], L["What Own, Can make, Have and owned reagents count: None (buy everything), your bags, or bags and bank (as last seen). With Reagents: Market it's greyed and None (Owned brings your choice back)."] },
	invest = { L["Invest Amount"], L["Gold to invest in each craft, with Reagents: Market: 50g, 1g 20s, or a number (gold). Can make and Total then show what it buys, on every row. Greyed with Owned and in Harvest (what you typed is kept). Not saved."] },
	Alliance = { L["Alliance"], L["Prices from the Alliance Auction House (your scans there)."] },
	Horde = { L["Horde"], L["Prices from the Horde Auction House (your scans there)."] },
	Neutral = { L["Neutral"], L["The goblin Auction House in Booty Bay, Gadgetzan and Everlook, shared by Alliance and Horde. Its own prices (your scans there); it keeps 15% of a sale."] },
}
local function Tip(w, key) local t = M.TIPS[key] return V.Tip(w, t[1], t[2]) end
M.TIP_ON = {
	top = function(f)
		for _, b in ipairs(f.kinds) do Tip(b, b.kind == "all" and "all" or b.kind == "craft" and "crafted" or "harvested") end
		Tip(f.prof, "topProf") Tip(f.level, "topLevel")
	end,
	results = function(f) Tip(f.search, "search") end,
	mine = function(f) Tip(f.scope.boxes[1], "bags") Tip(f.scope.boxes[2], "bank") Tip(f.gear, "gear") end,
	history = function(f) Tip(f.range.boxes[1], "day") Tip(f.range.boxes[2], "week") end,
	craft = function(f)
		Tip(f.drop, "craftProf") Tip(f.modeCrafts, "crafts") Tip(f.modeHarvest, "harvest") Tip(f.filter, "filter")
		for _, b in ipairs(f.owned.boxes) do Tip(b, b.value) end
		for _, b in ipairs(f.searchIn.boxes) do Tip(b, "search_" .. b.value) end
		V.Tip(f.known, L["Known only"], function() local t = M.TIPS[M.craftMode == "harvest" and "knownHarvest" or "knownCrafts"] return t[2] end)
		Tip(f.countDrop, "craftCount") Tip(f.invest, "invest") Tip(f.perStack, "perStack") Tip(f.inclOwned, "inclOwned")
	end,
}

local BUILD = { top = BuildTop, mine = BuildMine, history = BuildHistory, results = BuildResults, craft = BuildCraft }
-- (1.2.14) for Watch.lua (loaded after this file): its view's builder, its tips, the paged rows
M.BUILD, M.Paged, M.Tip = BUILD, Paged, Tip

--------------------------------------------------------------------------------
-- The page
--------------------------------------------------------------------------------

function V.BuildMarket(page)
	V.Header(page, L["AH Market"])
	page.status = Text(page, 11)
	page.status:SetPoint("TOPLEFT", 14, -36)
	page.status:SetPoint("RIGHT", page, "RIGHT", -250, 0)
	page.status:SetJustifyH("LEFT")
	page.hint = Text(page, 11, GOLD)
	page.hint:SetPoint("TOPLEFT", 14, -52)
	page.hint:SetPoint("RIGHT", page, "RIGHT", -14, 0)
	page.hint:SetJustifyH("LEFT")
	-- (v0.4.2.7) Alliance | Horde | Neutral, each lit when picked (a house with no scan yet: dimmer)
	page.houseButtons = {}
	for k, h in ipairs(M.HOUSES) do
		local b = V.Button(page, L[h], 76, 20, function() I.S.marketHouse, M.house = h, nil page:Refresh() if I.Changed then I.Changed() end end)
		b:SetPoint("TOPRIGHT", -10 - (#M.HOUSES - k) * 80, -8)
		b.house = h
		Tip(b, h)
		page.houseButtons[k] = b
	end
	page.subButtons, page.subs = {}, {}
	local x = 12
	for _, s in ipairs(M.SUBS) do
		local b = V.Button(page, s.label, 104, 22, function() if not s.soon then page:ShowSub(s.key) end end, "tab")
		if ns.Style then ns.Style.Tab(b, "top", 104, 22) end
		b:SetPoint("TOPLEFT", x, -72)
		b.key, b.soon = s.key, s.soon
		if s.soon then b:SetAlpha(0.5) b.text:SetText(s.label .. " " .. L["(soon)"]) end
		if s.tip then V.Tip(b, s.label, L[s.tip]) end   -- (1.2.6)
		page.subButtons[#page.subButtons + 1] = b
		x = x + 108
	end
	page.current = "top"
	page.allSubs = {}
	function page:Sub(key)
		if self.subs[key] then return self.subs[key] end
		local f = CreateFrame("Frame", nil, self)
		f:SetPoint("TOPLEFT", 8, -100)
		f:SetPoint("BOTTOMRIGHT", -8, 8)
		f.view, f.building = key, true   -- (f.view: Scan results keeps its own f.key, its list cache key)
		self.subs[key] = f   -- (v0.4.0.2: registered before it's built, so a lookup while building finds this one)
		self.allSubs[#self.allSubs + 1] = f
		BUILD[key](f, self)
		if M.TIP_ON[key] then M.TIP_ON[key](f) end
		f.building = nil
		f:Hide()
		return f
	end
	function page:ShowSub(key)
		if not BUILD[key] then key = "top" end
		self.current = key
		if I.S then I.S.marketSub = key end   -- (1.2.16: the inner tab last used, reopened after a /reload)
		local f = self:Sub(key)
		for _, g in ipairs(self.allSubs) do if g ~= f then g:Hide() end end   -- (every view ever made, not only the listed ones)
		f:Show()
		-- fit its rows now that it's listed and shown (its own OnSizeChanged waits while this runs)
		if f.Fit and not f.fitting then
			f.fitting = true
			local ok, err = pcall(f.Fit, f:GetHeight())
			f.fitting = nil
			if not ok then error(err, 0) end
		end
		self:Refresh()
	end
	function page:Refresh(keep)   -- (keep: the same list, another page)
		local house, houses = M.House()
		local sc, at = S().LastScan(house, "full")
		self.status:SetText(L["%s Auction House. Last full scan: %s%s. %s"]:format(house, S().Age(at),
			sc and L[" (%d items)"]:format(sc.items or 0) or "", S().CooldownText()))
		-- (1.2.20) a scan that didn't finish: what and why, until one does
		local last = S().LastAttemptText and S().LastAttemptText()
		local hint = I.ahOpen and "" or L["Scan at the Auction House: the Scan button is on Valhalla's list beside it."]
		self.hint:SetText(last and (hint ~= "" and (last .. " " .. hint) or last) or hint)
		local have = {}
		for _, h in ipairs(houses) do have[h] = true end
		for _, b in ipairs(self.houseButtons) do
			T.Skin(b, 0.9, b.house == house and GOLD or T.BRONZE)
			b:SetAlpha((have[b.house] or b.house == house) and 1 or 0.6)
		end
		for _, b in ipairs(self.subButtons) do T.Skin(b, 0.9, b.key == self.current and GOLD or T.BRONZE) end
		local f = self:Sub(self.current)
		f:Show()
		S().shown = f.Refresh(keep) or {}
	end
	-- (1.2.16) the inner tab last used (a saved one that's gone or still "soon": Top 10)
	local last = I.S and I.S.marketSub
	local listed = false
	for _, s in ipairs(M.SUBS) do if s.key == last and not s.soon then listed = true end end
	page:ShowSub(listed and BUILD[last] and last or "top")
end
