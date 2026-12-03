# Changelog

## 0.4.7 — 2026-12-03

- Keeps inspector tabs inside the panel using compact native controls and an adaptive menu fallback.
- Preserves access to all inspector sections when horizontal space is constrained.

## 0.4.6 — 2026-12-03

- Standardizes the application on English and removes the language switcher.
- Ignores legacy language preferences so existing installations use the same English interface.
- Declares English as the application language and exports review dates in English.

## 0.4.5 — 2026-12-02

- Includes the 0.4.4 library improvements: alphabetical course ordering, collapsible folders and removal of legacy activity timestamps.
- Uses English on first launch and identifies Gleb Lapkovsky as the developer.
- Adds a separate sandboxed WebKit target for Mac App Store distribution.
- Rejects malformed HTTP request lengths and unsupported transfer framing without crashing the loopback server.
- Adds HTTP parser regression coverage and an application privacy manifest.
- Updates personal-use licensing and organizational-use terms.
- Prepares timestamped Developer ID signing for nested Chromium components.

All notable changes to Local Course are documented here. The project follows semantic versioning for versioned builds where practical.

## [Unreleased]

No changes yet.

## [0.4.3] - 2026-07-13

### Changed

- Moved project development to a private GitHub repository.
- Removed the project open-source license from the source tree and application bundle while retaining mandatory third-party notices.

## [0.4.2] - 2026-07-13

### Added

- Original Local Course icon featuring a repaired ZIP archive.
- Full Contributor Covenant 2.1 and detailed Conventional Commits contribution workflow.

### Changed

- Expanded README Quick Start, Usage, and testing guidance.
- Expanded Swift/Xcode ignore rules for generated files, logs, environment files, credentials, and signing material.

## [0.4.1] - 2026-07-13

### Added

- English project documentation, contribution policies, GitHub templates, CI, and reproducible DMG tooling.
- Third-party license notices in the source tree and application bundle.

### Changed

- Enlarged library folder rows, icons, hit targets, action menus, and course counts.

## [0.4.0] - 2026-07-13

### Added

- English and Russian interface languages with live switching.
- System, light, and dark appearance settings.
- Native macOS Settings scene and settings access on iPhone/iPad.

## [0.3.0] - 2026-07-12

### Added

- AICC package detection and HACP runtime.
- xAPI/Tin Can local LRS endpoints and statement inspection.
- cmi5 launch, fetch, launch data, auth, and lifecycle validation.
- Stricter SCORM 1.2/2004 session and CMI validation.
- Automated protocol and SCORM bridge smoke tests.

## [0.2.0] - 2026-07-11

### Added

- Embedded CEF Chromium/Blink/V8 engine on macOS.
- Shared loopback HTTP runtime for WebKit and Chromium.
- Course folders and detailed package inspection.

## [0.1.0] - 2026-07-10

### Added

- Initial macOS and iOS/iPadOS SwiftUI application.
- Persistent ZIP library, SCORM package launch, runtime inspection, device viewports, and notes.
