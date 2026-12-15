#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build.sh release
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' build/Corde.app/Contents/Info.plist)"
DMG="build/Corde-$VERSION.dmg"
STAGE="$(mktemp -d)"

cp -R build/Corde.app "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "Corde" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
echo "OK : $DMG"
