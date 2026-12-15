#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
APP="build/Corde.app"
VERSION="1.0.0"

OUT="$(mktemp -d)"
for ARCH in arm64 x86_64; do
  swift build -c "$CONFIG" --product Corde --triple "$ARCH-apple-macosx14.0"
  cp "$(swift build -c "$CONFIG" --triple "$ARCH-apple-macosx14.0" --show-bin-path)/Corde" "$OUT/Corde-$ARCH"
done
lipo -create "$OUT/Corde-arm64" "$OUT/Corde-x86_64" -output "$OUT/Corde"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$OUT/Corde" "$APP/Contents/MacOS/Corde"
rm -rf "$OUT"

LANGUAGES=""
for dir in Sources/Corde/Resources/*.lproj; do
  cp -R "$dir" "$APP/Contents/Resources/"
  LANGUAGES="$LANGUAGES<string>$(basename "$dir" .lproj)</string>"
done

WORK="$(mktemp -d)"
swift scripts/make-icon.swift "$WORK/icon.png"
ICONSET="$WORK/Corde.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon.png" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$WORK/icon.png" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Corde.icns"
rm -rf "$WORK"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Corde</string>
  <key>CFBundleDisplayName</key><string>Corde</string>
  <key>CFBundleIdentifier</key><string>fr.corde.app</string>
  <key>CFBundleExecutable</key><string>Corde</string>
  <key>CFBundleIconFile</key><string>Corde</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>fr</string>
  <key>CFBundleLocalizations</key><array>${LANGUAGES}</array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSDesktopFolderUsageDescription</key>
  <string>Corde surveille le dossier où macOS range vos captures d’écran pour les accrocher à la corde.</string>
  <key>NSDocumentsFolderUsageDescription</key>
  <string>Corde surveille le dossier choisi pour y accrocher les nouvelles captures.</string>
  <key>NSDownloadsFolderUsageDescription</key>
  <string>Corde surveille le dossier choisi pour y accrocher les nouvelles captures.</string>
  <key>NSServices</key>
  <array>
    <dict>
      <key>NSMenuItem</key><dict><key>default</key><string>Accrocher à la corde</string></dict>
      <key>NSMessage</key><string>hangOnLine</string>
      <key>NSPortName</key><string>Corde</string>
      <key>NSRequiredContext</key><dict/>
      <key>NSSendFileTypes</key><array><string>public.image</string><string>public.plain-text</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP" >/dev/null
echo "OK : $APP"
