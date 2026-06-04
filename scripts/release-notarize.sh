#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

APP_NAME="StarBar"
PROJECT="StarBar.xcodeproj"
SCHEME="StarBar"
CONFIGURATION="Release"
ARTIFACT_ROOT="${ARTIFACT_ROOT:-.asc/artifacts}"
TEAM_ID="${TEAM_ID:-}"
VERSION=""
BUILD_NUMBER=""
SKIP_NOTARIZE=0

usage() {
  cat <<'USAGE'
Usage: scripts/release-notarize.sh [options]

Archives StarBar, exports it with Developer ID signing, zips it for Apple
notarization, waits for the notary result, staples the ticket, and writes a
final notarized zip.

Options:
  --team-id TEAM_ID       Apple Developer Team ID. Defaults to TEAM_ID env,
                          then the Xcode project, then a Developer ID cert.
  --version VERSION       CFBundleShortVersionString for this archive.
  --build-number NUMBER   CFBundleVersion for this archive.
  --skip-notarize         Build/export/zip only; do not submit to Apple.
  -h, --help              Show this help.

Examples:
  scripts/release-notarize.sh --version 1.0.0 --build-number 1
  scripts/release-notarize.sh --skip-notarize
USAGE
}

fail() {
  printf 'error: %s\n' "$*" >&2
  exit 1
}

require_cmd() {
  command -v "$1" >/dev/null 2>&1 || fail "missing required command: $1"
}

build_setting() {
  local key="$1"
  xcodebuild -showBuildSettings \
    -project "$PROJECT" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -destination "generic/platform=macOS" 2>/dev/null |
    awk -F' = ' -v key="$key" '$1 ~ "^[[:space:]]*" key "$" { print $2; exit }'
}

developer_id_identity() {
  security find-identity -v -p codesigning 2>/dev/null |
    awk -F'"' '/Developer ID Application/ && $0 !~ /CSSMERR/ { print $2; exit }'
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --team-id)
      [[ $# -ge 2 ]] || fail "--team-id requires a value"
      TEAM_ID="$2"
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

require_cmd xcodebuild
require_cmd security
require_cmd codesign
require_cmd ditto
require_cmd xcrun
require_cmd asc

if [[ -z "$TEAM_ID" ]]; then
  TEAM_ID="$(build_setting DEVELOPMENT_TEAM)"
fi

IDENTITY="$(developer_id_identity)"
if [[ -z "$TEAM_ID" && -n "$IDENTITY" ]]; then
  TEAM_ID="$(printf '%s\n' "$IDENTITY" | sed -n 's/.*(\([A-Z0-9][A-Z0-9]*\)).*/\1/p')"
fi
[[ -n "$TEAM_ID" ]] || fail "could not infer Team ID; pass --team-id or set TEAM_ID"

if [[ -z "$IDENTITY" ]]; then
  printf 'warning: no local Developer ID Application identity found; continuing with Xcode automatic signing for team %s.\n' "$TEAM_ID" >&2
else
  printf 'Using local signing identity: %s\n' "$IDENTITY"
fi

VERSION="${VERSION:-$(build_setting MARKETING_VERSION)}"
BUILD_NUMBER="${BUILD_NUMBER:-$(build_setting CURRENT_PROJECT_VERSION)}"
[[ -n "$VERSION" ]] || fail "could not read MARKETING_VERSION"
[[ -n "$BUILD_NUMBER" ]] || fail "could not read CURRENT_PROJECT_VERSION"

HARDENED_RUNTIME="$(build_setting ENABLE_HARDENED_RUNTIME)"
[[ "$HARDENED_RUNTIME" == "YES" ]] || fail "ENABLE_HARDENED_RUNTIME must be YES for notarization"

STAMP="$(date +%Y%m%d-%H%M%S)"
RELEASE_DIR="$ARTIFACT_ROOT/${APP_NAME}-${VERSION}-${BUILD_NUMBER}-${STAMP}"
ARCHIVE_PATH="$RELEASE_DIR/${APP_NAME}.xcarchive"
EXPORT_PATH="$RELEASE_DIR/export"
EXPORT_OPTIONS="$RELEASE_DIR/ExportOptions-DeveloperID.plist"
PRE_NOTARY_ZIP="$RELEASE_DIR/${APP_NAME}-${VERSION}-${BUILD_NUMBER}.zip"
FINAL_ZIP="$RELEASE_DIR/${APP_NAME}-${VERSION}-${BUILD_NUMBER}-notarized.zip"

mkdir -p "$RELEASE_DIR" "$EXPORT_PATH"

cat > "$EXPORT_OPTIONS" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>destination</key>
  <string>export</string>
  <key>method</key>
  <string>developer-id</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>signingCertificate</key>
  <string>Developer ID Application</string>
  <key>stripSwiftSymbols</key>
  <true/>
  <key>teamID</key>
  <string>$TEAM_ID</string>
</dict>
</plist>
PLIST

printf 'Archiving %s %s (%s) with team %s...\n' "$APP_NAME" "$VERSION" "$BUILD_NUMBER" "$TEAM_ID"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -archivePath "$ARCHIVE_PATH" \
  -destination "generic/platform=macOS" \
  -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER"

printf 'Exporting Developer ID signed app...\n'
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE_PATH" \
  -exportPath "$EXPORT_PATH" \
  -exportOptionsPlist "$EXPORT_OPTIONS" \
  -allowProvisioningUpdates

APP_PATH="$EXPORT_PATH/${APP_NAME}.app"
[[ -d "$APP_PATH" ]] || fail "export did not produce $APP_PATH"

printf 'Verifying code signature...\n'
CODESIGN_DETAILS="$(codesign -dvvv "$APP_PATH" 2>&1)"
printf '%s\n' "$CODESIGN_DETAILS" | tee "$RELEASE_DIR/codesign.txt"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "Authority=Developer ID Application" || fail "exported app is not signed with a Developer ID Application certificate"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "TeamIdentifier=$TEAM_ID" || fail "exported app is not signed for team $TEAM_ID"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "^Timestamp=" || fail "exported app signature does not include a secure timestamp"
printf '%s\n' "$CODESIGN_DETAILS" | grep -q "flags=.*runtime" || fail "exported app signature does not include hardened runtime"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

printf 'Creating notarization zip...\n'
ditto -c -k --keepParent "$APP_PATH" "$PRE_NOTARY_ZIP"

if [[ "$SKIP_NOTARIZE" -eq 1 ]]; then
  printf 'Skipping notarization. Zip ready at %s\n' "$PRE_NOTARY_ZIP"
  exit 0
fi

printf 'Submitting to Apple notarization...\n'
asc notarization submit \
  --file "$PRE_NOTARY_ZIP" \
  --wait \
  --poll-interval "${NOTARIZATION_POLL_INTERVAL:-30s}" \
  --timeout "${NOTARIZATION_TIMEOUT:-1h}" \
  --output json | tee "$RELEASE_DIR/notarization.json"

printf 'Stapling notarization ticket...\n'
xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"

printf 'Creating final stapled zip...\n'
ditto -c -k --keepParent "$APP_PATH" "$FINAL_ZIP"

printf 'Done: %s\n' "$FINAL_ZIP"
