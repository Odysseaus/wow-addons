-- Box tests for 1.2.81: the game's tracker sections (Professions, Quests ...) stay collapsed or expanded across
-- /reload, per character (Objectives/TrackerSections.lua). Lua 5.1.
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
assert(loadfile(root .. "Util.lua"))("Valhalla", ns)
assert(loadfile(root .. "UI/Parts.lua"))("Valhalla", ns)
assert(loadfile(root .. "Objectives/Objectives.lua"))("Valhalla", ns)
assert(loadfile(root .. "Objectives/QuestLogPins.lua"))("Valhalla", ns)
assert(loadfile(root .. "Objectives/TrackerSections.lua"))("Valhalla", ns)
local mod = ns:GetModule("objectives")
local O = mod.O
local TS = O.TrackerSections

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end

-- timers: keep them, run on demand
local timers = {}
C_Timer.After = function(t, fn) timers[#timers + 1] = { t = t, fn = fn } end
local function RunTimers() local t = timers timers = {} for _, e in ipairs(t) do e.fn() end end

-- the game's tracker: a module with a header (a Frame) and a minimize button (a Button)
local function Module(name)
  local m = W.NewFrame("Frame", name)
  m.isCollapsed = false
  function m:GetName() return name end
  function m:IsCollapsed() return self.isCollapsed end
  function m:SetCollapsed(c) self.isCollapsed = c and true or false self._sets = (self._sets or 0) + 1 end
  local h = W.NewFrame("Frame")
  local b = W.NewFrame("Button")
  b.HasScript = function(_, k) return k == "OnClick" end
  -- the game's own click: toggles the module
  b:SetScript("OnClick", function() m.isCollapsed = not m.isCollapsed end)
  h.MinimizeButton = b
  m.Header = h
  _G[name] = m
  return m, b
end
-- a click as the game delivers it: the button's own script, then the hooks
local function Click(b)
  local s = b:GetScript("OnClick")
  if s then s(b, "LeftButton") end
  for _, fn in ipairs((rawget(b, "_hooks") or {}).OnClick or {}) do fn(b, "LeftButton") end
end
local function FireEvent(event, a1)
  for _, f in ipairs(W.frames) do
    if rawget(f, "_events") and f._events[event] and f._scripts.OnEvent then f._scripts.OnEvent(f, event, a1) end
  end
end

_G.ObjectiveTrackerFrame = W.NewFrame("Frame")
ObjectiveTrackerFrame.modules = {}
local prof, profBtn = Module("ProfessionsRecipeTracker")
local quests, questsBtn = Module("QuestObjectiveTracker")
ObjectiveTrackerFrame.modules = { quests, prof }

mod.db = { enabled = true, readyCollapsed = false }
local charA = {}
mod.char = charA
mod.enabled = true
mod:OnEnable()
-- (the game's tracker has loaded by now: hook its section buttons)
TS.Hook()

---------------------------------------------------------------------------
print("== 1. a click on a section's minimize button is saved for this character")
Click(profBtn)
ok(prof.isCollapsed == true, "the game collapsed Professions on the click")
ok(charA.trackerCollapsed and charA.trackerCollapsed.ProfessionsRecipeTracker == true, "saved: trackerCollapsed.ProfessionsRecipeTracker = true (this character)",
  charA.trackerCollapsed and tostring(charA.trackerCollapsed.ProfessionsRecipeTracker))
Click(questsBtn)
ok(charA.trackerCollapsed.QuestObjectiveTracker == true, "the Quests section is saved the same way")
Click(questsBtn)
ok(quests.isCollapsed == false and charA.trackerCollapsed.QuestObjectiveTracker == false, "expanding Quests is saved as false")

---------------------------------------------------------------------------
print("== 2. /reload: the game starts every section expanded; the saved states are put back")
prof.isCollapsed, quests.isCollapsed = false, false   -- (the game's header OnLoad: expanded)
prof._sets, quests._sets = 0, 0
FireEvent("PLAYER_ENTERING_WORLD", false)
ok(prof.isCollapsed == true, "after entering the world, Professions is collapsed again as saved")
ok(quests.isCollapsed == false, "Quests (saved expanded) stays expanded")
ok(quests._sets == 0, "SetCollapsed only when the state differs (Quests not touched)", quests._sets)
-- once more shortly after
prof.isCollapsed = false
RunTimers()
ok(prof.isCollapsed == true, "once more shortly after: Professions collapsed again")

---------------------------------------------------------------------------
print("== 3. the restore is not saved as a click")
-- simulate a hooked click fired by our own SetCollapsed (should not happen, but guarded)
local store = charA.trackerCollapsed
store.ProfessionsRecipeTracker = true
-- call Apply while hooking: mark applying through a wrapped SetCollapsed
local realSet = prof.SetCollapsed
prof.SetCollapsed = function(self, c) realSet(self, c) TS.OnClick("ProfessionsRecipeTracker", self) end
prof.isCollapsed = false
TS.Apply()
ok(store.ProfessionsRecipeTracker == true, "a click heard during the restore is not saved")
prof.SetCollapsed = realSet

---------------------------------------------------------------------------
print("== 4. ADDON_LOADED for Blizzard_ObjectiveTracker")
prof.isCollapsed = false
FireEvent("ADDON_LOADED", "SomeOtherAddon")
ok(prof.isCollapsed == false, "ADDON_LOADED for another addon does nothing")
FireEvent("ADDON_LOADED", "Blizzard_ObjectiveTracker")
ok(prof.isCollapsed == true, "ADDON_LOADED for Blizzard_ObjectiveTracker puts the saved state back")

---------------------------------------------------------------------------
print("== 5. a second character is independent")
local charB = {}
mod.char = charB
prof.isCollapsed = true   -- (as character A left it this session)
TS.Apply()
ok(prof.isCollapsed == true and charB.trackerCollapsed == nil, "character B never clicked: nothing saved, the game's state left alone")
Click(profBtn)   -- B expands it
ok(prof.isCollapsed == false and charB.trackerCollapsed.ProfessionsRecipeTracker == false, "character B's expand is saved for B")
ok(charA.trackerCollapsed.ProfessionsRecipeTracker == true, "character A's saved collapsed state is unchanged")
mod.char = charA
prof.isCollapsed = false
TS.Apply()
ok(prof.isCollapsed == true, "back on character A: A's collapsed state put back")

---------------------------------------------------------------------------
print("== 6. in combat: put back after combat")
local queued = {}
ns.Util.InCombat = function() return W.combat end
local realDefer = ns.Util.Defer
ns.Util.Defer = function(key, fn) queued[#queued + 1] = { key = key, fn = fn } end
W.combat = true
prof.isCollapsed = false
TS.Apply()
ok(prof.isCollapsed == false and #queued == 1 and queued[1].key == "objectives:trackerSections", "in combat the restore is queued, not done", #queued)
W.combat = false
for _, q in ipairs(queued) do q.fn() end
ok(prof.isCollapsed == true, "after combat the queued restore puts Professions back collapsed")
ns.Util.Defer = realDefer
ns.Util.InCombat = nil

---------------------------------------------------------------------------
print("== 7. Valhalla's Ready sections and the quest log's zone headers are not touched")
local src = assert(io.open(root .. "Objectives/TrackerSections.lua")):read("*a")
ok(not src:find("readyCollapsed", 1, true) and not src:find("logZones", 1, true), "the new file never reads or writes readyCollapsed or logZones")
local toc = assert(io.open(root .. "Valhalla.toc")):read("*a")
ok(toc:find("## Version: 1.2.81", 1, true) ~= nil, "TOC: version 1.2.81")
ok(toc:find("Objectives\\TrackerSections.lua", 1, true) ~= nil, "TOC loads Objectives\\TrackerSections.lua")

print(("\n%d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
