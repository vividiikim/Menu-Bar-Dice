#!/bin/bash
# Menu Bar Dice build script — double-click to build and install to /Applications
set -e
cd "$(dirname "$0")"
if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are required to build. Install them with:"
  echo "  xcode-select --install"
  echo "Then double-click build.command again."
  read -r -p "Press Enter to close..." _ || true
  exit 1
fi
echo "Stopping running app..."
pkill -x MenuBarDice || true
sleep 1
echo "Building..."
swift build -c release
APP="Menu Bar Dice.app"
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
BIN_DIR="$(swift build -c release --show-bin-path)"
cp "$BIN_DIR/MenuBarDice" "$APP/Contents/MacOS/MenuBarDice"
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
echo "Installing to /Applications..."
rm -rf "/Applications/$APP"
cp -R "$APP" "/Applications/$APP"
if ! codesign --force --deep --sign - "/Applications/$APP"; then
  echo "Warning: ad-hoc codesign failed; macOS may warn on first launch (right-click > Open)."
fi
xattr -dr com.apple.quarantine "/Applications/$APP" 2>/dev/null || true
echo "Launching..."
open "/Applications/$APP"
echo "Done! Click the dice in the menu bar to roll. Right-click for settings."
