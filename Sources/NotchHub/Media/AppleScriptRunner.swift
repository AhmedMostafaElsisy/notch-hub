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

    func run(_ source: String) async -> Result<String, ScriptError> {
        await withCheckedContinuation { continuation in
            queue.async { [log] in
                var errorInfo: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&errorInfo)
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
}
