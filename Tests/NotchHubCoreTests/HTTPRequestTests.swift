import Foundation
import Testing
@testable import NotchHubCore

@Suite("Minimal HTTP request parsing")
struct HTTPRequestTests {
    @Test func parsesAPostWithBody() throws {
        let raw = "POST /notchhub/claude/stop HTTP/1.1\r\nHost: x\r\nContent-Length: 4\r\nX-App: com.apple.Terminal\r\n\r\nbody"
        guard case .complete(let req) = HTTPRequest.parse(Data(raw.utf8)) else { Issue.record("not complete"); return }
        #expect(req.method == "POST")
        #expect(req.path == "/notchhub/claude/stop")
        #expect(req.headers["x-app"] == "com.apple.Terminal")
        #expect(String(data: req.body, encoding: .utf8) == "body")
    }

    @Test func waitsForTheRestOfTheBody() {
        let raw = "POST /a HTTP/1.1\r\nContent-Length: 10\r\n\r\nabc"
        #expect(HTTPRequest.parse(Data(raw.utf8)) == .incomplete)
        #expect(HTTPRequest.parse(Data("POST /a HTTP/1.1\r\nContent".utf8)) == .incomplete)
    }

    @Test func rejectsHugeOrBrokenRequests() {
        let huge = "POST /a HTTP/1.1\r\nContent-Length: 99999999\r\n\r\n"
        #expect(HTTPRequest.parse(Data(huge.utf8)) == .invalid)
        #expect(HTTPRequest.parse(Data("garbage\r\n\r\n".utf8)) == .invalid)
    }
}
