import Foundation
import Network
import UniformTypeIdentifiers

final class CourseHTTPServer: @unchecked Sendable {
    static let shared = CourseHTTPServer()

    private struct Route: @unchecked Sendable {
        let root: URL
        let bridgeScript: String
        let receiveSCORM: @Sendable (Data) -> Void
        let protocolSession: LearningProtocolSession
    }

    private typealias Request = HTTPRequest

    private struct Response {
        let status: Int
        let headers: [String: String]
        let body: Data
    }

    private let queue = DispatchQueue(label: "app.localcourse.http", qos: .userInitiated)
    private let condition = NSCondition()
    private let routesLock = NSLock()
    private var listener: NWListener?
    private var listeningPort: NWEndpoint.Port?
    private var startupError: Error?
    private var routes: [String: Route] = [:]

    private init() {}

    @MainActor
    func launchURL(for course: Course, runtime: SCORMRuntimeController) throws -> URL {
        let port = try ensureStarted()
        let courseID = course.id.uuidString.lowercased()
        let root = CourseStorage.shared.extractedDirectory(for: course)
            .standardizedFileURL
            .resolvingSymlinksInPath()
        let protocolSession = LearningProtocolSession(
            courseID: course.id,
            standard: course.detectedStandard,
            protocolMetadata: course.protocolMetadata,
            initialState: runtime.state,
            emit: { [weak runtime] exchange in
                Task { @MainActor in
                    runtime?.receiveProtocolExchange(exchange)
                }
            }
        )
        let route = Route(
            root: root,
            bridgeScript: runtime.makeBridgeScript(),
            receiveSCORM: { [weak runtime] data in
                Task { @MainActor in
                    runtime?.receiveBridgePayload(data: data)
                }
            },
            protocolSession: protocolSession
        )

        routesLock.withLock {
            routes[courseID] = route
        }

        let launchPath = course.launchRelativePath
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .split(separator: "/")
            .map(String.init)
            .map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? $0 }
            .joined(separator: "/")
        guard var components = URLComponents(string: "http://127.0.0.1:\(port.rawValue)/course/\(courseID)/\(launchPath)") else {
            throw ServerError.invalidLaunchURL
        }
        var queryItems = URLComponents(
            string: "http://localhost/?\(course.protocolMetadata?.launchQuery ?? "")"
        )?.queryItems ?? []
        let baseURL = "http://127.0.0.1:\(port.rawValue)"
        let registration = course.id.uuidString.lowercased()
        let activityID = course.protocolMetadata?.activityID ?? "urn:uuid:\(registration)"

        switch course.detectedStandard {
        case .aicc:
            queryItems.removeAll { ["aicc_url", "aicc_sid"].contains($0.name.lowercased()) }
            queryItems.append(URLQueryItem(name: "AICC_URL", value: "\(baseURL)/aicc/\(courseID)"))
            queryItems.append(URLQueryItem(name: "AICC_SID", value: course.id.uuidString))
        case .xapi:
            queryItems.removeAll { ["endpoint", "auth", "actor", "registration", "activity_id"].contains($0.name.lowercased()) }
            queryItems.append(URLQueryItem(name: "endpoint", value: "\(baseURL)/xapi/\(courseID)/"))
            queryItems.append(URLQueryItem(name: "auth", value: LearningProtocolSession.authorization))
            queryItems.append(URLQueryItem(name: "actor", value: LearningProtocolSession.actor))
            queryItems.append(URLQueryItem(name: "registration", value: registration))
            queryItems.append(URLQueryItem(name: "activity_id", value: activityID))
        case .cmi5:
            queryItems.removeAll { ["endpoint", "fetch", "actor", "registration", "activityid"].contains($0.name.lowercased()) }
            queryItems.append(URLQueryItem(name: "endpoint", value: "\(baseURL)/xapi/\(courseID)/"))
            queryItems.append(URLQueryItem(name: "fetch", value: "\(baseURL)/fetch/\(courseID)/\(UUID().uuidString.lowercased())"))
            queryItems.append(URLQueryItem(name: "actor", value: LearningProtocolSession.actor))
            queryItems.append(URLQueryItem(name: "registration", value: registration))
            queryItems.append(URLQueryItem(name: "activityId", value: activityID))
        case .scorm12, .scorm2004, .web:
            break
        }
        components.queryItems = queryItems.isEmpty ? nil : queryItems
        guard let url = components.url else {
            throw ServerError.invalidLaunchURL
        }
        return url
    }

    private func ensureStarted() throws -> NWEndpoint.Port {
        condition.lock()
        defer { condition.unlock() }

        if let listeningPort {
            return listeningPort
        }
        if let startupError {
            throw startupError
        }

        if listener == nil {
            let parameters = NWParameters.tcp
            parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
            let createdListener = try NWListener(using: parameters)
            createdListener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            createdListener.stateUpdateHandler = { [weak self, weak createdListener] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.condition.withLock {
                        self.listeningPort = createdListener?.port
                        self.condition.broadcast()
                    }
                case .failed(let error):
                    self.condition.withLock {
                        self.startupError = error
                        self.condition.broadcast()
                    }
                default:
                    break
                }
            }
            listener = createdListener
            createdListener.start(queue: queue)
        }

        let deadline = Date().addingTimeInterval(4)
        while listeningPort == nil, startupError == nil, condition.wait(until: deadline) {
            // The listener callback fills one of the two state values.
        }
        if let listeningPort {
            return listeningPort
        }
        if let startupError {
            throw startupError
        }
        throw ServerError.startTimedOut
    }

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(from: connection, buffer: Data())
    }

    private func receive(from connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }

            var nextBuffer = buffer
            if let data {
                nextBuffer.append(data)
            }
            guard nextBuffer.count <= 2 * 1024 * 1024 else {
                self.send(self.errorResponse(status: 413, message: "Request is too large"), over: connection)
                return
            }

            do {
                if let request = try HTTPRequest.parse(nextBuffer) {
                    self.send(self.response(for: request), over: connection)
                } else if error != nil || isComplete {
                    self.send(self.errorResponse(status: 400, message: "Invalid HTTP request"), over: connection)
                } else {
                    self.receive(from: connection, buffer: nextBuffer)
                }
            } catch {
                self.send(self.errorResponse(status: 400, message: "Invalid HTTP request"), over: connection)
            }
        }
    }

    private func response(for request: Request) -> Response {
        // Protocol endpoints are routed before package files so course content can
        // use one origin without exposing arbitrary paths outside its extraction root.
        guard let path = request.target.split(separator: "?", maxSplits: 1).first
            .flatMap({ String($0).removingPercentEncoding }) else {
            return errorResponse(status: 400, message: "Invalid URL")
        }
        let components = path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)

        if request.method == "OPTIONS" {
            return Response(status: 204, headers: commonHeaders(contentType: nil, contentLength: 0), body: Data())
        }

        if components.count >= 2,
           ["aicc", "fetch", "xapi"].contains(components[0].lowercased()),
           let route = route(for: components[1]),
           let protocolResponse = route.protocolSession.handle(
               method: request.method,
               target: request.target,
               headers: request.headers,
               body: request.body
           ) {
            var headers = commonHeaders(contentType: nil, contentLength: protocolResponse.body.count)
            headers.merge(protocolResponse.headers) { _, protocolValue in protocolValue }
            headers["Content-Length"] = String(protocolResponse.body.count)
            return Response(status: protocolResponse.status, headers: headers, body: protocolResponse.body)
        }

        if components.count == 3, components[0] == "api", components[1] == "scorm" {
            guard request.method == "POST", let route = route(for: components[2]) else {
                return errorResponse(status: 404, message: "Course runtime was not found")
            }
            route.receiveSCORM(request.body)
            return Response(status: 204, headers: commonHeaders(contentType: nil, contentLength: 0), body: Data())
        }

        if components.count == 3, components[0] == "api", components[1] == "bridge" {
            guard request.method == "GET", let route = route(for: components[2]) else {
                return errorResponse(status: 404, message: "Course runtime was not found")
            }
            let endpoint = "/api/scorm/\(components[2])"
            let endpointJSON = jsonString(endpoint)
            let script = "window.__localCourseScormEndpoint = \(endpointJSON);\n\(route.bridgeScript)"
            let data = Data(script.utf8)
            return Response(
                status: 200,
                headers: commonHeaders(contentType: "text/javascript; charset=utf-8", contentLength: data.count),
                body: data
            )
        }

        guard components.count >= 3, components[0] == "course",
              let route = route(for: components[1]) else {
            return errorResponse(status: 404, message: "Course was not found")
        }
        guard request.method == "GET" || request.method == "HEAD" else {
            return errorResponse(status: 405, message: "Method is not allowed")
        }

        do {
            let fileURL = try resolveFile(components: Array(components.dropFirst(2)), in: route.root)
            let attributes = try fileURL.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard attributes.isRegularFile == true, let fileSizeValue = attributes.fileSize else {
                throw ServerError.fileNotFound
            }
            let fileSize = Int64(fileSizeValue)
            let requestedRange = request.headers["range"]
            let range = try requestedRange.map { try byteRange(from: $0, fileSize: fileSize) }
            var payload = try read(fileURL, range: range)
            let mimeType = contentType(for: fileURL)

            if range == nil, isHTML(fileURL), request.method == "GET" {
                payload = injectBridge(into: payload, courseID: components[1])
            }

            var headers = commonHeaders(contentType: mimeType, contentLength: payload.count)
            headers["Accept-Ranges"] = "bytes"
            let status: Int
            if let range {
                status = 206
                headers["Content-Range"] = "bytes \(range.lowerBound)-\(range.upperBound)/\(fileSize)"
            } else {
                status = 200
            }
            return Response(status: status, headers: headers, body: request.method == "HEAD" ? Data() : payload)
        } catch ServerError.invalidRange {
            return errorResponse(status: 416, message: "Invalid byte range")
        } catch {
            return errorResponse(status: 404, message: "Course resource was not found")
        }
    }

    private func route(for courseID: String) -> Route? {
        routesLock.withLock {
            routes[courseID.lowercased()]
        }
    }

    private func resolveFile(components: [String], in root: URL) throws -> URL {
        guard !components.isEmpty, !components.contains("..") else {
            throw ServerError.fileNotFound
        }
        let requested = components.reduce(root) { $0.appendingPathComponent($1) }.standardizedFileURL
        guard contains(requested, in: root) else {
            throw ServerError.fileNotFound
        }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: requested.path, isDirectory: &isDirectory) else {
            throw ServerError.fileNotFound
        }
        let file = (isDirectory.boolValue ? requested.appendingPathComponent("index.html") : requested)
            .resolvingSymlinksInPath()
        // A lexical path check is insufficient when an archive contains symlinks.
        // Resolve the final target and enforce the course root a second time.
        guard contains(file, in: root), FileManager.default.fileExists(atPath: file.path) else {
            throw ServerError.fileNotFound
        }
        return file
    }

    private func contains(_ candidate: URL, in root: URL) -> Bool {
        candidate.path == root.path || candidate.path.hasPrefix(root.path + "/")
    }

    private func byteRange(from header: String, fileSize: Int64) throws -> ClosedRange<Int64> {
        guard fileSize > 0, header.lowercased().hasPrefix("bytes="),
              let specification = header.split(separator: "=", maxSplits: 1).last,
              !specification.contains(",") else {
            throw ServerError.invalidRange
        }
        let bounds = specification.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard bounds.count == 2 else { throw ServerError.invalidRange }

        let startText = String(bounds[0])
        let endText = String(bounds[1])
        let start: Int64
        let end: Int64
        if startText.isEmpty {
            guard let suffix = Int64(endText), suffix > 0 else { throw ServerError.invalidRange }
            start = max(0, fileSize - suffix)
            end = fileSize - 1
        } else {
            guard let parsedStart = Int64(startText), parsedStart >= 0, parsedStart < fileSize else {
                throw ServerError.invalidRange
            }
            start = parsedStart
            if endText.isEmpty {
                end = fileSize - 1
            } else {
                guard let parsedEnd = Int64(endText), parsedEnd >= start else { throw ServerError.invalidRange }
                end = min(parsedEnd, fileSize - 1)
            }
        }
        return start...end
    }

    private func read(_ url: URL, range: ClosedRange<Int64>?) throws -> Data {
        guard let range else {
            return try Data(contentsOf: url, options: .mappedIfSafe)
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: UInt64(range.lowerBound))
        return try handle.read(upToCount: Int(range.count)) ?? Data()
    }

    private func injectBridge(into data: Data, courseID: String) -> Data {
        guard var html = String(data: data, encoding: .utf8) else {
            return data
        }
        let tag = "<script src=\"/api/bridge/\(courseID)\"></script>"
        if let headStart = html.range(of: "<head", options: .caseInsensitive),
           let headEnd = html[headStart.lowerBound...].firstIndex(of: ">") {
            html.insert(contentsOf: tag, at: html.index(after: headEnd))
        } else {
            html.insert(contentsOf: tag, at: html.startIndex)
        }
        return Data(html.utf8)
    }

    private func isHTML(_ url: URL) -> Bool {
        ["html", "htm", "xhtml"].contains(url.pathExtension.lowercased())
    }

    private func contentType(for url: URL) -> String {
        let extensionName = url.pathExtension.lowercased()
        let mimeType: String
        switch extensionName {
        case "js", "mjs": mimeType = "text/javascript"
        case "css": mimeType = "text/css"
        case "html", "htm": mimeType = "text/html"
        case "json": mimeType = "application/json"
        case "xml": mimeType = "application/xml"
        case "svg": mimeType = "image/svg+xml"
        case "wasm": mimeType = "application/wasm"
        default:
            mimeType = UTType(filenameExtension: extensionName)?.preferredMIMEType ?? "application/octet-stream"
        }
        let textTypes = ["text/", "application/json", "application/xml", "image/svg+xml"]
        return textTypes.contains(where: mimeType.hasPrefix) ? mimeType + "; charset=utf-8" : mimeType
    }

    private func commonHeaders(contentType: String?, contentLength: Int) -> [String: String] {
        var headers = [
            "Access-Control-Allow-Headers": "Authorization, Content-Type, If-Match, If-None-Match, Range, X-Experience-API-Version",
            "Access-Control-Allow-Methods": "DELETE, GET, HEAD, POST, PUT, OPTIONS",
            "Access-Control-Allow-Origin": "*",
            "Access-Control-Expose-Headers": "ETag, X-Experience-API-Version",
            "Cache-Control": "no-cache",
            "Connection": "close",
            "Content-Length": String(contentLength)
        ]
        if let contentType {
            headers["Content-Type"] = contentType
        }
        return headers
    }

    private func errorResponse(status: Int, message: String) -> Response {
        let body = Data(message.utf8)
        return Response(
            status: status,
            headers: commonHeaders(contentType: "text/plain; charset=utf-8", contentLength: body.count),
            body: body
        )
    }

    private func send(_ response: Response, over connection: NWConnection) {
        let reason: String
        switch response.status {
        case 200: reason = "OK"
        case 201: reason = "Created"
        case 204: reason = "No Content"
        case 206: reason = "Partial Content"
        case 400: reason = "Bad Request"
        case 401: reason = "Unauthorized"
        case 404: reason = "Not Found"
        case 405: reason = "Method Not Allowed"
        case 409: reason = "Conflict"
        case 412: reason = "Precondition Failed"
        case 413: reason = "Content Too Large"
        case 416: reason = "Range Not Satisfiable"
        default: reason = "Error"
        }
        var header = "HTTP/1.1 \(response.status) \(reason)\r\n"
        for (key, value) in response.headers.sorted(by: { $0.key < $1.key }) {
            header += "\(key): \(value)\r\n"
        }
        header += "\r\n"
        var payload = Data(header.utf8)
        payload.append(response.body)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func jsonString(_ value: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [value]),
              let array = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return String(array.dropFirst().dropLast())
    }
}

private enum ServerError: LocalizedError {
    case fileNotFound
    case invalidLaunchURL
    case invalidRange
    case startTimedOut

    var errorDescription: String? {
        switch self {
        case .fileNotFound: return AppLocalization.string("Файл курса не найден")
        case .invalidLaunchURL: return AppLocalization.string("Не удалось создать адрес запуска курса")
        case .invalidRange: return AppLocalization.string("Некорректный диапазон файла курса")
        case .startTimedOut: return AppLocalization.string("Локальный сервер курса не запустился")
        }
    }
}

private extension NSLocking {
    func withLock<T>(_ operation: () throws -> T) rethrows -> T {
        lock()
        defer { unlock() }
        return try operation()
    }
}
