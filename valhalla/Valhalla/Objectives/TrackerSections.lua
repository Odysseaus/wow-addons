--------------------------------------------------------------------------------
-- (1.2.95) The game's tracker sections are the game's: nothing here any more
-- 1.2.81 to 1.2.94 remembered each tracker section you collapsed (Professions, Quests ...) and put it back after a /reload by
-- calling the game's own ObjectiveTrackerModuleMixin:SetCollapsed from Valhalla's code. That call runs the game's tracker code
-- with Valhalla's taint: the tracker's dirty update (MarkDirty -> RunNextFrame) and its flags were then tainted, the tracker rebuilt
-- the quest item button tainted, and using a quest item (Hunting for Ectoplasm) in combat was blocked as an addon action
-- ("Valhalla has been blocked from an action only available to the Blizzard UI"). So the restore is gone, together with the hooks on
-- the sections' minimize buttons and the saved states that only fed it. After a /reload the sections start the game's way.
-- (ValhallaCharDB.objectives.trackerCollapsed in an older save is no longer read or written.)
-- Valhalla must never call SetCollapsed, MarkDirty or any other method of the game's tracker modules: tests/objectives/trackersections_test.lua
-- looks for it in every Valhalla file. The file stays in the TOC (empty) so an install over 1.2.94 simply replaces it.
--------------------------------------------------------------------------------

local _, ns = ...
local mod = ns:GetModule("objectives")
mod.O.TrackerSections = nil
