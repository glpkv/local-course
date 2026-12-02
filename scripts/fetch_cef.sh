#!/bin/zsh
set -euo pipefail

CEF_VERSION="150.0.11+gb887805+chromium-150.0.7871.115"
CEF_ARCHIVE="cef_binary_${CEF_VERSION}_macosarm64_minimal.tar.bz2"
CEF_SHA1="295e90b6af96c5e4a63508f6954f4164cbc09b05"
CEF_URL="https://cef-builds.spotifycdn.com/${CEF_ARCHIVE}"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$ROOT/Vendor/CEF"
WORK="${TMPDIR:-/tmp}/local-course-cef-${CEF_VERSION}"

if [[ "$(uname -m)" != "arm64" ]]; then
  echo "Local Course currently bundles the Apple Silicon CEF build." >&2
  exit 1
fi

if [[ -f "$VENDOR/.version" ]] && [[ "$(cat "$VENDOR/.version")" == "$CEF_VERSION" ]]; then
  echo "CEF $CEF_VERSION is already prepared."
  exit 0
fi

mkdir -p "$WORK"
ARCHIVE_PATH="$WORK/$CEF_ARCHIVE"
if [[ ! -f "$ARCHIVE_PATH" ]]; then
  curl --fail --location --progress-bar "$CEF_URL" --output "$ARCHIVE_PATH"
fi

ACTUAL_SHA1="$(shasum -a 1 "$ARCHIVE_PATH" | awk '{print $1}')"
if [[ "$ACTUAL_SHA1" != "$CEF_SHA1" ]]; then
  echo "CEF archive checksum mismatch: $ACTUAL_SHA1" >&2
  exit 1
fi

rm -rf "$WORK/extracted" "$WORK/build"
mkdir -p "$WORK/extracted"
tar -xjf "$ARCHIVE_PATH" -C "$WORK/extracted"
CEF_ROOT="$(find "$WORK/extracted" -maxdepth 1 -type d -name 'cef_binary_*' | head -1)"

cmake -S "$CEF_ROOT" -B "$WORK/build" -G Ninja -DPROJECT_ARCH=arm64 -DUSE_SANDBOX=OFF -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$(xcrun --find clang)" -DCMAKE_CXX_COMPILER="$(xcrun --find clang++)" \
  -DCMAKE_OSX_SYSROOT="$(xcrun --sdk macosx --show-sdk-path)"
cmake --build "$WORK/build" --config Release --target libcef_dll_wrapper --parallel 10

rm -rf "$VENDOR"
mkdir -p "$VENDOR"
ditto "$CEF_ROOT/include" "$VENDOR/include"
ditto "$CEF_ROOT/Release/Chromium Embedded Framework.framework" \
  "$VENDOR/Chromium Embedded Framework.framework"
cp "$WORK/build/libcef_dll_wrapper/libcef_dll_wrapper.a" "$VENDOR/"
cp "$CEF_ROOT/LICENSE.txt" "$CEF_ROOT/CREDITS.html" "$VENDOR/"
print -r -- "$CEF_VERSION" > "$VENDOR/.version"

echo "Prepared CEF $CEF_VERSION in $VENDOR"
