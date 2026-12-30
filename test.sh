#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" \
    -whole-module-optimization Sources/App/LoginItem.swift Sources/{Shared,Office,MenuBar,Mouse,Keyboard}/*.swift \
    Tests/*.swift -o "$work/check"
"$work/check"
