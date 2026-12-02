#!/bin/zsh
set -euo pipefail

if (( $# < 2 || $# > 3 )); then
  echo "Usage: $0 <application.app> <output.dmg> [volume-name]" >&2
  exit 64
fi

APP_PATH="${1:A}"
OUTPUT_PATH="${2:A}"
VOLUME_NAME="${3:-Local Course}"

if [[ ! -d "$APP_PATH" ]] || [[ "${APP_PATH:e}" != "app" ]]; then
  echo "Application bundle not found: $APP_PATH" >&2
  exit 66
fi

STAGING="$(mktemp -d "${TMPDIR:-/tmp}/local-course-dmg.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT

mkdir -p "${OUTPUT_PATH:h}"
ditto "$APP_PATH" "$STAGING/${APP_PATH:t}"
ln -s /Applications "$STAGING/Applications"

rm -f "$OUTPUT_PATH"
hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$STAGING" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -ov \
  "$OUTPUT_PATH"

hdiutil verify "$OUTPUT_PATH"
echo "Created $OUTPUT_PATH"
