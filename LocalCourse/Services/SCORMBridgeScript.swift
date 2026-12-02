import Foundation

enum SCORMBridgeScript {
    static func make(initialStoreJSON: String) -> String {
        // SCORM APIs are synchronous, while persistence is asynchronous. The bridge
        // returns to course JavaScript immediately and mirrors every call to Swift.
        #"""
        (function() {
          var isLocalScheme = window.location.protocol === "local-course:";
          var isLocalServer = window.location.protocol === "http:" &&
            (window.location.hostname === "127.0.0.1" || window.location.hostname === "localhost") &&
            window.location.pathname.indexOf("/course/") === 0;
          if (!isLocalScheme && !isLocalServer) { return; }
          if (window.__localCourseScormInstalled) { return; }
          window.__localCourseScormInstalled = true;

          var store = \#(initialStoreJSON);
          var sessions = {
            "SCORM 1.2": { initialized: false, terminated: false, lastError: "0", diagnostic: "" },
            "SCORM 2004": { initialized: false, terminated: false, lastError: "0", diagnostic: "" }
          };

          var errors12 = {
            "0": "No error",
            "101": "General exception",
            "201": "Invalid argument error",
            "202": "Element cannot have children",
            "203": "Element not an array - cannot have count",
            "301": "Not initialized",
            "401": "Not implemented error",
            "402": "Invalid set value, element is a keyword",
            "403": "Element is read only",
            "404": "Element is write only",
            "405": "Incorrect data type"
          };
          var errors2004 = {
            "0": "No error",
            "101": "General exception",
            "102": "General initialization failure",
            "103": "Already initialized",
            "104": "Content instance terminated",
            "111": "General termination failure",
            "112": "Termination before initialization",
            "113": "Termination after termination",
            "122": "Retrieve data before initialization",
            "123": "Retrieve data after termination",
            "132": "Store data before initialization",
            "133": "Store data after termination",
            "142": "Commit before initialization",
            "143": "Commit after termination",
            "201": "General argument error",
            "301": "General get failure",
            "351": "General set failure",
            "391": "General commit failure",
            "401": "Undefined data model element",
            "402": "Unimplemented data model element",
            "403": "Data model element value not initialized",
            "404": "Data model element is read only",
            "405": "Data model element is write only",
            "406": "Data model element type mismatch",
            "407": "Data model element value out of range",
            "408": "Data model dependency not established"
          };

          var defaults = {
            "cmi._version": "1.0",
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
            "cmi.score.scaled": "",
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
            "cmi.comments_from_learner._count": "0",
            "cmi.comments_from_lms._count": "0",
            "adl.nav.request": "_none_",
            "adl.nav.request_valid.continue": "true",
            "adl.nav.request_valid.previous": "false"
          };

          function stringify(value) {
            if (value === undefined || value === null) { return ""; }
            return String(value);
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

          function setError(version, code, detail) {
            var session = sessions[version];
            session.lastError = String(code);
            session.diagnostic = detail || errorMessage(version, code);
          }

          function clearError(version) {
            setError(version, "0", "");
          }

          function errorMessage(version, code) {
            var catalog = version === "SCORM 1.2" ? errors12 : errors2004;
            return catalog[String(code)] || "Unknown run-time error";
          }

          function record(version, method, key, value, result, code, diagnostic) {
            post({
              version: version,
              method: method,
              key: key || "",
              value: value === undefined || value === null ? "" : String(value),
              result: result === undefined ? "true" : String(result),
              errorCode: String(code || "0"),
              diagnostic: diagnostic || "",
              timestamp: new Date().toISOString()
            });
          }

          function fail(version, method, key, value, code, detail, returnValue) {
            setError(version, code, detail);
            record(version, method, key, value, "false", code, sessions[version].diagnostic);
            return returnValue;
          }

          function isKnown(version, element) {
            if (Object.prototype.hasOwnProperty.call(defaults, element)) { return true; }
            if (/\._children$|\._count$/.test(element)) { return knownCollection(version, element); }
            if (version === "SCORM 1.2") {
              return /^cmi\.objectives\.\d+\.(id|score\.(raw|min|max)|status)$/.test(element) ||
                /^cmi\.interactions\.\d+\.(id|time|type|weighting|student_response|result|latency)$/.test(element) ||
                /^cmi\.interactions\.\d+\.objectives\.\d+\.id$/.test(element) ||
                /^cmi\.interactions\.\d+\.correct_responses\.\d+\.pattern$/.test(element);
            }
            return /^cmi\.objectives\.\d+\.(id|score\.(scaled|raw|min|max)|success_status|completion_status|progress_measure|description)$/.test(element) ||
              /^cmi\.interactions\.\d+\.(id|type|timestamp|weighting|learner_response|result|latency|description)$/.test(element) ||
              /^cmi\.interactions\.\d+\.objectives\.\d+\.id$/.test(element) ||
              /^cmi\.interactions\.\d+\.correct_responses\.\d+\.pattern$/.test(element) ||
              /^cmi\.comments_from_(learner|lms)\.\d+\.(comment|location|timestamp)$/.test(element) ||
              /^adl\.nav\.request_valid\.(continue|previous|choice\..+|jump\..+)$/.test(element);
          }

          function knownCollection(version, element) {
            if (/^cmi\.(objectives|interactions)\._(children|count)$/.test(element)) { return true; }
            if (/^cmi\.(objectives|interactions)\.\d+\.(score|objectives|correct_responses)\._(children|count)$/.test(element)) { return true; }
            return version === "SCORM 2004" &&
              /^cmi\.comments_from_(learner|lms)\._(children|count)$/.test(element);
          }

          function isReadOnly(version, element) {
            if (/\._children$|\._count$/.test(element)) { return true; }
            if (version === "SCORM 1.2") {
              return /^(cmi\.core\.(student_id|student_name|credit|entry|total_time|lesson_mode)|cmi\.student_data\.|cmi\.comments_from_lms)/.test(element);
            }
            return /^(cmi\._version|cmi\.(learner_id|learner_name|credit|entry|mode|total_time|completion_threshold|scaled_passing_score|max_time_allowed|time_limit_action)|cmi\.comments_from_lms|adl\.nav\.request_valid)/.test(element);
          }

          function isWriteOnly(version, element) {
            if (version === "SCORM 1.2") {
              return /^(cmi\.core\.(exit|session_time)|cmi\.interactions\.\d+\.)/.test(element);
            }
            return /^(cmi\.(exit|session_time)|cmi\.interactions\.\d+\.(id|type|timestamp|weighting|learner_response|result|latency|description)|cmi\.interactions\.\d+\.(objectives|correct_responses)\.)/.test(element);
          }

          function countFor(prefix) {
            var expression = new RegExp("^" + prefix.replace(/\./g, "\\.") + "(\\d+)\\.");
            var maximum = -1;
            Object.keys(store).forEach(function(key) {
              var match = key.match(expression);
              if (match) { maximum = Math.max(maximum, Number(match[1])); }
            });
            return maximum + 1;
          }

          function valueFor(element) {
            if (/\._count$/.test(element)) {
              return String(countFor(element.slice(0, -6)));
            }
            if (/\._children$/.test(element)) {
              if (element.indexOf("score") >= 0) { return "scaled,raw,min,max"; }
              if (element.indexOf("interactions") >= 0) { return "id,type,objectives,timestamp,correct_responses,weighting,learner_response,result,latency,description"; }
              if (element.indexOf("objectives") >= 0) { return "id,score,success_status,completion_status,progress_measure,description"; }
              return "comment,location,timestamp";
            }
            if (Object.prototype.hasOwnProperty.call(store, element)) { return store[element]; }
            if (Object.prototype.hasOwnProperty.call(defaults, element)) { return defaults[element]; }
            return "";
          }

          function dependencyError(version, element) {
            var match = element.match(/^cmi\.(objectives|interactions|comments_from_learner)\.(\d+)\.(.+)$/);
            if (!match) { return null; }
            var prefix = "cmi." + match[1] + ".";
            var index = Number(match[2]);
            var count = countFor(prefix);
            if (index > count) {
              return { code: version === "SCORM 2004" ? "408" : "201", message: "Collection index " + index + " skips expected index " + count };
            }
            if (index === count && match[3] !== "id" && match[1] !== "comments_from_learner") {
              return { code: version === "SCORM 2004" ? "408" : "201", message: "Set the collection item id before " + match[3] };
            }
            return null;
          }

          function validateValue(version, element, value) {
            var allowed = null;
            if (element === "cmi.core.lesson_status") { allowed = ["passed", "completed", "failed", "incomplete", "browsed", "not attempted"]; }
            if (/completion_status$/.test(element)) { allowed = ["completed", "incomplete", "not attempted", "unknown"]; }
            if (/success_status$/.test(element)) { allowed = ["passed", "failed", "unknown"]; }
            if (/\.type$/.test(element)) { allowed = ["true-false", "choice", "fill-in", "long-fill-in", "matching", "performance", "sequencing", "likert", "numeric", "other"] ; }
            if (element === "cmi.core.exit") { allowed = ["", "time-out", "suspend", "logout"] ; }
            if (element === "cmi.exit") { allowed = ["", "time-out", "suspend", "logout", "normal"] ; }
            if (element === "adl.nav.request") { allowed = ["continue", "previous", "choice", "exit", "exitAll", "abandon", "abandonAll", "suspendAll", "_none_"]; }
            if (allowed && allowed.indexOf(value) < 0 && !(element === "adl.nav.request" && /^(choice|jump)=/.test(value))) {
              return { code: version === "SCORM 2004" ? "406" : "405", message: "Value is outside the vocabulary for " + element };
            }

            if (/score\.(raw|min|max|scaled)$|progress_measure$|completion_threshold$|scaled_passing_score$|mastery_score$|weighting$/.test(element) && value !== "") {
              var number = Number(value);
              if (!isFinite(number)) {
                return { code: version === "SCORM 2004" ? "406" : "405", message: "A decimal value is required" };
              }
              if (/scaled$|progress_measure$|completion_threshold$/.test(element) && (number < -1 || number > 1 || (element.indexOf("progress_measure") >= 0 && number < 0))) {
                return { code: version === "SCORM 2004" ? "407" : "405", message: "Decimal value is outside the allowed range" };
              }
            }

            if (/session_time$/.test(element)) {
              var validTime = version === "SCORM 1.2"
                ? /^\d{2,4}:[0-5]\d:[0-5]\d(?:\.\d{1,2})?$/.test(value)
                : /^P(?=\d|T\d)(?:\d+Y)?(?:\d+M)?(?:\d+D)?(?:T(?:\d+H)?(?:\d+M)?(?:\d+(?:\.\d+)?S)?)?$/.test(value);
              if (!validTime) {
                return { code: version === "SCORM 2004" ? "406" : "405", message: "Session time does not match the SCORM duration format" };
              }
            }

            var suspendLimit = version === "SCORM 1.2" ? 4096 : 64000;
            if (element === "cmi.suspend_data" && value.length > suspendLimit) {
              return { code: version === "SCORM 2004" ? "407" : "405", message: "suspend_data exceeds " + suspendLimit + " characters" };
            }
            if ((element === "cmi.core.lesson_location" && value.length > 255) || (element === "cmi.location" && value.length > 1000)) {
              return { code: version === "SCORM 2004" ? "407" : "405", message: "Location value is too long" };
            }
            return dependencyError(version, element);
          }

          function initialize(version, method, parameter) {
            var session = sessions[version];
            parameter = stringify(parameter);
            if (parameter !== "") { return fail(version, method, "", parameter, "201", "Initialize requires an empty argument", "false"); }
            if (session.terminated) { return fail(version, method, "", parameter, version === "SCORM 2004" ? "104" : "101", "The content instance has terminated", "false"); }
            if (session.initialized) { return fail(version, method, "", parameter, version === "SCORM 2004" ? "103" : "101", "Initialize was called more than once", "false"); }
            session.initialized = true;
            clearError(version);
            record(version, method, "", parameter, "true", "0", "");
            return "true";
          }

          function terminate(version, method, parameter) {
            var session = sessions[version];
            parameter = stringify(parameter);
            if (parameter !== "") { return fail(version, method, "", parameter, "201", "Terminate requires an empty argument", "false"); }
            if (!session.initialized) { return fail(version, method, "", parameter, version === "SCORM 2004" ? "112" : "301", "Terminate was called before Initialize", "false"); }
            if (session.terminated) { return fail(version, method, "", parameter, version === "SCORM 2004" ? "113" : "101", "Terminate was called more than once", "false"); }
            session.terminated = true;
            clearError(version);
            record(version, method, "", parameter, "true", "0", "");
            return "true";
          }

          function sessionError(version, operation) {
            var session = sessions[version];
            if (!session.initialized) {
              if (version === "SCORM 1.2") { return { code: "301", message: operation + " was called before Initialize" }; }
              return { code: operation === "GetValue" ? "122" : operation === "SetValue" ? "132" : "142", message: operation + " was called before Initialize" };
            }
            if (session.terminated) {
              if (version === "SCORM 1.2") { return { code: "101", message: operation + " was called after Finish" }; }
              return { code: operation === "GetValue" ? "123" : operation === "SetValue" ? "133" : "143", message: operation + " was called after Terminate" };
            }
            return null;
          }

          function getValue(version, method, element) {
            element = stringify(element);
            var stateError = sessionError(version, "GetValue");
            if (stateError) { return fail(version, method, element, "", stateError.code, stateError.message, ""); }
            if (!element) { return fail(version, method, element, "", "201", "A data model element is required", ""); }
            if (!isKnown(version, element)) { return fail(version, method, element, "", version === "SCORM 2004" ? "401" : "401", "Undefined data model element", ""); }
            if (isWriteOnly(version, element)) { return fail(version, method, element, "", version === "SCORM 2004" ? "405" : "404", "The data model element is write only", ""); }
            var value = valueFor(element);
            clearError(version);
            record(version, method, element, value, "true", "0", "");
            return value;
          }

          function setValue(version, method, element, value) {
            element = stringify(element);
            value = stringify(value);
            var stateError = sessionError(version, "SetValue");
            if (stateError) { return fail(version, method, element, value, stateError.code, stateError.message, "false"); }
            if (!element) { return fail(version, method, element, value, "201", "A data model element is required", "false"); }
            if (!isKnown(version, element)) { return fail(version, method, element, value, "401", "Undefined data model element", "false"); }
            if (isReadOnly(version, element)) { return fail(version, method, element, value, version === "SCORM 2004" ? "404" : "403", "The data model element is read only", "false"); }
            var invalid = validateValue(version, element, value);
            if (invalid) { return fail(version, method, element, value, invalid.code, invalid.message, "false"); }
            store[element] = value;
            clearError(version);
            record(version, method, element, value, "true", "0", "");
            return "true";
          }

          function commit(version, method, parameter) {
            parameter = stringify(parameter);
            var stateError = sessionError(version, "Commit");
            if (stateError) { return fail(version, method, "", parameter, stateError.code, stateError.message, "false"); }
            if (parameter !== "") { return fail(version, method, "", parameter, "201", "Commit requires an empty argument", "false"); }
            clearError(version);
            record(version, method, "", parameter, "true", "0", "");
            return "true";
          }

          function lastError(version, method) {
            var code = sessions[version].lastError;
            record(version, method, "", "", code, code, sessions[version].diagnostic);
            return code;
          }

          function getErrorString(version, method, code) {
            code = stringify(code);
            var message = errorMessage(version, code);
            record(version, method, "", code, message, sessions[version].lastError, sessions[version].diagnostic);
            return message;
          }

          function getDiagnostic(version, method, code) {
            code = stringify(code || sessions[version].lastError);
            var message = code === sessions[version].lastError && sessions[version].diagnostic
              ? sessions[version].diagnostic
              : errorMessage(version, code);
            record(version, method, "", code, message, sessions[version].lastError, message);
            return message;
          }

          var api12 = {
            LMSInitialize: function(value) { return initialize("SCORM 1.2", "LMSInitialize", value); },
            LMSFinish: function(value) { return terminate("SCORM 1.2", "LMSFinish", value); },
            LMSGetValue: function(value) { return getValue("SCORM 1.2", "LMSGetValue", value); },
            LMSSetValue: function(key, value) { return setValue("SCORM 1.2", "LMSSetValue", key, value); },
            LMSCommit: function(value) { return commit("SCORM 1.2", "LMSCommit", value); },
            LMSGetLastError: function() { return lastError("SCORM 1.2", "LMSGetLastError"); },
            LMSGetErrorString: function(value) { return getErrorString("SCORM 1.2", "LMSGetErrorString", value); },
            LMSGetDiagnostic: function(value) { return getDiagnostic("SCORM 1.2", "LMSGetDiagnostic", value); }
          };
          var api2004 = {
            Initialize: function(value) { return initialize("SCORM 2004", "Initialize", value); },
            Terminate: function(value) { return terminate("SCORM 2004", "Terminate", value); },
            GetValue: function(value) { return getValue("SCORM 2004", "GetValue", value); },
            SetValue: function(key, value) { return setValue("SCORM 2004", "SetValue", key, value); },
            Commit: function(value) { return commit("SCORM 2004", "Commit", value); },
            GetLastError: function() { return lastError("SCORM 2004", "GetLastError"); },
            GetErrorString: function(value) { return getErrorString("SCORM 2004", "GetErrorString", value); },
            GetDiagnostic: function(value) { return getDiagnostic("SCORM 2004", "GetDiagnostic", value); }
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
        """#
    }
}
