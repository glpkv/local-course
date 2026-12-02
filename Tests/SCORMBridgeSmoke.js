const fs = require("node:fs");
const vm = require("node:vm");

const scriptPath = process.argv[2];
if (!scriptPath) throw new Error("Pass the generated bridge script path");

const messages = [];
const context = {
  console,
  Date,
  JSON,
  Promise,
  location: {
    protocol: "http:",
    hostname: "127.0.0.1",
    pathname: "/course/test/index.html"
  },
  webkit: {
    messageHandlers: {
      localCourseSCORM: {
        postMessage(message) { messages.push(message); }
      }
    }
  },
  fetch() { return Promise.resolve({ ok: true }); }
};
context.window = context;
context.parent = context;
context.top = context;
vm.createContext(context);
vm.runInContext(fs.readFileSync(scriptPath, "utf8"), context);

function equal(actual, expected, label) {
  if (actual !== expected) {
    throw new Error(`${label}: expected ${expected}, got ${actual}`);
  }
}

equal(context.API.LMSGetValue("cmi.core.lesson_status"), "", "SCORM 1.2 GetValue before initialize");
equal(context.API.LMSGetLastError(), "301", "SCORM 1.2 not initialized error");
equal(context.API.LMSInitialize(""), "true", "SCORM 1.2 initialize");
equal(context.API.LMSInitialize(""), "false", "SCORM 1.2 duplicate initialize");
equal(context.API.LMSGetLastError(), "101", "SCORM 1.2 duplicate initialize error");
equal(context.API.LMSSetValue("cmi.core.student_id", "other"), "false", "SCORM 1.2 read-only field");
equal(context.API.LMSGetLastError(), "403", "SCORM 1.2 read-only error");
equal(context.API.LMSSetValue("cmi.core.lesson_status", "maybe"), "false", "SCORM 1.2 invalid vocabulary");
equal(context.API.LMSGetLastError(), "405", "SCORM 1.2 vocabulary error");
equal(context.API.LMSSetValue("cmi.core.lesson_status", "passed"), "true", "SCORM 1.2 valid status");
equal(context.API.LMSSetValue("cmi.suspend_data", "x".repeat(4097)), "false", "SCORM 1.2 suspend limit");

equal(context.API_1484_11.Initialize(""), "true", "SCORM 2004 initialize");
equal(context.API_1484_11.SetValue("cmi.score.scaled", "1.2"), "false", "SCORM 2004 scaled range");
equal(context.API_1484_11.GetLastError(), "407", "SCORM 2004 range error");
equal(context.API_1484_11.SetValue("cmi.interactions.0.type", "true-false"), "false", "SCORM 2004 dependency");
equal(context.API_1484_11.GetLastError(), "408", "SCORM 2004 dependency error");
equal(context.API_1484_11.SetValue("cmi.interactions.0.id", "question-1"), "true", "SCORM 2004 interaction id");
equal(context.API_1484_11.SetValue("cmi.interactions.0.type", "true-false"), "true", "SCORM 2004 interaction type");
equal(context.API_1484_11.Terminate(""), "true", "SCORM 2004 terminate");
equal(context.API_1484_11.Commit(""), "false", "SCORM 2004 commit after terminate");
equal(context.API_1484_11.GetLastError(), "143", "SCORM 2004 terminated error");

if (!messages.some(message => message.errorCode === "408" && message.method === "SetValue")) {
  throw new Error("SCORM diagnostic event was not emitted");
}

console.log("SCORM bridge smoke tests passed");
