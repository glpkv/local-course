# Architecture

## Overview

Local Course separates native application state from browser execution. SwiftUI presents the library, player, inspectors, notes, and settings. Browser engines load course content from a private loopback server, while Swift services parse packages and persist diagnostic state.

```mermaid
flowchart LR
    ZIP["Course ZIP"] --> Importer["CourseImporter"]
    Importer --> Storage["Application Support"]
    Importer --> Parsers["SCORM / AICC / xAPI / cmi5 parsers"]
    Storage --> Server["CourseHTTPServer on 127.0.0.1"]
    Parsers --> Server
    Server --> WebKit["WKWebView"]
    Server --> CEF["CEF Chromium on macOS"]
    WebKit --> Runtime["Runtime controllers"]
    CEF --> Runtime
    Runtime --> Inspectors["CMI / AICC / xAPI inspectors"]
    Runtime --> Notes["JSON and Markdown notes"]
```

## Main Components

### Application And Views

- `LocalCourseApp.swift` configures platform scenes, preferences, and settings.
- `ContentView.swift` owns the adaptive split navigation.
- `CourseSidebarView.swift` presents the persistent library and folders.
- `CoursePlayerView.swift` and `CoursePreviewSurface.swift` coordinate engine and viewport selection.
- `RuntimeInspectorView.swift` and `InspectorPanelView.swift` present protocol and manifest data.
- `NotesPanelView.swift` captures review notes and exports reports.

### Import And Storage

- `CourseImporter` validates the archive, extracts it with ZIPFoundation, invokes package parsers, and creates a `Course` model.
- `CourseStorage` resolves platform-specific Application Support locations and course directories.
- `CourseLibraryStore` persists the course index and logical folder metadata.
- `CourseNotesController` writes `notes.json` and regenerates `notes.md`.

### Package Parsing

- `ManifestParser` parses SCORM `imsmanifest.xml`, including organizations, items, resources, and a generic XML tag/attribute index.
- `AlternativePackageParser` detects and parses AICC, Tin Can, and cmi5 descriptors.
- Parsers return normalized launch and protocol metadata. They do not execute package code.

### Loopback Server

`CourseHTTPServer` binds only to `127.0.0.1` on an ephemeral port. It:

- maps `/course/<course-id>/...` to the selected extracted directory;
- prevents decoded paths from escaping the course root;
- sends MIME, cache, CORS, and byte-range headers required by course assets;
- receives Chromium SCORM events at `/api/scorm`;
- routes AICC, xAPI, and cmi5 requests to `LearningProtocolSession`.

The server gives WebKit and Chromium the same origin and protocol behavior. It also avoids the restrictions and inconsistent behavior of `file://` URLs.

### Browser Engines

`CourseWebView` is a platform wrapper around `WKWebView`. It installs the SCORM bridge at document start and accepts native script messages only for local course pages.

`LCChromiumView` embeds CEF on macOS. CEF helper applications and the Chromium framework are assembled by `scripts/embed_cef.sh`. Chromium sends SCORM events to the same loopback endpoint used by the rest of the runtime.

### Runtime

- `SCORMBridgeScript` generates the SCORM 1.2 `API` and SCORM 2004 `API_1484_11` objects.
- `SCORMRuntimeController` normalizes calls, persists CMI values and events, and exposes summaries to SwiftUI.
- `LearningProtocolSession` owns AICC session data, xAPI statements and documents, cmi5 launch data, and protocol validation issues.

## Persistence

Application data is intentionally outside the Git checkout. Each imported course receives a stable directory containing extracted package files, metadata, runtime state, and notes. The library index stores user organization such as logical folders.

Deleting a course through the application removes its managed directory. Deleting a logical library folder does not delete its courses.

## Security Boundary

Imported packages contain executable web code. Local Course limits exposure by binding the server to loopback, validating resource paths, and installing the LMS bridge only in the local course origin. It does not provide a malware sandbox and should not be used to open untrusted archives.
