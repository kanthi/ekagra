#!/bin/sh
# Builds the latest Ekagra release, stops any running instance, installs to ~/Applications/Ekagra.app,
# and launches it. Keeps bundle.sh build-only so VM scripts (scripts/tart/deploy.sh) don't launch on host.
#
#   ./scripts/install.sh                uses ../VERSION (or VERSION/BUILD env overrides)
#   SKIP_BUILD=1 ./scripts/install.sh   installs the already-built build/Ekagra.app
set -e
cd "$(dirname "$0")/.."

if [ "${SKIP_BUILD:-0}" != "1" ]; then
  ./scripts/bundle.sh
fi

APP="$PWD/build/Ekagra.app"
DEST_DIR="$HOME/Applications"
DEST="$DEST_DIR/Ekagra.app"
[ -d "$APP" ] || { echo "Missing $APP; run ./scripts/bundle.sh first." >&2; exit 1; }

# Stop any running Ekagra gracefully first, then force-stop if still alive.
if pgrep -x Ekagra >/dev/null 2>&1; then
  osascript -e 'tell application "Ekagra" to quit' >/dev/null 2>&1 || true
  i=0
  while pgrep -x Ekagra >/dev/null 2>&1 && [ "$i" -lt 20 ]; do
    sleep 0.25
    i=$((i + 1))
  done
  if pgrep -x Ekagra >/dev/null 2>&1; then
    pkill -x Ekagra 2>/dev/null || true
    sleep 0.5
  fi
fi

mkdir -p "$DEST_DIR"
rm -rf "$DEST"
ditto "$APP" "$DEST"
xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$DEST/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$DEST/Contents/Info.plist")"

open "$DEST"
sleep 1
if pgrep -x Ekagra >/dev/null 2>&1; then
  echo "Installed and launched $DEST ($VERSION ($BUILD))."
else
  echo "Installed $DEST ($VERSION ($BUILD)), but Ekagra process was not detected yet." >&2
  exit 1
fi
