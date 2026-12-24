# Silence Edit V3: action sequence

By Juanchis · [YouTube](https://www.youtube.com/@itsoundshuman) · [Instagram](https://www.instagram.com/itsoundshuman)

Four actions and one shared engine, `Silence Edit Core (No Load, Keep Here).lua`. Keep all five in one folder. Load only the four actions in the Action list.

| Action | Cuts where | After the cut |
|---|---|---|
| **Strip Silence (It Sounds Human)** | Each selected item is silent | Gaps stay, nothing moves |
| **Strip Silence - Ripple per Track (It Sounds Human)** | Each selected item is silent | Later items on that track move earlier |
| **Strip Silence - Shared (It Sounds Human)** | All selected items are silent together | Gaps stay, nothing moves |
| **Strip Silence - Shared & Ripple (It Sounds Human)** | All selected items are silent together | Everything later moves earlier on all tracks, with markers, regions and track automation |

All settings are in the **SETTINGS** block at the top of the Core file.

## The sequence

```text
 1. READ SELECTION      collectSelection()
    // Selected items, time selection and edit cursor.
    // With a time selection, only that range is analyzed.
 2. ANALYZE AUDIO       readLoud()
    // 10 ms slices at 8 kHz. A slice is loud if any sample peaks above
    // THRESHOLD_DB (-45 dBFS). Muted items count (COUNT_MUTED_ITEMS).
    // Items with no audio channels are not analyzed.
    //   shared: one map for all items.  each: one map per item.
 3. FIND SILENCES       silencesFromLoud()
    // Runs of at least MIN_SILENCE (3 s), minus PADDING (0.25 s) per side.
 4. TINT                tintPreview()
    // Temporary undo point. Splits and tints red what would be removed.
 5. REVIEW WINDOW       reviewWindow()
    // Left/Right = move, Space = keep or remove, Enter = Cut, Esc = Cancel.
 6. REMOVE THE TINT     undoPreview()
    // Undoes step 4. Cancel stops here and restores cursor/time selection.
 7. CUT                 cutShared() / cutEach()
    // One undo point, last silence first.
    //   Shared & Ripple: every track, selected or not.
    //   The other three: selected items only.
 8. FADES               applyFades()
    // Fade-in (8 ms, steep fast start, low-pass) on every selected item and
    // every piece that starts at a cut. 5 ms fade-out on every piece that
    // ends at a cut.
```

Cmd+Z reverses a whole cut in one step.

## Changes in V3

- New action: Strip Silence - Shared.
- Renamed the three cutting actions.
- Removed Restore snapshot, Save fade template and both previews, with their code in the Core. Cuts no longer store a snapshot in the project.
