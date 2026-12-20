#!/bin/bash
# Menu Bar Dice — make a prebuilt .app zip for distribution (run on the developer's Mac).
# Double-click this file. It builds a universal binary (Apple Silicon + Intel)
# when possible, assembles "Menu Bar Dice.app", ad-hoc signs it, and creates
# MenuBarDice_v1.0_macOS.zip next to this script. Upload that zip to the
# GitHub release. Users then just unzip and drag the app to Applications.
# NOTE: ad-hoc signing is NOT Apple notarization. First launch on another Mac
# will still show a warning (see INSTALL.txt inside the zip).
set -eu
cd "$(dirname "$0")"

pause() { read -r -p "Press Enter to close..." _ || true; }
# Any failed step stops packaging instead of reporting Done
# with a broken app inside.
trap 'echo "Packaging FAILED. Do not upload the output."; pause' ERR

if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are required. Install them with:"
  echo "  xcode-select --install"
  echo "Then double-click package.command again."
  pause
  exit 1
fi

APP="Menu Bar Dice.app"
OUT_ZIP="MenuBarDice_v1.0_macOS.zip"

echo "Building universal binary (arm64 + x86_64)..."
BIN_PATH=""
if swift build -c release --arch arm64 --arch x86_64; then
  BIN_PATH="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/MenuBarDice"
  echo "Universal build OK."
else
  echo "Universal build failed; falling back to this Mac's architecture only."
  echo "The resulting app will only run on Macs like this one."
  if ! swift build -c release; then
    echo "Build failed."
    pause
    exit 1
  fi
  BIN_PATH="$(swift build -c release --show-bin-path)/MenuBarDice"
fi

if [ ! -f "$BIN_PATH" ]; then
  echo "Built binary not found at: $BIN_PATH"
  pause
  exit 1
fi
echo "Binary architectures:"
lipo -info "$BIN_PATH" || true

echo "Assembling $APP ..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

ICON_TMP="$(mktemp -d)"
trap 'rm -rf "$ICON_TMP"' EXIT
ICONSET="$ICON_TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size AppIcon.png --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size*2)) $((size*2)) AppIcon.png --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
cp "$BIN_PATH" "$APP/Contents/MacOS/MenuBarDice"
chmod +x "$APP/Contents/MacOS/MenuBarDice"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Menu Bar Dice</string>
    <key>CFBundleDisplayName</key><string>Menu Bar Dice</string>
    <key>CFBundleIdentifier</key><string>local.menubardice</string>
    <key>CFBundleVersion</key><string>1.0</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleExecutable</key><string>MenuBarDice</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

echo "Ad-hoc signing (not notarization)..."
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Codesign verify OK."

echo "Creating $OUT_ZIP ..."
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
cat > "$STAGE/INSTALL.txt" <<'TXT'
Menu Bar Dice v1.0 — Install
============================

1. Drag "Menu Bar Dice.app" into your Applications folder.
2. Open it from Applications. The dice tile appears in the menu bar
   (there is no Dock icon). Left-click to roll, right-click for settings.

First-launch warning
--------------------
This app is made by an indie developer and is not notarized by Apple,
so macOS may block the first launch with a warning that the developer
cannot be verified. This is expected. To allow it (one time only):

  - Try opening the app once. When the warning appears, click Done/Cancel.
  - Open System Settings -> Privacy & Security.
  - Scroll down and click "Open Anyway" next to the Menu Bar Dice message.
  - Confirm with "Open". After that it opens normally every time.

On older macOS versions you can also right-click (Control-click) the app
in Applications and choose "Open", then confirm.

Requires macOS 13 or later.
Homepage: https://muse.ai/s/menu-bar-dice-homepage-xkxl75xzb6a0ru/IWsRB3wJfkdWXF5NwM3vKJR2_5CSVC6t_af0dlikl4A
Support:  https://buymeacoffee.com/vividiikim
(c) 2026 vividii kim. All rights reserved.
TXT
rm -f "$OUT_ZIP"
# ditto preserves the .app bundle structure and resource forks correctly.
ditto -c -k --sequesterRsrc "$STAGE" "$OUT_ZIP"
rm -rf "$STAGE"

echo ""
echo "Done: $OUT_ZIP"
ls -lh "$OUT_ZIP"
echo "SHA-256:"
shasum -a 256 "$OUT_ZIP"
echo ""
echo "Next: upload $OUT_ZIP to the GitHub release (menu-bar-dice repo),"
echo "then test by downloading it and dragging the app to Applications."
pause
