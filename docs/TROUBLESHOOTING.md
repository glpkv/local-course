# Troubleshooting

## The Course Shows A White Screen

1. Open the package inspector and confirm the detected format and launch path.
2. Reload the course and inspect protocol validation messages.
3. Compare WebKit and Chromium on macOS.
4. Check whether the package expects a remote server, blocked mixed content, or files that were not included in the ZIP.
5. Confirm filename case: a package built on a case-insensitive machine may reference a differently cased path.

Local Course serves packages over HTTP specifically to support modules and `fetch`. A white screen can still be caused by package JavaScript errors or missing assets.

## YouTube Or Another iframe Is Missing

- Confirm the Mac is online.
- Open the same URL in a regular browser.
- The provider may block embedding with Content Security Policy or `X-Frame-Options`.
- Authentication and third-party cookie requirements can differ in embedded browsers.
- A local package can be offline while its iframe content is not.

## A Link Does Not Open

Links that create a new window are forwarded to the system browser. If nothing happens, check whether course JavaScript prevented the navigation or generated an invalid URL.

## Video Does Not Play In Chromium

The CEF binary distribution is not identical to branded Google Chrome and may not include every proprietary codec configuration. Compare the same asset in WebKit and inspect the asset's codec, response MIME type, and byte-range behavior.

## Gatekeeper Blocks The App

The public ad hoc build is not notarized. In **System Settings > Privacy & Security**, use **Open Anyway** after the first blocked launch. Do not disable Gatekeeper globally.

## More Than One App Appears In Spotlight

Xcode and release builds are complete `.app` bundles, so Spotlight may index them. Keep the installed copy in `/Applications` and remove old `DerivedData`, `build`, or release staging directories. The release script deletes its temporary app bundle after creating the DMG.

## CEF Is Missing

```bash
./scripts/fetch_cef.sh
xcodegen generate
```

The script currently requires an Apple Silicon Mac. It verifies the pinned archive before installing files under `Vendor/CEF`.

## Protocol Tests Fail Before Building

Confirm that Xcode Command Line Tools and Node.js are available:

```bash
xcode-select -p
xcrun swiftc --version
node --version
```

Then run `./scripts/test_protocols.sh` directly to see the failing stage.
