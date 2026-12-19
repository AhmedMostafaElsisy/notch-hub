import Foundation
import os

enum ScriptError: Error, Equatable {
    /// The user has not allowed (or has denied) NotchHub to control this app.
    case notAuthorized
    case failed(code: Int, message: String)
}

/// Runs AppleScript off the main thread, one script at a time (NSAppleScript is not thread-safe).
final class AppleScriptRunner: @unchecked Sendable {
    private let queue = DispatchQueue(label: "notchhub.applescript", qos: .userInitiated)
    private let log = Logger(subsystem: "notchhub", category: "applescript")

    /// Compiled scripts that run again and again (the player reads), so they compile once.
    /// Only touched on `queue`.
    private var compiled: [String: NSAppleScript] = [:]

    /// Runs `source`. Pass `reuse: true` for a fixed script run on a timer; one-off commands
    /// (which carry tab ids or positions) are not kept.
    func run(_ source: String, reuse: Bool = false) async -> Result<String, ScriptError> {
        await withCheckedContinuation { continuation in
            queue.async { [log] in
                var errorInfo: NSDictionary?
                let script = reuse ? self.cachedScript(source) : NSAppleScript(source: source)
                let result = script?.executeAndReturnError(&errorInfo)
                if let errorInfo {
                    let code = errorInfo[NSAppleScript.errorNumber] as? Int ?? 0
                    let message = errorInfo[NSAppleScript.errorMessage] as? String ?? "unknown"
                    // -1743: not authorized; -1744: would need to ask but cannot.
                    if code == -1743 || code == -1744 {
                        continuation.resume(returning: .failure(.notAuthorized))
                    } else {
                        log.error("AppleScript failed \(code, privacy: .public): \(message, privacy: .public)")
                        continuation.resume(returning: .failure(.failed(code: code, message: message)))
                    }
                    return
                }
                continuation.resume(returning: .success(result?.stringValue ?? ""))
            }
        }
    }

    private func cachedScript(_ source: String) -> NSAppleScript? {
        if let script = compiled[source] { return script }
        guard let script = NSAppleScript(source: source) else { return nil }
        var error: NSDictionary?
        // Keep it only when it compiles; a failing one is rebuilt next time and reports its error.
        if script.compileAndReturnError(&error) { compiled[source] = script }
        return script
    }
}
