import Foundation

private final class ExchangeStore: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [RuntimeProtocolExchange] = []

    func append(_ exchange: RuntimeProtocolExchange) {
        lock.lock()
        storage.append(exchange)
        lock.unlock()
    }

    var exchanges: [RuntimeProtocolExchange] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

@main
struct ProtocolSmokeTests {
    static func main() throws {
        try testPackageDetection()
        try testAICCSession()
        try testCMI5Session()
        print("Protocol smoke tests passed")
    }

    private static func testPackageDetection() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("local-course-parser-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Data("<!doctype html><title>Test</title>".utf8).write(to: root.appendingPathComponent("index.html"))

        let cmi5 = """
        <?xml version="1.0" encoding="UTF-8"?>
        <courseStructure>
          <title><langstring>cmi5 Smoke</langstring></title>
          <au id="https://local.course/activities/cmi5-smoke" masteryScore="0.8" moveOn="Passed">
            <url launchMethod="OwnWindow">index.html</url>
          </au>
        </courseStructure>
        """
        try Data(cmi5.utf8).write(to: root.appendingPathComponent("cmi5.xml"))
        let launch = try require(AlternativePackageParser.resolveLaunchInfo(in: root), "cmi5 package was not detected")
        require(launch.standard == .cmi5, "wrong cmi5 standard")
        require(launch.protocolMetadata?.activityID == "https://local.course/activities/cmi5-smoke", "cmi5 activity ID was not parsed")
        require(launch.protocolMetadata?.masteryScore == "0.8", "cmi5 mastery score was not parsed")

        try FileManager.default.removeItem(at: root.appendingPathComponent("cmi5.xml"))
        let tincan = """
        <?xml version="1.0" encoding="UTF-8"?>
        <tincan><activities><activity id="https://local.course/activities/tincan-smoke">
          <name>Tin Can Smoke</name><launch>index.html?source=fixture</launch>
        </activity></activities></tincan>
        """
        try Data(tincan.utf8).write(to: root.appendingPathComponent("tincan.xml"))
        let tinCanLaunch = try require(AlternativePackageParser.resolveLaunchInfo(in: root), "Tin Can package was not detected")
        require(tinCanLaunch.standard == .xapi, "wrong Tin Can standard")
        require(tinCanLaunch.protocolMetadata?.launchQuery == "source=fixture", "Tin Can query was not preserved")

        try FileManager.default.removeItem(at: root.appendingPathComponent("tincan.xml"))
        let aicc = """
        "system_id","type","command_line","mastery_score"
        "local-course-aicc","Course","index.html?from=aicc","80"
        """
        try Data(aicc.utf8).write(to: root.appendingPathComponent("course.au"))
        let aiccLaunch = try require(AlternativePackageParser.resolveLaunchInfo(in: root), "AICC package was not detected")
        require(aiccLaunch.standard == .aicc, "wrong AICC standard")
        require(aiccLaunch.protocolMetadata?.aiccSystemID == "local-course-aicc", "AICC system ID was not parsed")
    }

    private static func testAICCSession() throws {
        let courseID = UUID()
        let exchanges = ExchangeStore()
        let session = LearningProtocolSession(
            courseID: courseID,
            standard: .aicc,
            protocolMetadata: nil,
            initialState: SCORMRuntimeState(),
            emit: { exchange in exchanges.append(exchange) }
        )
        let endpoint = "/aicc/\(courseID.uuidString)"

        let earlyPut = require(session.handle(
            method: "POST",
            target: endpoint,
            headers: [:],
            body: Data("command=PutParam&session_id=\(courseID.uuidString)&aicc_data=x".utf8)
        ), "AICC PutParam response missing")
        require(earlyPut.status == 200 && String(data: earlyPut.body, encoding: .utf8)?.contains("error=1") == true, "AICC sequence error was not reported")

        let get = require(session.handle(
            method: "POST",
            target: endpoint,
            headers: [:],
            body: Data("command=GetParam&session_id=\(courseID.uuidString)".utf8)
        ), "AICC GetParam response missing")
        require(String(data: get.body, encoding: .utf8)?.contains("[Core]") == true, "AICC core data missing")

        let data = "[Core]\nLesson_Status=Passed\nScore=95"
        let encoded = data.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        _ = session.handle(
            method: "POST",
            target: endpoint,
            headers: [:],
            body: Data("command=PutParam&session_id=\(courseID.uuidString)&aicc_data=\(encoded)".utf8)
        )
        require(exchanges.exchanges.contains { $0.values["lesson_status"] == "Passed" }, "AICC values were not recorded")
    }

    private static func testCMI5Session() throws {
        let courseID = UUID()
        let activityID = "https://local.course/activities/cmi5-smoke"
        let exchanges = ExchangeStore()
        let session = LearningProtocolSession(
            courseID: courseID,
            standard: .cmi5,
            protocolMetadata: CourseProtocolMetadata(activityID: activityID, masteryScore: "0.8", moveOn: "Passed"),
            initialState: SCORMRuntimeState(),
            emit: { exchange in exchanges.append(exchange) }
        )

        let fetch = require(session.handle(
            method: "POST",
            target: "/fetch/\(courseID.uuidString)/once",
            headers: [:],
            body: Data()
        ), "cmi5 fetch response missing")
        require(String(data: fetch.body, encoding: .utf8)?.contains("auth-token") == true, "cmi5 auth token missing")

        var stateURL = URLComponents()
        stateURL.path = "/xapi/\(courseID.uuidString)/activities/state"
        stateURL.queryItems = [
            URLQueryItem(name: "activityId", value: activityID),
            URLQueryItem(name: "agent", value: LearningProtocolSession.actor),
            URLQueryItem(name: "stateId", value: "LMS.LaunchData"),
            URLQueryItem(name: "registration", value: courseID.uuidString.lowercased())
        ]
        let launchData = require(session.handle(
            method: "GET",
            target: require(stateURL.string, "state URL missing"),
            headers: xapiHeaders,
            body: Data()
        ), "cmi5 LaunchData response missing")
        require(launchData.status == 200, "cmi5 LaunchData was not found")
        require(String(data: launchData.body, encoding: .utf8)?.contains("masteryScore") == true, "cmi5 LaunchData is incomplete")

        let statement: [String: Any] = [
            "actor": try JSONSerialization.jsonObject(with: Data(LearningProtocolSession.actor.utf8)),
            "verb": ["id": "http://adlnet.gov/expapi/verbs/initialized"],
            "object": ["id": activityID],
            "context": [
                "registration": courseID.uuidString.lowercased(),
                "contextActivities": [
                    "category": [["id": "https://w3id.org/xapi/cmi5/context/categories/cmi5"]]
                ]
            ]
        ]
        let body = try JSONSerialization.data(withJSONObject: statement)
        let stored = require(session.handle(
            method: "POST",
            target: "/xapi/\(courseID.uuidString)/statements",
            headers: xapiHeaders,
            body: body
        ), "cmi5 statement response missing")
        require(stored.status == 200, "valid cmi5 initialized statement was rejected")
        require(exchanges.exchanges.flatMap(\.statements).count == 1, "cmi5 statement was not recorded")
    }

    private static var xapiHeaders: [String: String] {
        [
            "authorization": LearningProtocolSession.authorization,
            "x-experience-api-version": "1.0.3",
            "content-type": "application/json"
        ]
    }

    @discardableResult
    private static func require<T>(_ value: T?, _ message: String) -> T {
        guard let value else { fatalError(message) }
        return value
    }

    private static func require(_ condition: @autoclosure () -> Bool, _ message: String) {
        guard condition() else { fatalError(message) }
    }
}
