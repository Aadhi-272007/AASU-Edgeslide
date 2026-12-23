#!/bin/sh
set -e
cd "$(dirname "$0")"
mkdir -p EdgeSlide.app/Contents/MacOS
swiftc -O main.swift -o EdgeSlide.app/Contents/MacOS/EdgeSlide
cat > EdgeSlide.app/Contents/Info.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>EdgeSlide</string>
<key>CFBundleIdentifier</key><string>local.edgeslide</string>
<key>CFBundleName</key><string>EdgeSlide</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - EdgeSlide.app
tccutil reset Accessibility local.edgeslide || true   # drop the stale permission
echo "Built EdgeSlide.app"
pkill -x EdgeSlide && sleep 1 || true   # close the old copy
open EdgeSlide.app
