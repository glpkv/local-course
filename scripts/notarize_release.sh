#!/bin/zsh
set -euo pipefail
# Use an existing Keychain profile, or App Store Connect API key environment.
APP="${1:A}"
DMG="${2:A}"
IDENTITY="${LOCAL_COURSE_SIGN_IDENTITY:?Set LOCAL_COURSE_SIGN_IDENTITY to your Developer ID Application identity}"
ROOT="${0:A:h:h}"
RECEIPTS="$ROOT/dist/notarization"
mkdir -p "$RECEIPTS"
if [[ -n "${LOCAL_COURSE_NOTARY_PROFILE:-}" ]]; then
  AUTH=(--keychain-profile "$LOCAL_COURSE_NOTARY_PROFILE")
else
  AUTH=(--key "${ASC_KEY_PATH:?}" --key-id "${ASC_KEY_ID:?}" --issuer "${ASC_ISSUER_ID:?}")
fi
codesign --verify --deep --strict "$APP"
ditto -c -k --keepParent "$APP" "$RECEIPTS/Local-Course.zip"
submit() {
  local file="$1" name="$2"
  xcrun notarytool submit "$file" "${AUTH[@]}" --wait --output-format json > "$RECEIPTS/$name.json"
  local submission_id
  submission_id="$(plutil -extract id raw "$RECEIPTS/$name.json")"
  xcrun notarytool log "$submission_id" "${AUTH[@]}" "$RECEIPTS/$name-log.json"
  [[ "$(plutil -extract status raw "$RECEIPTS/$name.json")" == "Accepted" ]] || { print -u2 'Notarization did not pass.'; return 1; }
}
submit "$RECEIPTS/Local-Course.zip" app
xcrun stapler staple "$APP"
xcrun stapler validate "$APP"
spctl --assess --type execute --verbose=2 "$APP"
"$ROOT/scripts/create_dmg.sh" "$APP" "$DMG" "Local Course"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"
submit "$DMG" dmg
xcrun stapler staple "$DMG"
xcrun stapler validate "$DMG"
hdiutil verify "$DMG"
spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
shasum -a 256 "$DMG" > "$DMG.sha256"
