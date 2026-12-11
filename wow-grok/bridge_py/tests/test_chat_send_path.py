"""0.1.40: WoWGrok must not sit in the game chat send path.

The /r-to-Grok feature replaced ProcessChatType / SendMessage / SendText on the
ChatFrame edit boxes, which tainted Enter and made the protected /target command
fail. These tests load the real addon in Lua 5.1 (lupa) with stub chat edit
boxes and check that loading and logging in leave those methods untouched.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

try:
    from lupa.lua51 import LuaRuntime
except ImportError:  # pragma: no cover
    LuaRuntime = None

ADDON = Path(__file__).resolve().parents[2] / "addon" / "WoWGrok"

STUBS = r"""
__frames = {}
METHOD_NAMES = {}
for _, m in ipairs({
  "Show", "Hide", "Enable", "Disable", "IsEnabled", "EnableMouse", "EnableKeyboard",
  "RegisterForClicks", "RegisterForDrag", "ClearAllPoints", "ClearFocus", "HasFocus",
  "IsShown", "IsVisible", "StartMoving", "StopMovingOrSizing", "StartSizing",
  "CreateTexture", "CreateFontString", "RegisterEvent", "UnregisterEvent", "HookScript",
  "Insert", "HighlightText", "SetFocus", "Clear", "UpdateHeader", "ClearChat",
  "Raise", "Lower", "EnableMouseWheel", "IsMouseOver", "StopAnimating", "Play",
}) do METHOD_NAMES[m] = true end
local function newobj(kind, name)
  local o = {__kind = kind, __name = name, __scripts = {}, __events = {}}
  local mt = {}
  function mt.__index(t, k)
    if k == "GetName" then return function(self) return self.__name end end
    if k == "GetText" then return function(self) return self.__text or "" end end
    if k == "SetText" then return function(self, v) self.__text = v end end
    if k == "IsShown" or k == "HasFocus" or k == "IsVisible" then return function() return false end end
    if k == "GetWidth" or k == "GetHeight" then return function() return 100 end end
    if k == "GetStringHeight" or k == "GetStringWidth" then return function() return 12 end end
    if k == "GetPoint" then return function() return "TOPLEFT", nil, "TOPLEFT", 0, 0 end end
    if k == "GetEffectiveScale" or k == "GetScale" then return function() return 1 end end
    if k == "GetFrameLevel" then return function() return 1 end end
    if k == "GetParent" then return function(self) return self.__parent end end
    if k == "CreateTexture" or k == "CreateFontString" then
      return function(self) return newobj("region", nil) end
    end
    if k == "RegisterEvent" then return function(self, e) self.__events[e] = true end end
    if k == "SetScript" then return function(self, s, f) self.__scripts[s] = f end end
    if k == "GetScript" then return function(self, s) return self.__scripts[s] end end
    if k == "HookScript" then return function(self, s, f) end end
    if k == "GetObjectType" then return function(self) return self.__kind end end
    -- Only widget methods (Set*/Get*/...) are auto-stubbed. Data fields such as
    -- grokReplyHooked must read as nil, or the 0.1.39 hook would skip itself.
    if type(k) == "string" and (k:match("^Set%u") or k:match("^Get%u") or METHOD_NAMES[k]) then
      return function(...) return nil end
    end
    return nil
  end
  function mt.__newindex(t, k, v) rawset(t, k, v) end
  setmetatable(o, mt)
  if name then _G[name] = o end
  table.insert(__frames, o)
  return o
end

function CreateFrame(kind, name, parent, template)
  local o = newobj(kind, name)
  o.__parent = parent
  return o
end

NUM_CHAT_WINDOWS = 10
for i = 1, 10 do
  local eb = newobj("EditBox", "ChatFrame" .. i .. "EditBox")
  eb.ProcessChatType = function() return "origProcess" end
  eb.SendMessage = function() return "origSendMessage" end
  eb.SendText = function() return "origSendText" end
  __orig = __orig or {}
  __orig[i] = { eb.ProcessChatType, eb.SendMessage, eb.SendText }
  eb.UpdateHeader = function() end
  eb.ClearChat = function() end
  newobj("FontString", "ChatFrame" .. i .. "EditBoxHeader")
  newobj("FontString", "ChatFrame" .. i .. "EditBoxHeaderSuffix")
  newobj("Frame", "ChatFrame" .. i)
end

UIParent = newobj("Frame", "UIParent")
DEFAULT_CHAT_FRAME = newobj("Frame", "DEFAULT_CHAT_FRAME")
GameTooltip = newobj("GameTooltip", "GameTooltip")

__hooks = {}
function hooksecurefunc(a, b, c)
  if type(a) == "string" then
    table.insert(__hooks, "global:" .. a)
  else
    table.insert(__hooks, "object:" .. tostring(a.__name) .. ":" .. tostring(b))
  end
end

SlashCmdList = {}
tinsert = table.insert
tremove = table.remove
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
strtrim = function(s) return (tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end
strsplit = function(sep, s) return tostring(s):match("^([^" .. sep .. "]*)") end
StaticPopupDialogs = {}
UISpecialFrames = {}

function GetTime() return 100 end
function time() return 1796400000 end
function date() return "12:00" end
function GetPhysicalScreenSize() return 3440, 1440 end
function InCombatLockdown() return false end
function UnitName() return "Tester" end
function GetRealmName() return "Realm" end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end
function PlaySound() end
function PlaySoundFile() return true, 1 end
function StopSound() end
function GetLocale() return "enUS" end

C_Timer = {
  NewTicker = function() return {Cancel = function() end} end,
  After = function() end,
}
C_AddOns = {
  IsAddOnLoaded = function() return false end,
  LoadAddOn = function() return false, "MISSING" end,
  GetAddOnMetadata = function() return "0.1.40" end,
}
"""


def _load_addon():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute(STUBS)
    for fname in ("Codec.lua", "WoWGrok.lua"):
        src = (ADDON / fname).read_text(encoding="utf-8")
        chunk = lua.eval("function(s, n) local f, e = loadstring(s, n); if not f then error(e) end; return f end")(src, fname)
        chunk("WoWGrok", lua.table())
    g = lua.globals()
    handler_frame = None
    for fr in g.__frames.values():
        ev = fr.__events
        if ev["ADDON_LOADED"] and fr.__scripts["OnEvent"] is not None:
            handler_frame = fr
            break
    assert handler_frame is not None, "addon event frame not found"
    on_event = handler_frame.__scripts["OnEvent"]
    on_event(handler_frame, "ADDON_LOADED", "WoWGrok")
    on_event(handler_frame, "PLAYER_LOGIN")
    return lua


@unittest.skipIf(LuaRuntime is None, "lupa (Lua 5.1) not installed")
class ChatSendPathRuntimeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.lua = _load_addon()
        cls.g = cls.lua.globals()

    def test_edit_box_methods_are_not_replaced(self):
        for i in range(1, 11):
            eb = self.g["ChatFrame%dEditBox" % i]
            # Identity, not behavior: the 0.1.39 wrapper called the original when
            # not in Grok mode, so a return-value check would miss the replacement.
            # lupa wraps each access in a new object, so compare inside Lua.
            same = self.lua.eval(
                "function(i, eb) local o = __orig[i]; "
                "return rawequal(eb.ProcessChatType, o[1]), rawequal(eb.SendMessage, o[2]), "
                "rawequal(eb.SendText, o[3]) end"
            )(i, eb)
            self.assertEqual(tuple(same), (True, True, True), i)
            self.assertIsNone(self.lua.eval("rawget")(eb, "grokReplyHooked"), i)
            self.assertIsNone(self.lua.eval("rawget")(eb, "grokTarget"), i)

    def test_no_hooks_on_chat_edit_box_methods(self):
        hooks = list(self.g.__hooks.values()) if self.g.__hooks is not None else []
        bad = [h for h in hooks if "EditBox" in h and not h.startswith("global:")]
        self.assertEqual(bad, [], hooks)

    def test_slash_commands_still_registered(self):
        self.assertEqual(self.g.SLASH_GROKASK1, "/ai")
        self.assertEqual(self.g.SLASH_GROKASK2, "/ask")
        self.assertEqual(self.g.SLASH_WOWGROK1, "/wow-grok")
        self.assertEqual(self.g.SLASH_WOWGROK2, "/grok")
        self.assertIsNotNone(self.g.SlashCmdList["GROKASK"])
        self.assertIsNotNone(self.g.SlashCmdList["WOWGROK"])


class ChatSendPathSourceTests(unittest.TestCase):
    def setUp(self):
        self.src = (ADDON / "WoWGrok.lua").read_text(encoding="utf-8")

    def test_no_reply_to_grok_code_remains(self):
        for needle in (
            "HookReplyCommand",
            "grokTarget",
            "grokReplyHooked",
            "SendBoxToGrok",
            "PaintGrokHeader",
            "lastMessenger",
            "lastReplyChat",
            "To Grok [",
        ):
            self.assertNotIn(needle, self.src, needle)

    def test_no_assignment_to_edit_box_send_methods(self):
        pat = re.compile(r"(ProcessChatType|SendMessage|SendText)\s*\]?\s*=\s*function")
        self.assertIsNone(pat.search(self.src))
        self.assertNotRegex(self.src, r"\.(ProcessChatType|SendMessage|SendText)\s*=")

    def test_no_hooks_on_chat_send_globals(self):
        for needle in ("ChatEdit_SendText", "ChatEdit_ParseText", "ChatEdit_OnEnterPressed", "hash_SlashCmdList"):
            self.assertNotIn(needle, self.src, needle)


if __name__ == "__main__":
    unittest.main()
