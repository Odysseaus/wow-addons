-- Box tests for 1.2.95: Valhalla no longer restores the game's collapsed tracker sections (1.2.81 to 1.2.94 called the game's
-- SetCollapsed from Valhalla's code; that tainted the tracker's update and blocked using a quest item in combat). Lua 5.1.
-- Run: lua valhalla/tests/objectives/trackersections_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "stubs.lua")

local ns = { modules = {}, Media = { path = "Interface\\AddOns\\Valhalla\\Media\\" } }
ns.L = setmetatable({}, { __index = function(_, k) return k end })
ns.Safe = { Value = function(v) return v end }
function ns:Print() end
function ns:NewModule(key, spec) local m = spec or {} m.key = key m.defaults = m.defaults or {} self.modules[key] = m return m end
function ns:GetModule(key) return self.modules[key] end

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

-- timers: keep them, run on demand
local timers = {}
C_Timer.After = function(t, fn) timers[#timers + 1] = { t = t, fn = fn } end
local function RunTimers() local t = timers timers = {} for _, e in ipairs(t) do e.fn() end end

-- the game's tracker: a module with a header and a minimize button; every call into the game's module is counted, every write is seen
local calls = {}
local function Module(name)
  local m = W.NewFrame("Frame", name)
  m.isCollapsed = false
  local function Count(fn) return function(...) calls[#calls + 1] = name .. ":" .. fn return nil end end
  m.GetName = function() return name end
  m.IsCollapsed = function(self) calls[#calls + 1] = name .. ":IsCollapsed" return self.isCollapsed end
  m.SetCollapsed = function(self, c) calls[#calls + 1] = name .. ":SetCollapsed" self.isCollapsed = c and true or false end
  m.MarkDirty = Count("MarkDirty")
  m.Update = Count("Update")
  local h = W.NewFrame("Frame")
  local b = W.NewFrame("Button")
  b.HasScript = function(_, k) return k == "OnClick" end
  b:SetScript("OnClick", function() m.isCollapsed = not m.isCollapsed end)
  h.MinimizeButton = b
  m.Header = h
  _G[name] = m
  return m, b
end
local function FireEvent(event, a1)
  for _, f in ipairs(W.frames) do
    if rawget(f, "_events") and f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, a1) end
  end
end

_G.ObjectiveTrackerFrame = W.NewFrame("Frame")
local prof, profBtn = Module("ProfessionsRecipeTracker")
local quests, questsBtn = Module("QuestObjectiveTracker")
ObjectiveTrackerFrame.modules = { quests, prof }

assert(loadfile(root .. "Util.lua"))("Valhalla", ns)
assert(loadfile(root .. "UI/Parts.lua"))("Valhalla", ns)
assert(loadfile(root .. "Objectives/Objectives.lua"))("Valhalla", ns)
assert(loadfile(root .. "Objectives/QuestLogPins.lua"))("Valhalla", ns)
local framesBefore = #W.frames
assert(loadfile(root .. "Objectives/TrackerSections.lua"))("Valhalla", ns)
local framesAfter = #W.frames
local mod = ns:GetModule("objectives")
local O = mod.O

---------------------------------------------------------------------------
print("== 1. an older save says Professions is collapsed: nothing puts it back, whatever the event")
mod.db = { enabled = true, readyCollapsed = false }
local char = { trackerCollapsed = { ProfessionsRecipeTracker = true, QuestObjectiveTracker = true } }   -- (what 1.2.81 to 1.2.94 saved)
mod.char = char
mod.enabled = true
mod:OnEnable()
FireEvent("ADDON_LOADED", "Blizzard_ObjectiveTracker")
FireEvent("PLAYER_ENTERING_WORLD")
RunTimers()
FireEvent("PLAYER_ENTERING_WORLD")
RunTimers()
local setc = 0
for _, c in ipairs(calls) do if c:find("SetCollapsed", 1, true) then setc = setc + 1 end end
ok(setc == 0, "SetCollapsed of the game's tracker modules is never called", setc)
ok(#calls == 0, "no call of any kind into the game's tracker modules (SetCollapsed, MarkDirty, Update, IsCollapsed)", table.concat(calls, ","))
ok(prof.isCollapsed == false and quests.isCollapsed == false, "the sections stay as the game made them (expanded)")
ok(O.TrackerSections == nil, "no tracker-sections object")
ok(char.trackerCollapsed.ProfessionsRecipeTracker == true and next(char.trackerCollapsed) ~= nil, "the old saved key is neither read nor changed (left as it is)")

---------------------------------------------------------------------------
print("== 2. a click on a section's minimize button: the game's own, nothing of Valhalla's hooked")
ok(rawget(profBtn, "_hooks") == nil or next(rawget(profBtn, "_hooks")) == nil, "no hook on the minimize button")
local s = profBtn:GetScript("OnClick") s(profBtn, "LeftButton")
ok(prof.isCollapsed == true and char.trackerCollapsed.ProfessionsRecipeTracker == true, "a click collapses it (the game's); nothing is saved")
local reg = false
for i = framesBefore + 1, framesAfter do
  local f = W.frames[i]
  if rawget(f, "_events") and (f._events.ADDON_LOADED or f._events.PLAYER_ENTERING_WORLD) and f._scripts.OnEvent then reg = true end
end
ok(not reg, "the file listens to no tracker events")

---------------------------------------------------------------------------
print("== 3. no Valhalla file calls the game's tracker module methods or reads the saved key")
local function Files()
  local out = {}
  local p = io.popen('find "' .. root .. '" -name "*.lua" -not -path "*/Libs/*" -not -path "*/Data/*" 2>/dev/null')
  if p then for l in p:lines() do out[#out + 1] = l end p:close() end
  return out
end
local files = Files()
ok(#files > 20, "the Valhalla files were found (" .. #files .. ")")
local badFiles = {}
local FORBID = { "SetCollapsed", "trackerCollapsed", "ToggleCollapsed", "ObjectiveTrackerManager", "ObjectiveTrackerFrame%.modules" }
for _, path in ipairs(files) do
  local f = assert(io.open(path, "rb")) local src = f:read("*a") f:close()
  local code = src:gsub("%-%-%[=*%[.-%]=*%]", ""):gsub("%-%-[^\n]*", "")
  for _, pat in ipairs(FORBID) do
    if code:find(pat) then badFiles[#badFiles + 1] = path:match("[^/]+$") .. ":" .. pat end
  end
end
ok(#badFiles == 0, "no code in any Valhalla file mentions SetCollapsed, trackerCollapsed, ToggleCollapsed or the tracker's manager", table.concat(badFiles, ", "))
local ts = assert(io.open(root .. "Objectives/TrackerSections.lua")):read("*a")
local tsCode = ts:gsub("%-%-[^\n]*", "")
ok(not tsCode:find("SetCollapsed") and not tsCode:find("HookScript") and not tsCode:find("RegisterEvent") and not tsCode:find("pcall"), "TrackerSections.lua has no code that touches the game's tracker (no SetCollapsed, hook, event or pcall)")
local codeLines = 0
for l in tsCode:gmatch("[^\n]+") do if l:find("%S") then codeLines = codeLines + 1 end end
ok(codeLines <= 4 and framesAfter == framesBefore, "it is an almost empty file now: no frames, " .. codeLines .. " lines of code")
local toc = assert(io.open(root .. "Valhalla.toc")):read("*a")
ok(toc:find("## Version: 1.2.136", 1, true) ~= nil, "TOC: version 1.2.95")
ok(toc:find("Objectives\\TrackerSections.lua", 1, true) ~= nil, "TOC still lists the (empty) file, so an install over 1.2.94 replaces it")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
