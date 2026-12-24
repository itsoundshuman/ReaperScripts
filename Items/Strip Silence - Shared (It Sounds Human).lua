-- @noindex
-- @description Strip Silence - Shared (It Sounds Human)
-- @author Juanchis
-- @version 3.0
-- @links
--   YouTube https://www.youtube.com/@itsoundshuman
--   Instagram https://www.instagram.com/itsoundshuman
-- @about
--   Cuts the selected items only where ALL of them are silent at the same
--   time, and leaves the gaps. Nothing moves.
--   Needs "Silence Edit Core (No Load, Keep Here).lua" in the same folder.

-- Loads the shared engine that sits next to this file.
local CORE = "Silence Edit Core (No Load, Keep Here).lua"
local dir = debug.getinfo(1, "S").source:match("^@?(.*[/\\])") or ""
local ok, err = pcall(dofile, dir .. CORE)
if not ok then
  reaper.ShowMessageBox("Could not load \"" .. CORE .. "\".\nKeep it in the same folder as this action.\n\n" .. tostring(err), "Silence Edit", 0)
  return
end

SilenceEdit.Run{ mode = "shared", ripple = "none", title = "Strip Silence - Shared" }
