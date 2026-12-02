# Release process

The direct-download and Mac App Store editions share SwiftUI and protocol code.
They have separate build targets and distribution checks.

## Direct download

1. Run `make test`; update the version and build number in `project.yml`.
2. Run `scripts/fetch_cef.sh` and `xcodegen generate`.
3. Build `LocalCourseMac` in Release with Developer ID Application signing and
   Hardened Runtime. Sign nested libraries, the CEF framework and each helper
   explicitly, using secure timestamps.
4. Verify the entire app with `codesign --verify --deep --strict`.
5. Submit an app ZIP to Apple's notary service. Require an Accepted result;
   staple and validate the app ticket, then assess it with Gatekeeper.
6. Create and sign the DMG. Notarize it, require Accepted, staple the ticket and
   run `hdiutil verify`, `stapler validate` and `spctl` on the final artifact.
7. Mount the DMG and verify the packaged app, its version and signing team.
8. Publish the DMG and SHA-256 checksum as GitHub Release assets. Link that
   exact release from the website. Never describe an unsigned or unaccepted
   candidate as notarized.

Never commit binaries, private keys, profiles, notarization credentials,
DerivedData, imported courses or user state.

## Mac App Store

`LocalCourseAppStore` excludes all CEF/Chromium code and uses system WebKit.
Its entitlements enable App Sandbox, user-selected file read/write access and
network client/server access for the loopback course runtime and course assets.
It does not carry Chromium JIT or library-validation exceptions.

Archive with an authorized Apple team, export using `app-store-connect`, then
validate and upload the signed installer package. Verify a clean sandboxed
launch, file import, course playback, runtime data and note export before
submission. The store listing, screenshots, privacy answers, age rating,
review contact and pricing must match this edition. A successful upload is not
App Review approval. Submit only after all required listing and build checks
pass.

## Publication review

Inspect every branch, tag, release asset and retained history before changing
repository visibility. Preserve private recovery snapshots separately. Public
source should contain engineering documentation and test fixtures, with no
credentials, corporate course material or internal agent instructions.
Keep mandatory third-party notices in both source and applicable binaries.
