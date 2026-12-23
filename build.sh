#!/bin/bash
set -eu
cd "$(dirname "$0")"
stage="$(mktemp -d /tmp/CloudLater.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
dest="$stage/CloudLater.app/Contents"
mkdir -p "$dest/MacOS"
cat > "$dest/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>CloudLater</string>
<key>CFBundleIdentifier</key><string>local.cloudlater.mac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>CloudLater</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
/usr/bin/xcrun swiftc -target "$(uname -m)-apple-macos13.0" CloudLater.swift -o "$dest/MacOS/CloudLater"
/usr/bin/codesign --force --sign - "$stage/CloudLater.app"
/usr/bin/codesign --verify --strict "$stage/CloudLater.app"
"$dest/MacOS/CloudLater" --test
/usr/bin/ditto --norsrc "$stage/CloudLater.app" ./CloudLater.app
