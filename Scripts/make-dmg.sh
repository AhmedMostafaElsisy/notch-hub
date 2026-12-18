#!/usr/bin/env bash
# Builds a release NotchHub.app and packs it into build/NotchHub-<version>.dmg,
# with an Applications shortcut to drag it onto.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# Shared builds are signed ad hoc: a personal "Apple Development" certificate would put your
# Apple ID email inside the app. Set NOTCHHUB_SIGN_IDENTITY to sign with something else.
NOTCHHUB_SIGN_IDENTITY="${NOTCHHUB_SIGN_IDENTITY:--}" "$ROOT/Scripts/bundle.sh" release
APP="$ROOT/build/NotchHub.app"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
DMG="$ROOT/build/NotchHub-$VERSION.dmg"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"

rm -f "$DMG"
hdiutil create -volname "NotchHub $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
echo "Built: $DMG"
echo "Not notarized: teammates open it the first time with right-click → Open."
