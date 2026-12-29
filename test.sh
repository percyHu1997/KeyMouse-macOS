#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
swiftc -target "$(uname -m)-apple-macos14.0" \
    Sources/App/LoginItem.swift Sources/MenuBar/{MenuIcon,Power}.swift \
    Sources/Mouse/{Protocol,Receiver}.swift \
    Sources/Keyboard/{KeyboardProtocol,KeyboardLink}.swift \
    Tests/*.swift -o "$work/check"
"$work/check"
