-- Box tests for the Gold Tracker launcher (1.2.140), with the real window and title-bar frames. Lua 5.1.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "../investments/stubs.lua")

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function ReadFile(path) local f = io.open(path, "r") if not f then return nil end local s = f:read("*a") f:close() return s end


local ns = { modules = {}, version = "v1.2.139", Media = { path = "" } }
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
-- Build the real title-bar structure before Valhalla starts.
-- Blizzard_WorldMap.xml: WorldMapFrame.BorderFrame (HIGH) inherits PortraitFrameTemplateMinimizable.
-- SharedUIPanelTemplates.xml: NineSlice level 500, TitleContainer 510, CloseButton 510, MaximizeMinimizeFrame 510.
-- Investments/Tabs.lua: ValhallaViews and its tabs start at T.LEVEL = 9920.
local map = WorldMapFrame
map:SetFrameStrata("HIGH")
map:SetFrameLevel(1)
local border = map.BorderFrame
border:SetFrameStrata("HIGH")
border:SetFrameLevel(2)
border:SetParent(map)
local function child(kind, level)
  local f = CreateFrame(kind, nil, border)
  f:SetFrameStrata("HIGH")
  f:SetFrameLevel(level)
  return f
end
border.NineSlice = child("Frame", 500)
border.TitleContainer = child("Frame", 510)
border.CloseButton = child("Button", 510)
border.CloseButton:SetPoint("TOPRIGHT", border, "TOPRIGHT", 0, 3)
border.MaximizeMinimizeFrame = child("Frame", 510)
border.MaximizeMinimizeFrame.MaximizeButton = CreateFrame("Button", nil, border.MaximizeMinimizeFrame)
border.MaximizeMinimizeFrame.MinimizeButton = CreateFrame("Button", nil, border.MaximizeMinimizeFrame)

-- late map: nothing to attach to at login
_G.WorldMapFrame = nil
local mod = ns:GetModule("invest")
ValhallaInvestDB = nil
mod.db, mod.char, mod.enabled = { enabled = true }, {}, true
local gm = ns:GetModule("goldfarm")
gm.db, gm.char, gm.enabled = { enabled = true }, {}, true
gm:OnEnable()
local K, TV = ns.GoldTracker, ns.GoldTrackerView
ok(TV.launcher == nil and TV.watch ~= nil, "no map at login: launcher waits and a watcher keeps trying")

_G.WorldMapFrame = map
mod:OnEnable()
local T = mod.I.Tabs
if not T.Attached() then T.Attach() end
local host = _G.ValhallaViews
ok(host ~= nil and host == T.Host(), "Valhalla's window content is ValhallaViews")

local function Tick() if TV.watch then W.Run(TV.watch, "OnUpdate", 0.3) else TV.UpdateLauncher() end end
Tick()
local b = _G.ValhallaGoldTrackerButton
ok(b ~= nil and b == TV.launcher, "watcher creates ValhallaGoldTrackerButton after the late map appears")
ok(b and not b:IsVisible(), "launcher hidden on Map & Quest Log")

map:Show()
T.Select("goldfarm")
b = _G.ValhallaGoldTrackerButton
ok(b:IsVisible(), "launcher visible immediately on Gold Farm")
ok(b:GetParent() == host, "launcher belongs to ValhallaViews")
local p = b._points[1]
ok(p and p[1] == "RIGHT" and p[2] == WorldMapFrame.BorderFrame.CloseButton and p[3] == "LEFT" and p[4] < 0,
  "launcher sits left of WorldMapFrame.BorderFrame.CloseButton")
ok(b:GetFrameStrata() == border.CloseButton:GetFrameStrata(), "launcher and close button share the HIGH strata")
for _, name in ipairs({ "NineSlice", "TitleContainer", "CloseButton", "MaximizeMinimizeFrame" }) do
  ok(b:GetFrameLevel() > border[name]:GetFrameLevel(), "launcher draws above BorderFrame." .. name,
    tostring(b:GetFrameLevel()) .. " vs " .. tostring(border[name]:GetFrameLevel()))
end
ok(b:GetFrameLevel() > host:GetFrameLevel(), "launcher draws above ValhallaViews")
ok(b:GetFrameLevel() > T.Strip():GetFrameLevel(), "launcher draws above Valhalla's tab strip")
ok(not border.MaximizeMinimizeFrame:IsShown(), "the minimize button is still hidden on Gold Farm")

local src = ReadFile(root .. "Investments/Tabs.lua")
ok(src:find('CreateFrame("Frame", "ValhallaViews", map)', 1, true) ~= nil, "Tabs.lua creates the ValhallaViews parent used here")

for _, key in ipairs({ "map", "invest", "gear", "settings" }) do
  T.Select(key)
  ok(not b:IsVisible(), "launcher hidden on " .. key)
  Tick()
  ok(not b:IsVisible(), "launcher stays hidden after a watcher tick on " .. key)
  T.Select("goldfarm")
  ok(b:IsVisible(), "launcher returns to Gold Farm from " .. key)
end
map:Hide()
Tick()
ok(not b:IsVisible(), "launcher hidden when Valhalla closes")
map:Show()
T.Select("goldfarm")
ok(b:IsVisible(), "launcher visible when Gold Farm opens again")

-- a raised or reset frame level is corrected
b:SetFrameLevel(3)
Tick()
ok(b:GetFrameLevel() > border.NineSlice:GetFrameLevel(), "watcher restores a lowered launcher level")

-- fallback when the close button is missing
local close = border.CloseButton
border.CloseButton = nil
Tick()
local gf = ns.GoldFarmView.root
p = b._points[1]
ok(#b._points == 1 and p[1] == "TOPRIGHT" and p[2] == gf and p[3] == "TOPRIGHT",
  "missing close button: launcher anchored to the top right of the Gold Farm content")
ok(b:IsVisible(), "fallback launcher is still visible on Gold Farm")
local d = K.Diag()
ok(d.launcher and d.launcher.mode == "fallback" and d.launcher.detail:find("missing", 1, true) ~= nil,
  "diagnostic records the fallback")
local found = false
for _, e in ipairs((d.launcher and d.launcher.log) or {}) do if e.mode == "fallback" then found = true end end
ok(found and gm.char.trackerLauncher ~= nil, "fallback is kept in the saved launcher log")
local count = #gm.char.trackerLauncher
Tick(); Tick()
ok(#gm.char.trackerLauncher == count, "unchanged fallback is not logged repeatedly")
T.Select("map")
ok(not b:IsVisible(), "fallback launcher hidden on other tabs")
T.Select("goldfarm")

border.CloseButton = close
Tick()
p = b._points[1]
ok(p[2] == close and K.Diag().launcher.mode == "close", "launcher returns beside the close button when it is available")

W.Click(b)
ok(TV.popup and TV.popup:IsShown(), "clicking the launcher opens the popup")
W.Click(b)
ok(not TV.popup:IsShown(), "clicking the launcher again hides the popup")

gm.char.trackerDiag = nil
SlashCmdList.VALHALLAGOLD("")
ok(TV.popup:IsShown(), "/vgold with no arguments opens the popup")
ok(gm.char.trackerDiag == nil, "/vgold with no arguments does not save a diagnostic")
SlashCmdList.VALHALLAGOLD(nil)
ok(not TV.popup:IsShown(), "/vgold again hides the popup")
SlashCmdList.VALHALLAGOLD("diag")
ok(gm.char.trackerDiag ~= nil and gm.char.trackerDiag.launcher ~= nil, "/vgold diag saves the diagnostic with launcher state")
ok(not TV.popup:IsShown(), "/vgold diag leaves the popup as it was")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
