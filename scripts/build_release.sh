#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
PROJECT="$ROOT/LocalCourse.xcodeproj"
BUILD_ROOT="$ROOT/.release-build"
DERIVED_DATA="$BUILD_ROOT/DerivedData"
DIST="$ROOT/dist"

cleanup() {
  rm -rf "$BUILD_ROOT"
}
trap cleanup EXIT

for tool in xcodegen xcodebuild xcrun cmake ninja node hdiutil; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "Missing required tool: $tool" >&2
    exit 69
  fi
done

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "The current CEF release requires an Apple Silicon build host." >&2
  exit 69
fi

VERSION="$(awk '/MARKETING_VERSION:/ { print $2; exit }' "$ROOT/project.yml")"
if [[ -z "$VERSION" ]]; then
  echo "Could not read MARKETING_VERSION from project.yml" >&2
  exit 65
fi

APP_NAME="Local Course.app"
DMG_NAME="Local-Course-${VERSION}-arm64.dmg"
ARCHIVE_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME"
STAGED_APP="$BUILD_ROOT/$APP_NAME"
OUTPUT_DMG="$DIST/$DMG_NAME"

rm -rf "$BUILD_ROOT"
mkdir -p "$BUILD_ROOT" "$DIST"

"$ROOT/scripts/fetch_cef.sh"
(cd "$ROOT" && xcodegen generate)
"$ROOT/scripts/test_protocols.sh"

xcodebuild \
  -project "$PROJECT" \
  -scheme LocalCourseMac \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath "$DERIVED_DATA" \
  CODE_SIGNING_ALLOWED=YES \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="${LOCAL_COURSE_SIGN_IDENTITY:--}" \
  DEVELOPMENT_TEAM="${LOCAL_COURSE_TEAM:-}" \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  OTHER_CODE_SIGN_FLAGS="${LOCAL_COURSE_SIGN_FLAGS:---timestamp=none}" \
  build

if [[ ! -d "$ARCHIVE_APP" ]]; then
  echo "Release application was not produced at $ARCHIVE_APP" >&2
  exit 70
fi

ditto "$ARCHIVE_APP" "$STAGED_APP"
codesign --verify --deep --strict --verbose=2 "$STAGED_APP"

ditto "$STAGED_APP" "$DIST/$APP_NAME"
"$ROOT/scripts/create_dmg.sh" "$STAGED_APP" "$OUTPUT_DMG" "Local Course ${VERSION}"

echo "$OUTPUT_DMG"
