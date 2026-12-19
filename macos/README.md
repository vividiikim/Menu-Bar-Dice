# Menu Bar Dice

A retro black-and-white macOS menu bar game by **vividii kim**. Click the icon to roll; click fast to speed up through 3 stages. The result is decided the moment the roll starts — clicking only changes the show, never the odds. Once settled, the result image stays fixed until the next roll. Every mode uses the same square menu-bar tile (dice are large pips inside the square border, Number uses a seven-segment LED font in the same square, with a small clear margin between every mode's glyphs and the border). The UI is English only.

## Modes
- **Dice** (default; the app always starts on Dice) — tumbles in all directions, then settles vertically (opposite faces sum to 7)
- **O / X** — pachinko-style reel; O is a perfect circle
- **Y / N** — pachinko-style reel
- **Up / Down**, **Left / Right** — flipping cards with slim filled triangle-head arrows (Left/Right flips around a vertical axis, Up/Down around a horizontal axis)
- **Number** — seven-segment LED digits drawn in code (same font while rolling and settled), same color as the border, each reel stops independently; in Settings it is the last, double-height box: Number on the top line, Min/Max (default 00–99, typeable by keyboard, always shown as two digits) on the bottom line

## How to play
- Left-click: start a roll. One click is enough — it stops on its own.
- The roll starts at 8 cells/sec; stages run 8 / 16 / 28 cells/sec. Keep clicking fast (within 300 ms) to build count and reach stage 2 (13, the inversion flashes twice; from 20% of the way to stage 3 (count 27) the whole tile shakes left-right with 1.4pt total travel, and past 70% (count 60) it switches to a fast left-right/up-down shake with 1.8pt total travel, alternating between the horizontal and vertical axes 30 steps a second) and stage 3 (79, that inversion repeats inverted/normal every 85 ms and the shaking stays on, both only while you keep clicking — stop clicking and the inversion snaps back to normal and the shaking stops with it, right after your last click, and neither shows during deceleration). Slipping the rhythm while a chain is alive costs count (−2 / −10); waiting too long just breaks the chain.
- Right-click: Settings / Launch at Login / About / Quit. About shows a fresh random dice face (1–6) every time it opens. Settings/About are ordinary windows (normal level — other windows can cover them, and clicking the icon to roll does not pull them to the front), and they stay on the desktop where you opened them — they do not follow you across Mission Control desktops.

## Install
**Prebuilt app (easiest):** download `MenuBarDice_v1.0_macOS.zip` from https://github.com/vividiikim/menu-bar-dice/releases/latest, unzip it, and drag **Menu Bar Dice.app** into your **Applications** folder. No build tools needed. Requires macOS 13+.

**First-launch warning:** the app is not notarized by Apple, so macOS may block the first launch saying the developer cannot be verified. This is expected. Try opening it once, then go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the Menu Bar Dice message (one time only). On older macOS, right-click the app in Applications → **Open** also works.

**Build from source:** download the source zip from the same release page, unzip it, and double-click `build.command`. Requires macOS 13+ and the Xcode Command Line Tools (`xcode-select --install`). `build.command` builds the app, installs it to `/Applications`, and launches it.

**Maintainer — make the prebuilt zip:** double-click `package.command` on a Mac. It builds a universal binary (Apple Silicon + Intel) when possible, assembles and ad-hoc signs `Menu Bar Dice.app`, and creates `MenuBarDice_v1.0_macOS.zip` (app + `INSTALL.txt`) to upload to the GitHub release. Ad-hoc signing is not notarization, so the first-launch warning above still applies.

## Settings
Mode (all modes listed as white-bordered square toggle boxes, no checkboxes — tap a box to select; selection only thickens the selected box's white border (no color inversion, no shading); Number is the last, double-height two-line box (name on top, Min/Max below, fields typeable), and changing mode mid-roll cancels the current roll and shows the new mode immediately), number range for Number, auto-roll while idle (1–60 min via slider plus up/down stepper beside the number, skipped while locked/menu open). The result reaction is always on (short, sharp grow-shrink pulses only, 0.12 s per pulse with a 0.45 s rest gap between consecutive pulses: none 1×, light 2×, strong 3×; no shaking) and there is no sound — neither has a Settings toggle. Debug builds add a Tuning section with live sliders. The settle/pulse feel is baked in (settle wait 0.5 s, pulse curve 2.30, pulse duration 0.12 s, pulse gap 0.45 s) and the tuning sliders are hidden: 30 rapid clicks on "Follows system (template icon)" at the bottom of Settings reveal the "Temporary Tuning" section as an easter egg. Closing Settings hides the tuning section again, and the section has "Reset to Default" (settle 0.5 s, curve 2.30, duration 0.12 s, gap 0.45 s) and "Hide Tuning" buttons.

Menu-bar images are cached per discrete state (symbol/inversion/shake) and only redrawn when the picture actually changes; continuous effects (pulse, arrow flip, blink) still draw every frame, so nothing looks different — it just uses less CPU/battery. The final symbol rests on screen for the baked-in 0.5 s settle wait before the reaction pulse, the near-miss suspense step is kept, the pulse eases in/out instead of jump-cutting, and the settled reaction is sampled at 120 Hz so its start is not eaten by a late frame.

Support: https://buymeacoffee.com/vividiikim
Homepage: https://muse.ai/s/menu-bar-dice-homepage-xkxl75xzb6a0ru/IWsRB3wJfkdWXF5NwM3vKJR2_5CSVC6t_af0dlikl4A

© 2026 vividii kim. All rights reserved.
