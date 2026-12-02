# Format Support

Local Course implements enough LMS/LRS behavior to diagnose common package integration problems. It does not claim complete standards conformance or vendor certification.

## SCORM 1.2

- Detects `imsmanifest.xml` and resolves organization/resource launch paths.
- Exposes `window.API` with initialize, finish, get, set, commit, and error methods.
- Tracks standard scalar fields and dynamic objectives/interactions.
- Validates implemented read/write rules, vocabularies, types, ranges, collection order, and the 4,096-character `suspend_data` limit.
- Displays calls, results, CMI values, diagnostics, and validation issues.

Sequencing beyond the selected launch resource and every vendor-specific extension are not emulated.

## SCORM 2004

- Exposes `window.API_1484_11` and the corresponding runtime method names.
- Tracks completion, success, score, progress, location, learner comments, objectives, interactions, navigation values, and timing fields.
- Implements common session and CMI error codes for supported paths.
- Applies the implemented 64,000-character `suspend_data` limit.

Full SCORM 2004 sequencing and navigation across a multi-SCO LMS tree are not yet implemented.

## AICC

- Detects `.au` and `.crs` descriptors and parses quoted CSV fields.
- Resolves a local `command_line` launch when available.
- Provides HACP `GetParam`, `PutParam`, `PutComments`, and `ExitAU` behavior.
- Shows AICC values, requests, and validation issues.

Real packages from multiple authoring tools are still needed for broad compatibility testing.

## xAPI / Tin Can

- Detects `tincan.xml` and resolves the first local activity launch.
- Provides local xAPI 1.0.x About, Statements, Activities, Agents, State, Activity Profile, and Agent Profile routes used by typical packages.
- Stores statements and documents for the local diagnostic session.

This is an in-process diagnostic LRS, not a persistent multi-user production LRS. Authentication and server behavior are scoped to locally launched content.

## cmi5

- Detects `cmi5.xml` and selects a local AU launch.
- Supplies endpoint, actor, registration, activity ID, auth token, one-time fetch URL, and `LMS.LaunchData`.
- Validates key initialized/completed/passed/failed/terminated lifecycle expectations.

The generated smoke course is covered. Independent packages and official conformance tests remain backlog items.

## Plain HTML

When no supported descriptor exists, Local Course searches common entry files such as `index.html`, `story.html`, `launch.html`, and `player.html`. The package runs in the browser but no protocol is inferred.

## Browser Differences

WebKit and Chromium are different rendering engines, but Local Course is not a complete clone of Safari or Google Chrome. The embedded CEF build uses Chromium/Blink/V8 and its own codec/build configuration. Browser extensions, user profiles, password stores, and vendor-specific Chrome services are intentionally absent.

External content can fail because of connectivity, Content Security Policy, `X-Frame-Options`, cookie policy, authentication, or codec availability. Those failures do not necessarily indicate a package extraction problem.
