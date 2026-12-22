#!/bin/bash
# Builds build/Lantern.app (release, universal arm64 + x86_64). Needs only the Xcode Command Line Tools.
#   ./build.sh                 local build
#   VERSION=1.2.0 ./build.sh   also stamps the version and writes dist/Lantern-1.2.0.zip + .sha256
set -euo pipefail
cd "$(dirname "$0")"
VERSION="${VERSION:-}"

# Command Line Tools can't build multi-arch in one go, so build each slice and lipo them.
for arch in arm64 x86_64; do swift build -c release --arch "$arch" --scratch-path ".build/$arch"; done

APP=build/Lantern.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
lipo -create .build/arm64/release/Lantern .build/x86_64/release/Lantern -output "$APP/Contents/MacOS/Lantern"
cp Info.plist "$APP/Contents/"
cp AppIcon.icns "$APP/Contents/Resources/"   # redraw with: swift scripts/icon.swift
if [ -n "$VERSION" ]; then
    /usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" \
        -c "Set :CFBundleVersion $(git rev-list --count HEAD)" "$APP/Contents/Info.plist"
fi
codesign --force --sign - "$APP"
"$APP/Contents/MacOS/Lantern" --selftest
echo "Built $APP ($(lipo -archs "$APP/Contents/MacOS/Lantern"))"

if [ -n "$VERSION" ]; then
    mkdir -p dist
    ZIP="dist/Lantern-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"   # ditto keeps the bundle's signature and metadata intact
    (cd dist && shasum -a 256 "Lantern-$VERSION.zip" > "Lantern-$VERSION.zip.sha256")
    echo "Packaged $ZIP"
fi
