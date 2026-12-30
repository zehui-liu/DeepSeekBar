#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Builds (unless --no-build) and installs the app into /Applications/DeepSeekBar.app,
# then relaunches it from there. The launch-at-login item is re-pointed to the
# installed copy automatically by macOS (same bundle id + signature).
# Usage: scripts/install.sh [--no-build]
set -euo pipefail
cd "$(dirname "$0")/.."

TARGET="/Applications/DeepSeekBar.app"

if [ "${1:-}" != "--no-build" ]; then
  ./scripts/bundle.sh release
fi

if [ ! -d dist/DeepSeekBar.app ]; then
  echo "error: dist/DeepSeekBar.app not found; run scripts/bundle.sh release first" >&2
  exit 1
fi

pkill -x DeepSeekBar 2>/dev/null || true
sleep 0.5
rm -rf "$TARGET"
ditto dist/DeepSeekBar.app "$TARGET"
open "$TARGET"
echo "Installed $TARGET and launched"
