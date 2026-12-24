#!/bin/bash
set -eu
cd "$(dirname "$0")"
app="$HOME/Applications/TiboAX.app"
mkdir -p "$app/Contents/"{MacOS,Resources}
swiftc -O Detector.swift Overlay.swift Pictures.swift main.swift -o "$app/Contents/MacOS/TiboAX"
cp levels.png "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleName</key><string>TiboAX</string>
<key>CFBundleExecutable</key><string>TiboAX</string>
<key>CFBundleIdentifier</key><string>local.tibo.ax</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.1.0</string>
<key>CFBundleVersion</key><string>2</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
codesign --verify --strict "$app"
