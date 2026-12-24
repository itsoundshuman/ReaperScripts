-- @description Strip Silence - 4 actions (It Sounds Human)
-- @author Juanchis
-- @version 3.02
-- @changelog
--   Actions:
--   - Strip Silence: cuts each item's own silences, leaves the gaps.
--   - Ripple per Track: same cuts, then closes the gaps on that track only.
--   - Shared: cuts where all selected items are silent, leaves the gaps.
--   - Shared & Ripple: same cuts on all tracks, then closes the gaps.
--
--   Changes in 3.02:
--   - The fade-in now uses the steep fast start curve, also in REAPER 7.81 and later.
-- @links
--   YouTube https://www.youtube.com/@itsoundshuman
--   Instagram https://www.instagram.com/itsoundshuman
-- @provides
--   [main] .
--   [main] Strip Silence - Ripple per Track (It Sounds Human).lua
--   [main] Strip Silence - Shared (It Sounds Human).lua
--   [main] Strip Silence - Shared & Ripple (It Sounds Human).lua
--   [nomain] Silence Edit Core (No Load, Keep Here).lua
-- @about
--   # Strip Silence
--
--   Four actions that remove silence from the selected items. Each one opens a
--   review window first, where you choose which silences to remove.
--
--   - **Strip Silence:** cuts each selected item's own silences and leaves the gaps.
--   - **Strip Silence - Ripple per Track:** the same cuts, then moves later items on that track earlier. That track can drift out of sync with the others.
--   - **Strip Silence - Shared:** cuts only where all selected items are silent at the same time, and leaves the gaps.
--   - **Strip Silence - Shared & Ripple:** the same cuts on every track, then moves everything later earlier, with markers, regions and track automation.

-- Loads the shared engine that sits next to this file.
local CORE = "Silence Edit Core (No Load, Keep Here).lua"
local dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local ok, err = pcall(dofile, dir .. CORE)
if not ok then
  reaper.ShowMessageBox("Could not load \"" .. CORE .. "\".\nKeep it in the same folder as this action.\n\n" .. tostring(err), "Silence Edit", 0)
  return
end

SilenceEdit.Run{ mode = "each", ripple = "none", title = "Strip Silence" }
