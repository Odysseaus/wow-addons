-- Box tests for Gold Tracker group loot and the mini view (1.2.141). Lua 5.1.
local here = (arg[0] or ""):match("^(.*[/\\])") or "./"
local root = arg[1] or (here .. "../../Valhalla/")
dofile(here .. "../investments/stubs.lua")

local pass, fail = 0, 0
local function ok(cond, name, detail)
  if cond then pass = pass + 1 print("PASS  " .. name)
  else fail = fail + 1 print("FAIL  " .. name .. (detail and ("  -- " .. tostring(detail)) or "")) end
end
local function ReadFile(path) local f = io.open(path, "r") if not f then return nil end local s = f:read("*a") f:close() return s end

local toc = ReadFile(root .. "Valhalla.toc")
ok(toc and toc:find("## Version: 1.2.147", 1, true), "TOC version is 1.2.147")
local pv, pt, ptv = toc:find("GoldFarm\\View.lua", 1, true), toc:find("GoldFarm\\Tracker.lua", 1, true), toc:find("GoldFarm\\TrackerView.lua", 1, true)
ok(pv and pt and ptv and pv < pt and pt < ptv, "Tracker.lua and TrackerView.lua in the TOC after GoldFarm\\View.lua")

local ns = { modules = {}, version = "v1.2.147", Media = { path = "" } }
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

-- Forever 1.60.1 enUS global strings (Ketho GlobalStrings, forever branch)
LOOT_ITEM_SELF = "You receive loot: %s"
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d"
LOOT_ITEM_PUSHED_SELF = "You receive item: %s"
LOOT_ITEM_PUSHED_SELF_MULTIPLE = "You receive item: %sx%d"
LOOT_ITEM_CREATED_SELF = "You create: %s."
LOOT_ITEM_BONUS_ROLL_SELF = "You receive bonus loot: %s"
LOOT_ITEM_BONUS_ROLL_SELF_MULTIPLE = "You receive bonus loot: %sx%d"
LOOT_ROLL_YOU_WON = "|HlootHistory:%d|h[Loot]|h: You won: %s"
LOOT_ROLL_YOU_WON_NO_SPAM_GREED = "|HlootHistory:%d|h[Loot]|h: You (Greed - %d) Won: %s"
LOOT_ROLL_YOU_WON_NO_SPAM_NEED = "|HlootHistory:%d|h[Loot]|h: You (Need - %d, Main-Spec) Won: %s"
YOU_LOOT_MONEY = "You loot %s"
YOU_LOOT_MONEY_GUILD = "You loot %s (%s deposited to guild bank)"
YOU_LOOT_MONEY_MOD = "You loot %s (+%s)"
LOOT_MONEY_SPLIT = "Your share of the loot is %s."
LOOT_MONEY_SPLIT_GUILD = "Your share of the loot is %s. (%s deposited to guild bank)"
LOOT_MONEY_SPLIT_MOD = "Your share of the loot is %s (+%s)"
GOLD, SILVER, COPPER = "Gold", "Silver", "Copper"
local C, K, TV = ns.GoldFarm, ns.GoldTracker, ns.GoldTrackerView
K.ResetPatterns()

local ITEMS = { [14047] = { "Runecloth", 400, 0 }, [2589] = { "Linen Cloth", 13, 0 } }
C_Item = C_Item or {}
C_Item.GetItemInfo = function(id) local it = ITEMS[id] if not it then return nil end return it[1], "item:" .. id, 1, 1, 1, "", "", 20, "", 1, it[2], 7, 0, it[3] end
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, 7, 5 end
C_Item.GetItemIconByID = function(id) return 1000 end
local clock = 1000000
GetServerTime = function() return clock end
local money = 50000
GetMoney = function() return money end
local function link(id) return "|cffffffff|Hitem:" .. id .. ":0:0:0|h[" .. ITEMS[id][1] .. "]|h|r" end
local function fire(ev, a1)
  K.eventCounts[ev] = (K.eventCounts[ev] or 0) + 1
  if ev == "CHAT_MSG_LOOT" then K.OnLoot(a1)
  elseif ev == "CHAT_MSG_MONEY" then K.OnMoney(a1)
  elseif ev == "LOOT_OPENED" then K.LootOpened()
  elseif ev == "LOOT_CLOSED" then K.LootClosed()
  elseif ev == "PLAYER_MONEY" then K.CheckMoneyDelta() end
end

print("== group coin lines")
K.Start()
ok(K.ParseMoney("Your share of the loot is 3 Silver, 12 Copper.") == 312, "group share parsed")
ok(K.ParseMoney("Your share of the loot is 3 Silver, 12 Copper. (1 Silver deposited to guild bank)") == 312, "group share with guild cut parsed")
ok(K.ParseMoney("Your share of the loot is 40 Copper (+5 Copper).") == 40, "group share with bonus parsed")
ok(K.ParseMoney("You loot 2 Silver (10 Copper deposited to guild bank)") == 200, "solo guild cut parsed")
ok(K.ParseMoney("You loot 2 Silver (+3 Copper)") == 200, "solo bonus parsed")
fire("LOOT_OPENED")
fire("CHAT_MSG_MONEY", "Your share of the loot is 3 Silver, 12 Copper.")
money = money + 312
fire("PLAYER_MONEY")
fire("LOOT_CLOSED")
ok(K.DB().coin == 312, "group silver and copper counted once when the chat line and the money delta both fire", K.DB().coin)

print("== delta fallback")
local before = K.DB().coin
fire("LOOT_OPENED")
fire("CHAT_MSG_MONEY", "Your share of the loot is 7|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:2:0|t 5|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:2:0|t.")
local parsedIcons = K.DB().coin - before
ok(parsedIcons == 705, "group share written with coin icons parsed", parsedIcons)
money = money + 705
fire("PLAYER_MONEY")
fire("LOOT_CLOSED")
ok(K.DB().coin - before == 705, "icon share not doubled by the delta", K.DB().coin - before)

before = K.DB().coin
fire("LOOT_OPENED")
fire("CHAT_MSG_MONEY", "Your share of the loot is something new.")
money = money + 250
fire("PLAYER_MONEY")
fire("LOOT_CLOSED")
ok(K.DB().coin - before == 250, "unparsed coin line still counted from the money rise while looting", K.DB().coin - before)
ok(#(K.DB().unparsedMoney or {}) >= 1, "unparsed money line logged for /vgold diag")

before = K.DB().coin
fire("LOOT_OPENED")
money = money + 90
fire("PLAYER_MONEY")
fire("CHAT_MSG_MONEY", "Your share of the loot is 90 Copper.")
fire("LOOT_CLOSED")
ok(K.DB().coin - before == 90, "delta first, then the chat line: counted once", K.DB().coin - before)

clock = clock + 10
before = K.DB().coin
money = money + 1000
fire("PLAYER_MONEY")
ok(K.DB().coin - before == 0, "money gained outside a loot window (vendor, mail) is not counted")

before = K.DB().coin
clock = clock + 10
fire("LOOT_OPENED")
fire("CHAT_MSG_LOOT", "Your share of the loot is 1 Silver, 5 Copper.")
fire("LOOT_CLOSED")
ok(K.DB().coin - before == 105, "group share arriving on the loot channel counted", K.DB().coin - before)

print("== group item lines")
local items0 = #K.DB().recent
fire("CHAT_MSG_LOOT", "You receive loot: " .. link(14047) .. "x2")
ok(K.DB().recent[1].id == 14047 and K.DB().recent[1].count == 2, "own loot line in a group counted")
fire("CHAT_MSG_LOOT", "|HlootHistory:3|h[Loot]|h: You (Greed - 44) Won: " .. link(2589))
ok(K.DB().recent[1].id == 2589, "roll win counted")
fire("CHAT_MSG_LOOT", "You receive loot: " .. link(2589))
ok(K.DB().recent[1].id == 2589 and K.DB().recent[2].id == 14047, "roll win announced again when received is not counted twice", K.DB().recent[1].id)
fire("CHAT_MSG_LOOT", "You receive bonus loot: " .. link(14047))
ok(K.DB().recent[1].id == 14047, "bonus roll counted")
fire("CHAT_MSG_LOOT", "You receive item: " .. link(2589))
ok(K.DB().recent[1].id == 14047, "pushed item line (quest reward, mail, trade) still not counted")
fire("CHAT_MSG_LOOT", "You create: " .. link(2589) .. ".")
ok(K.DB().recent[1].id == 14047, "crafted item still not counted")
fire("CHAT_MSG_LOOT", "You won something odd")
ok(#(K.DB().unparsedLoot or {}) >= 1, "unparsed own loot line logged for /vgold diag")
local d = K.Diag()
ok(d.unparsedMoney and d.unparsedLoot and d.strings.LOOT_MONEY_SPLIT_GUILD ~= nil, "diagnostic carries unparsed lines and the coin format strings")

print("== mini view")
TV.Init()
TV.Show()
local f = TV.popup
ok(f.mini ~= nil and not f.mini:IsShown() and f.full:IsShown(), "full view by default")
f.fold:GetScript("OnClick")(f.fold)
ok(K.DB().mini == true and f.mini:IsShown() and not f.full:IsShown(), "collapse button switches to the mini view")
ok(f:GetWidth() == 470, "mini view is the compact strip", f:GetWidth())
ok(f.miniCols[1].val:GetText() == "Tracking", "mini status shows Tracking while running", f.miniCols[1].val:GetText())
K.Stop() K.Reset()
ok(f.miniCols[1].val:GetText() == "Not tracking", "mini status shows Not tracking when idle", f.miniCols[1].val:GetText())
ok(f.mini:IsShown() and f:IsShown(), "mini view stays open")
f.fold:GetScript("OnClick")(f.fold)
ok(not K.DB().mini and f.full:IsShown(), "collapse button switches back to the full view")
TV.SetMini(true)
ok(gm.char.tracker.mini == true, "mini choice saved per character")

print(("\n%d passed, %d failed"):format(pass, fail))
if fail > 0 then os.exit(1) end
