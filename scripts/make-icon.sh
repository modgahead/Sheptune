#!/bin/bash
# Renders the app icon and writes Resources/AppIcon.icns (run again after editing make-icon.swift).
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
SET="$WORK/AppIcon.iconset"
mkdir -p "$SET" Resources

swift scripts/make-icon.swift "$WORK/icon.png"
for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$WORK/icon.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
    sips -z "$((s * 2))" "$((s * 2))" "$WORK/icon.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
