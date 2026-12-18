import Foundation
import Testing
@testable import NotchHubCore

@Suite("Hook request policy")
struct HookRequestPolicyTests {
    func request(path: String = "/notchhub/claude/Stop", _ headers: [String: String]) -> HTTPRequest {
        HTTPRequest(method: "POST", path: path, headers: headers, body: Data("{}".utf8))
    }
    let curl = ["host": "127.0.0.1:47823", "content-type": "application/json"]

    @Test func acceptsTheCurlHook() {
        #expect(HookRequestPolicy.allows(request(curl), port: 47823))
    }

    @Test func rejectsWebPages() {
        var withOrigin = curl; withOrigin["origin"] = "https://evil.example"
        #expect(!HookRequestPolicy.allows(request(withOrigin), port: 47823))
        var plain = curl; plain["content-type"] = "text/plain"
        #expect(!HookRequestPolicy.allows(request(plain), port: 47823))
        var rebound = curl; rebound["host"] = "evil.example:47823"
        #expect(!HookRequestPolicy.allows(request(rebound), port: 47823))
        var noHost = curl; noHost["host"] = nil
        #expect(!HookRequestPolicy.allows(request(noHost), port: 47823))
    }

    @Test func rejectsOtherPaths() {
        #expect(!HookRequestPolicy.allows(request(path: "/other", curl), port: 47823))
    }
}
