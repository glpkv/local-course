# Third-party source information

[Download the matching FFmpeg source archive](https://github.com/glpkv/local-course/releases/download/v0.4.7/Local-Course-0.4.7-FFmpeg-source.tar.gz).

```text
LOCAL COURSE 0.4.7 — THIRD-PARTY SOURCE INFORMATION

This information concerns the Chromium engine in the direct-download edition.
The Mac App Store edition does not bundle Chromium/CEF or FFmpeg.
Third-party components retain their own licenses; Local Course's personal-use
restrictions do not replace or limit rights granted by those licenses.

CEF: 150.0.11+gb887805+chromium-150.0.7871.115
CEF source revision: b88780525f76c1c1d67d30b87e3b16bb37955175
https://github.com/chromiumembedded/cef/tree/b88780525f76c1c1d67d30b87e3b16bb37955175

Chromium source revision: 25f5b661e5b08141ec24b17d1ce96c5ceb5828da
https://chromium.googlesource.com/chromium/src/+/25f5b661e5b08141ec24b17d1ce96c5ceb5828da/

FFmpeg source revision: ad41607c61898cf7150e0fb20fe4bbabd44922a3
This exact revision is pinned by that Chromium release's DEPS file. The
accompanying FFmpeg archive is an unmodified archive of that Chromium fork,
including COPYING.LGPLv2.1, CREDITS.chromium, BUILD.gn, generated GN file lists,
Chromium-specific patches and platform configuration headers. Its upstream
README.chromium identifies BSD-2-Clause, BSD-3-Clause, ISC, LGPL-2.1 and MIT.
The supplied Chromium/mac/arm64 configuration sets CONFIG_GPL=0 and
CONFIG_NONFREE=0. These are source configuration facts, not an assertion that
every generated credits entry is linked into the macOS framework.

Source archive: Local-Course-0.4.7-FFmpeg-source.tar.gz
SHA-256: 2c1000803b0fae7bf0295a904e3b71a0baecadc90d2d359f83c4b400ed246243
Original source archive:
https://chromium.googlesource.com/chromium/third_party/ffmpeg/+archive/ad41607c61898cf7150e0fb20fe4bbabd44922a3.tar.gz

CEF build documentation:
https://github.com/chromiumembedded/cef/wiki/MasterBuildQuickStart
The application embeds the pinned upstream CEF macosarm64 minimal binary
distribution, rather than a privately modified engine. Its complete generated
credits and CEF license are in the application's Resources directory.

Local Course source includes its CEF wrapper, embedding script and engine
version pin. The direct edition dynamically loads the CEF framework; its
entitlements disable library validation so a locally replaced framework is
not rejected by application-level library validation. macOS signing and
quarantine checks may still require local rebuilding or signing.

This source information is not a replacement for any component's license.
```
