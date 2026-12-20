# Menu Bar Dice

A retro black-and-white macOS menu bar game by **vividii kim**. Click the icon to roll; click fast to speed up through 3 stages. The result is decided the moment the roll starts — clicking only changes the show, never the odds. Once settled, the result image stays fixed until the next roll. Every mode uses the same square menu-bar tile (dice are large pips inside the square border, Number uses a seven-segment LED font in the same square, with a small clear margin between every mode's glyphs and the border). The UI is English only.

## Modes
- Dice
- O / X
- Y / N
- Up / Down
- Left / Right
- Number

## How to play
- Left-click the menu bar tile to roll. One click is enough — it stops on its own.
- Keep clicking fast to build up stages, with inversion and shake effects.
- When it settles, the reaction pulse shows how strong the signal is. Keep rolling until you get a strong Yes, or a strong 6.
- Right-click for Settings, Launch at Login, About, and Quit.

## Install
**Installer (easiest):** download `MenuBarDice_v1.0_macOS.pkg` from https://github.com/vividiikim/menu-bar-dice/releases/latest and double-click it. Follow the installer (Continue → Install; macOS may ask for your password) and **Menu Bar Dice.app** is installed into your **Applications** folder. Open it from Applications — the dice tile appears in the menu bar (there is no Dock icon). No build tools needed. Requires macOS 13+.

**First-open warning:** the installer and app are not notarized by Apple, so macOS may block the first open saying the developer cannot be verified. This is expected. Try opening it once, then go to **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to the Menu Bar Dice message (one time only). On older macOS, right-click the file → **Open** also works.

**Prebuilt app zip (alternative):** download `MenuBarDice_v1.0_macOS.zip` from the same release page, unzip it, and drag **Menu Bar Dice.app** into your **Applications** folder.

**Build from source:** download the source zip from the same release page, unzip it, and double-click `build.command`. Requires macOS 13+ and the Xcode Command Line Tools (`xcode-select --install`). `build.command` builds the app, installs it to `/Applications`, and launches it.

**Maintainer — make the installer:** double-click `package-pkg.command` on a Mac. It builds a universal binary (Apple Silicon + Intel) when possible, assembles and ad-hoc signs `Menu Bar Dice.app`, and creates the unsigned `MenuBarDice_v1.0_macOS.pkg` installer (installs into `/Applications`) to upload to the GitHub release. `package.command` makes the alternative prebuilt zip (`MenuBarDice_v1.0_macOS.zip`, app + `INSTALL.txt`) the same way. Neither is notarization, so the first-open warning above still applies.

## Settings
- Choose a mode.
- For Number, set the Min and Max values.
- Turn Auto Roll on or off, and choose how often it rolls while idle.
- The icon color follows the system appearance.

Support: https://buymeacoffee.com/vividiikim
Homepage: https://muse.ai/s/menu-bar-dice-homepage-xkxl75xzb6a0ru/IWsRB3wJfkdWXF5NwM3vKJR2_5CSVC6t_af0dlikl4A

© 2026 vividii kim. All rights reserved.
