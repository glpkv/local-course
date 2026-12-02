# Runtime Flow

## Course Launch

1. The selected course provides its extraction root, launch path, and protocol metadata.
2. `CourseHTTPServer` starts on an ephemeral `127.0.0.1` port.
3. The launch URL uses `/course/<course-id>/<launch-path>` and includes package-specific query values.
4. WebKit or CEF navigates to that URL.
5. Local resources are served with normalized MIME types and byte-range support.

## SCORM

The SCORM bridge is installed at document start. It exits immediately for pages outside the local course origin. The bridge keeps synchronous API calls compatible with course JavaScript and asynchronously mirrors each call to Swift:

- WebKit uses a `WKScriptMessageHandler`.
- Chromium posts JSON to `/api/scorm` on the loopback server.

`SCORMRuntimeController` updates the CMI store, event log, summaries, and persisted `runtime.json`. A course panel refresh does not recreate the browser view, so inspecting values does not restart a course.

## AICC, xAPI, And cmi5

`LearningProtocolSession` derives launch query values from parsed package metadata. Requests reach dedicated loopback routes and are processed in memory for the active course. Statements, AICC values, document resources, request logs, and validation issues are published to the inspector.

## Notes

When a note is created, `CourseNotesController` reads the current location from the active runtime, captures a small status snapshot, appends the structured record to `notes.json`, and regenerates `notes.md`.

## Reset And Reload

- **Reload** navigates the current engine to the same launch URL and preserves stored runtime values.
- **Reset** clears the local protocol state for that course before reloading.
- Reimporting a package creates a separate library entry unless future duplicate detection is implemented.
