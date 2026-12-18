import Testing
import Foundation
@testable import NotchHubCore

/// Compiles (never runs) every AppleScript with osacompile, so a syntax slip fails the build.
@Suite("AppleScript sources compile")
struct ScriptsCompileTests {
    static let scripts: [String] = [
        MediaScripts.spotifyRead,
        MediaScripts.chromeRead,
        MediaScripts.spotifyCommand(.playPause),
        MediaScripts.spotifyCommand(.next),
        MediaScripts.chromeCommand(.playPause, tab: ChromeTab(windowID: 1, tabID: 2)),
        MediaScripts.chromeCommand(.previous, tab: ChromeTab(windowID: 1, tabID: 2)),
    ]

    @Test(arguments: scripts)
    func compiles(source: String) throws {
        let dir = FileManager.default.temporaryDirectory
        let input = dir.appendingPathComponent(UUID().uuidString + ".applescript")
        let output = dir.appendingPathComponent(UUID().uuidString + ".scpt")
        defer {
            try? FileManager.default.removeItem(at: input)
            try? FileManager.default.removeItem(at: output)
        }
        try source.write(to: input, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osacompile")
        p.arguments = ["-o", output.path, input.path]
        let err = Pipe()
        p.standardError = err
        try p.run()
        p.waitUntilExit()
        let message = String(data: err.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        #expect(p.terminationStatus == 0, "\(message)")
    }
}
