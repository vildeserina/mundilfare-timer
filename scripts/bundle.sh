#!/bin/bash
# Bygger Mundilfare og pakker den som .app-bundle i dist/Mundilfare.app.
# Én-linjes bygg: ./scripts/bundle.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CONFIG="${1:-release}"
APP="$ROOT/dist/Mundilfare.app"

cd "$ROOT"
swift build -c "$CONFIG"

BIN="$(swift build -c "$CONFIG" --show-bin-path)/Mundilfare"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Mundilfare"
cp "$ROOT/Mundilfare/Info.plist" "$APP/Contents/Info.plist"

# Ad-hoc-signering: gir TCC en stabil identitet lokalt.
codesign --force --sign - "$APP"

echo "OK: $APP"
