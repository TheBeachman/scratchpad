#!/bin/bash
# Build Scratchpad.app (Command Line Tools only, no Xcode).
#   ./build.sh          build and install to ~/Applications
#   ./build.sh --open   same, then launch it
set -euo pipefail
cd "$(dirname "$0")"

APP=build/Scratchpad.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

swiftc -O Sources/*.swift -o "$APP/Contents/MacOS/Scratchpad"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
codesign --force --sign - "$APP"

pkill -x Scratchpad 2>/dev/null || true
mkdir -p ~/Applications
rm -rf ~/Applications/Scratchpad.app
cp -R "$APP" ~/Applications/
# macOS 26 puts a legacy .icns on a grey tile; a custom icon is shown exactly as drawn.
swiftc -O scripts/set-icon.swift -o build/set-icon
build/set-icon Resources/icon-preview.png ~/Applications/Scratchpad.app
echo "Installed ~/Applications/Scratchpad.app"
[ "${1:-}" = "--open" ] && open ~/Applications/Scratchpad.app
exit 0
