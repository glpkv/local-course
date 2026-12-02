#!/bin/bash
set -euo pipefail

VENDOR="$SRCROOT/Vendor/CEF"
SOURCE_FRAMEWORK="$VENDOR/Chromium Embedded Framework.framework"
APP_FRAMEWORKS="$TARGET_BUILD_DIR/$CONTENTS_FOLDER_PATH/Frameworks"
APP_RESOURCES="$TARGET_BUILD_DIR/$UNLOCALIZED_RESOURCES_FOLDER_PATH"
DEST_FRAMEWORK="$APP_FRAMEWORKS/Chromium Embedded Framework.framework"
HELPER_SOURCE="$SRCROOT/CEFHelper/CEFHelperMain.mm"
HELPER_BUILD="$DERIVED_FILE_DIR/Local Course Helper"

if [ ! -f "$VENDOR/libcef_dll_wrapper.a" ] || [ ! -d "$SOURCE_FRAMEWORK" ]; then
  echo "error: CEF is missing. Run scripts/fetch_cef.sh first." >&2
  exit 1
fi

mkdir -p "$APP_FRAMEWORKS"
rm -f "$APP_FRAMEWORKS/CEF-LICENSE.txt" "$APP_FRAMEWORKS/CEF-CREDITS.html"
rm -rf "$DEST_FRAMEWORK"
mkdir -p "$DEST_FRAMEWORK/Versions/A"
ditto "$SOURCE_FRAMEWORK/Chromium Embedded Framework" \
  "$DEST_FRAMEWORK/Versions/A/Chromium Embedded Framework"
ditto "$SOURCE_FRAMEWORK/Libraries" "$DEST_FRAMEWORK/Versions/A/Libraries"
ditto "$SOURCE_FRAMEWORK/Resources" "$DEST_FRAMEWORK/Versions/A/Resources"
ln -s A "$DEST_FRAMEWORK/Versions/Current"
ln -s "Versions/A/Chromium Embedded Framework" \
  "$DEST_FRAMEWORK/Chromium Embedded Framework"
ln -s "Versions/A/Libraries" "$DEST_FRAMEWORK/Libraries"
ln -s "Versions/A/Resources" "$DEST_FRAMEWORK/Resources"

xcrun --sdk macosx clang++ \
  -std=c++20 \
  -fobjc-arc \
  -arch arm64 \
  -mmacosx-version-min="$MACOSX_DEPLOYMENT_TARGET" \
  -I"$VENDOR" \
  "$HELPER_SOURCE" \
  "$VENDOR/libcef_dll_wrapper.a" \
  -lpthread \
  -framework AppKit \
  -framework Cocoa \
  -framework IOSurface \
  -o "$HELPER_BUILD"

for helper_kind in base alerts gpu plugin renderer; do
  case "$helper_kind" in
    base) suffix=""; bundle_suffix="" ;;
    alerts) suffix=" (Alerts)"; bundle_suffix=".alerts" ;;
    gpu) suffix=" (GPU)"; bundle_suffix=".gpu" ;;
    plugin) suffix=" (Plugin)"; bundle_suffix=".plugin" ;;
    renderer) suffix=" (Renderer)"; bundle_suffix=".renderer" ;;
  esac
  name="Local Course Helper${suffix}"
  bundle="$APP_FRAMEWORKS/$name.app"
  executable="$bundle/Contents/MacOS/$name"
  rm -rf "$bundle"
  mkdir -p "$bundle/Contents/MacOS"
  cp "$HELPER_BUILD" "$executable"
  chmod +x "$executable"

  cat > "$bundle/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleDisplayName</key><string>$name</string>
  <key>CFBundleExecutable</key><string>$name</string>
  <key>CFBundleIdentifier</key><string>app.localcourse.mac.helper${bundle_suffix}</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleName</key><string>$name</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${MARKETING_VERSION}</string>
  <key>CFBundleVersion</key><string>${CURRENT_PROJECT_VERSION}</string>
  <key>LSEnvironment</key><dict><key>MallocNanoZone</key><string>0</string></dict>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST
done

mkdir -p "$APP_RESOURCES"
cp "$VENDOR/LICENSE.txt" "$APP_RESOURCES/CEF-LICENSE.txt"
cp "$VENDOR/CREDITS.html" "$APP_RESOURCES/CEF-CREDITS.html"

if [ "${CODE_SIGNING_ALLOWED:-NO}" != "NO" ] && [ -n "${EXPANDED_CODE_SIGN_IDENTITY:-}" ]; then
  timestamp="--timestamp"
  if [ "$EXPANDED_CODE_SIGN_IDENTITY" = "-" ]; then timestamp="--timestamp=none"; fi
  find "$DEST_FRAMEWORK/Versions/A/Libraries" -type f -name '*.dylib' -print0 | while IFS= read -r -d '' library; do
    codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" --options runtime "$timestamp" "$library"
  done
  codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" --options runtime "$timestamp" "$DEST_FRAMEWORK"
  for helper in "$APP_FRAMEWORKS"/Local\ Course\ Helper*.app; do
    codesign --force --sign "$EXPANDED_CODE_SIGN_IDENTITY" --options runtime "$timestamp" \
      --entitlements "$SRCROOT/LocalCourse/Chromium/LocalCourse.entitlements" "$helper"
  done
fi
