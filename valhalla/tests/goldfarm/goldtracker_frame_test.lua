-- Box tests for the Gold Tracker popup frame, dragging and icons (1.2.142). Lua 5.1.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "../investments/stubs.lua")

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function ReadFile(path) local f = io.open(path, "r") if not f then return nil end local s = f:read("*a") f:close() return s end

local all = {}
local FM = debug.getmetatable(UIParent)
for _, m in ipairs({ "CreateTexture", "CreateFontString", "CreateLine" }) do
  local orig = FM[m]
  FM[m] = function(self, ...)
    local o = orig(self, ...)
    all[#all + 1] = o
    return o
  end
end
local create = CreateFrame
CreateFrame = function(...)
  local o = create(...)
  all[#all + 1] = o
  return o
end
FM.SetMovable = function(self, v) self._movable = v end
FM.IsMovable = function(self) return self._movable == true end
FM.SetClampedToScreen = function(self, v) self._clamped = v end
FM.RegisterForDrag = function(self, ...) self._drag = { ... } end
FM.StartMoving = function(self)
  self._moving = true
  W.moves = (W.moves or 0) + 1
  W.lastMoved = self
end
FM.StopMovingOrSizing = function(self) self._moving = false W.lastStopped = self end
FM.GetLeft = function(self) return rawget(self, "_left") end
FM.GetTop = function(self) return rawget(self, "_top") end
local setPoint = FM.SetPoint
FM.SetPoint = function(self, point, rel, rp, x, y)
  if rawget(self, "_root") and point == "TOPLEFT" and rp == "BOTTOMLEFT" then
    self._left, self._top = x, y
  elseif rawget(self, "_root") and self._w and self._h then
    -- restore of a saved anchor: record the equivalent top-left for the simulated screen
    if point == "CENTER" then
      self._left = 400 + (tonumber(x) or 0) - self._w / 2
      self._top = 350 + (tonumber(y) or 0) + self._h / 2
    end
  end
  return setPoint(self, point, rel, rp, x, y)
end
local mark = CreateFrame
CreateFrame = function(kind, name, ...)
  local o = mark(kind, name, ...)
  if name == "ValhallaGoldTracker" then o._root = true end
  return o
end

local toc = ReadFile(root .. "Valhalla.toc")
ok(toc and toc:find("## Version: 1.2.149", 1, true), "TOC version is 1.2.149")
local pv, pt, ptv = toc:find("GoldFarm\\View.lua", 1, true), toc:find("GoldFarm\\Tracker.lua", 1, true), toc:find("GoldFarm\\TrackerView.lua", 1, true)
ok(pv and pt and ptv and pv < pt and pt < ptv, "Tracker.lua and TrackerView.lua in the TOC after GoldFarm\\View.lua")

local ns = { modules = {}, version = "v1.2.149", Media = { path = "" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Safe = { Value = function(v) return v end }
ns.Look = { Font = function(_, fs, size) fs._size = size return fs end }
ns.printed = {}
function ns:Print(fmt, ...) ns.printed[#ns.printed + 1] = fmt end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end
ns.modules.worldmap = { key = "worldmap", enabled = true, TabAway = function() end }
for _, f in ipairs({ "Util.lua", "UI/Style.lua", "Links.lua", "Investments/Invest.lua", "Investments/Scan.lua", "Investments/Tabs.lua", "Investments/Views.lua", "Investments/Market.lua", "Investments/Watch.lua", "Investments/Tooltip.lua", "Data/Forever/Recipes.lua", "Data/Forever/TopSkills.lua", "Investments/Craft.lua", "Investments/Trainer.lua", "Investments/Merchant.lua", "Investments/AHPanel.lua", "Data/Forever/GoldFarms.lua", "GoldFarm/Core.lua", "GoldFarm/View.lua", "GoldFarm/Tracker.lua", "GoldFarm/TrackerView.lua" }) do
  assert(loadfile(root .. f))("Valhalla", ns)
end
local mod = ns:GetModule("invest")
ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
mod:OnEnable()
local gm = ns:GetModule("goldfarm")
gm.db, gm.char, gm.enabled = { enabled = true }, {}, true
gm:OnEnable()

local C, K, TV = ns.GoldFarm, ns.GoldTracker, ns.GoldTrackerView
do
  local function Have(t)
    for _, v in pairs(t) do
      if type(v) == "string" and v:find("%-") and not v:find("\\", 1, true) then W.atlases[v] = { 64, 64 }
      elseif type(v) == "table" then Have(v) end
    end
  end
  Have(ns.Style and ns.Style.THEMES or {})
end
ValhallaDB = ValhallaDB or {}
ValhallaDB.ui = { look = "norse" }
local LOADED_BEFORE = #all

K.DB().mini = false
K.Start()
K.DB().coin = 12345
K.DB().breakdown = true
K.DB().unpriced = 1
K.DB().recent = {
  { kind = "item", id = 14047, name = "Runecloth", count = 4, value = 2120, from = "ah", group = "other", icon = "Interface\\Icons\\inv_fabric_purplefire_02" },
  { kind = "item", id = 8170, name = "Rugged Leather", count = 2, value = 3640, from = "ah", group = "skinning", icon = "Interface\\Icons\\inv_misc_pelt_wolf_01" },
  { kind = "coin", value = 312 },
}
TV.Init()
TV.Show()
TV.Refresh()
local f = TV.popup

local function Under(x, root)
  local p, n = x, 0
  while p and n < 100 do
    if p == root then return true end
    p = rawget(p, "_parent")
    n = n + 1
  end
  return false
end

local function AnchorOf(p)
  if p[1] == "ALL" then return p[2] end
  if #p >= 2 and type(p[2]) ~= "number" then return p[2] end
  return nil
end

local function Check(view)
  local visible, badParent, badAnchor, badMove, badText, unanchored = 0, {}, {}, {}, {}, {}
  local seen = {}
  local mini = view == "mini"
  for _, x in ipairs(all) do
    if x ~= f and x:IsVisible() then
      local inside = Under(x, f)
      local popupText = rawget(x, "_text")
      if inside then
        visible = visible + 1
        seen[x] = true
        local pts = rawget(x, "_points") or {}
        for _, p in ipairs(pts) do
          local a = AnchorOf(p)
          if a == nil then a = x:GetParent() end
          if type(a) ~= "table" or a == UIParent or not Under(a, f) then
            badAnchor[#badAnchor + 1] = x._kind .. " " .. tostring(popupText or "") .. " -> " .. tostring(a)
          end
        end
        if #pts == 0 then unanchored[#unanchored + 1] = x._kind .. " " .. tostring(popupText or "") end
        if rawget(x, "_movable") then badMove[#badMove + 1] = x._kind end
        if type(popupText) == "string" and popupText:find("[\128-\255]") then badText[#badText + 1] = popupText end
      end
    end
  end

  -- Every element the tracker displays must belong to the popup, including any stray sibling.
  local expected = { f.head, f.grip, f.title, f.close, f.fold, f.rule, f.start, f.stop, f.reset }
  if mini then
    expected[#expected + 1] = f.mini
    expected[#expected + 1] = f.miniTimer
    expected[#expected + 1] = f.miniTotal
    expected[#expected + 1] = f.miniNote
    for _, c in ipairs(f.miniCols) do expected[#expected + 1] = c.cap; expected[#expected + 1] = c.val end
  else
    for _, k in ipairs({ "full", "status", "timer", "big", "sub", "br", "breakdownBtn", "rh", "rn", "rline", "foot" }) do
      expected[#expected + 1] = f[k]
    end
    for _, row in ipairs(f.rows) do
      if row:IsShown() then
        for _, k in ipairs({ "icon", "name", "tag", "value" }) do expected[#expected + 1] = row[k] end
      end
    end
  end
  local missing = 0
  for _, x in ipairs(expected) do
    if not x or x == f or not Under(x, f) or not x:IsVisible() then
      missing = missing + 1
      print("missing element", x and x._kind, x and rawget(x, "_text"))
    end
  end

  -- A newly created visible element outside the popup, other than the launcher, would be detached.
  local detached = 0
  for i = LOADED_BEFORE + 1, #all do
    local x = all[i]
    if x ~= f and x:IsVisible() and not Under(x, f) and not (TV.launcher and Under(x, TV.launcher)) then
      detached = detached + 1
      print("detached", x._kind, tostring(rawget(x, "_name")), tostring(rawget(x, "_text")))
    end
  end

  -- Hidden content is checked too, so switching views cannot reveal a detached element.
  local hiddenOutside = 0
  for _, x in ipairs(all) do
    if x ~= f and Under(x, f) then
      if rawget(x, "_movable") then hiddenOutside = hiddenOutside + 1 end
      for _, p in ipairs(rawget(x, "_points") or {}) do
        local a = AnchorOf(p) or x:GetParent()
        if type(a) ~= "table" or a == UIParent or not Under(a, f) then hiddenOutside = hiddenOutside + 1 end
      end
    end
  end

  ok(visible > 40 and missing == 0 and detached == 0, view .. ": every visible element is a descendant of the one movable frame", visible .. " visible, " .. missing .. " missing, " .. detached .. " detached")
  ok(#badAnchor == 0 and hiddenOutside == 0, view .. ": no element is anchored outside the popup and no child is movable", table.concat(badAnchor, "; ") .. " hidden=" .. hiddenOutside)
  ok(#badMove == 0, view .. ": no visible child moves separately")
  ok(#unanchored == 0, view .. ": every visible element is anchored", table.concat(unanchored, "; "))
  ok(#badText == 0, view .. ": displayed text uses only ASCII characters", table.concat(badText, "; "))

  local h = f.head
  local a, b = h._points[1], h._points[2]
  ok(h:GetParent() == f and a and b and a[1] == "TOPLEFT" and a[2] == f and a[4] >= 4 and a[5] <= -4
    and b[1] == "TOPRIGHT" and b[2] == f and b[4] <= -4 and b[5] <= -4
    and -a[5] + h:GetHeight() <= -f.rule._points[1][5]
    and h:GetFrameLevel() > f.full:GetFrameLevel() and h:GetFrameLevel() > f.mini:GetFrameLevel(),
    view .. ": title bar is inside the border and above the content")

  ok(f:IsMovable() and f._clamped == true and f._drag and f._drag[1] == "LeftButton",
    view .. ": popup is movable, clamped to the screen and registered for dragging")

  for _, name in ipairs({ "head", "grip" }) do
    local handle = f[name]
    local before = W.moves or 0
    W.Run(handle, "OnDragStart", "LeftButton")
    ok(f._moving and W.lastMoved == f and W.moves == before + 1 and not handle._moving,
      view .. ": dragging the " .. name .. " moves the whole popup")
    f._left, f._top = 500 + (mini and 20 or 0), 700
    W.Run(handle, "OnDragStop", "LeftButton")
    local p = gm.char.tracker.pos
    ok(not f._moving and W.lastStopped == f and p and p[1] == "TOPLEFT" and p[2] == "BOTTOMLEFT"
      and p[3] == f._left and p[4] == 700, view .. ": " .. name .. " drag stops the popup and saves its position per character")
  end

  ok(f.start.text:GetText() == "Start" and f.stop.text:GetText() == "Stop"
    and #(f.start.iconParts or {}) > 0 and #(f.stop.iconParts or {}) == 1,
    view .. ": Start and Stop use texture icons")
  ok(f.fold:GetWidth() == f.close:GetWidth() and f.fold:GetHeight() == f.close:GetHeight()
    and f.fold._edge and f.close._edge and f.fold._edge[1] == f.close._edge[1]
    and f.fold._edge[2] == f.close._edge[2] and f.fold._edge[3] == f.close._edge[3]
    and f.fold.text:GetText() == "" and f.close.text:GetText() == ""
    and f.fold.vertical:IsShown() == mini,
    view .. ": collapse button matches the close button and shows the right texture icon")
end

Check("full")
f._left, f._top = 430, 720
f:ClearAllPoints()
-- Simulate a position saved by an earlier version, anchored by the centre.
local oldPoint = { "CENTER", UIParent, "CENTER", 0, 0 }
f._points = { oldPoint }
TV.SetMini(true)
ok(f._left == 430 and f._top == 720 and f:GetPoint(1) == "TOPLEFT", "switching to mini keeps the top-left position")
Check("mini")
f._left, f._top = 460, 710
TV.SetMini(false)
ok(f._left == 460 and f._top == 710 and gm.char.tracker.pos[3] == 460 and gm.char.tracker.pos[4] == 710,
  "switching to full keeps and saves the top-left position")

-- Rebuild the popup as a new login would, restoring the saved character position.
f:Hide()
TV.popup = nil
TV.Show()
local g = TV.popup
local point, rel, rp, x, y = g:GetPoint(1)
ok(g ~= f and point == "TOPLEFT" and rel == UIParent and rp == "BOTTOMLEFT" and x == 460 and y == 710,
  "saved position is restored when the popup is rebuilt")

local src = ReadFile(root .. "GoldFarm/TrackerView.lua")
ok(src and not src:find("[\128-\255]"), "tracker view source has no non-ASCII symbols")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
