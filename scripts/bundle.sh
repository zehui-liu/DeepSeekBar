#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Build DeepSeekBar and assemble a minimal .app bundle.
# Signs with the stable local identity "DeepSeekBar Dev" when present (run
# scripts/setup-signing.sh once), otherwise falls back to ad-hoc signing.
# Usage: scripts/bundle.sh [debug|release] [--run]
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="release"
RUN=0
for arg in "$@"; do
  case "$arg" in
    debug|release) CONFIG="$arg" ;;
    --run) RUN=1 ;;
    *) echo "Unknown argument: $arg" >&2; exit 2 ;;
  esac
done

# The native build system is used because this machine only has Command Line Tools.
swift build --build-system native -c "$CONFIG"
BIN_DIR="$(swift build --build-system native -c "$CONFIG" --show-bin-path)"
APP="dist/DeepSeekBar.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/DeepSeekBar" "$APP/Contents/MacOS/DeepSeekBar"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"
SIGN_IDENTITY="${DEEPSEEKBAR_SIGN_IDENTITY:-DeepSeekBar Dev}"
if security find-identity -p codesigning "$KEYCHAIN" 2>/dev/null | grep -qF "\"$SIGN_IDENTITY\""; then
  codesign --force --sign "$SIGN_IDENTITY" "$APP"
  echo "Signed with identity: $SIGN_IDENTITY"
else
  echo "warning: signing identity \"$SIGN_IDENTITY\" not found; using ad-hoc signature." >&2
  echo "         Run scripts/setup-signing.sh once, otherwise macOS will ask for the Keychain password after every rebuild." >&2
  codesign --force --sign - "$APP"
fi

echo "Built $APP"
if [ "$RUN" -eq 1 ]; then
  open "$APP"
fi
