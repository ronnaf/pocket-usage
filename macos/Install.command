#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
if ! xcode-select -p >/dev/null 2>&1; then
    echo 'Install the Apple Command Line Tools, then run this installer again.'
    xcode-select --install
    exit 1
fi
if pgrep -x PocketUsage >/dev/null; then
    echo 'Quit Pocket Usage from its menu bar popup, then run this installer again.'
    exit 1
fi
bash macos/build.sh
mkdir -p "$HOME/Applications"
target="$HOME/Applications/Pocket Usage.app"
if [[ -e "$target" ]]; then
    identity=$(plutil -extract CFBundleIdentifier raw "$target/Contents/Info.plist")
    if [[ "$identity" != io.github.ronnaf.pocketusage ]]; then
        echo 'Another application already uses this name. Installation stopped.'
        exit 1
    fi
fi
ditto 'build/Pocket Usage.app' "$target"
codesign --verify --strict "$target"
open "$target"
