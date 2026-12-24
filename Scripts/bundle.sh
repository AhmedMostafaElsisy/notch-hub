#!/usr/bin/env bash
# Build NotchHub and wrap it in a .app bundle (needed for the Automation and Calendar
# permission prompts). Usage: Scripts/bundle.sh [debug|release]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
CONFIG="${1:-release}"

swift build -c "$CONFIG"
BIN="$(swift build -c "$CONFIG" --show-bin-path)/NotchHub"
APP="$ROOT/build/NotchHub.app"
CONTENTS="$APP/Contents"

rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources"
cp "$BIN" "$CONTENTS/MacOS/NotchHub"
# Debug symbols carry the paths of the machine that built the app; release builds leave them out.
if [ "$CONFIG" = release ]; then strip -S "$CONTENTS/MacOS/NotchHub"; fi
cp -R "$ROOT/Resources/Jingles" "$CONTENTS/Resources/Jingles"
cp "$ROOT/Resources/AppIcon.icns" "$CONTENTS/Resources/AppIcon.icns"

cat > "$CONTENTS/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>NotchHub</string>
  <key>CFBundleDisplayName</key><string>NotchHub</string>
  <key>CFBundleIdentifier</key><string>dev.notchhub.NotchHub</string>
  <key>CFBundleExecutable</key><string>NotchHub</string>
  <key>CFBundleVersion</key><string>4</string>
  <key>CFBundleShortVersionString</key><string>1.3.1</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCalendarsFullAccessUsageDescription</key>
  <string>NotchHub shows your meetings for today and this week, counts down to the next call and plays the jingle.</string>
  <key>NSCalendarsUsageDescription</key>
  <string>NotchHub shows your meetings for today and this week, counts down to the next call and plays the jingle.</string>
  <key>NSAppleEventsUsageDescription</key>
  <string>NotchHub reads what is playing in Spotify and YouTube in Chrome, and sends play, pause, next and previous.</string>
</dict>
</plist>
PLIST

# Sign with a stable identity so macOS keeps Calendar / Automation permissions across rebuilds
# (an ad-hoc signature changes every build, and macOS then forgets them).
# Order: $NOTCHHUB_SIGN_IDENTITY, else .signing-identity, else your first "Apple Development" certificate (free with any
# Apple ID in Xcode → Settings → Accounts), else ad hoc.
IDENTITY="${NOTCHHUB_SIGN_IDENTITY:-}"
# A personal choice, kept out of git: put a certificate's SHA-1 or name in .signing-identity.
if [[ -z "$IDENTITY" && -f "$ROOT/.signing-identity" ]]; then
  IDENTITY="$(head -n 1 "$ROOT/.signing-identity")"
fi
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | awk -F'"' '/Apple Development/ {print $2; exit}')"
fi
if [[ -n "$IDENTITY" ]]; then
  codesign --force --sign "$IDENTITY" "$APP"
  echo "Signed with: $IDENTITY"
else
  codesign --force --sign - "$APP"
  echo "Signed ad hoc: permissions will be asked again after each rebuild."
fi
echo "Built: $APP"
