# ReaperScripts
Some scripts and effects that I find useful for my workflow.

By Juanchis, It Sounds Human · [YouTube](https://www.youtube.com/@itsoundshuman) · [Instagram](https://www.instagram.com/itsoundshuman)

## Install with ReaPack

1. Install [ReaPack](https://reapack.com) and restart REAPER.
2. Go to **Extensions > ReaPack > Import repositories...** and paste:

   ```
   https://github.com/itsoundshuman/ReaperScripts/raw/main/index.xml
   ```
3. Go to **Extensions > ReaPack > Browse packages...**, find **Strip Silence**, **Stereo Metering Tools** or **Multiband Lissajous + Correlation** and install it.
4. Search for `It Sounds Human`: scripts are in the Action list, effects in the FX browser.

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

## Stereo Metering Tools

A script that analyzes the selected stereo item without playing it, and shows the whole song in one window that you can dock.

- **Correlation:** the line is green from +0.3 to +0.8, orange from -0.8 to -0.3, and yellow everywhere else. The mono sum is drawn behind it.
- **Mid over Side:** Mid goes up and Side goes down, on the same scale. The color is the frequency range with the most energy.
- **Markers and regions:** your project's markers and regions are drawn on top.

Click to move the edit cursor. Press A to analyze the selected item again and D to dock, or right-click for the menu.

## Multiband Lissajous + Correlation

A JSFX meter that shows the stereo image and the correlation of a track or mix in 3 to 5 bands. Audio passes through untouched, with zero latency.

- **Detect key:** play the verse or chorus for at least 30 seconds, then click one of the two keys it suggests to set the crossovers. It's an estimate, so check it by ear.
- **Crossovers:** one per octave, on the flat 2 and the 4th of the key. Drag them to set your own.
- **Layouts:** Grid, Overlay and Energy map.

It installs in `Effects/It Sounds Human`.

## License

[MIT](LICENSE): use, modify and share these scripts and effects freely, as long as you keep the copyright notice.
