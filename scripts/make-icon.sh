#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Renders Resources/icon/deepseekbar-icon.svg to Resources/AppIcon.icns (via headless Chrome + iconutil).
# Usage: scripts/make-icon.sh
set -euo pipefail
cd "$(dirname "$0")/.."

CHROME="${CHROME_BIN:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
SVG="$PWD/Resources/icon/deepseekbar-icon.svg"
OUT="Resources/AppIcon.icns"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

"$CHROME" --headless=new --disable-gpu --hide-scrollbars \
  --default-background-color=00000000 \
  --window-size=1024,1024 \
  --screenshot="$TMP/icon_1024.png" \
  "file://$SVG" >/dev/null 2>&1

ICONSET="$TMP/AppIcon.iconset"
mkdir -p "$ICONSET"
for spec in "16 16x16" "32 16x16@2x" "32 32x32" "64 32x32@2x" "128 128x128" "256 128x128@2x" "256 256x256" "512 256x256@2x" "512 512x512" "1024 512x512@2x"; do
  set -- $spec
  sips -z "$1" "$1" "$TMP/icon_1024.png" --out "$ICONSET/icon_$2.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$OUT"
echo "Wrote $OUT"
