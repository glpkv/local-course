# Third-Party Notices

Local Course depends on software distributed under separate licenses. Those components are not relicensed by the Local Course project.

## Chromium Embedded Framework

- Project: https://github.com/chromiumembedded/cef
- Bundled version: `150.0.11+gb887805+chromium-150.0.7871.115`
- License: BSD-style CEF license plus Chromium third-party notices

The release application includes the complete CEF license as `CEF-LICENSE.txt` and the generated Chromium notices as `CEF-CREDITS.html` in its Resources directory. The downloaded development copy is stored under ignored `Vendor/CEF/`.

## FFmpeg and Chromium source information

The direct-download Chromium engine includes FFmpeg under its applicable LGPL and permissive licenses. The matching FFmpeg source archive and source information are available with [release 0.4.5](https://github.com/glpkv/local-course/releases/tag/v0.4.5). See [third-party source information](docs/third-party-sources.md) for the exact CEF, Chromium and FFmpeg revisions. The Mac App Store edition uses system WebKit and does not bundle CEF or FFmpeg.

## ZIPFoundation

- Project: https://github.com/weichsel/ZIPFoundation
- Pinned version: `0.9.20` (`22787ffb59de99e5dc1fbfe80b19c97a904ad48d`)
- License: MIT
- Copyright: 2017-2025 Thomas Zoechling (https://www.peakstep.com)

The complete ZIPFoundation MIT license is included in `LocalCourse/Resources/THIRD-PARTY-NOTICES.txt` and copied into release application bundles.

## Apple Frameworks

SwiftUI, Foundation, WebKit, Network, and other Apple SDK frameworks are provided under the terms that accompany Xcode and the applicable Apple SDK. They are linked from the operating system and are not redistributed in this repository.
