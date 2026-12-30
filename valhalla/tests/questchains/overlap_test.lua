-- (1.2.143) Regression: quest log rows fit their wrapped title and description with Ready to Turn In on and off.
-- Reuses the quest log fixture from chain_test.lua. Run: lua valhalla/tests/questchains/overlap_test.lua [path to Valhalla/]
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local file = assert(io.open(here .. "chain_test.lua", "r"))
local fixture = file:read("*a")
file:close()
local stop = assert(fixture:find('print("-- Ready to Turn In: on")', 1, true))
local regression = [==[
print("== (1.2.143) wrapped quest log text")
local long = "You must search the world for a being capable of restoring the power to the Ego Stone. The only information you possess about such a being is that they exist."
local medium = "Return to the Athenaeum and find the Treasure of the Shen'dralar. Claim your reward."

-- Like the game before layout: a FontString without an explicit width reports one line.
local function WrapHeight(fs)
  local text = tostring(fs:GetText() or "")
  if text == "" then return 0 end
  local width = rawget(fs, "_explicit")
  local lines = 0
  for para in (text .. "\n"):gmatch("(.-)\n") do
    if not width or width <= 0 then
      lines = lines + 1
    else
      local limit = math.max(1, math.floor(width / 5))
      local n, len = 1, 0
      for word in para:gmatch("%S+") do
        local add = (len == 0) and #word or #word + 1
        if len + add > limit and len > 0 then n = n + 1; len = #word else len = len + add end
      end
      lines = lines + n
    end
  end
  return lines * 12
end
Frame.SetWidth = function(self, w) self._explicit = w end
Frame.GetWidth = function(self)
  if self._kind == "FontString" then
    local w = rawget(self, "_explicit")
    if w and w > 0 then return w end
    return rawget(self, "_layoutWidth") or 500
  end
  return rawget(self, "_w") or 290
end
Frame.GetHeight = function(self)
  if rawget(self, "_height") then return self._height end
  return rawget(self, "_h") or 0
end
Frame.GetStringHeight = function(self) return WrapHeight(self) end
Frame.SetWordWrap = function(self, v) self._wrap = v end

local showObjectives = true
GetCVarBool = function(name) if name == "showQuestObjectivesInLog" then return showObjectives end return false end
QUEST_WATCH_QUEST_READY = "Ready for turn-in"
local descriptions = { [201] = long, [45] = medium, [101] = medium, [301] = long }
GetQuestLogCompletionText = function(idx)
  local e = C_QuestLog.GetInfo(idx)
  return e and descriptions[e.questID] or nil
end

W.quests[201].title = "[60] The Treasure of the Shen'dralar and another very long quest title that wraps"
contents._w = 304

W.collapsed = {}
local timers = {}
C_Timer.After = function(_, fn) timers[#timers + 1] = fn; fn() end
local built = QuestLogQuests_Update
local function AddNativeText()
  for row in SF8.titleFramePool:EnumerateActive() do
    row._w = 290
    row.Text._layoutWidth = 220
    row.Text._explicit = nil
    local e = W.quests[row.questID]
    for o in objPool:EnumerateActive() do
      if o.questID == row.questID then
        o._shown = showObjectives
        o.Text = W.NewFrame("FontString")
        o.Text._layoutWidth = 205
        o.Text._text = e and e.ready and (descriptions[row.questID] or "Ready for turn-in") or (descriptions[row.questID] or "- 0/1 objective")
        o._height = 12
      end
    end
    row._height = 40   -- the game measured these rows before the text wrapped
  end
end

local function Rebuild()
  built()
  AddNativeText()
  QC.Arrange()
end

local function Actual(fs, width)
  local old = rawget(fs, "_explicit")
  fs._explicit = width
  local h = WrapHeight(fs)
  fs._explicit = old
  return h
end

local function CheckRows(label)
  local ready = QC.IsReadyOn()
  local bad, count, readyCount = {}, 0, 0
  local positions, y = {}, 0
  for _, s in ipairs(QC.lastSeq or {}) do
    local f = s.f
    if f:IsShown() then
      local need = 0
      if rawget(f, "valhallaReady") and rawget(f, "Sub") then
        readyCount = readyCount + 1
        local w = (WidthOf43(f) - 31 - 26)
        need = 8 + Actual(f.Text, w)
        if showObjectives then need = need + 3 + Actual(f.Sub, w) end
        if showObjectives ~= f.Sub:IsShown() then bad[#bad+1] = "visibility" end
      elseif s.kind == "Quest" and not rawget(f, "valhallaReady") then
        count = count + 1
        need = 8 + Actual(f.Text, 220)
        local n = 0
        for o in objPool:EnumerateActive() do
          if o.questID == f.questID and o:IsShown() and o.Text then
            n = n + 1
            need = need + (n == 1 and 3 or 2) + Actual(o.Text, 205)
          end
        end
      end
      y = y + (f.topPadding or 0)
      if need > 0 and f:GetHeight() < need then
        bad[#bad+1] = tostring(f.questID) .. " height " .. tostring(f:GetHeight()) .. " needs " .. tostring(need)
      end
      positions[#positions+1] = { top = y, bottom = y + math.max(need, 0), zone = s.kind }
      y = y + f:GetHeight()
    end
  end
  for i = 1, #positions - 1 do
    if positions[i].bottom > positions[i+1].top + 0.01 then
      bad[#bad+1] = "text overlaps next row " .. i
    end
  end
  ok(#bad == 0, label, table.concat(bad, "; "))
  return count, readyCount
end

function WidthOf43(f) return f:GetWidth() end

QC.SetReady(true)
Rebuild()
local z, r = CheckRows("Ready on: Ready and zone rows fit wrapped titles and descriptions")
ok(z > 0 and r == 4, "Ready on: both zone and Ready rows were checked", z .. "/" .. r)

local before = contents.layouts
QC.Arrange()
ok(contents.layouts == before, "Ready on: unchanged rows do not lay the log out again", contents.layouts - before)

QC.SetReady(false)
CheckRows("Ready off: restored zone rows fit their wrapped text")
Rebuild()
z, r = CheckRows("Ready off: rebuilt zone rows fit wrapped titles and descriptions")
ok(z == 6 and r == 0, "Ready off: all six quests are in their zones", z .. "/" .. r)

-- Narrow a Ready row without changing the order: it must grow and the log must lay out again.
QC.SetReady(true)
Rebuild()
local rr = QC.ours.rows[1]
local oldH = rr:GetHeight()
rr._w = 190
before = contents.layouts
QC.Arrange()
CheckRows("Ready on: a narrower row is measured again")
ok(rr:GetHeight() >= oldH and contents.layouts > before, "Ready on: changed height alone lays the log out again", tostring(oldH) .. " -> " .. tostring(rr:GetHeight()))
rr._w = 290

-- Reusing rows for shorter text shrinks them again.
for k in pairs(descriptions) do descriptions[k] = nil end
Rebuild()
local shortOk = true
for _, row in ipairs(QC.ours.rows) do
  if row:IsShown() and row.Sub:GetText() == "Ready for turn-in" then
    local want = 8 + Actual(row.Text, 233) + 3 + 12 + 6
    if math.abs(row:GetHeight() - want) > 1 then shortOk = false end
  end
end
ok(shortOk, "Ready on: reused rows shrink to fit short descriptions")
for k, v in pairs({ [201] = long, [45] = medium, [101] = medium, [301] = long }) do descriptions[k] = v end

showObjectives = false
Rebuild()
CheckRows("Ready on, objectives hidden: rows still fit")
QC.SetReady(false)
Rebuild()
CheckRows("Ready off, objectives hidden: zone rows still fit")


-- A frame laid out later can change the available width; the next-frame check corrects it.
showObjectives = true
QC.SetReady(true)
Rebuild()
timers = {}
C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
QC.Arrange()
QC.Arrange()
local delayedRow = W.log.rows[1]
for _, row in ipairs(W.log.rows) do if row.questID == 301 then delayedRow = row end end
local nativeShort = nil
for o in objPool:EnumerateActive() do
  if o.questID == 301 then nativeShort = o end
end
nativeShort.Text._layoutWidth = 80
nativeShort.Text._explicit = 80
delayedRow._height = 40
local scheduled = #timers
for _, fn in ipairs(timers) do fn() end
local dw = 80
ok(scheduled == 1 and delayedRow:GetHeight() >= 8 + Actual(delayedRow.Text, 220) + 3 + Actual(nativeShort.Text, dw),
  "next frame: one recheck fits a zone row whose text became narrower", tostring(scheduled) .. " timers, height " .. tostring(delayedRow:GetHeight()))

print(("regression: %d passed, %d failed"):format(pass, fail))
os.exit(fail == 0 and 0 or 1)
]==]
local stub = 'dofile(here .. "../objectives/stubs.lua")'
local first, last = assert(fixture:find(stub, 1, true))
fixture = fixture:sub(1, last) .. '\nC_Timer.After = function(_, fn) fn() end' .. fixture:sub(last + 1)
stop = assert(fixture:find('print("-- Ready to Turn In: on")', 1, true))
local source = fixture:sub(1, stop - 1) .. "\npass = 0\n" .. regression
assert(loadstring(source, "=overlap_test"))()
