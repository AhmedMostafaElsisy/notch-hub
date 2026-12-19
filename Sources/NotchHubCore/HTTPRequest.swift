import Foundation

/// Just enough HTTP/1.1 to receive a hook's POST on localhost.
public struct HTTPRequest: Equatable, Sendable {
    public let method: String
    public let path: String
    /// Lower-cased header names.
    public let headers: [String: String]
    public let body: Data

    public enum ParseResult: Equatable, Sendable {
        case incomplete
        case complete(HTTPRequest)
        case invalid
    }

    /// Tool results (a big file read) can make a PostToolUse event several MB. Dropping one could
    /// leave a session showing "needs you", so the cap only guards against runaway input.
    public static let maxBodyBytes = 16 * 1024 * 1024
    private static let headerEnd = Data("\r\n\r\n".utf8)

    public static func parse(_ data: Data) -> ParseResult {
        guard let end = data.range(of: headerEnd) else {
            return data.count > 16 * 1024 ? .invalid : .incomplete
        }
        guard let head = String(data: data[data.startIndex..<end.lowerBound], encoding: .utf8) else { return .invalid }
        let lines = head.components(separatedBy: "\r\n")
        let requestLine = lines[0].split(separator: " ")
        guard requestLine.count == 3, requestLine[2].hasPrefix("HTTP/") else { return .invalid }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let length = Int(headers["content-length"] ?? "0") ?? -1
        guard length >= 0, length <= maxBodyBytes else { return .invalid }
        let bodyStart = end.upperBound
        guard data.count - bodyStart >= length else { return .incomplete }
        let body = data[bodyStart..<(bodyStart + length)]
        return .complete(HTTPRequest(method: String(requestLine[0]), path: String(requestLine[1]),
                                     headers: headers, body: Data(body)))
    }
}
