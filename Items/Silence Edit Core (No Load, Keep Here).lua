-- @noindex
-- @description Silence Edit Core V3 (shared engine, not an action)
-- @author Juanchis
-- @version 3.0
-- @links
--   YouTube https://www.youtube.com/@itsoundshuman
--   Instagram https://www.instagram.com/itsoundshuman
--[[
  Silence Edit Core (No Load, Keep Here).lua  (version 3)
  -------------------------------------------------------------------------
  Shared engine for the "Silence Edit" actions. This file is NOT an action:
  don't load it in the Action list. The action files load it with dofile()
  and call SilenceEdit.Run{...}. It has to stay in the same folder as them.

  Pipeline (see "Silence Edit - Action sequence (No Load, Keep Here).md" for the long version):
    1. Read the selection             -> collectSelection()
    2. Analyze audio                  -> readLoud()
    3. Find silent ranges             -> silencesFromLoud()
    4. Tint them red (temporary)      -> tintPreview()      [undo point "Silence Edit preview"]
    5. Review window (left/right)     -> reviewWindow()
    6. Undo the temporary tint        -> undoPreview()
    7. Cut (and ripple)               -> cutShared() / cutEach()   [one undo point]
    8. Fades on every piece           -> applyFades()
  -------------------------------------------------------------------------
]]

local r = reaper
SilenceEdit = {}
local SE = SilenceEdit

------------------------------------------------------------------
-- SETTINGS: shared by every Silence Edit action
------------------------------------------------------------------
SE.S = {
  THRESHOLD_DB      = -45,    -- quieter than this = silence (peak, dBFS)
  MIN_SILENCE       = 3.0,    -- only silences longer than this get cut (s)
  PADDING           = 0.25,   -- silence kept before/after the sound (s)

  FADE_IN_LEN       = 0.008,  -- fade-in on every piece (s). 0.008 s = 8 ms
  FADE_IN_SHAPE     = 3,      -- steep fast start (REAPER 7.80 and earlier)
  FADE_IN_DIR       = 1.0,    -- the same curve in REAPER 7.81 and later:
  FADE_IN_DIR2      = 0.0,    --   curvature and S parameter, both -1..1
  FADE_OUT_LEN      = 0.005,  -- tiny fade-out before each cut, avoids clicks (s)
  FADE_IN_LPF       = true,   -- low-pass fade-in (I_FADELPF, recent REAPER versions)

  COUNT_MUTED_ITEMS = true,   -- muted selected items still count as "sound"
  MOVE_MARKERS      = true,   -- "Shared & Ripple" action: ripple markers/regions
  MOVE_ENVELOPES    = true,   -- "Shared & Ripple" action: ripple track automation

  TINT_RGB          = { 255, 0, 0 }, -- review tint color
  TINT_AMOUNT       = 0.12,   -- 12 % red over the item's own color

  WINDOW            = 0.01,   -- analysis slice (s)
  ANALYSIS_RATE     = 8000,   -- audio is read at this rate (Hz); lower = faster

  YOUTUBE_URL       = "https://www.youtube.com/@itsoundshuman",
  INSTAGRAM_URL     = "https://www.instagram.com/itsoundshuman",
}
------------------------------------------------------------------

local S = SE.S
local EPS = 0.000001
local PREVIEW_LABEL = "Silence Edit preview (temporary)"

--== small helpers ==--------------------------------------------
local function msg(s, title) r.ShowMessageBox(s, title or "Silence Edit", 0) end

local function fmtLen(sec)                -- 3:24.5
  local m = math.floor(sec / 60)
  return string.format("%d:%04.1f", m, sec - m * 60)
end

local function fmtTime(sec)               -- 0:02:14.300
  local h = math.floor(sec / 3600); sec = sec - h * 3600
  local m = math.floor(sec / 60);   sec = sec - m * 60
  return string.format("%d:%02d:%06.3f", h, m, sec)
end

local function itemGUID(it)
  local _, g = r.GetSetMediaItemInfo_String(it, "GUID", "", false)
  return g
end

local function findItemByGUID(guid)
  for i = 0, r.CountMediaItems(0) - 1 do
    local it = r.GetMediaItem(0, i)
    if itemGUID(it) == guid then return it end
  end
end

local function trackName(tr)
  local _, n = r.GetSetMediaTrackInfo_String(tr, "P_NAME", "", false)
  if n == "" then n = "Track " .. math.floor(r.GetMediaTrackInfo_Value(tr, "IP_TRACKNUMBER")) end
  return n
end

--== 1. selection ==-----------------------------------------------
-- Returns a list of {item, guid, track, pos, len} for the selected items.
local function collectSelection()
  local list = {}
  for i = 0, r.CountSelectedMediaItems(0) - 1 do
    local it = r.GetSelectedMediaItem(0, i)
    list[#list + 1] = {
      item = it, guid = itemGUID(it), track = r.GetMediaItem_Track(it),
      pos = r.GetMediaItemInfo_Value(it, "D_POSITION"),
      len = r.GetMediaItemInfo_Value(it, "D_LENGTH"),
    }
  end
  return list
end

--== 2. analysis ==------------------------------------------------
-- Reads item d between project times a..b and marks loud[k] = true for every
-- WINDOW-long slice k (counted from gStart) where the peak is above threshold.
-- Returns false if the item has no audio to read.
local function readLoud(d, a, b, gStart, nWin, loud)
  local it = d.item
  local take = r.GetActiveTake(it)
  if not take or r.TakeIsMIDI(take) then return false end
  if not S.COUNT_MUTED_ITEMS and r.GetMediaItemInfo_Value(it, "B_MUTE") == 1 then return false end
  local src = r.GetMediaItemTake_Source(take)
  local nch = src and r.GetMediaSourceNumChannels(src) or 0
  if nch == 0 then return false end          -- video-only stream: nothing to hear

  local thr   = 10 ^ (S.THRESHOLD_DB / 20)   -- dB -> linear
  local spw   = math.max(1, math.floor(S.ANALYSIS_RATE * S.WINDOW + 0.5))
  local BLOCK = 100                          -- slices per read (= 1 s)
  local acc   = r.CreateTakeAudioAccessor(take)
  local buf   = r.new_array(spw * BLOCK * nch)
  local k  = math.floor((a - gStart) / S.WINDOW)
  local k1 = math.min(nWin - 1, math.ceil((b - gStart) / S.WINDOW) - 1)
  while k <= k1 do
    local cnt = math.min(BLOCK, k1 - k + 1)
    buf.clear()
    -- accessor time is relative to the item start
    r.GetAudioAccessorSamples(acc, S.ANALYSIS_RATE, nch, gStart + k * S.WINDOW - d.pos, spw * cnt, buf)
    for w = 0, cnt - 1 do
      if not loud[k + w] then                -- already loud from another item: skip
        local base = w * spw * nch
        for s = base + 1, base + spw * nch do
          local v = buf[s]
          if v > thr or v < -thr then loud[k + w] = true break end
        end
      end
    end
    k = k + cnt
  end
  r.DestroyAudioAccessor(acc)
  return true
end

--== 3. silent ranges ==-------------------------------------------
-- Turns the loud[] slices into {s, e} ranges: silent runs >= MIN_SILENCE,
-- shrunk by PADDING on both sides.
local function silencesFromLoud(loud, gStart, gEnd, nWin)
  local out, runStart = {}, nil
  for k = 0, nWin do
    if k < nWin and not loud[k] then
      if not runStart then runStart = k end
    elseif runStart then
      local s = gStart + runStart * S.WINDOW
      local e = math.min(gStart + k * S.WINDOW, gEnd)
      if e - s >= S.MIN_SILENCE then
        local cs, ce = s + S.PADDING, e - S.PADDING
        if ce - cs > 0.001 then out[#out + 1] = { s = cs, e = ce } end
      end
      runStart = nil
    end
  end
  return out
end

-- Builds the review list. Each entry: {s, e, guids = {...}, label, remove = true}
local function findEntries(cfg, sel, tsS, tsE)
  local entries = {}
  if cfg.mode == "shared" then
    -- all selected items analyzed together into ONE loud[] map
    local gStart, gEnd = math.huge, -math.huge
    for _, d in ipairs(sel) do
      gStart = math.min(gStart, d.pos); gEnd = math.max(gEnd, d.pos + d.len)
    end
    if tsE > tsS then gStart, gEnd = math.max(gStart, tsS), math.min(gEnd, tsE) end
    if gEnd - gStart < S.MIN_SILENCE then return entries, 0 end
    local nWin, loud, n = math.ceil((gEnd - gStart) / S.WINDOW), {}, 0
    for _, d in ipairs(sel) do
      local a, b = math.max(gStart, d.pos), math.min(gEnd, d.pos + d.len)
      if b > a and readLoud(d, a, b, gStart, nWin, loud) then n = n + 1 end
    end
    if n == 0 then return entries, 0 end
    local guids = {}
    for _, d in ipairs(sel) do guids[#guids + 1] = d.guid end
    for _, c in ipairs(silencesFromLoud(loud, gStart, gEnd, nWin)) do
      entries[#entries + 1] = { s = c.s, e = c.e, guids = guids, label = "All selected items", remove = true }
    end
    return entries, n
  else
    -- every selected item analyzed on its own
    local n = 0
    for _, d in ipairs(sel) do
      local a, b = d.pos, d.pos + d.len
      if tsE > tsS then a, b = math.max(a, tsS), math.min(b, tsE) end
      if b - a >= S.MIN_SILENCE then
        local nWin, loud = math.ceil((b - a) / S.WINDOW), {}
        if readLoud(d, a, b, a, nWin, loud) then
          n = n + 1
          for _, c in ipairs(silencesFromLoud(loud, a, b, nWin)) do
            entries[#entries + 1] = { s = c.s, e = c.e, guids = { d.guid }, track = d.track,
                                      label = trackName(d.track), remove = true }
          end
        end
      end
    end
    table.sort(entries, function(x, y) return x.s < y.s end)
    return entries, n
  end
end

--== 4. temporary red tint ==---------------------------------------
-- The color an item shows: its own custom color, else its track's, else gray.
local function shownRGB(it)
  local c = r.GetMediaItemInfo_Value(it, "I_CUSTOMCOLOR")
  if c == 0 then c = r.GetMediaTrackInfo_Value(r.GetMediaItem_Track(it), "I_CUSTOMCOLOR") end
  if c == 0 then return 110, 110, 110 end
  return r.ColorFromNative(math.floor(c) & 0xFFFFFF)
end

local function tintedColor(it)
  local R, G, B = shownRGB(it)
  local a, t = S.TINT_AMOUNT, S.TINT_RGB
  local function mix(x, y) return math.floor(x * (1 - a) + y * a + 0.5) end
  return r.ColorToNative(mix(R, t[1]), mix(G, t[2]), mix(B, t[3])) | 0x1000000
end

-- Splits the selected items at every silence boundary and tints the parts
-- that would be removed. Everything here is ONE undo point (PREVIEW_LABEL),
-- which undoPreview() rolls back when the window closes.
local function tintPreview(entries, sel)
  r.Undo_BeginBlock()
  r.PreventUIRefresh(1)
  local pieces = {}                                    -- guid -> pieces of that item
  for _, d in ipairs(sel) do pieces[d.guid] = { d.item } end
  for _, en in ipairs(entries) do
    en.tint = {}
    for _, g in ipairs(en.guids) do
      local list = pieces[g]
      for _, it in ipairs(list or {}) do
        local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
        local q = p + r.GetMediaItemInfo_Value(it, "D_LENGTH")
        if p < en.e - EPS and q > en.s + EPS then     -- this piece overlaps the silence
          local mid = it
          if p < en.s - EPS then mid = r.SplitMediaItem(it, en.s) or it end
          if mid ~= it then list[#list + 1] = mid end
          local right = r.SplitMediaItem(mid, en.e)
          if right then list[#list + 1] = right end
          en.tint[#en.tint + 1] = { item = mid, color = r.GetMediaItemInfo_Value(mid, "I_CUSTOMCOLOR"),
                                    tinted = tintedColor(mid) }
          r.SetMediaItemInfo_Value(mid, "I_CUSTOMCOLOR", en.tint[#en.tint].tinted)
          break
        end
      end
    end
  end
  r.PreventUIRefresh(-1)
  r.UpdateArrange()
  r.Undo_EndBlock(PREVIEW_LABEL, -1)
end

-- Shows or hides the tint of one entry (used by the "Remove this silence" box)
local function setEntryTint(en)
  for _, t in ipairs(en.tint or {}) do
    if r.ValidatePtr2(0, t.item, "MediaItem*") then
      r.SetMediaItemInfo_Value(t.item, "I_CUSTOMCOLOR", en.remove and t.tinted or t.color)
    end
  end
  r.UpdateArrange()
end

--== 6. roll back the tint ==---------------------------------------
local function undoPreview()
  if r.Undo_CanUndo2(0) == PREVIEW_LABEL then
    r.Undo_DoUndo2(0)
    return true
  end
  msg("Something else was edited while the Silence Edit window was open,\n" ..
      "so the red preview couldn't be removed automatically.\n\n" ..
      "Use Edit > Undo history to go back to before \"" .. PREVIEW_LABEL .. "\".")
  return false
end

--== 8. fades ==-----------------------------------------------------
-- REAPER 7.81 replaced the fade shape number with two curvature values.
local NEW_FADES = (tonumber(r.GetAppVersion():match("^%d+%.%d+")) or 0) >= 7.81

local function applyFades(fadeIn, fadeOut)
  for it in pairs(fadeIn) do
    if r.ValidatePtr2(0, it, "MediaItem*") then
      r.SetMediaItemInfo_Value(it, "D_FADEINLEN", S.FADE_IN_LEN)
      if NEW_FADES then
        r.SetMediaItemInfo_Value(it, "D_FADEINDIR_NEW", S.FADE_IN_DIR)
        r.SetMediaItemInfo_Value(it, "D_FADEINDIR2_NEW", S.FADE_IN_DIR2)
      else
        r.SetMediaItemInfo_Value(it, "C_FADEINSHAPE", S.FADE_IN_SHAPE)
      end
      if S.FADE_IN_LPF then                                     -- &1 = fade-in, &2 = fade-out
        local lpf = math.floor(r.GetMediaItemInfo_Value(it, "I_FADELPF"))
        r.SetMediaItemInfo_Value(it, "I_FADELPF", lpf | 1)
      end
    end
  end
  if S.FADE_OUT_LEN > 0 then
    for it in pairs(fadeOut) do
      if r.ValidatePtr2(0, it, "MediaItem*") then r.SetMediaItemInfo_Value(it, "D_FADEOUTLEN", S.FADE_OUT_LEN) end
    end
  end
end

--== 7. cutting ==---------------------------------------------------
local function shiftTime(x, s, e)                    -- where time x lands after removing s..e
  if x >= e then return x - (e - s) elseif x > s then return s else return x end
end

-- Removes s..e from one track and slides everything after it left.
local function rippleItems(tr, s, e, fadeIn, fadeOut)
  local d, list = e - s, {}
  for i = 0, r.CountTrackMediaItems(tr) - 1 do list[#list + 1] = r.GetTrackMediaItem(tr, i) end
  for _, it in ipairs(list) do
    local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
    local q = p + r.GetMediaItemInfo_Value(it, "D_LENGTH")
    if q <= s + EPS then
      -- before the cut: untouched
    elseif p >= e - EPS then
      r.SetMediaItemInfo_Value(it, "D_POSITION", p - d)         -- after the cut: slide left
    else
      local left, mid, right = nil, it, nil                     -- overlaps: split, drop the middle
      if p < s then mid = r.SplitMediaItem(it, s); left = it end
      if mid and q > e then right = r.SplitMediaItem(mid, e) end
      if mid then r.DeleteTrackMediaItem(tr, mid) end
      if right then
        r.SetMediaItemInfo_Value(right, "D_POSITION", s); fadeIn[right] = true
        if fadeOut[it] then fadeOut[right] = true end           -- `right` now ends at the later cut
      end
      if left then fadeOut[left] = true end
    end
  end
end

local function rippleEnvelope(env, s, e)
  local n0 = r.CountEnvelopePoints(env)
  if n0 == 0 then return end
  local _, lastT = r.GetEnvelopePoint(env, n0 - 1)
  if lastT <= s then return end
  -- Levels on both sides of the cut, plus the point shape in force at e.
  -- Two points go at the cut: valAtS keeps the automation before the cut
  -- as it was, valAtE starts the automation after it at the right level.
  local _, valAtS = r.Envelope_Evaluate(env, s, 0, 0)
  local _, valAtE = r.Envelope_Evaluate(env, e, 0, 0)
  local shapeE, tensE = 0, 0
  for i = 0, n0 - 1 do
    local _, t, _, sh, tn = r.GetEnvelopePoint(env, i)
    if t > e then break end
    shapeE, tensE = sh, tn
  end
  r.DeleteEnvelopePointRange(env, s - EPS, e + EPS)
  for i = 0, r.CountEnvelopePoints(env) - 1 do
    local _, t = r.GetEnvelopePoint(env, i)
    if t >= e then r.SetEnvelopePoint(env, i, t - (e - s), nil, nil, nil, nil, true) end
  end
  r.InsertEnvelopePoint(env, s, valAtS, 0, 0, false, true)
  r.InsertEnvelopePoint(env, s, valAtE, shapeE, tensE, false, true)
  r.Envelope_SortPoints(env)
end

local function rippleMarkers(s, e)
  local _, nm, nr = r.CountProjectMarkers(0)
  -- flags 2 = don't re-sort yet. Re-sorting after each move changes the
  -- indexes mid-loop, so some markers would move twice and others not at all.
  for i = nm + nr - 1, 0, -1 do
    local _, isrgn, pos, rend, name, idx, color = r.EnumProjectMarkers3(0, i)
    local np, ne = shiftTime(pos, s, e), isrgn and shiftTime(rend, s, e) or 0
    if np ~= pos or (isrgn and ne ~= rend) then
      r.SetProjectMarkerByIndex2(0, i, isrgn, np, ne, idx, name, color, 2)
    end
  end
  r.SetProjectMarkerByIndex2(0, -1, false, 0, 0, -1, "", 0, 2)  -- re-sort once, at the end
end

-- Shared mode: cut each range out of EVERY track (Ripple All).
local function cutShared(active, fadeIn, fadeOut)
  for c = #active, 1, -1 do                                     -- last first
    local s, e = active[c].s, active[c].e
    for t = 0, r.CountTracks(0) - 1 do
      local tr = r.GetTrack(0, t)
      rippleItems(tr, s, e, fadeIn, fadeOut)
      if S.MOVE_ENVELOPES then
        for ei = 0, r.CountTrackEnvelopes(tr) - 1 do rippleEnvelope(r.GetTrackEnvelope(tr, ei), s, e) end
      end
    end
    if S.MOVE_MARKERS then rippleMarkers(s, e) end
  end
end

-- Shared mode without ripple: one entry per silence AND item, so cutEach() can
-- cut every shared range out of the selected items only. Nothing moves.
local function perItem(active)
  local out = {}
  for _, en in ipairs(active) do
    for _, g in ipairs(en.guids) do out[#out + 1] = { s = en.s, e = en.e, guids = { g } } end
  end
  return out
end

-- Cuts each range out of its own item only.
-- ripple = true slides later items on that same track left.
local function cutEach(active, ripple, fadeIn, fadeOut)
  local handle = {}                                             -- guid -> left-most piece
  for c = #active, 1, -1 do                                     -- last first
    local en = active[c]
    local g = en.guids[1]
    if handle[g] == nil then handle[g] = findItemByGUID(g) or false end
    local it = handle[g]
    if it then                                                  -- skip items outside this range
      local p = r.GetMediaItemInfo_Value(it, "D_POSITION")
      local q = p + r.GetMediaItemInfo_Value(it, "D_LENGTH")
      if q <= en.s + EPS or p >= en.e - EPS then it = nil end
    end
    if it then
      local tr = r.GetMediaItem_Track(it)
      local mid = r.SplitMediaItem(it, en.s) or it              -- `it` stays the left part
      local right = r.SplitMediaItem(mid, en.e)
      if right and fadeOut[it] then fadeOut[right] = true end   -- `right` now ends at the later cut
      if mid ~= it then
        r.DeleteTrackMediaItem(tr, mid); fadeOut[it] = true
      else
        r.DeleteTrackMediaItem(tr, it); handle[g] = false       -- silence reached the item start
      end
      if right then
        fadeIn[right] = true
        if ripple then
          for i = 0, r.CountTrackMediaItems(tr) - 1 do
            local x = r.GetTrackMediaItem(tr, i)
            local p = r.GetMediaItemInfo_Value(x, "D_POSITION")
            if p >= en.e - EPS then r.SetMediaItemInfo_Value(x, "D_POSITION", p - (en.e - en.s)) end
          end
        end
      end
    end
  end
end

-- Opens a web page in the default browser (macOS / Windows / Linux)
local function openURL(url)
  if r.CF_ShellExecute then r.CF_ShellExecute(url) return end   -- SWS, if installed
  local os_name = r.GetOS()
  if os_name:match("^Win") then os.execute('start "" "' .. url .. '"')
  elseif os_name:match("^OSX") or os_name:match("^macOS") then os.execute('open "' .. url .. '"')
  else os.execute('xdg-open "' .. url .. '"') end
end

--== 5. review window ==---------------------------------------------
-- A small gfx window in the style of "Dynamic split items".
-- Left/Right (or the buttons) step through the silences; each step moves the
-- edit cursor there and time-selects the part that would be removed.
local function reviewWindow(cfg, entries, total, done)
  local idx, lastCap, closed = 1, 0, false
  local W, H = 470, 270
  local mx, my = r.GetMousePosition()
  gfx.init(cfg.title, W, H, 0, mx - W / 2, my - H / 2)
  gfx.setfont(1, "Arial", 15)
  gfx.setfont(2, "Arial", 15, string.byte("b"))

  local function focus(i)
    idx = math.max(1, math.min(#entries, i))
    local en = entries[idx]
    r.SetEditCurPos(en.s, true, false)                          -- cursor + scroll view
    r.GetSet_LoopTimeRange(true, false, en.s, en.e, false)      -- time-select what goes
    r.UpdateArrange()
  end

  local function counts()
    local n, t = 0, 0
    for _, en in ipairs(entries) do if en.remove then n = n + 1; t = t + en.e - en.s end end
    return n, t
  end

  local function finish(action)
    if closed then return end
    closed = true
    gfx.quit()
    done(action)
  end
  r.atexit(function() finish("cancel") end)                    -- script stopped any other way

  local buttons = {}
  local function button(id, x, y, w, h, label, primary)
    buttons[id] = { x, y, w, h }
    if primary then gfx.set(0.16, 0.45, 0.85) else gfx.set(0.32, 0.32, 0.34) end
    gfx.rect(x, y, w, h, 1)
    gfx.set(1, 1, 1); gfx.setfont(1)
    local tw, th = gfx.measurestr(label)
    gfx.x, gfx.y = x + (w - tw) / 2, y + (h - th) / 2
    gfx.drawstr(label)
  end
  local function group(x, y, w, h, title)
    gfx.set(0.55, 0.55, 0.58); gfx.setfont(2)
    gfx.x, gfx.y = x, y; gfx.drawstr(title)
    gfx.set(0.24, 0.24, 0.26); gfx.rect(x, y + 20, w, h, 1)
  end
  local function text(x, y, s, bright)
    gfx.setfont(1); gfx.set(bright and 1 or 0.8, bright and 1 or 0.8, bright and 1 or 0.82)
    gfx.x, gfx.y = x, y; gfx.drawstr(s)
  end
  local function hit(id)
    local b = buttons[id]
    return b and gfx.mouse_x >= b[1] and gfx.mouse_x <= b[1] + b[3] and gfx.mouse_y >= b[2] and gfx.mouse_y <= b[2] + b[4]
  end

  local function toggle()
    entries[idx].remove = not entries[idx].remove
    setEntryTint(entries[idx])
  end

  local function loop()
    if closed then return end
    local ch = gfx.getchar()
    if ch < 0 or ch == 27 then return finish("cancel") end      -- closed / Esc
    if ch == 1818584692 then focus(idx - 1) end                 -- Left arrow
    if ch == 1919379572 then focus(idx + 1) end                 -- Right arrow
    if ch == 32 then toggle() end                               -- Space
    if ch == 13 then return finish("cut") end                 -- Enter

    local click = (gfx.mouse_cap & 1) == 1 and (lastCap & 1) == 0
    lastCap = gfx.mouse_cap

    -- draw
    gfx.set(0.18, 0.18, 0.19); gfx.rect(0, 0, gfx.w, gfx.h, 1)
    local n, t = counts()
    group(14, 10, W - 28, 44, "Result")
    text(24, 36, string.format("Found %d silent parts, %s in total (min:sec).", #entries, fmtLen(total)), true)
    text(24, 54, string.format("Removing %d of them, %s.", n, fmtLen(t)))

    local en = entries[idx]
    group(14, 84, W - 28, 100, string.format("Silence %d of %d   ·   %s", idx, #entries, en.label))
    text(24, 112, string.format("Start  %s      End  %s", fmtTime(en.s), fmtTime(en.e)))
    text(24, 132, string.format("Length  %.2f s", en.e - en.s))
    buttons.chk = { 24, 154, 220, 20 }
    gfx.set(0.8, 0.8, 0.82); gfx.rect(24, 156, 16, 16, 0)
    if en.remove then gfx.set(0.16, 0.45, 0.85); gfx.rect(27, 159, 11, 11, 1) end
    text(48, 155, "Remove this silence  (Space)")
    button("prev", W - 210, 150, 90, 26, "<  Previous")
    button("next", W - 112, 150, 90, 26, "Next  >")

    button("cut", W - 210, H - 44, 90, 28, "Cut", true)
    button("cancel", W - 112, H - 44, 90, 28, "Cancel")
    gfx.setfont(1); gfx.set(0.5, 0.5, 0.52)
    gfx.x, gfx.y = 14, H - 42
    gfx.drawstr("Left / Right to move")
    -- small links in the bottom-left corner (click opens the browser)
    local lx = 14
    for _, l in ipairs({ { "yt", "YouTube", S.YOUTUBE_URL }, { "ig", "Instagram", S.INSTAGRAM_URL } }) do
      if l[3] ~= "" then
        local tw, th = gfx.measurestr(l[2])
        gfx.set(0.45, 0.62, 0.9); gfx.x, gfx.y = lx, H - 22; gfx.drawstr(l[2])
        buttons[l[1]] = { lx, H - 22, tw, th }
        lx = lx + tw + 16
      end
    end

    if click then
      if hit("prev") then focus(idx - 1)
      elseif hit("next") then focus(idx + 1)
      elseif hit("chk") then toggle()
      elseif hit("cut") then return finish("cut")
      elseif hit("cancel") then return finish("cancel")
      elseif hit("yt") then openURL(S.YOUTUBE_URL)
      elseif hit("ig") then openURL(S.INSTAGRAM_URL) end
    end

    gfx.update()
    r.defer(loop)
  end

  focus(1)
  loop()
end

--== RUN ==-----------------------------------------------------------
-- cfg.mode    "shared" | "each"
-- cfg.ripple  "all" (shared) | "track" (each) | "none" (leave gaps, both modes)
-- cfg.title   action name: window title and undo point
function SE.Run(cfg)
  local sel = collectSelection()
  if #sel == 0 then msg("Select the items to analyze first.") return end

  local tsS, tsE = r.GetSet_LoopTimeRange(false, false, 0, 0, false)
  local cursor0 = r.GetCursorPosition()

  local entries, analyzed = findEntries(cfg, sel, tsS, tsE)
  if analyzed == 0 then msg("None of the selected items has audio to analyze.") return end
  if #entries == 0 then
    msg(string.format("No silence longer than %.1f s below %d dB found.", S.MIN_SILENCE, S.THRESHOLD_DB))
    return
  end
  local total = 0
  for _, en in ipairs(entries) do total = total + en.e - en.s end

  tintPreview(entries, sel)

  reviewWindow(cfg, entries, total, function(action)
    if not undoPreview() then return end                 -- removes splits + tint
    if action ~= "cut" then                              -- Cancel / window closed
      r.GetSet_LoopTimeRange(true, false, tsS, tsE, false)
      r.SetEditCurPos(cursor0, true, false)
      return
    end

    local active = {}
    for _, en in ipairs(entries) do if en.remove then active[#active + 1] = en end end
    if #active == 0 then return end
    local removed = 0
    for _, en in ipairs(active) do removed = removed + en.e - en.s end

    r.Undo_BeginBlock()
    r.PreventUIRefresh(1)
    local fadeIn, fadeOut = {}, {}
    for _, d in ipairs(sel) do                           -- every selected item gets the fade-in
      local it = findItemByGUID(d.guid)
      if it then fadeIn[it] = true end
    end
    if cfg.mode == "shared" and cfg.ripple == "all" then
      cutShared(active, fadeIn, fadeOut)
    elseif cfg.mode == "shared" then
      cutEach(perItem(active), false, fadeIn, fadeOut)
    else
      cutEach(active, cfg.ripple == "track", fadeIn, fadeOut)
    end
    applyFades(fadeIn, fadeOut)
    r.GetSet_LoopTimeRange(true, false, 0, 0, false)     -- time selection no longer matches
    r.PreventUIRefresh(-1)
    r.UpdateArrange()
    r.Undo_EndBlock(string.format("%s: %d cuts, %s removed", cfg.title, #active, fmtLen(removed)), -1)
  end)
end
