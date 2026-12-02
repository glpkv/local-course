import Foundation
import WebKit

@MainActor
final class SCORMRuntimeController: NSObject, ObservableObject {
    @Published private(set) var state = SCORMRuntimeState()
    @Published private(set) var activeCourseID: Course.ID?
    @Published var errorMessage: String?

    private let storage: CourseStorage
    private var activeCourse: Course?
    private let eventLimit = 1200

    init(storage: CourseStorage = .shared) {
        self.storage = storage
    }

    func load(for course: Course?) {
        guard let course else {
            activeCourse = nil
            activeCourseID = nil
            state = SCORMRuntimeState()
            return
        }

        activeCourse = course
        activeCourseID = course.id

        do {
            let runtimeURL = storage.runtimeURL(for: course)
            guard FileManager.default.fileExists(atPath: runtimeURL.path) else {
                state = SCORMRuntimeState(detectedVersion: course.scormVersionHint)
                return
            }
            let data = try Data(contentsOf: runtimeURL)
            var decoded = try JSONDecoder.localCourse.decode(SCORMRuntimeState.self, from: data)
            if decoded.detectedVersion == nil {
                decoded.detectedVersion = course.scormVersionHint
            }
            state = decoded
        } catch {
            errorMessage = error.localizedDescription
            state = SCORMRuntimeState(detectedVersion: course.scormVersionHint)
        }
    }

    func reset(for course: Course) {
        activeCourse = course
        activeCourseID = course.id
        state = SCORMRuntimeState(detectedVersion: course.scormVersionHint)
        try? FileManager.default.removeItem(at: storage.runtimeURL(for: course))
        save()
    }

    func makeBridgeScript() -> String {
        let jsonData = (try? JSONSerialization.data(withJSONObject: state.values, options: [])) ?? Data("{}".utf8)
        let initialStore = String(data: jsonData, encoding: .utf8) ?? "{}"
        return SCORMBridgeScript.make(initialStoreJSON: initialStore)
    }

    func receiveBridgePayload(data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let payload = SCORMBridgePayload(body: object) else {
            return
        }
        receive(payload)
    }

    private func receive(_ payload: SCORMBridgePayload) {
        let method = payload.method
        guard !method.isEmpty else {
            return
        }

        let version = payload.version
        let key = payload.key
        let value = payload.value
        let result = payload.result
        let succeeded = result != "false"

        if !version.isEmpty {
            state.detectedVersion = version
        }

        if let errorCode = payload.errorCode {
            state.lastError = errorCode
        }

        switch method {
        case "LMSInitialize", "Initialize":
            if succeeded { state.initializedAt = Date() }
        case "LMSFinish", "Terminate":
            if succeeded { state.terminatedAt = Date() }
        case "LMSCommit", "Commit":
            if succeeded { state.lastCommitAt = Date() }
        case "LMSSetValue", "SetValue":
            if succeeded, let key, let value {
                state.values[key] = value
            }
        case "LMSGetValue", "GetValue":
            if succeeded, let key, let value, state.values[key] == nil {
                state.values[key] = value
            }
        default:
            break
        }

        let errorInspectionMethods = [
            "LMSGetLastError", "LMSGetErrorString", "LMSGetDiagnostic",
            "GetLastError", "GetErrorString", "GetDiagnostic"
        ]
        if let errorCode = payload.errorCode,
           errorCode != "0",
           !errorInspectionMethods.contains(method) {
            state.validationIssues.append(
                RuntimeValidationIssue(
                    protocolName: version.isEmpty ? "SCORM" : version,
                    severity: .error,
                    code: errorCode,
                    message: payload.diagnostic ?? "SCORM runtime error",
                    field: key
                )
            )
        }

        state.events.append(
            SCORMEvent(
                version: version.isEmpty ? (state.detectedVersion ?? "Unknown") : version,
                method: method,
                key: key,
                value: value,
                result: result,
                errorCode: payload.errorCode,
                diagnostic: payload.diagnostic
            )
        )

        if state.events.count > eventLimit {
            state.events.removeFirst(state.events.count - eventLimit)
        }

        save()
    }

    func receiveProtocolExchange(_ exchange: RuntimeProtocolExchange) {
        state.protocolEvents.append(exchange.event)
        for (key, value) in exchange.values {
            state.aiccValues[key] = value
            state.values["aicc.\(key)"] = value
        }
        state.xapiStatements.append(contentsOf: exchange.statements)
        state.validationIssues.append(contentsOf: exchange.issues)

        if state.protocolEvents.count > eventLimit {
            state.protocolEvents.removeFirst(state.protocolEvents.count - eventLimit)
        }
        if state.xapiStatements.count > eventLimit {
            state.xapiStatements.removeFirst(state.xapiStatements.count - eventLimit)
        }
        if state.validationIssues.count > eventLimit {
            state.validationIssues.removeFirst(state.validationIssues.count - eventLimit)
        }
        save()
    }

    private func save() {
        guard let activeCourse else {
            return
        }
        do {
            let data = try JSONEncoder.localCourse.encode(state)
            try data.write(to: storage.runtimeURL(for: activeCourse), options: .atomic)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private static func bridgeScript(initialStoreJSON: String) -> String {
        """
        (function() {
          var isLocalScheme = window.location.protocol === "local-course:";
          var isLocalServer = window.location.protocol === "http:" &&
            (window.location.hostname === "127.0.0.1" || window.location.hostname === "localhost") &&
            window.location.pathname.indexOf("/course/") === 0;
          if (!isLocalScheme && !isLocalServer) { return; }
          if (window.__localCourseScormInstalled) { return; }
          window.__localCourseScormInstalled = true;

          var store = \(initialStoreJSON);
          var lastError = "0";

          function stringify(value) {
            if (value === undefined || value === null) { return ""; }
            return String(value);
          }

          function defaultValue(element) {
            var defaults = {
              "cmi.core.student_id": "local-course-user",
              "cmi.core.student_name": "Local Course User",
              "cmi.core.lesson_status": "not attempted",
              "cmi.core.score.raw": "",
              "cmi.core.score.min": "0",
              "cmi.core.score.max": "100",
              "cmi.core.lesson_location": "",
              "cmi.suspend_data": "",
              "cmi.core.credit": "credit",
              "cmi.core.entry": "ab-initio",
              "cmi.core.lesson_mode": "normal",
              "cmi.core.exit": "",
              "cmi.core.session_time": "0000:00:00.00",
              "cmi.core.total_time": "0000:00:00.00",
              "cmi.launch_data": "",
              "cmi.comments": "",
              "cmi.comments_from_lms": "",
              "cmi.objectives._count": "0",
              "cmi.interactions._count": "0",
              "cmi.student_data.mastery_score": "",
              "cmi.student_data.max_time_allowed": "",
              "cmi.student_data.time_limit_action": "continue,no message",
              "cmi.completion_status": "unknown",
              "cmi.success_status": "unknown",
              "cmi.score.raw": "",
              "cmi.score.min": "0",
              "cmi.score.max": "100",
              "cmi.location": "",
              "cmi.progress_measure": "",
              "cmi.entry": "ab-initio",
              "cmi.mode": "normal",
              "cmi.credit": "credit",
              "cmi.exit": "",
              "cmi.session_time": "PT0H0M0S",
              "cmi.total_time": "PT0H0M0S",
              "cmi.learner_id": "local-course-user",
              "cmi.learner_name": "Local Course User",
              "cmi.scaled_passing_score": "",
              "cmi.completion_threshold": "",
              "cmi.max_time_allowed": "",
              "cmi.time_limit_action": "continue,no message",
              "cmi.objectives._count": "0",
              "cmi.interactions._count": "0",
              "cmi.comments_from_learner._count": "0",
              "cmi.comments_from_lms._count": "0",
              "adl.nav.request": "_none_"
            };
            if (Object.prototype.hasOwnProperty.call(store, element)) { return store[element]; }
            if (Object.prototype.hasOwnProperty.call(defaults, element)) { return defaults[element]; }
            if (/_count$/.test(element)) { return "0"; }
            return "";
          }

          function post(payload) {
            try {
              if (window.webkit && window.webkit.messageHandlers &&
                  window.webkit.messageHandlers.localCourseSCORM) {
                window.webkit.messageHandlers.localCourseSCORM.postMessage(payload);
                return;
              }
            } catch (error) {}
            try {
              var endpoint = window.__localCourseScormEndpoint || "/api/scorm";
              fetch(endpoint, {
                method: "POST",
                headers: { "Content-Type": "application/json" },
                body: JSON.stringify(payload),
                keepalive: true
              }).catch(function() {});
            } catch (error) {}
          }

          function record(version, method, key, value, result) {
            post({
              version: version,
              method: method,
              key: key || "",
              value: value === undefined || value === null ? "" : String(value),
              result: result || "true",
              timestamp: new Date().toISOString()
            });
          }

          var api12 = {
            LMSInitialize: function(parameter) {
              lastError = "0";
              record("SCORM 1.2", "LMSInitialize", "", parameter || "", "true");
              return "true";
            },
            LMSFinish: function(parameter) {
              lastError = "0";
              record("SCORM 1.2", "LMSFinish", "", parameter || "", "true");
              return "true";
            },
            LMSGetValue: function(element) {
              element = stringify(element);
              var value = defaultValue(element);
              record("SCORM 1.2", "LMSGetValue", element, value, "true");
              return value;
            },
            LMSSetValue: function(element, value) {
              element = stringify(element);
              value = stringify(value);
              store[element] = value;
              lastError = "0";
              record("SCORM 1.2", "LMSSetValue", element, value, "true");
              return "true";
            },
            LMSCommit: function(parameter) {
              lastError = "0";
              record("SCORM 1.2", "LMSCommit", "", parameter || "", "true");
              return "true";
            },
            LMSGetLastError: function() {
              record("SCORM 1.2", "LMSGetLastError", "", "", lastError);
              return lastError;
            },
            LMSGetErrorString: function(errorCode) {
              var message = errorCode === "0" || errorCode === 0 ? "No error" : "Local Course runtime error";
              record("SCORM 1.2", "LMSGetErrorString", "", stringify(errorCode), message);
              return message;
            },
            LMSGetDiagnostic: function(errorCode) {
              var message = "Local Course SCORM 1.2 diagnostic: " + stringify(errorCode);
              record("SCORM 1.2", "LMSGetDiagnostic", "", stringify(errorCode), message);
              return message;
            }
          };

          var api2004 = {
            Initialize: function(parameter) {
              lastError = "0";
              record("SCORM 2004", "Initialize", "", parameter || "", "true");
              return "true";
            },
            Terminate: function(parameter) {
              lastError = "0";
              record("SCORM 2004", "Terminate", "", parameter || "", "true");
              return "true";
            },
            GetValue: function(element) {
              element = stringify(element);
              var value = defaultValue(element);
              record("SCORM 2004", "GetValue", element, value, "true");
              return value;
            },
            SetValue: function(element, value) {
              element = stringify(element);
              value = stringify(value);
              store[element] = value;
              lastError = "0";
              record("SCORM 2004", "SetValue", element, value, "true");
              return "true";
            },
            Commit: function(parameter) {
              lastError = "0";
              record("SCORM 2004", "Commit", "", parameter || "", "true");
              return "true";
            },
            GetLastError: function() {
              record("SCORM 2004", "GetLastError", "", "", lastError);
              return lastError;
            },
            GetErrorString: function(errorCode) {
              var message = errorCode === "0" || errorCode === 0 ? "No error" : "Local Course runtime error";
              record("SCORM 2004", "GetErrorString", "", stringify(errorCode), message);
              return message;
            },
            GetDiagnostic: function(errorCode) {
              var message = "Local Course SCORM 2004 diagnostic: " + stringify(errorCode);
              record("SCORM 2004", "GetDiagnostic", "", stringify(errorCode), message);
              return message;
            }
          };

          try { window.API = api12; } catch (error) {}
          try { window.API_1484_11 = api2004; } catch (error) {}
          try {
            if (window.parent && window.parent !== window) {
              window.parent.API = api12;
              window.parent.API_1484_11 = api2004;
            }
          } catch (error) {}
          try {
            if (window.top && window.top !== window) {
              window.top.API = api12;
              window.top.API_1484_11 = api2004;
            }
          } catch (error) {}
        })();
        """
    }
}

extension SCORMRuntimeController: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let payload = SCORMBridgePayload(body: message.body) else {
            return
        }
        receive(payload)
    }
}

private struct SCORMBridgePayload: Sendable {
    var version: String
    var method: String
    var key: String?
    var value: String?
    var result: String?
    var errorCode: String?
    var diagnostic: String?

    init?(body: Any) {
        guard let dictionary = body as? [String: Any] else {
            return nil
        }

        version = dictionary.optionalStringValue("version") ?? ""
        method = dictionary.optionalStringValue("method") ?? ""
        key = dictionary.optionalStringValue("key")
        value = dictionary.optionalStringValue("value")
        result = dictionary.optionalStringValue("result")
        errorCode = dictionary.optionalStringValue("errorCode")
        diagnostic = dictionary.optionalStringValue("diagnostic")
    }
}

private extension Dictionary where Key == String, Value == Any {
    func optionalStringValue(_ key: String) -> String? {
        guard let value = self[key] else { return nil }
        if let value = value as? String {
            return value
        }
        if let value = value as? NSNumber {
            return value.stringValue
        }
        return nil
    }
}
