#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
out="${1:-$PWD/build}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
temp="$(mktemp -d "$out/.pane.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
app="$temp/窗格.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
xcrun swift Assets/Icon.swift "$temp/AppIcon.iconset"
iconutil --convert icns --output "$app/Contents/Resources/AppIcon.icns" "$temp/AppIcon.iconset"
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macosx13.0" -O -whole-module-optimization \
    Sources/*.swift -o "$app/Contents/MacOS/Pane"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict "$app"
if [[ -e "$out/窗格.app" ]]; then
    if [[ "$(plutil -extract CFBundleIdentifier raw "$out/窗格.app/Contents/Info.plist")" != "local.chuangge.Pane" ]]; then
        echo "目标位置已有同名的其他应用。请指定另一目录。" >&2
        exit 1
    fi
    mv "$out/窗格.app" "$temp/previous.app"
fi
mv "$app" "$out/"
echo "$out/窗格.app"
