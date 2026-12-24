#!/bin/bash
# Installs (or updates) NotchHub from its latest GitHub release:
#
#   curl -fsSL https://raw.githubusercontent.com/AhmedMostafaElsisy/notch-hub/main/Scripts/install.sh | bash
#
# No sudo. It downloads the .dmg, checks it against the SHA-256 GitHub publishes for it,
# and copies NotchHub.app to Applications. Settings and tasks are kept.
#
# NOTCHHUB_INSTALL_DIR=<folder>  install somewhere else
# NOTCHHUB_NO_OPEN=1             don't open the app afterwards
set -euo pipefail

REPO="AhmedMostafaElsisy/notch-hub"
BUNDLE_ID="dev.notchhub.NotchHub"
WORK=""
MOUNT=""
STAGED=""

say()  { printf '%s\n' "$*"; }
fail() { printf 'Error: %s\n' "$*" >&2; exit 1; }

cleanup() {
  if [ -n "$MOUNT" ]; then hdiutil detach "$MOUNT" -quiet >/dev/null 2>&1 || true; fi
  if [ -n "$STAGED" ]; then rm -rf "$STAGED"; fi
  if [ -n "$WORK" ]; then rm -rf "$WORK"; fi
}

check_mac() {
  [ "$(uname -s)" = "Darwin" ] || fail "NotchHub is a macOS app."
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)" = "1" ] \
    || fail "NotchHub needs a Mac with Apple Silicon (M1 or later)."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "NotchHub needs macOS 14 or later."
}

# Quits only the copy being replaced, never one running from another folder.
quit_running() {
  local binary="$1/Contents/MacOS/NotchHub" pids i
  pids="$(ps -Axo pid=,comm= | awk -v b="$binary" '{ p=$1; sub(/^ *[0-9]+ +/, ""); if ($0 == b) print p }')"
  [ -n "$pids" ] || return 0
  say "Quitting the running NotchHub…"
  # shellcheck disable=SC2086
  kill $pids 2>/dev/null || true
  for i in $(seq 1 50); do
    # shellcheck disable=SC2086
    kill -0 $pids 2>/dev/null || return 0
    sleep 0.2
  done
  fail "NotchHub is still running. Quit it and run this again."
}

main() {
  trap cleanup EXIT
  check_mac

  local dest="${NOTCHHUB_INSTALL_DIR:-/Applications}"
  [ -d "$dest" ] || fail "$dest does not exist."
  [ -w "$dest" ] || fail "You can't write to $dest. Set NOTCHHUB_INSTALL_DIR to a folder you own, such as ~/Applications."
  dest="$(cd "$dest" && pwd -P)"
  local app="$dest/NotchHub.app"

  WORK="$(mktemp -d)"
  say "Finding the latest release…"
  curl -fsSL --retry 2 -o "$WORK/release.json" "https://api.github.com/repos/$REPO/releases/latest" \
    || fail "Couldn't reach GitHub. Check your connection and try again."

  local tag version name="" digest="" i=0
  tag="$(plutil -extract tag_name raw -o - "$WORK/release.json")" || fail "GitHub's answer wasn't understood."
  version="${tag#v}"
  [[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ ]] || fail "Unexpected version '$version'."
  while name="$(plutil -extract "assets.$i.name" raw -o - "$WORK/release.json" 2>/dev/null)"; do
    if [ "$name" = "NotchHub-$version.dmg" ]; then
      digest="$(plutil -extract "assets.$i.digest" raw -o - "$WORK/release.json" 2>/dev/null)" || digest=""
      break
    fi
    i=$((i + 1))
  done
  [ "$name" = "NotchHub-$version.dmg" ] || fail "Release $tag has no NotchHub-$version.dmg."
  [[ "$digest" =~ ^sha256:[0-9a-f]{64}$ ]] || fail "Release $tag has no checksum, so it can't be checked."

  say "Downloading NotchHub ${version}…"
  curl -fL --retry 2 --progress-bar -o "$WORK/NotchHub.dmg" \
    "https://github.com/$REPO/releases/download/$tag/NotchHub-$version.dmg" || fail "The download failed."
  [ "sha256:$(shasum -a 256 "$WORK/NotchHub.dmg" | cut -d' ' -f1)" = "$digest" ] \
    || fail "The download doesn't match its checksum. Nothing was installed."

  mkdir "$WORK/mount"
  hdiutil attach "$WORK/NotchHub.dmg" -nobrowse -readonly -mountpoint "$WORK/mount" >/dev/null 2>&1 \
    || fail "Couldn't open the .dmg."
  MOUNT="$WORK/mount"
  local source="$MOUNT/NotchHub.app"
  [ "$(plutil -extract CFBundleIdentifier raw -o - "$source/Contents/Info.plist" 2>/dev/null)" = "$BUNDLE_ID" ] \
    || fail "The .dmg doesn't contain NotchHub."
  codesign --verify --deep --strict "$source" 2>/dev/null || fail "The app in the .dmg is damaged."

  # Copy next to the old app first, so a failed copy never leaves you without one.
  STAGED="$(mktemp -d "$dest/.notchhub-install.XXXXXX")"
  ditto "$source" "$STAGED/NotchHub.app" || fail "Couldn't copy NotchHub to $dest."
  quit_running "$app"
  if [ -e "$app" ]; then mv "$app" "$STAGED/old.app" || fail "Couldn't replace $app."; fi
  if ! mv "$STAGED/NotchHub.app" "$app"; then
    if [ -e "$STAGED/old.app" ]; then mv "$STAGED/old.app" "$app"; fi
    fail "Couldn't install to $dest. Your previous version was put back."
  fi

  say "Installed NotchHub $version in $dest."
  if [ -z "${NOTCHHUB_NO_OPEN:-}" ]; then
    open "$app" || fail "Installed, but it couldn't be opened. Open it from $dest."
    say "Hover the notch to open it."
  fi
}

# Everything runs from here, so a half-downloaded script does nothing.
main "$@"
