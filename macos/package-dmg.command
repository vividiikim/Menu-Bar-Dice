#!/bin/bash
# Menu Bar Dice — make a .dmg disk image for distribution (run on the developer's Mac).
# Double-click this file. It builds a universal binary (Apple Silicon + Intel)
# when possible, assembles "Menu Bar Dice.app", ad-hoc signs the app, and
# creates MenuBarDice_v1.0_macOS.dmg next to this script. Upload that .dmg to
# the GitHub release. Users open it and drag the app onto the Applications
# shortcut inside the window.
# NOTE: the app is only ad-hoc signed, not Apple-notarized, so macOS may warn
# when opening the app for the first time.
set -eu
cd "$(dirname "$0")"

pause() { read -r -p "Press Enter to close..." _ || true; }
# Any failed step stops packaging instead of reporting Done
# with a broken app inside.
trap 'echo "Packaging FAILED. Do not upload the output."; pause' ERR

if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1 || ! command -v hdiutil >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are required. Install them with:"
  echo "  xcode-select --install"
  echo "Then double-click package-dmg.command again."
  pause
  exit 1
fi

APP="Menu Bar Dice.app"
OUT_DMG="MenuBarDice_v1.0_macOS.dmg"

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

WORK_TMP="$(mktemp -d)"
trap 'hdiutil detach "$WORK_TMP/mount" -force >/dev/null 2>&1 || true; rm -rf "$WORK_TMP"' EXIT
ICONSET="$WORK_TMP/AppIcon.iconset"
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

echo "Ad-hoc signing the app (not notarization)..."
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
echo "Codesign verify OK."

echo "Creating $OUT_DMG ..."
STAGE="$WORK_TMP/dmg-stage"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

RW_DMG="$WORK_TMP/MenuBarDice-rw.dmg"
MOUNT_POINT="$WORK_TMP/mount"
mkdir -p "$MOUNT_POINT"
if ! hdiutil create -volname "Menu Bar Dice" -srcfolder "$STAGE" -ov -format UDRW "$RW_DMG" >/dev/null; then
  echo "hdiutil create failed."
  pause
  exit 1
fi

# Best-effort window layout: app on the left, Applications shortcut on the
# right, large icons, no toolbar. If Finder automation is not allowed, the
# DMG is still created with the default layout.
echo "Setting DMG window layout (Finder may ask for automation permission)..."
if hdiutil attach "$RW_DMG" -nobrowse -mountpoint "$MOUNT_POINT" >/dev/null; then
  osascript <<'APPLESCRIPT' || echo "Warning: window layout skipped; DMG will use the default layout."
tell application "Finder"
  tell disk "Menu Bar Dice"
    open
    set current view of container window to icon view
    set toolbar visible of container window to false
    set statusbar visible of container window to false
    set bounds of container window to {200, 200, 760, 520}
    set arrangement of icon view options of container window to not arranged
    set icon size of icon view options of container window to 128
    set position of item "Menu Bar Dice.app" of container window to {150, 170}
    set position of item "Applications" of container window to {410, 170}
    close
    open
    update without registering applications
    delay 1
    close
  end tell
end tell
APPLESCRIPT
  sync
  if ! hdiutil detach "$MOUNT_POINT" >/dev/null; then
    hdiutil detach "$MOUNT_POINT" -force >/dev/null
  fi
else
  echo "Warning: could not mount the DMG to set its layout; continuing anyway."
fi

rm -f "$OUT_DMG"
if ! hdiutil convert "$RW_DMG" -format UDZO -imagekey zlib-level=9 -o "$OUT_DMG" >/dev/null; then
  echo "hdiutil convert failed."
  pause
  exit 1
fi

echo ""
echo "Done: $OUT_DMG"
ls -lh "$OUT_DMG"
echo "SHA-256:"
shasum -a 256 "$OUT_DMG"
echo ""
echo "Next: upload $OUT_DMG to the GitHub release (menu-bar-dice repo),"
echo "then test by downloading it, dragging the app onto Applications,"
echo "and opening Menu Bar Dice from Applications."
pause
