#!/bin/bash
# Builds build/Stash.app (menu bar app, no Dock icon).
# ./build.sh --install also copies it to /Applications and opens it, so it can start at login from there.
set -euo pipefail
cd "$(dirname "$0")"
# Universal binary: runs on Apple silicon and Intel Macs.
ARCHS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCHS[@]}"
APP=build/Stash.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release "${ARCHS[@]}" --show-bin-path)/Stash" "$APP/Contents/MacOS/Stash"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# A real signing identity keeps the Accessibility grant across rebuilds; ad-hoc (-) loses it each build.
IDENTITY=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/{print $2; exit}')
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP (signed with: ${IDENTITY:-ad-hoc})"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x Stash || true
    rm -rf /Applications/Stash.app
    cp -R "$APP" /Applications/Stash.app
    open /Applications/Stash.app
    echo "Installed /Applications/Stash.app"
fi
