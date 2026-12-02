# Building

## Requirements

- Apple Silicon Mac
- macOS 14 or later
- Xcode 26 or a compatible Swift 6 toolchain
- XcodeGen
- CMake and Ninja
- Node.js
- Command Line Tools selected through `xcode-select`

Install common prerequisites with Homebrew:

```bash
brew install xcodegen cmake node
```

## Bootstrap

```bash
git clone <repository-url>
cd local-course
make bootstrap
```

Bootstrap downloads the pinned Apple Silicon CEF binary distribution, verifies its SHA-1 checksum, builds `libcef_dll_wrapper`, and regenerates `LocalCourse.xcodeproj` from `project.yml`.

CEF is large and is stored under ignored `Vendor/CEF/`. Do not commit that directory.

## Tests

```bash
make test
```

The protocol smoke suite compiles the parsers and protocol session directly with `swiftc`, then emits the JavaScript bridge and executes SCORM 1.2/2004 behavior checks with Node.js.

## macOS

```bash
make build-macos
```

The target is currently `arm64` because the pinned CEF distribution is Apple Silicon only. Open `LocalCourse.xcodeproj` and run the `LocalCourseMac` scheme for interactive debugging.

## iPhone And iPad Simulator

```bash
make build-ios
```

The iOS target excludes CEF and uses system WebKit. In Xcode, select the `LocalCourseiOS` scheme and any iOS 17 or later iPhone/iPad simulator.

## Physical iOS Devices

Choose a Development Team and a unique bundle identifier if Xcode reports a signing conflict. A free Personal Team profile expires according to Apple's provisioning rules. App Store, TestFlight, or managed distribution requires the appropriate paid Apple program and release process.

## Generated Project

`project.yml` is the source of truth for targets and build settings. After changing it, run:

```bash
xcodegen generate
```

Review both `project.yml` and the generated `LocalCourse.xcodeproj` in pull requests so contributors can open the project without installing XcodeGen first.
