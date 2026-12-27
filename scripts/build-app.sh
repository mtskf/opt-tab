#!/bin/bash
# Builds build/OptTab.app. These variables change the build:
#   CODESIGN_IDENTITY  sign with this certificate; the default is ad hoc
#   VERSION            the app's version; the default is 0.1.0
#   UNIVERSAL=1        build for Apple silicon and Intel; needs Xcode
set -euo pipefail
cd "$(dirname "$0")/.."

app="build/OptTab.app"
options=(-c release)
if [ "${UNIVERSAL:-}" = 1 ]; then options+=(--arch arm64 --arch x86_64); fi
swift build "${options[@]}" --product OptTab
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build "${options[@]}" --show-bin-path)/OptTab" "$app/Contents/MacOS/OptTab"
cp -R Resources/*.lproj "$app/Contents/Resources/"
# The licence of the Incognito icon must come with every copy of the app.
cp THIRD-PARTY-NOTICES.txt "$app/Contents/Resources/"

# The icon is drawn in code by the developer tool, which is not part of the app.
swift run LiveTest --icon build/AppIcon.iconset
iconutil --convert icns --output "$app/Contents/Resources/AppIcon.icns" build/AppIcon.iconset

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleExecutable</key><string>OptTab</string>
    <key>CFBundleIdentifier</key><string>local.opttab</string>
    <key>CFBundleName</key><string>OptTab</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST

plutil -replace CFBundleShortVersionString -string "${VERSION:-0.1.0}" "$app/Contents/Info.plist"

# Hardened runtime, no entitlements. Apple notarises only signatures with a timestamp from its server.
identity="${CODESIGN_IDENTITY:--}"
timestamp=--timestamp=none
if [[ "$identity" == "Developer ID"* ]]; then timestamp=--timestamp; fi
codesign --force --options runtime "$timestamp" --sign "$identity" "$app"
codesign --verify --strict --verbose=2 "$app"
echo "Built $PWD/$app"
