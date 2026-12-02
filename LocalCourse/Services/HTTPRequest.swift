import Foundation

struct HTTPRequest {
    let method: String
    let target: String
    let headers: [String: String]
    let body: Data

    enum ParseError: Error { case malformed }

    /// Returns nil only while a valid request is still arriving.
    static func parse(_ data: Data) throws -> HTTPRequest? {
        let maxRequestBytes = 2 * 1024 * 1024
        guard data.count <= maxRequestBytes else { throw ParseError.malformed }
        guard let marker = data.range(of: Data("\r\n\r\n".utf8)) else {
            guard data.count <= 64 * 1024 else { throw ParseError.malformed }
            return nil
        }
        guard marker.lowerBound <= 64 * 1024,
              let text = String(data: data[..<marker.lowerBound], encoding: .utf8) else {
            throw ParseError.malformed
        }
        let lines = text.components(separatedBy: "\r\n")
        let parts = (lines.first ?? "").split(separator: " ", omittingEmptySubsequences: false)
        guard parts.count == 3, !parts[0].isEmpty, parts[1].hasPrefix("/"),
              ["HTTP/1.0", "HTTP/1.1"].contains(String(parts[2])) else {
            throw ParseError.malformed
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let separator = line.firstIndex(of: ":") else { throw ParseError.malformed }
            let key = line[..<separator].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { throw ParseError.malformed }
            if key == "content-length", headers[key] != nil { throw ParseError.malformed }
            headers[key] = value
        }
        // This server closes after one request and does not implement chunked framing.
        guard headers["transfer-encoding"] == nil else { throw ParseError.malformed }
        let lengthText = headers["content-length"] ?? "0"
        guard !lengthText.isEmpty, lengthText.utf8.allSatisfy({ (48...57).contains($0) }),
              let length = Int(lengthText), length <= maxRequestBytes - marker.upperBound else {
            throw ParseError.malformed
        }
        guard data.count - marker.upperBound >= length else { return nil }
        return HTTPRequest(method: parts[0].uppercased(), target: String(parts[1]), headers: headers,
                           body: data.subdata(in: marker.upperBound..<(marker.upperBound + length)))
    }
}
