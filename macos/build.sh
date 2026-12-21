#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app="build/Pocket Usage.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
for arch in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -O -target "$arch-apple-macosx13.0" macos/main.swift -o "build/$arch"
done
xcrun lipo -create build/arm64 build/x86_64 -output "$app/Contents/MacOS/PocketUsage"
cp contents/scripts/usage.py contents/ui/{codex,claude}.svg "$app/Contents/Resources/"
cp macos/Info.plist "$app/Contents/"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
