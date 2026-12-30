#!/bin/bash
# Builds "build/Tailkey.app". A real signing identity keeps the Accessibility grant across rebuilds.
set -euo pipefail
cd "$(dirname "$0")"
app="build/Tailkey.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
cp AppIcon.icns "$app/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" Sources/*.swift -o "$app/Contents/MacOS/Tailkey"
identity=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ {print $2; exit}')
codesign --force --options runtime --sign "${identity:--}" "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "--install" ]]; then
    mkdir -p "$HOME/Applications"
    rsync -a --delete "$app/" "$HOME/Applications/Tailkey.app/"
    codesign --verify --strict "$HOME/Applications/Tailkey.app"
    echo "$HOME/Applications/Tailkey.app"
else
    echo "$PWD/$app"
fi
