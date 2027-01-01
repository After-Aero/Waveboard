#!/bin/zsh -ef
cd "${0:A:h}"
out="$PWD/build/Waveboard.app"
mkdir -p "$out/Contents/"{MacOS,Resources} AppIcon.iconset
export CLANG_MODULE_CACHE_PATH="$PWD/.cache"
swiftc -swift-version 5 MakeIcon.swift -o build/MakeIcon
./build/MakeIcon
iconutil -c icns AppIcon.iconset -o "$out/Contents/Resources/AppIcon.icns"
plutil -lint Info.plist
cp Info.plist "$out/Contents/Info.plist"
swiftc -swift-version 5 -target arm64-apple-macos13.0 -O Connection.swift Pairing.swift Sync.swift App.swift main.swift -o "$out/Contents/MacOS/Waveboard"
codesign --force --sign - --timestamp=none "$out"
codesign --verify --strict --verbose=2 "$out"
