#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/键鼠设置.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/Mouse.iconset"
swiftc Assets/Icon.swift -framework AppKit -o "$work/icon"
"$work/icon" "$work/Mouse.iconset"
iconutil -c icns -o "$app/Contents/Resources/KeyboardMouse.icns" "$work/Mouse.iconset"
cp Assets/Info.plist "$app/Contents/"
# The 214 pt sidebar uses < 480 physical pixels at 2x. Keep the full original in source.
mkdir -p "$app/Contents/Resources/Mouse"
sips --resampleHeight 720 Assets/Mouse/porcelain.png --out "$app/Contents/Resources/Mouse/porcelain.png" >/dev/null
sips --resampleHeight 480 Assets/Mouse/aj199.png --out "$app/Contents/Resources/Mouse/aj199.png" >/dev/null
for cpu in x86_64 arm64; do
    swiftc -Osize -whole-module-optimization -Xlinker -dead_strip -target "$cpu-apple-macos14.0" Sources/*/*.swift -o "$work/$cpu"
    strip -x "$work/$cpu"
done
lipo -create "$work/x86_64" "$work/arm64" -output "$app/Contents/MacOS/M600Control"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --deep --strict "$app"
out="${1:-build}"
mkdir -p "$out"
ditto --norsrc --noextattr "$app" "$out/键鼠设置.app"
codesign --verify --deep --strict "$out/键鼠设置.app"
echo "Built $out/键鼠设置.app"
