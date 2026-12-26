#!/bin/bash
# Builds Focus Glow. Run `./build.sh install` to also put it in ~/Applications and open it.
set -euo pipefail
cd "$(dirname "$0")"
app="build/Focus Glow.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp icon/AppIcon.icns "$app/Contents/Resources/"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" *.swift -o "$app/Contents/MacOS/FocusGlow"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.focusglow</string>
<key>CFBundleName</key><string>Focus Glow</string>
<key>CFBundleExecutable</key><string>FocusGlow</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
if [ "${1:-}" = install ]; then
  mkdir -p ~/Applications
  pkill -x FocusGlow || true
  rm -rf ~/Applications/"Focus Glow.app"
  ditto "$app" ~/Applications/"Focus Glow.app"
  open ~/Applications/"Focus Glow.app"
fi
