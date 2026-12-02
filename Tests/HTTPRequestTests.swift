import Foundation

@main struct HTTPRequestTests {
    static func main() throws {
        func parse(_ string: String) throws -> HTTPRequest? { try HTTPRequest.parse(Data(string.utf8)) }
        func reject(_ string: String) {
            do { _ = try parse(string); fatalError("Malformed request was accepted") }
            catch HTTPRequest.ParseError.malformed {} catch { fatalError("Unexpected error: \(error)") }
        }
        let request = try parse("POST /api/scorm/course HTTP/1.1\r\nContent-Length: 3\r\n\r\nabc")
        precondition(request?.body == Data("abc".utf8))
        precondition(request?.method == "POST")
        let incompleteHeader = try parse("GET / HTTP/1.1\r\nHost: local")
        let incompleteBody = try parse("POST / HTTP/1.1\r\nContent-Length: 3\r\n\r\na")
        precondition(incompleteHeader == nil && incompleteBody == nil)
        for length in ["-1", "+2", "abc", "", "9999999999999999999999999", "2097152"] {
            reject("POST / HTTP/1.1\r\nContent-Length: \(length)\r\n\r\n")
        }
        reject("POST / HTTP/1.1\r\nContent-Length: 0\r\nContent-Length: 3\r\n\r\nabc")
        reject("POST / HTTP/1.1\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
        reject("GET /\r\n\r\n")
        reject("GET http://remote/ HTTP/1.1\r\n\r\n")
        reject(String(repeating: "x", count: 65537))
        let empty = try parse("GET / HTTP/1.1\r\n\r\n")
        precondition(empty?.body.isEmpty == true)
        print("HTTP request regression tests passed (15 cases).")
    }
}
