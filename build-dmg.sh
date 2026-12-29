#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="$ROOT/../水印合成工具.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
VOLNAME="水印合成工具 ${VERSION}"
DIST_DIR="$ROOT/dist"
OUT="$DIST_DIR/水印合成工具-v${VERSION}.dmg"
BG="${TMPDIR:-/tmp}/wm-dmg-background-${VERSION}.png"
WORK="$(mktemp -d /tmp/wm-dmg-build.XXXXXX)"
RW_DMG="$WORK/rw.dmg"
MOUNT="/Volumes/$VOLNAME"

cleanup() {
  hdiutil detach "$MOUNT" -quiet 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

[ -d "$APP" ] || { echo "缺少 App：$APP" >&2; exit 1; }

swift "$ROOT/make_dmg_background.swift" "$BG" "$VERSION"

STAGE="$WORK/stage"
mkdir -p "$STAGE/.background"
cp -R "$APP" "$STAGE/水印合成工具.app"
ln -s /Applications "$STAGE/Applications"
cp "$BG" "$STAGE/.background/background.png"
cp "$APP/Contents/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"

for m in "/Volumes/$VOLNAME" "/Volumes/$VOLNAME 1"; do
  [ -d "$m" ] && hdiutil detach "$m" -quiet 2>/dev/null || true
done
sleep 1

hdiutil create -quiet -size 80m -fs HFS+ -volname "$VOLNAME" -srcfolder "$STAGE" -format UDRW "$RW_DMG"
hdiutil attach "$RW_DMG" -readwrite -noverify -noautoopen -quiet
SetFile -a C "$MOUNT" 2>/dev/null || true

osascript <<EOF
tell application "Finder"
  activate
  tell disk "$VOLNAME"
    open
    delay 1
    set dmgWindow to container window
    set current view of dmgWindow to icon view
    set toolbar visible of dmgWindow to false
    set statusbar visible of dmgWindow to false
    set iconOptions to icon view options of dmgWindow
    set arrangement of iconOptions to not arranged
    set icon size of iconOptions to 96
    set text size of iconOptions to 12
    set shows item info of iconOptions to false
    set background picture of iconOptions to file ".background:background.png"
    set position of item "水印合成工具.app" of dmgWindow to {205, 150}
    set position of item "Applications" of dmgWindow to {555, 150}
    delay 0.5
    set bounds of dmgWindow to {100, 160, 860, 498}
    update without registering applications
    delay 2
    close
  end tell
end tell
EOF

sync
hdiutil detach "$MOUNT" -quiet
rm -f "$OUT"
mkdir -p "$DIST_DIR"
hdiutil convert "$RW_DMG" -quiet -format UDZO -imagekey zlib-level=9 -o "$OUT"

if [ -d "$HOME/Downloads" ]; then
  cp "$OUT" "$HOME/Downloads/"
fi

shasum -a 256 "$OUT"
ls -lh "$OUT"
echo "$OUT"
