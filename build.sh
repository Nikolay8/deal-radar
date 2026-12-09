#!/bin/zsh
# Builds DealRadar.app as a universal binary (Apple silicon + Intel).
# Usage:  ./build.sh        build DealRadar.app
#         ./build.sh zip    also create DealRadar.zip for sharing
set -e
cd "$(dirname "$0")"
swift build -c release --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/DealRadar"

APP="DealRadar.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Deal Radar</string>
<key>CFBundleDisplayName</key><string>Deal Radar</string>
<key>CFBundleIdentifier</key><string>local.dealradar</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleExecutable</key><string>DealRadar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
# Ad-hoc signature (not notarized): users must right-click > Open the first time.
codesign --force --sign - "$APP" >/dev/null 2>&1 || true
echo "Done: $PWD/$APP ($(lipo -archs "$APP/Contents/MacOS/DealRadar"))"

if [[ "$1" == "zip" ]]; then
  rm -f DealRadar.zip
  ditto -c -k --norsrc --noextattr --keepParent "$APP" DealRadar.zip
  echo "Done: $PWD/DealRadar.zip"
fi
