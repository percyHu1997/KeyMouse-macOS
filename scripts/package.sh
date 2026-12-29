#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Assets/Info.plist)
dest="$PWD/dist"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
./test.sh
./build.sh "$work/build"
file="KeyMouse-macOS-$version-universal.zip"
mkdir -p "$dest"
# Mark Chinese names as UTF-8 so both Archive Utility and other ZIP readers agree.
COPYFILE_DISABLE=1 LC_ALL=en_US.UTF-8 /usr/bin/tar --format zip --no-mac-metadata --no-xattrs \
    -cf "$work/$file" -C "$work/build" "键鼠设置.app"
ditto -xk "$work/$file" "$work/check"
diff -qr "$work/build/键鼠设置.app" "$work/check/键鼠设置.app"
codesign --verify --deep --strict "$work/check/键鼠设置.app"
lipo "$work/check/键鼠设置.app/Contents/MacOS/M600Control" -verify_arch x86_64 arm64
mv "$work/$file" "$dest/"
cd "$dest"
shasum -a 256 "$file" > SHA256SUMS.txt
shasum -a 256 -c SHA256SUMS.txt
