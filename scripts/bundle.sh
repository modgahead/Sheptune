#!/bin/bash
# Builds Sheptune and assembles build/Sheptune.app.
# Signs with the "Sheptune Dev" certificate when it exists (see make-cert.sh), so macOS
# keeps the Accessibility permission across rebuilds; otherwise falls back to ad-hoc signing.
set -euo pipefail
cd "$(dirname "$0")/.."

IDENTITY="Sheptune Dev"
APP="build/Sheptune.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Sheptune" "$APP/Contents/MacOS/Sheptune"
# Resource bundles of Swift package dependencies, if any.
find "$BIN" -maxdepth 1 -name '*.bundle' -exec cp -R {} "$APP/Contents/Resources/" \;
# App icon; regenerate with scripts/make-icon.sh.
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Sheptune</string>
    <key>CFBundleDisplayName</key><string>Sheptune</string>
    <key>CFBundleIdentifier</key><string>local.sheptune</string>
    <key>CFBundleExecutable</key><string>Sheptune</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
    <key>NSMicrophoneUsageDescription</key>
    <string>Sheptune listens while you hold the dictation key and turns your speech into text on this Mac.</string>
</dict>
</plist>
PLIST

if security find-certificate -c "$IDENTITY" >/dev/null 2>&1; then
    codesign --force --sign "$IDENTITY" "$APP"
    echo "Signed with \"$IDENTITY\"."
else
    codesign --force --sign - "$APP"
    echo "warning: \"$IDENTITY\" certificate not found; signed ad-hoc." >&2
    echo "         macOS will ask for Accessibility again after every rebuild. Run scripts/make-cert.sh once to fix." >&2
fi
echo "Built $APP"
