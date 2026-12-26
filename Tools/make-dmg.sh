#!/bin/bash
# Builds an installable disk image. Usage: Tools/make-dmg.sh <CardForge.app> <output.dmg>
set -euo pipefail
app=$1 out=$2
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
mount=""
trap '[ -n "$mount" ] && hdiutil detach "$mount" -quiet -force 2>/dev/null; rm -rf "$work"' EXIT

mkdir -p "$work/image/.background"
ditto "$app" "$work/image/CardForge.app"
ln -s /Applications "$work/image/Applications"
cp "$here/dmg-background.png" "$work/image/.background/background.png"
hdiutil create -quiet -srcfolder "$work/image" -volname CardForge -fs HFS+ -format UDRW "$work/rw.dmg"
mount=$(hdiutil attach "$work/rw.dmg" -readwrite -noverify -noautoopen | awk -F'\t' '/\/Volumes\//{print $NF}')

# The window layout needs permission to control Finder. Without it the image still works, just unstyled.
osascript <<A || echo "warning: Finder layout skipped"
with timeout of 60 seconds
tell application "Finder" to tell disk "$(basename "$mount")"
  open
  set w to container window
  set current view of w to icon view
  set toolbar visible of w to false
  set statusbar visible of w to false
  set bounds of w to {300, 200, 960, 628}
  set o to icon view options of w
  set arrangement of o to not arranged
  set icon size of o to 128
  set background picture of o to file ".background:background.png"
  set position of item "CardForge.app" of w to {170, 190}
  set position of item "Applications" of w to {490, 190}
  close
end tell
end timeout
A
sync
hdiutil detach "$mount" -quiet || { sleep 3; hdiutil detach "$mount" -force -quiet; }
mount=""
rm -f "$out"
hdiutil convert "$work/rw.dmg" -quiet -format UDZO -imagekey zlib-level=9 -o "$out"
hdiutil verify -quiet "$out"
echo "Made $out ($(du -h "$out" | cut -f1 | tr -d ' '))"
