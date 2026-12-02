# Local Course

A native macOS workspace for testing packaged e-learning before it reaches an LMS.
Built by [Gleb Lapkovsky](https://gleblapkovsky.com).


Import a course ZIP, play through it, inspect its runtime data and keep review
notes alongside the current slide. No LMS deployment or account is required.

[Download for Mac](https://github.com/glpkv/local-course/releases/latest) ·
[Website](https://gleblapkovsky.com/projects/local-course/) ·
[Report an issue](https://github.com/glpkv/local-course/issues)

## What it does

- Organizes imported courses into a persistent local library with folders.
- Emulates SCORM 1.2 and SCORM 2004 JavaScript APIs and records CMI values,
  calls, errors and validation issues.
- Provides local AICC HACP, xAPI and cmi5 endpoints for package testing.
- Inspects manifests, organizations, launch resources and package metadata.
- Previews desktop, phone and tablet viewports, including landscape layouts.
- Saves review notes with course location and exports Markdown reports.
- Supports English and Russian, with English selected for a fresh install.

This is a diagnostic player, not a certified LMS or LRS. Final compatibility
must be checked in the destination LMS. See [format support](docs/FORMATS.md).

## Install

The direct download requires **macOS 14 or later on Apple Silicon**.
Open the DMG, drag Local Course to Applications, then open it from Applications.
Official public downloads must pass Developer ID signing, Apple notarization,
stapling and Gatekeeper checks before publication.

| Edition | Browser engines | Use |
| --- | --- | --- |
| Direct download | WebKit and embedded Chromium | Free for personal, noncommercial use |
| Mac App Store | System WebKit; App Sandbox enabled | Paid edition under the applicable Apple terms |

Companies and people using the free edition for an employer or client must
[request permission](mailto:hi@gleblapkovsky.com) or purchase the App Store
edition when available. The App Store edition is being prepared for review;
this repository does not imply App Store approval or availability.

## Local data and privacy

Packages, runtime state and notes are stored locally. The app does not operate
an analytics service, require a user account or upload your library. A loopback
HTTP server binds to `127.0.0.1` to serve course content to the embedded browser.
A course can contain external links, scripts or videos that contact its own
servers. Only open packages from sources you trust.

[Privacy policy](https://gleblapkovsky.com/projects/local-course/privacy/)

## Development

The source is available for inspection. Building, modification and reuse require
permission under [LICENSE](LICENSE).

Prerequisites: Xcode with Swift 6, XcodeGen, CMake, Ninja and Node.js.
The Chromium edition additionally requires an Apple Silicon build host and a
first-run CEF download. Dependency versions are recorded in the build scripts
and Swift package resolution file.

```sh
xcodegen generate
make test
# Sandboxed WebKit edition; no CEF download required:
xcodebuild -project LocalCourse.xcodeproj -scheme LocalCourseAppStore \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
# Chromium edition:
make bootstrap
make build-macos
```

Shared iPhone/iPad source is retained as a development target. Mobile binaries
are not part of this macOS release.

## Engineering documentation

- [Architecture](docs/ARCHITECTURE.md)
- [Supported formats](docs/FORMATS.md)
- [Runtime behavior](docs/RUNTIME.md)
- [Build instructions](docs/BUILDING.md)
- [Release process](docs/RELEASING.md)
- [Troubleshooting](docs/TROUBLESHOOTING.md)
- [Change history](CHANGELOG.md)
- [License and use policy](docs/LICENSING.md)
- [Third-party notices](THIRD_PARTY_NOTICES.md)

## License and contact

Copyright © 2026 **Gleb Lapkovsky**. All rights reserved.
This is proprietary, source-available software. Public access does not grant
permission to reuse the source, artwork or documentation. The official free
binary has a limited personal, noncommercial use permission. Third-party
licenses and earlier license grants remain unaffected.

For organizational use and other permissions: [hi@gleblapkovsky.com](mailto:hi@gleblapkovsky.com).

Third-party components retain their own licenses. [Notices and source information](THIRD_PARTY_NOTICES.md) cover the embedded Chromium engine and ZIPFoundation.
