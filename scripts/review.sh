#!/bin/bash
# Optional development checks. No HID session, settings window or device writes.
set -euo pipefail
cd "$(dirname "$0")/.."
target="$(uname -m)-apple-macos14.0"
checks=(-typecheck -strict-concurrency=complete -warnings-as-errors -target "$target")
swiftc "${checks[@]}" Sources/*/*.swift
swiftc "${checks[@]}" Sources/App/LoginItem.swift Sources/{Shared,Office,MenuBar,Mouse,Keyboard}/*.swift Tests/*.swift
echo "App and test targets passed strict concurrency checks."
if command -v swiftformat >/dev/null 2>&1; then
    swiftformat --lint --cache ignore Sources/Office/*.swift Sources/Shared/{Devices,Office,SettingsUI}.swift Tests/OfficeChecks.swift
else
    echo "SwiftFormat not found. Skipped optional formatting check."
fi
