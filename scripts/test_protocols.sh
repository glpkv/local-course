#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
OUTPUT="${TMPDIR:-/tmp}/local-course-protocol-tests"
BRIDGE_EMITTER="${TMPDIR:-/tmp}/local-course-bridge-emitter"
BRIDGE_SCRIPT="${TMPDIR:-/tmp}/local-course-bridge.js"

xcrun swiftc \
  "$ROOT/LocalCourse/Models/AppPreferences.swift" \
  "$ROOT/LocalCourse/Models/CourseStandard.swift" \
  "$ROOT/LocalCourse/Models/CourseManifestMetadata.swift" \
  "$ROOT/LocalCourse/Models/Course.swift" \
  "$ROOT/LocalCourse/Models/SCORMModels.swift" \
  "$ROOT/LocalCourse/Services/ManifestParser.swift" \
  "$ROOT/LocalCourse/Services/LocalCourseError.swift" \
  "$ROOT/LocalCourse/Services/AlternativePackageParser.swift" \
  "$ROOT/LocalCourse/Services/LearningProtocolSession.swift" \
  "$ROOT/Tests/ProtocolSmokeTests.swift" \
  -o "$OUTPUT"

"$OUTPUT"

xcrun swiftc \
  "$ROOT/LocalCourse/Services/SCORMBridgeScript.swift" \
  "$ROOT/Tests/EmitSCORMBridge.swift" \
  -o "$BRIDGE_EMITTER"

"$BRIDGE_EMITTER" > "$BRIDGE_SCRIPT"
node "$ROOT/Tests/SCORMBridgeSmoke.js" "$BRIDGE_SCRIPT"

HTTP_TESTS="${TMPDIR:-/tmp}/local-course-http-tests"
xcrun swiftc "$ROOT/LocalCourse/Services/HTTPRequest.swift" "$ROOT/Tests/HTTPRequestTests.swift" -o "$HTTP_TESTS"
"$HTTP_TESTS"
