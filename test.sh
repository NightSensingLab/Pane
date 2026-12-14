#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -z "${DEVELOPER_DIR:-}" && -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
temp="$(mktemp -d "$PWD/.tests.XXXXXXXX")"
trap 'rm -rf "$temp"' EXIT
xcrun swiftc Sources/Geometry.swift Tests/GeometryTests.swift -o "$temp/geometry"
"$temp/geometry"
if [[ "${1:-}" == "--ui" ]]; then
    xcrun swiftc -parse-as-library Tests/Fixture.swift -o "$temp/fixture"
    xcrun swiftc Sources/{Geometry,WindowEngine}.swift Tests/WindowTests.swift -o "$temp/windows"
    "$temp/windows" "$temp/fixture"
    if [[ $# -ge 2 ]]; then app="$2"; else ./build.sh "$temp"; app="$temp/窗格.app"; fi
    xcrun swiftc Sources/Geometry.swift Tests/PanelTests.swift -o "$temp/panel"
    "$temp/panel" "$app/Contents/MacOS/Pane"
fi
