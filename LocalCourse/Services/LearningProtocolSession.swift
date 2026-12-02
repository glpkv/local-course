import Foundation

struct LearningProtocolResponse: Sendable {
    var status: Int
    var headers: [String: String]
    var body: Data
}

final class LearningProtocolSession: @unchecked Sendable {
    private struct StoredDocument {
        var body: Data
        var contentType: String
        var etag: String
    }

    private let lock = NSLock()
    private let courseID: UUID
    private let standard: CourseStandard
    private let activityID: String
    private let masteryScore: Double?
    private let moveOn: String?
    private let emit: @Sendable (RuntimeProtocolExchange) -> Void
    private var aiccValues: [String: String]
    private var aiccStarted = false
    private var aiccPutReceived = false
    private var fetchUsed = false
    private var statements: [String: Data] = [:]
    private var statementOrder: [String] = []
    private var documents: [String: StoredDocument] = [:]
    private var cmi5Verbs: [String] = []

    init(
        courseID: UUID,
        standard: CourseStandard,
        protocolMetadata: CourseProtocolMetadata?,
        initialState: SCORMRuntimeState,
        emit: @escaping @Sendable (RuntimeProtocolExchange) -> Void
    ) {
        self.courseID = courseID
        self.standard = standard
        activityID = protocolMetadata?.activityID ?? "urn:uuid:\(courseID.uuidString.lowercased())"
        masteryScore = protocolMetadata?.masteryScore.flatMap(Double.init)
        moveOn = protocolMetadata?.moveOn
        aiccValues = initialState.aiccValues
        self.emit = emit

        for record in initialState.xapiStatements {
            if let data = record.json.data(using: .utf8) {
                statements[record.statementID] = data
                statementOrder.append(record.statementID)
            }
        }
        seedCMI5LaunchData()
    }

    func handle(
        method: String,
        target: String,
        headers: [String: String],
        body: Data
    ) -> LearningProtocolResponse? {
        guard let components = URLComponents(string: "http://localhost\(target)"),
              let path = components.percentEncodedPath.removingPercentEncoding else {
            return nil
        }
        let parts = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
        guard parts.count >= 2,
              parts[1].caseInsensitiveCompare(courseID.uuidString) == .orderedSame else {
            return nil
        }
        let query = (components.queryItems ?? []).reduce(into: [String: String]()) { result, item in
            result[item.name.lowercased()] = item.value ?? ""
        }

        switch parts[0] {
        case "aicc":
            return handleAICC(method: method, target: target, query: query, body: body)
        case "fetch":
            return handleFetch(method: method, target: target)
        case "xapi":
            return handleXAPI(
                method: method,
                target: target,
                resource: Array(parts.dropFirst(2)),
                query: query,
                headers: headers,
                body: body
            )
        default:
            return nil
        }
    }

    private func handleAICC(
        method: String,
        target: String,
        query: [String: String],
        body: Data
    ) -> LearningProtocolResponse {
        let bodyText = String(data: body, encoding: .utf8) ?? ""
        var parameters = query
        for (key, value) in formValues(bodyText) {
            parameters[key] = value
        }
        let command = parameters["command"]?.lowercased() ?? ""
        let sessionID = parameters["session_id"] ?? parameters["aicc_sid"] ?? ""
        var issues: [RuntimeValidationIssue] = []

        guard sessionID.caseInsensitiveCompare(courseID.uuidString) == .orderedSame else {
            issues.append(issue(protocolName: "AICC", code: "AICC_SESSION", message: "Некорректный AICC session_id"))
            return aiccResponse(
                command: command,
                method: method,
                target: target,
                requestBody: bodyText,
                error: 1,
                errorText: "Invalid session_id",
                issues: issues
            )
        }

        if !aiccStarted, command != "getparam" {
            issues.append(issue(protocolName: "AICC", code: "AICC_SEQUENCE", message: "Первой HACP-командой должна быть GetParam"))
            return aiccResponse(
                command: command,
                method: method,
                target: target,
                requestBody: bodyText,
                error: 1,
                errorText: "GetParam must be the first command",
                issues: issues
            )
        }

        var responseData = ""
        var changedValues: [String: String] = [:]
        switch command {
        case "getparam":
            lock.withLock { aiccStarted = true }
            responseData = aiccData()
        case "putparam", "putcomments":
            let incoming = parseAICCData(parameters["aicc_data"] ?? "")
            lock.withLock {
                for (key, value) in incoming {
                    aiccValues[key] = value
                    changedValues[key] = value
                }
                if command == "putparam" { aiccPutReceived = true }
            }
        case "exitau":
            if !lock.withLock({ aiccPutReceived }) {
                issues.append(issue(protocolName: "AICC", code: "AICC_SEQUENCE", message: "ExitAU вызван до PutParam"))
            }
            changedValues["session_state"] = "terminated"
        default:
            issues.append(issue(protocolName: "AICC", code: "AICC_COMMAND", message: "Неизвестная HACP-команда: \(command)"))
            return aiccResponse(
                command: command,
                method: method,
                target: target,
                requestBody: bodyText,
                error: 1,
                errorText: "Unsupported command",
                issues: issues
            )
        }

        return aiccResponse(
            command: command,
            method: method,
            target: target,
            requestBody: bodyText,
            aiccData: responseData,
            values: changedValues,
            issues: issues
        )
    }

    private func aiccResponse(
        command: String,
        method: String,
        target: String,
        requestBody: String,
        error: Int = 0,
        errorText: String = "Successful",
        aiccData: String = "",
        values: [String: String] = [:],
        issues: [RuntimeValidationIssue]
    ) -> LearningProtocolResponse {
        let responseText = "error=\(error)\r\nerror_text=\(errorText)\r\naicc_data=\r\n\(aiccData)"
        let status = 200
        emit(
            RuntimeProtocolExchange(
                event: RuntimeProtocolEvent(
                    protocolName: "AICC",
                    method: command.isEmpty ? method : command,
                    endpoint: target,
                    statusCode: status,
                    requestBody: clipped(requestBody),
                    responseBody: clipped(responseText)
                ),
                values: values,
                issues: issues
            )
        )
        return textResponse(status: status, text: responseText)
    }

    private func handleFetch(method: String, target: String) -> LearningProtocolResponse {
        var issues: [RuntimeValidationIssue] = []
        let responseText: String
        if method != "POST" {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_FETCH_METHOD", message: "Fetch URL допускает только POST"))
            responseText = jsonString(["error-code": "3", "error-text": "POST is required"])
        } else if lock.withLock({ fetchUsed }) {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_FETCH_REUSE", message: "Одноразовый fetch URL использован повторно"))
            responseText = jsonString(["error-code": "1", "error-text": "The authorization token has already been returned."])
        } else {
            lock.withLock { fetchUsed = true }
            responseText = jsonString(["auth-token": Self.authorization])
        }
        emit(
            RuntimeProtocolExchange(
                event: RuntimeProtocolEvent(
                    protocolName: "cmi5",
                    method: method,
                    endpoint: target,
                    statusCode: 200,
                    responseBody: responseText
                ),
                issues: issues
            )
        )
        return jsonResponse(status: 200, objectText: responseText)
    }

    private func handleXAPI(
        method: String,
        target: String,
        resource: [String],
        query: [String: String],
        headers: [String: String],
        body: Data
    ) -> LearningProtocolResponse {
        let firstResource = resource.first?.lowercased() ?? "about"
        let secondResource = resource.dropFirst().first?.lowercased()
        let resourceName: String
        if (firstResource == "activities" && secondResource.map { ["state", "profile"].contains($0) } == true)
            || (firstResource == "agents" && secondResource == "profile") {
            resourceName = "\(firstResource)/\(secondResource ?? "")"
        } else {
            resourceName = firstResource
        }
        let requestText = String(data: body, encoding: .utf8)
        var issues: [RuntimeValidationIssue] = []

        if resourceName != "about" {
            let version = headers["x-experience-api-version"] ?? ""
            let supportedVersions = ["1.0.3", "1.0.2", "1.0.1", "1.0.0"]
            if !supportedVersions.contains(version) {
                issues.append(issue(protocolName: standard == .cmi5 ? "cmi5" : "xAPI", code: "XAPI_VERSION", message: "X-Experience-API-Version отсутствует или не поддерживается: \(version.isEmpty ? "пусто" : version)"))
                return emitXAPI(
                    method: method,
                    target: target,
                    status: 400,
                    requestBody: requestText,
                    responseBody: "Unsupported xAPI version",
                    issues: issues,
                    response: textResponse(status: 400, text: "Unsupported xAPI version")
                )
            }
            let authorization = headers["authorization"] ?? ""
            if authorization != Self.authorization {
                issues.append(issue(protocolName: standard == .cmi5 ? "cmi5" : "xAPI", code: "XAPI_AUTH", message: "Отсутствует или неверен Authorization header"))
                return emitXAPI(
                    method: method,
                    target: target,
                    status: 401,
                    requestBody: requestText,
                    responseBody: "Unauthorized",
                    issues: issues,
                    response: textResponse(status: 401, text: "Unauthorized")
                )
            }
        }

        switch resourceName {
        case "about":
            let response = jsonString(["version": ["1.0.3", "1.0.2", "1.0.1", "1.0.0"]])
            return emitXAPI(
                method: method,
                target: target,
                status: 200,
                requestBody: requestText,
                responseBody: response,
                issues: [],
                response: xapiJSONResponse(status: 200, text: response)
            )
        case "statements":
            return handleStatements(method: method, target: target, query: query, headers: headers, body: body)
        case "activities":
            let id = query["activityid"] ?? activityID
            let response = jsonString(["id": id, "objectType": "Activity"])
            return emitXAPI(method: method, target: target, status: 200, requestBody: requestText, responseBody: response, issues: [], response: xapiJSONResponse(status: 200, text: response))
        case "agents":
            let response = jsonString([
                "objectType": "Person",
                "name": ["Local Course User"],
                "account": [["homePage": "https://local.course", "name": "local-course-user"]]
            ])
            return emitXAPI(method: method, target: target, status: 200, requestBody: requestText, responseBody: response, issues: [], response: xapiJSONResponse(status: 200, text: response))
        case "activities/state", "activities/profile", "agents/profile":
            return handleDocument(method: method, target: target, resource: resourceName, query: query, headers: headers, body: body)
        default:
            issues.append(issue(protocolName: "xAPI", code: "XAPI_RESOURCE", message: "LRS resource не поддерживается: \(resourceName)"))
            return emitXAPI(method: method, target: target, status: 404, requestBody: requestText, responseBody: "Not Found", issues: issues, response: textResponse(status: 404, text: "Not Found"))
        }
    }

    private func handleStatements(
        method: String,
        target: String,
        query: [String: String],
        headers: [String: String],
        body: Data
    ) -> LearningProtocolResponse {
        switch method {
        case "GET", "HEAD":
            if let statementID = query["statementid"] ?? query["voidedstatementid"],
               let statement = lock.withLock({ statements[statementID] }) {
                let response = method == "HEAD" ? Data() : statement
                return emitXAPI(
                    method: method,
                    target: target,
                    status: 200,
                    requestBody: nil,
                    responseBody: String(data: statement, encoding: .utf8),
                    issues: [],
                    response: LearningProtocolResponse(status: 200, headers: xapiHeaders(contentType: "application/json"), body: response)
                )
            }
            let all = lock.withLock { statementOrder.compactMap { statements[$0] } }
            let objects = all.compactMap { try? JSONSerialization.jsonObject(with: $0) }
            let response = jsonString(["statements": objects, "more": ""])
            return emitXAPI(method: method, target: target, status: 200, requestBody: nil, responseBody: response, issues: [], response: xapiJSONResponse(status: 200, text: method == "HEAD" ? "" : response))
        case "POST", "PUT":
            guard headers["content-type"]?.lowercased().hasPrefix("application/json") == true else {
                let issue = issue(protocolName: standard == .cmi5 ? "cmi5" : "xAPI", code: "XAPI_CONTENT_TYPE", message: "Statements требуют Content-Type application/json")
                return emitXAPI(method: method, target: target, status: 400, requestBody: String(data: body, encoding: .utf8), responseBody: "Invalid Content-Type", issues: [issue], response: textResponse(status: 400, text: "Invalid Content-Type"))
            }
            return storeStatements(method: method, target: target, query: query, body: body)
        default:
            return emitXAPI(method: method, target: target, status: 405, requestBody: String(data: body, encoding: .utf8), responseBody: "Method Not Allowed", issues: [], response: textResponse(status: 405, text: "Method Not Allowed"))
        }
    }

    private func storeStatements(
        method: String,
        target: String,
        query: [String: String],
        body: Data
    ) -> LearningProtocolResponse {
        let requestText = String(data: body, encoding: .utf8)
        guard let json = try? JSONSerialization.jsonObject(with: body) else {
            let issue = issue(protocolName: "xAPI", code: "XAPI_JSON", message: "Statement body не является JSON")
            return emitXAPI(method: method, target: target, status: 400, requestBody: requestText, responseBody: "Invalid JSON", issues: [issue], response: textResponse(status: 400, text: "Invalid JSON"))
        }

        let rawStatements: [[String: Any]]
        if let one = json as? [String: Any] {
            rawStatements = [one]
        } else if let many = json as? [[String: Any]], method == "POST" {
            rawStatements = many
        } else {
            let issue = issue(protocolName: "xAPI", code: "XAPI_STATEMENT_SHAPE", message: "Ожидался Statement object или массив Statements")
            return emitXAPI(method: method, target: target, status: 400, requestBody: requestText, responseBody: "Invalid Statement", issues: [issue], response: textResponse(status: 400, text: "Invalid Statement"))
        }

        var storedIDs: [String] = []
        var records: [XAPIStatementRecord] = []
        var allIssues: [RuntimeValidationIssue] = []
        var prepared: [(String, Data)] = []
        // Validate a statement batch against a provisional cmi5 history. Nothing is
        // committed if one statement fails, which keeps lifecycle state transactional.
        var pendingCMI5Verbs = lock.withLock { cmi5Verbs }
        for var statement in rawStatements {
            let proposedID = method == "PUT" ? query["statementid"] : statement["id"] as? String
            let statementID = proposedID ?? UUID().uuidString.lowercased()
            statement["id"] = statementID
            statement["stored"] = ISO8601DateFormatter().string(from: Date())
            if statement["timestamp"] == nil { statement["timestamp"] = statement["stored"] }
            if statement["version"] == nil { statement["version"] = "1.0.3" }

            let validation = validateStatement(statement, cmi5History: pendingCMI5Verbs)
            allIssues.append(contentsOf: validation)
            if validation.contains(where: { $0.severity == .error }) { continue }
            if standard == .cmi5,
               let verbID = (statement["verb"] as? [String: Any])?["id"] as? String {
                pendingCMI5Verbs.append(verbID)
            }
            guard let data = try? JSONSerialization.data(withJSONObject: statement, options: [.prettyPrinted, .sortedKeys]) else { continue }
            prepared.append((statementID, data))
            storedIDs.append(statementID)
            records.append(statementRecord(statement: statement, id: statementID, data: data))
        }

        if prepared.count != rawStatements.count {
            return emitXAPI(method: method, target: target, status: 400, requestBody: requestText, responseBody: "Statement validation failed", issues: allIssues, response: textResponse(status: 400, text: "Statement validation failed"))
        }

        lock.withLock {
            for (id, data) in prepared {
                if statements[id] == nil { statementOrder.append(id) }
                statements[id] = data
            }
            if standard == .cmi5 {
                cmi5Verbs = pendingCMI5Verbs
            }
        }
        let responseText = method == "POST" ? jsonString(storedIDs) : ""
        return emitXAPI(
            method: method,
            target: target,
            status: method == "POST" ? 200 : 204,
            requestBody: requestText,
            responseBody: responseText,
            issues: allIssues,
            statements: records,
            response: method == "POST" ? xapiJSONResponse(status: 200, text: responseText) : LearningProtocolResponse(status: 204, headers: xapiHeaders(contentType: nil), body: Data())
        )
    }

    private func validateStatement(
        _ statement: [String: Any],
        cmi5History: [String]
    ) -> [RuntimeValidationIssue] {
        let protocolName = standard == .cmi5 ? "cmi5" : "xAPI"
        var issues: [RuntimeValidationIssue] = []
        let actor = statement["actor"] as? [String: Any]
        let verb = statement["verb"] as? [String: Any]
        let object = statement["object"] as? [String: Any]
        if actor == nil { issues.append(issue(protocolName: protocolName, code: "XAPI_ACTOR", message: "Statement.actor обязателен")) }
        if (verb?["id"] as? String)?.isEmpty != false { issues.append(issue(protocolName: protocolName, code: "XAPI_VERB", message: "Statement.verb.id обязателен")) }
        if (object?["id"] as? String)?.isEmpty != false { issues.append(issue(protocolName: protocolName, code: "XAPI_OBJECT", message: "Statement.object.id обязателен")) }
        if let id = statement["id"] as? String, UUID(uuidString: id) == nil {
            issues.append(issue(protocolName: protocolName, code: "XAPI_ID", message: "Statement.id должен быть UUID"))
        }
        guard standard == .cmi5, let verbID = verb?["id"] as? String else { return issues }

        let cmi5Defined = [
            "http://adlnet.gov/expapi/verbs/initialized",
            "http://adlnet.gov/expapi/verbs/completed",
            "http://adlnet.gov/expapi/verbs/passed",
            "http://adlnet.gov/expapi/verbs/failed",
            "http://adlnet.gov/expapi/verbs/terminated"
        ]
        if cmi5History.isEmpty, verbID != cmi5Defined[0] {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_INITIALIZED_FIRST", message: "Первым AU statement должен быть initialized"))
        }
        if cmi5History.contains("http://adlnet.gov/expapi/verbs/terminated") {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_AFTER_TERMINATED", message: "После terminated нельзя отправлять statements"))
        }
        if cmi5Defined.contains(verbID), cmi5History.contains(verbID) {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_DUPLICATE_VERB", message: "cmi5 verb отправлен повторно: \(verbID)"))
        }
        if verbID.hasSuffix("/passed"), cmi5History.contains(where: { $0.hasSuffix("/failed") }) {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_PASS_FAIL", message: "passed и failed взаимоисключающие"))
        }
        if verbID.hasSuffix("/failed"), cmi5History.contains(where: { $0.hasSuffix("/passed") }) {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_PASS_FAIL", message: "passed и failed взаимоисключающие"))
        }
        if let objectID = object?["id"] as? String, objectID != activityID, cmi5Defined.contains(verbID) {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_ACTIVITY", message: "Object.id не совпадает с activityId запуска"))
        }
        let actorAccount = actor?["account"] as? [String: Any]
        if actorAccount?["homePage"] as? String != "https://local.course"
            || actorAccount?["name"] as? String != "local-course-user" {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_ACTOR", message: "Statement.actor не совпадает с actor запуска"))
        }
        let context = statement["context"] as? [String: Any]
        if let registration = context?["registration"] as? String {
            if registration.caseInsensitiveCompare(courseID.uuidString) != .orderedSame {
                issues.append(issue(protocolName: "cmi5", code: "CMI5_REGISTRATION", message: "context.registration не совпадает с запуском"))
            }
        } else {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_REGISTRATION", message: "context.registration обязателен"))
        }
        let contextActivities = context?["contextActivities"] as? [String: Any]
        let categories = contextActivities?["category"] as? [[String: Any]]
        if categories?.contains(where: { $0["id"] as? String == "https://w3id.org/xapi/cmi5/context/categories/cmi5" }) != true {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_CATEGORY", message: "В contextActivities.category отсутствует категория cmi5"))
        }
        let result = statement["result"] as? [String: Any]
        if verbID.hasSuffix("/completed"), result?["completion"] as? Bool != true {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_COMPLETION", message: "completed требует result.completion=true"))
        }
        if verbID.hasSuffix("/passed"), result?["success"] as? Bool != true {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_SUCCESS", message: "passed требует result.success=true"))
        }
        if verbID.hasSuffix("/failed"), result?["success"] as? Bool != false {
            issues.append(issue(protocolName: "cmi5", code: "CMI5_SUCCESS", message: "failed требует result.success=false"))
        }
        if let masteryScore,
           let result,
           let score = result["score"] as? [String: Any],
           let scaled = score["scaled"] as? Double {
            if verbID.hasSuffix("/passed"), scaled < masteryScore {
                issues.append(issue(protocolName: "cmi5", code: "CMI5_MASTERY", message: "passed score ниже masteryScore"))
            }
            if verbID.hasSuffix("/failed"), scaled >= masteryScore {
                issues.append(issue(protocolName: "cmi5", code: "CMI5_MASTERY", message: "failed score не ниже masteryScore"))
            }
        }
        return issues
    }

    private func handleDocument(
        method: String,
        target: String,
        resource: String,
        query: [String: String],
        headers: [String: String],
        body: Data
    ) -> LearningProtocolResponse {
        let key = documentKey(resource: resource, query: query)
        guard !key.isEmpty else {
            let issue = issue(protocolName: "xAPI", code: "XAPI_DOCUMENT_KEY", message: "Не хватает параметров Document API")
            return emitXAPI(method: method, target: target, status: 400, requestBody: String(data: body, encoding: .utf8), responseBody: "Missing parameters", issues: [issue], response: textResponse(status: 400, text: "Missing parameters"))
        }
        switch method {
        case "GET", "HEAD":
            guard let document = lock.withLock({ documents[key] }) else {
                return emitXAPI(method: method, target: target, status: 404, requestBody: nil, responseBody: "Not Found", issues: [], response: textResponse(status: 404, text: "Not Found"))
            }
            var responseHeaders = xapiHeaders(contentType: document.contentType)
            responseHeaders["ETag"] = document.etag
            let responseBody = method == "HEAD" ? Data() : document.body
            return emitXAPI(method: method, target: target, status: 200, requestBody: nil, responseBody: String(data: document.body, encoding: .utf8), issues: [], response: LearningProtocolResponse(status: 200, headers: responseHeaders, body: responseBody))
        case "PUT", "POST":
            let contentType = headers["content-type"] ?? "application/octet-stream"
            let etag = "\"\(body.base64EncodedString().hashValue.magnitude)\""
            lock.withLock { documents[key] = StoredDocument(body: body, contentType: contentType, etag: etag) }
            return emitXAPI(method: method, target: target, status: 204, requestBody: String(data: body, encoding: .utf8), responseBody: nil, issues: [], response: LearningProtocolResponse(status: 204, headers: xapiHeaders(contentType: nil), body: Data()))
        case "DELETE":
            _ = lock.withLock { documents.removeValue(forKey: key) }
            return emitXAPI(method: method, target: target, status: 204, requestBody: nil, responseBody: nil, issues: [], response: LearningProtocolResponse(status: 204, headers: xapiHeaders(contentType: nil), body: Data()))
        default:
            return emitXAPI(method: method, target: target, status: 405, requestBody: nil, responseBody: "Method Not Allowed", issues: [], response: textResponse(status: 405, text: "Method Not Allowed"))
        }
    }

    private func emitXAPI(
        method: String,
        target: String,
        status: Int,
        requestBody: String?,
        responseBody: String?,
        issues: [RuntimeValidationIssue],
        statements: [XAPIStatementRecord] = [],
        response: LearningProtocolResponse
    ) -> LearningProtocolResponse {
        emit(
            RuntimeProtocolExchange(
                event: RuntimeProtocolEvent(
                    protocolName: standard == .cmi5 ? "cmi5" : "xAPI",
                    method: method,
                    endpoint: target,
                    statusCode: status,
                    requestBody: clipped(requestBody),
                    responseBody: clipped(responseBody)
                ),
                statements: statements,
                issues: issues
            )
        )
        return response
    }

    private func statementRecord(statement: [String: Any], id: String, data: Data) -> XAPIStatementRecord {
        let actorObject = statement["actor"] as? [String: Any]
        let actor = actorObject?["name"] as? String
            ?? (actorObject?["mbox"] as? String)
            ?? ((actorObject?["account"] as? [String: Any])?["name"] as? String)
            ?? "Unknown actor"
        let verbID = ((statement["verb"] as? [String: Any])?["id"] as? String) ?? ""
        let activity = ((statement["object"] as? [String: Any])?["id"] as? String) ?? ""
        let result = statement["result"].flatMap { jsonString($0) }
        return XAPIStatementRecord(
            statementID: id,
            actor: actor,
            verbID: verbID,
            activityID: activity,
            resultSummary: result,
            json: String(data: data, encoding: .utf8) ?? "{}"
        )
    }

    private func seedCMI5LaunchData() {
        guard standard == .cmi5 else { return }
        var launchData: [String: Any] = [
            "contextTemplate": [
                "contextActivities": [
                    "grouping": [["id": "urn:uuid:\(courseID.uuidString.lowercased())"]],
                    "category": [["id": "https://w3id.org/xapi/cmi5/context/categories/cmi5"]]
                ],
                "extensions": ["https://w3id.org/xapi/cmi5/context/extensions/sessionid": UUID().uuidString.lowercased()]
            ],
            "launchMode": "Normal",
            "moveOn": moveOn ?? "NotApplicable"
        ]
        if let masteryScore {
            launchData["masteryScore"] = masteryScore
        }
        guard let actor = Self.actor.data(using: .utf8),
              let launch = try? JSONSerialization.data(withJSONObject: launchData, options: [.sortedKeys]) else { return }
        let stateKey = [
            "activities/state",
            activityID,
            String(data: actor, encoding: .utf8) ?? "",
            "LMS.LaunchData",
            courseID.uuidString.lowercased()
        ].joined(separator: "|")
        documents[stateKey] = StoredDocument(body: launch, contentType: "application/json", etag: "\"launch-data\"")
    }

    private func documentKey(resource: String, query: [String: String]) -> String {
        switch resource {
        case "activities/state":
            guard let activity = query["activityid"], let agent = query["agent"], let state = query["stateid"] else { return "" }
            return [resource, activity, agent, state, query["registration"] ?? ""].joined(separator: "|")
        case "activities/profile":
            guard let activity = query["activityid"], let profile = query["profileid"] else { return "" }
            return [resource, activity, profile].joined(separator: "|")
        case "agents/profile":
            guard let agent = query["agent"], let profile = query["profileid"] else { return "" }
            return [resource, agent, profile].joined(separator: "|")
        default:
            return ""
        }
    }

    private func aiccData() -> String {
        let values = lock.withLock { aiccValues }
        return """
        [Core]
        Student_ID=\(values["student_id"] ?? "local-course-user")
        Student_Name=\(values["student_name"] ?? "Local Course User")
        Lesson_Location=\(values["lesson_location"] ?? "")
        Credit=\(values["credit"] ?? "Credit")
        Lesson_Status=\(values["lesson_status"] ?? "Not Attempted")
        Score=\(values["score"] ?? "")
        Time=\(values["time"] ?? "00:00:00")
        Lesson_Mode=\(values["lesson_mode"] ?? "Normal")
        [Core_Lesson]
        \(values["core_lesson"] ?? "")
        [Core_Vendor]
        \(values["core_vendor"] ?? "")
        """
    }

    private func parseAICCData(_ text: String) -> [String: String] {
        var result: [String: String] = [:]
        var section = ""
        for rawLine in text.replacingOccurrences(of: "\r", with: "").split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("["), line.hasSuffix("]") {
                section = line.dropFirst().dropLast().lowercased()
                continue
            }
            if let separator = line.firstIndex(of: "=") {
                let key = line[..<separator].trimmingCharacters(in: .whitespaces).lowercased()
                let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
                result[key] = value
            } else if !line.isEmpty, section == "core_lesson" || section == "core_vendor" {
                result[section] = (result[section].map { $0 + "\n" } ?? "") + line
            }
        }
        return result
    }

    private func formValues(_ text: String) -> [String: String] {
        var values: [String: String] = [:]
        for pair in text.split(separator: "&", omittingEmptySubsequences: false) {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard let rawKey = parts.first else { continue }
            let key = decodeForm(String(rawKey)).lowercased()
            let value = parts.count == 2 ? decodeForm(String(parts[1])) : ""
            values[key] = value
        }
        return values
    }

    private func decodeForm(_ value: String) -> String {
        value.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? value
    }

    private func issue(protocolName: String, code: String, message: String) -> RuntimeValidationIssue {
        RuntimeValidationIssue(protocolName: protocolName, severity: .error, code: code, message: message)
    }

    private func xapiJSONResponse(status: Int, text: String) -> LearningProtocolResponse {
        LearningProtocolResponse(status: status, headers: xapiHeaders(contentType: "application/json"), body: Data(text.utf8))
    }

    private func jsonResponse(status: Int, objectText: String) -> LearningProtocolResponse {
        LearningProtocolResponse(status: status, headers: ["Content-Type": "application/json; charset=utf-8"], body: Data(objectText.utf8))
    }

    private func textResponse(status: Int, text: String) -> LearningProtocolResponse {
        LearningProtocolResponse(status: status, headers: ["Content-Type": "text/plain; charset=utf-8"], body: Data(text.utf8))
    }

    private func xapiHeaders(contentType: String?) -> [String: String] {
        var headers = ["X-Experience-API-Version": "1.0.3"]
        if let contentType { headers["Content-Type"] = contentType }
        return headers
    }

    private func jsonString(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    private func clipped(_ value: String?) -> String? {
        guard let value else { return nil }
        return value.count > 20_000 ? String(value.prefix(20_000)) + "…" : value
    }

    static let authorization = "Basic bG9jYWwtY291cnNlOnRlc3Q="
    static let actor = "{\"objectType\":\"Agent\",\"account\":{\"homePage\":\"https://local.course\",\"name\":\"local-course-user\"}}"
}

private extension NSLocking {
    func withLock<T>(_ operation: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try operation()
    }
}
