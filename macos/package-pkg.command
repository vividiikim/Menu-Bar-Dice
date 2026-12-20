#!/bin/bash
# Menu Bar Dice — make a .pkg installer for distribution (run on the developer's Mac).
# Double-click this file. It builds a universal binary (Apple Silicon + Intel)
# when possible, assembles "Menu Bar Dice.app", ad-hoc signs the app, and
# creates MenuBarDice_v1.0_macOS.pkg next to this script. Upload that .pkg to
# the GitHub release. Users double-click it and follow the installer; the app
# is installed into /Applications.
# NOTE: the .pkg is unsigned and the app is only ad-hoc signed. Neither is
# Apple notarization, so macOS may warn when opening the installer or the app
# for the first time.
set -u
cd "$(dirname "$0")"

pause() { read -r -p "Press Enter to close..." _ || true; }

if ! xcode-select -p >/dev/null 2>&1 || ! command -v swift >/dev/null 2>&1 || ! command -v pkgbuild >/dev/null 2>&1; then
  echo "Xcode Command Line Tools are required. Install them with:"
  echo "  xcode-select --install"
  echo "Then double-click package-pkg.command again."
  pause
  exit 1
fi

APP="Menu Bar Dice.app"
OUT_PKG="MenuBarDice_v1.0_macOS.pkg"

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
trap 'rm -rf "$WORK_TMP"' EXIT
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
if ! codesign --force --deep --sign - "$APP"; then
  echo "Warning: ad-hoc codesign failed."
fi
codesign --verify --deep --strict "$APP" && echo "Codesign verify OK." || echo "Codesign verify FAILED."

echo "Creating $OUT_PKG ..."
# Stage the payload exactly as it should land on disk: /Applications/<app>.
PKG_ROOT="$WORK_TMP/root"
mkdir -p "$PKG_ROOT/Applications"
cp -R "$APP" "$PKG_ROOT/Applications/"
rm -f "$OUT_PKG"
if ! pkgbuild \
    --root "$PKG_ROOT" \
    --install-location / \
    --identifier local.menubardice.pkg \
    --version 1.0 \
    --ownership recommended \
    "$OUT_PKG"; then
  echo "pkgbuild failed."
  pause
  exit 1
fi

echo ""
echo "Done: $OUT_PKG"
ls -lh "$OUT_PKG"
echo "SHA-256:"
shasum -a 256 "$OUT_PKG"
echo "Package signature (expected: unsigned):"
pkgutil --check-signature "$OUT_PKG" || true
echo ""
echo "Next: upload $OUT_PKG to the GitHub release (menu-bar-dice repo),"
echo "then test by downloading it, double-clicking the installer, and"
echo "opening Menu Bar Dice from Applications."
pause
