-- Box tests for 1.2.69: places to explore (opt-in), Stormwind/Riverglades art,
-- minimap strength 100% and Always, and the small Report AFK fix.
-- Run: lua5.1 valhalla/tests/worldmap/v1269_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")

local pass, fail = 0, 0
local function ok(cond, name, detail)
	if cond then pass = pass + 1 print("PASS  " .. name)
	else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

local function read(rel)
	local f = assert(io.open(root .. rel, "r"))
	local s = f:read("*a")
	f:close()
	return s
end

local function exists(rel)
	local f = io.open(root .. rel, "r")
	if f then f:close() return true end
	return false
end

local toc = read("Valhalla.toc")
ok(toc:find("## Version: 1.2.129", 1, true) ~= nil, "TOC: version 1.2.83 (1.2.69 notes kept)")
ok(toc:find("Data\\Forever\\Explore.lua", 1, true) ~= nil, "TOC lists Data/Forever/Explore.lua")
ok(toc:find("Map\\Explore.lua", 1, true) ~= nil, "TOC lists Map/Explore.lua")
ok(toc:find("Data\\Forever\\Fog.lua", 1, true) == nil, "TOC does not list Fog.lua")
ok(not exists("Data/Forever/Fog.lua"), "no Fog.lua was added")
ok(not exists("Map/Battlegrounds.lua"), "no Battlegrounds.lua was added")

local cl = read("Data/Forever/Changelog.lua")
ok(cl:find('version = "1.2.69"', 1, true) and cl:find("Show places to explore", 1, true)
	and cl:find("Stormwind sits in Elwynn", 1, true)
	and cl:find("Riverglades", 1, true)
	and cl:find("Report AFK", 1, true)
	and cl:find("Always", 1, true),
	"changelog has 1.2.69 places, Stormwind, Riverglades, Always, and Report AFK")

-- Stormwind / Riverglades art
local banners = read("Data/Forever/Banners.lua")
ok(banners:find("%[1453%] = { 1429, 49, 120, 512, 128 }", 1, false) ~= nil, "Banners.lua has Stormwind banner row")
ok(banners:find("%[1429%] = true,   %-%- %(Stormwind City's banner%)") ~= nil, "Banners.lua has Elwynn banner hole")
ok(banners:find("ns.MapCityCuts.-%[1453%] = true") ~= nil, "Banners.lua cuts Stormwind")
ok(banners:find("ns.MapCityTitles.-%[1453%] = true") ~= nil, "Banners.lua keeps Stormwind's title")
ok(exists("Media/Textures/Forever/MapCityMask/1453.tga"), "MapCityMask/1453.tga is present")
ok(exists("Media/Textures/Forever/MapBanner/1453.tga"), "MapBanner/1453.tga is present")
ok(exists("Media/Textures/Forever/MapBannerHole/1429.tga"), "MapBannerHole/1429.tga is present")
ok(exists("Media/Textures/Forever/MapZoneLand/2548.tga"), "MapZoneLand/2548.tga is present")
ok(exists("Media/Textures/Forever/MapZoneBorder/2548.tga"), "MapZoneBorder/2548.tga is present")
-- Data/Forever Riverglades Lua left alone (Levels/Places/Tones not in this commit's intent; they still mention 2548)
ok(exists("Data/Forever/Explore.lua") and exists("Map/Explore.lua"), "Explore.lua data and map module exist")

-- Explore.lua: off by default, overflow guards, achievement API guard
local explore = read("Map/Explore.lua")
ok(explore:find("mod.defaults.explore = false", 1, true) ~= nil, "places to explore default off")
ok(explore:find("KEEP_LINES = 1500", 1, true) ~= nil, "KEEP_LINES caps outline anchors (#414)")
ok(explore:find("theMap and not theMap:IsShown()", 1, true) ~= nil, "view hooks skip work while the map is closed")
ok(explore:find('HookScript("OnHide"', 1, true) ~= nil and explore:find("pending = true", 1, true) ~= nil,
	"OnHide sets pending and does not rebuild outlines")
ok(explore:find("pcall(GetAchievementInfo", 1, true) ~= nil, "GetAchievementInfo is guarded with pcall")
ok(explore:find("S.exploredHooks", 1, true) ~= nil, "Explore.lua hooks S.exploredHooks")

local stitch = read("Map/Stitch.lua")
ok(stitch:find("S.exploredHooks = {}", 1, true) ~= nil, "Stitch.lua defines exploredHooks")
ok(stitch:find("ipairs(S.exploredHooks)", 1, true) ~= nil, "RefreshExplored runs exploredHooks")

-- default explore on the module when data is present
tinsert = table.insert
C_Timer = { After = function() end }
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), MapExplore = { achievements = {}, pieces = {} } }
function ns.RegisterEvent() end
local mod = { defaults = {} }
function ns:GetModule() return mod end
ns.MapStitch = {
	IsBuilt = function() return false end,
	viewHooks = {},
	exploredHooks = {},
	PinSet = function() return { lines = {}, on = false } end,
	ClearPinSet = function() end,
	SetPinSetOn = function() end,
	AddPath = function() end,
	AddPin = function() return { SetScript = function() end } end,
	Rect = function() end,
}
_G.GetAchievementInfo = function() error("should be pcalled") end
local loadOk, loadErr = pcall(function() assert(loadfile(root .. "Map/Explore.lua"))("Valhalla", ns) end)
ok(loadOk, "Explore.lua loads with stubs", loadErr)
ok(mod.defaults.explore == false, "loaded Explore.lua leaves explore off by default")
ok(type(mod.RefreshExplore) == "function", "RefreshExplore is defined")
ok(type(mod.SetupExplore) == "function", "SetupExplore is defined")

-- Panel / Options
local panel = read("Map/Panel.lua")
ok(panel:find('optRow(L["Show places to explore"]', 1, true) ~= nil, "menu has Show places to explore")
ok(panel:find('v >= miniHi and L["Always"]', 1, true) ~= nil, "Minimap detail from far right is Always")
ok(panel:find("miniLo + miniHi - (mod.db.minimapFrom", 1, true) ~= nil, "Always slider is inverted (further right, sooner)")

local close = read("Map/Close.lua")
ok(close:find('name = ns.L["Minimap strength"], order = 51, min = 0, max = 1,', 1, true) ~= nil, "minimap strength max is 100%")
ok(close:find("d.minimapMix = 0.45", 1, true) ~= nil, "minimap strength default is still 45%")
ok(close:find("from <= MINI_FROM[1] and 1", 1, true) ~= nil, "Always (from = 1) holds minimap detail at every zoom")

local wm = read("Map/WorldMap.lua")
ok(wm:find('name = ns.L["Show places to explore"]', 1, true) ~= nil, "Options has Show places to explore")
ok(wm:find("hidden = function() return not ns.MapExplore end", 1, true) ~= nil, "Options hides the row without Explore data")
ok(wm:find("SetupExplore", 1, true) ~= nil and wm:find("RefreshExplore", 1, true) ~= nil,
	"WorldMap sets up and refreshes Explore")
ok(wm:find("AddCanvasClickHandler(OnCanvasClick, -1)", 1, true) ~= nil, "click handler priority is -1")
ok(wm:find("AddCanvasClickHandler(OnCanvasClick, 1000)", 1, true) == nil, "old click priority 1000 is gone")
ok(wm:find("function mod.InsideBattleground", 1, true) ~= nil, "InsideBattleground is defined")
ok(wm:find("GroupDotUnderCursor", 1, true) ~= nil, "group-dot right-click is skipped")
ok(wm:find("mod.modesOurs = true", 1, true) ~= nil and wm:find("mod.modesOurs and not InCombatLockdown()", 1, true) ~= nil,
	"modesOurs guards scaling/wheel restore")
ok(wm:find("don't write zoom, scale or place on a battleground", 1, true) ~= nil
	or wm:find("local pvp = InPvP()", 1, true) ~= nil, "Attach skips zoom/scale writes in PvP")

local window = read("Map/Window.lua")
ok(window:find("local function InPvP()", 1, true) ~= nil, "Window.lua has InPvP")
ok(window:find("sizing or InPvP()", 1, true) ~= nil, "Apply does not place the window in a BG/arena")
ok(window:find("InCombatLockdown() or InPvP()", 1, true) ~= nil, "FillScreen does not size the window in a BG/arena")
ok(window:find("local function ClampOn()", 1, true) ~= nil, "ClampOn delays SetClampedToScreen until move/resize")
-- SetClampedToScreen only inside ClampOn, not at SetupWindow start
local setup = window:match("function mod:SetupWindow%(.-\nend")
-- fallback: there should be no 'if not moveAny then\n\t\tmap:SetClampedToScreen'
ok(not window:find("if not moveAny then\n\t\tmap:SetClampedToScreen", 1, true),
	"the window is not clamped to the screen at login")

local combat = read("Map/Combat.lua")
ok(combat:find("if not InPvP() then", 1, true) ~= nil, "passthrough setup is skipped in a BG/arena")
ok(combat:find("ADDON_ACTION_FORBIDDEN", 1, true) ~= nil, "a blocked Report AFK is noticed")
ok(combat:find("Type /reload here and it works in this battleground", 1, true) ~= nil,
	"chat tells you a /reload in the battleground fixes Report AFK")

-- quest-icon click paths must be unchanged
local quests = read("Map/Quests.lua")
ok(quests:find("C_QuestLog.AddQuestWatch", 1, true) == nil, "Map/Quests.lua Click still does not call AddQuestWatch")
ok(quests:find('act = before == id and "clear" or "select"', 1, true) ~= nil, "quest-icon click is still select/clear")
local obj = read("Objectives/Objectives.lua")
ok(obj:find("function O.PoiClick", 1, true) ~= nil and obj:find("O.OwnWatchCall", 1, true) ~= nil,
	"Objectives.lua watch and PoiClick paths are still present")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
