-- @noindex
-- @description Strip Silence - Ripple per Track (It Sounds Human)
-- @author Juanchis
-- @version 3.0
-- @links
--   YouTube https://www.youtube.com/@itsoundshuman
--   Instagram https://www.instagram.com/itsoundshuman
-- @about
--   Cuts each selected item's own silences, then moves later items on the
--   SAME track earlier. That track can drift out of sync with the others.
--   Needs "Silence Edit Core (No Load, Keep Here).lua" in the same folder.

-- Loads the shared engine that sits next to this file.
local CORE = "Silence Edit Core (No Load, Keep Here).lua"
local dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local ok, err = pcall(dofile, dir .. CORE)
if not ok then
  reaper.ShowMessageBox("Could not load \"" .. CORE .. "\".\nKeep it in the same folder as this action.\n\n" .. tostring(err), "Silence Edit", 0)
  return
end

SilenceEdit.Run{ mode = "each", ripple = "track", title = "Strip Silence - Ripple per Track" }
