# ReaperScripts
Some scripts that I find useful for my workflow.

By Juanchis, It Sounds Human · [YouTube](https://www.youtube.com/@itsoundshuman) · [Instagram](https://www.instagram.com/itsoundshuman)

## Install with ReaPack

1. Install [ReaPack](https://reapack.com) and restart REAPER.
2. Go to **Extensions > ReaPack > Import repositories...** and paste:

   ```
   https://github.com/itsoundshuman/ReaperScripts/raw/main/index.xml
   ```
3. Go to **Extensions > ReaPack > Browse packages...**, find **Strip Silence** and install it.
4. In the Action list, search for `It Sounds Human`.

To update, run **Extensions > ReaPack > Synchronize packages**.

## Strip Silence

Each action analyzes the selected items, tints the silences red and opens a review window. Left and Right move between silences, Space keeps or removes one, Enter cuts and Esc cancels. One undo reverses the whole cut.

| Action | Cuts where | After the cut |
|---|---|---|
| **Strip Silence** | Each selected item is silent | Gaps stay |
| **Strip Silence - Ripple per Track** | Each selected item is silent | Later items on that track move earlier |
| **Strip Silence - Shared** | All selected items are silent together | Gaps stay |
| **Strip Silence - Shared & Ripple** | All selected items are silent together | Everything later moves earlier on all tracks, with markers, regions and track automation |

By default it removes silences of 3 s or longer below -45 dB peak, and keeps 0.25 s on each side. The settings are at the top of `Silence Edit Core (No Load, Keep Here).lua`. ReaPack overwrites that file when it updates, so note any changes you make.

## License

[MIT](LICENSE): use, modify and share these scripts freely, as long as you keep the copyright notice.
