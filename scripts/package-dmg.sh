#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="StarBar"
APP_PATH=""
OUTPUT_DIR=""
VERSION=""
BUILD_NUMBER=""
VOLUME_NAME="StarBar"
DMG_SIZE="${DMG_SIZE:-100m}"
SKIP_NOTARIZE=0
DMG_SIGN_IDENTITY=""

usage() {
  cat <<'USAGE'
Usage: scripts/package-dmg.sh --app PATH [options]

Creates a drag-to-Applications DMG from a signed StarBar.app, submits the DMG
to Apple notarization, staples the ticket, and verifies Gatekeeper acceptance.

Options:
  --app PATH              Signed StarBar.app to package.
  --output-dir DIR        Destination directory. Defaults to the app's release dir
                          when PATH is .../export/StarBar.app, otherwise cwd.
  --version VERSION       Version for the DMG filename. Defaults to app Info.plist.
  --build-number NUMBER   Build number for the DMG filename. Defaults to app Info.plist.
  --volume-name NAME      Mounted DMG volume name. Defaults to StarBar.
  --sign-identity NAME    Optional Developer ID identity for signing the DMG
                          container before notarization.
  --skip-notarize         Create the DMG only; do not submit to Apple.
  -h, --help              Show this help.

Example:
  scripts/package-dmg.sh --app .asc/artifacts/StarBar-1.0-1-20260601-232719/export/StarBar.app
USAGE
}

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

abs_path() {
  local path="$1"
  local dir
  local base
  dir="$(cd "$(dirname "$path")" && pwd)"
  base="$(basename "$path")"
  printf '%s/%s\n' "$dir" "$base"
}

app_plist_value() {
  local key="$1"
  /usr/libexec/PlistBuddy -c "Print :$key" "$APP_PATH/Contents/Info.plist" 2>/dev/null || true
}

developer_id_identity() {
  security find-identity -v -p codesigning 2>/dev/null |
    awk -F'"' '/Developer ID Application/ && $0 !~ /CSSMERR/ { print $2; exit }'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --app)
      [[ $# -ge 2 ]] || fail "--app requires a value"
      APP_PATH="$2"
      shift 2
      ;;
    --output-dir)
      [[ $# -ge 2 ]] || fail "--output-dir requires a value"
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --version)
      [[ $# -ge 2 ]] || fail "--version requires a value"
      VERSION="$2"
      shift 2
      ;;
    --build-number)
      [[ $# -ge 2 ]] || fail "--build-number requires a value"
      BUILD_NUMBER="$2"
      shift 2
      ;;
    --volume-name)
      [[ $# -ge 2 ]] || fail "--volume-name requires a value"
      VOLUME_NAME="$2"
      shift 2
      ;;
    --sign-identity)
      [[ $# -ge 2 ]] || fail "--sign-identity requires a value"
      DMG_SIGN_IDENTITY="$2"
      shift 2
      ;;
    --skip-notarize)
      SKIP_NOTARIZE=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "unknown option: $1"
      ;;
  esac
done

[[ -n "$APP_PATH" ]] || fail "--app is required"
[[ -d "$APP_PATH" ]] || fail "app not found: $APP_PATH"
APP_PATH="$(abs_path "$APP_PATH")"

if [[ -z "$OUTPUT_DIR" ]]; then
  if [[ "$(basename "$(dirname "$APP_PATH")")" == "export" ]]; then
    OUTPUT_DIR="$(cd "$(dirname "$APP_PATH")/.." && pwd)"
  else
    OUTPUT_DIR="$PWD"
  fi
else
  mkdir -p "$OUTPUT_DIR"
  OUTPUT_DIR="$(cd "$OUTPUT_DIR" && pwd)"
fi

require_cmd codesign
require_cmd ditto
require_cmd hdiutil
require_cmd osascript
require_cmd spctl
require_cmd security
require_cmd xcrun
if [[ "$SKIP_NOTARIZE" -eq 0 ]]; then
  require_cmd asc
fi

VERSION="${VERSION:-$(app_plist_value CFBundleShortVersionString)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(app_plist_value CFBundleVersion)}"
[[ -n "$VERSION" ]] || fail "could not read CFBundleShortVersionString"
[[ -n "$BUILD_NUMBER" ]] || fail "could not read CFBundleVersion"

DMG_BASENAME="${APP_NAME}-${VERSION}-${BUILD_NUMBER}"
STAGE_DIR="$OUTPUT_DIR/dmg-stage"
BACKGROUND_DIR="$STAGE_DIR/.background"
BACKGROUND_IMAGE="$BACKGROUND_DIR/background.png"
BACKGROUND_SCRIPT="$ROOT_DIR/scripts/render-dmg-background.swift"
APP_ICON_PNG="$ROOT_DIR/StarBar/Assets.xcassets/AppIcon.appiconset/app-icon-1024.png"
RW_DMG="$OUTPUT_DIR/${DMG_BASENAME}-rw.dmg"
FINAL_DMG="$OUTPUT_DIR/${DMG_BASENAME}.dmg"
NOTARIZATION_JSON="$OUTPUT_DIR/dmg-notarization.json"
MOUNT_DIR=""
ATTACH_PLIST=""

cleanup() {
  if [[ -n "$MOUNT_DIR" && -d "$MOUNT_DIR" ]]; then
    hdiutil detach "$MOUNT_DIR" -quiet >/dev/null 2>&1 || true
  fi
  if [[ -n "$ATTACH_PLIST" ]]; then
    rm -f "$ATTACH_PLIST"
  fi
}
trap cleanup EXIT

printf 'Verifying source app signature...\n'
CODESIGN_DETAILS="$(codesign -dvvv "$APP_PATH" 2>&1)"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "Authority=Developer ID Application" || fail "source app is not signed with a Developer ID Application certificate"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "^Timestamp=" || fail "source app signature does not include a secure timestamp"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "flags=.*runtime" || fail "source app signature does not include hardened runtime"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"
spctl -a -vvv -t execute "$APP_PATH"

printf 'Preparing DMG staging folder...\n'
rm -rf "$STAGE_DIR"
rm -f "$RW_DMG" "$FINAL_DMG"
mkdir -p "$STAGE_DIR" "$BACKGROUND_DIR"
ditto "$APP_PATH" "$STAGE_DIR/${APP_NAME}.app"
ln -s /Applications "$STAGE_DIR/Applications"
if [[ -f "$BACKGROUND_SCRIPT" && -f "$APP_ICON_PNG" ]]; then
  printf 'Rendering branded DMG background...\n'
  swift "$BACKGROUND_SCRIPT" "$BACKGROUND_IMAGE" "$APP_ICON_PNG"
else
  printf 'warning: DMG background assets missing; continuing with plain Finder background.\n' >&2
fi

printf 'Creating read-write DMG...\n'
hdiutil create "$RW_DMG" \
  -volname "$VOLUME_NAME" \
  -srcfolder "$STAGE_DIR" \
  -fs HFS+ \
  -format UDRW \
  -size "$DMG_SIZE" \
  -quiet

MOUNT_DIR="$(mktemp -d "/tmp/${APP_NAME}.dmg.XXXXXX")"
rm -rf "$MOUNT_DIR"
ATTACH_PLIST="$(mktemp "/tmp/${APP_NAME}.attach.XXXXXX.plist")"
hdiutil attach "$RW_DMG" -readwrite -noverify -plist > "$ATTACH_PLIST"
MOUNT_DIR=""
for index in 0 1 2 3 4; do
  MOUNT_DIR="$(/usr/libexec/PlistBuddy -c "Print :system-entities:$index:mount-point" "$ATTACH_PLIST" 2>/dev/null || true)"
  if [[ -n "$MOUNT_DIR" ]]; then
    break
  fi
done
[[ -n "$MOUNT_DIR" && -d "$MOUNT_DIR" ]] || fail "could not determine mounted DMG path"

printf 'Configuring Finder drag-to-Applications layout...\n'
if ! osascript <<APPLESCRIPT
tell application "Finder"
  set dmgFolder to POSIX file "$MOUNT_DIR" as alias
  set backgroundImage to POSIX file "$MOUNT_DIR/.background/background.png" as alias
  open dmgFolder
  delay 1
  set dmgWindow to container window of dmgFolder
  set current view of dmgWindow to icon view
  try
    set toolbar visible of dmgWindow to false
  end try
  try
    set statusbar visible of dmgWindow to false
  end try
  set bounds of dmgWindow to {200, 120, 900, 590}
  set viewOptions to icon view options of dmgWindow
  set icon size of viewOptions to 112
  set arrangement of viewOptions to not arranged
  try
    set label position of viewOptions to bottom
    set text size of viewOptions to 13
  end try
  set background picture of viewOptions to backgroundImage
  set position of item "$APP_NAME.app" of dmgFolder to {176, 218}
  set position of item "Applications" of dmgFolder to {524, 218}
  update dmgFolder without registering applications
  set selection to {}
  delay 1.5
  try
    close dmgWindow
  end try
end tell
APPLESCRIPT
then
  printf 'warning: Finder layout automation failed; DMG still contains the app and Applications shortcut.\n' >&2
fi

sync
sleep 1
hdiutil detach "$MOUNT_DIR" -quiet
MOUNT_DIR=""

printf 'Compressing final DMG...\n'
hdiutil convert "$RW_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -o "$FINAL_DMG" \
  -quiet
rm -f "$RW_DMG"

DMG_SIGN_IDENTITY="${DMG_SIGN_IDENTITY:-$(developer_id_identity)}"
if [[ -n "$DMG_SIGN_IDENTITY" ]]; then
  printf 'Signing DMG container with %s...\n' "$DMG_SIGN_IDENTITY"
  codesign --force --timestamp --sign "$DMG_SIGN_IDENTITY" "$FINAL_DMG"
  codesign --verify --verbose=2 "$FINAL_DMG"
else
  printf 'warning: no local Developer ID Application identity found; DMG container will be notarized but not code-signed.\n' >&2
fi

if [[ "$SKIP_NOTARIZE" -eq 1 ]]; then
  printf 'Skipping DMG notarization. DMG ready at %s\n' "$FINAL_DMG"
  exit 0
fi

printf 'Submitting DMG to Apple notarization...\n'
asc notarization submit \
  --file "$FINAL_DMG" \
  --wait \
  --poll-interval "${NOTARIZATION_POLL_INTERVAL:-30s}" \
  --timeout "${NOTARIZATION_TIMEOUT:-1h}" \
  --output json | tee "$NOTARIZATION_JSON"

printf 'Stapling DMG notarization ticket...\n'
xcrun stapler staple "$FINAL_DMG"
xcrun stapler validate "$FINAL_DMG"

printf 'Verifying DMG with Gatekeeper...\n'
if [[ -n "$DMG_SIGN_IDENTITY" ]]; then
  spctl -a -vvv -t open --context context:primary-signature "$FINAL_DMG"
else
  printf 'warning: skipped Gatekeeper primary-signature check because the DMG is not code-signed.\n' >&2
fi

printf 'Done: %s\n' "$FINAL_DMG"
