import Foundation

/// One Claude Code hook call, as the hook script posts it.
public struct ClaudeEvent: Equatable, Sendable {
    public enum Kind: String, Sendable, CaseIterable {
        case sessionStart = "SessionStart"
        case userPromptSubmit = "UserPromptSubmit"
        case preToolUse = "PreToolUse"
        case postToolUse = "PostToolUse"
        case notification = "Notification"
        case stop = "Stop"
        case sessionEnd = "SessionEnd"
        /// Claude is about to show its permission dialog; the hook can answer allow or deny.
        case permissionRequest = "PermissionRequest"
    }

    public let sessionID: String
    public let kind: Kind
    public let cwd: String?
    public let message: String?
    public let notificationType: String?
    public let toolName: String?
    public let prompt: String?
    /// For PermissionRequest: the command, file name or URL the tool wants to use.
    public let toolSummary: String?
    /// The app hosting the session (Terminal, VS Code, Claude desktop), from the hook's environment.
    public let terminalBundleID: String?

    public init(sessionID: String, kind: Kind, cwd: String?, message: String?, notificationType: String?,
                toolName: String?, prompt: String?, terminalBundleID: String?, toolSummary: String? = nil) {
        self.toolSummary = toolSummary
        self.sessionID = sessionID
        self.kind = kind
        self.cwd = cwd
        self.message = message
        self.notificationType = notificationType
        self.toolName = toolName
        self.prompt = prompt
        self.terminalBundleID = terminalBundleID
    }

    public var projectName: String? {
        guard let cwd, !cwd.isEmpty else { return nil }
        return URL(fileURLWithPath: cwd).lastPathComponent
    }

    private struct Payload: Decodable {
        let session_id: String?
        let hook_event_name: String?
        let cwd: String?
        let message: String?
        let notification_type: String?
        let tool_name: String?
        let prompt: String?
        let tool_input: ToolInput?
    }

    private struct ToolInput: Decodable {
        let command: String?
        let file_path: String?
        let url: String?
        let pattern: String?

        var summary: String? {
            let raw = command ?? file_path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? url ?? pattern
            guard let raw else { return nil }
            let line = raw.split(whereSeparator: \.isNewline).first.map(String.init) ?? raw
            return line.count > 120 ? String(line.prefix(119)) + "…" : line
        }
    }

    public static let maxIDLength = 128
    public static let maxTextLength = 2000
    public static let maxPathLength = 1024

    private static func cut(_ value: String?, _ limit: Int) -> String? {
        guard let value else { return nil }
        return value.count > limit ? String(value.prefix(limit)) : value
    }

    /// Nil for anything that isn't a hook payload we understand.
    public static func decode(_ data: Data, terminalBundleID: String? = nil) -> ClaudeEvent? {
        guard let p = try? JSONDecoder().decode(Payload.self, from: data),
              let id = p.session_id, !id.isEmpty,
              let name = p.hook_event_name, let kind = Kind(rawValue: name) else { return nil }
        let bundle = terminalBundleID.flatMap { $0.isEmpty ? nil : $0 }
        return ClaudeEvent(sessionID: String(id.prefix(maxIDLength)), kind: kind, cwd: cut(p.cwd, maxPathLength),
                           message: cut(p.message, maxTextLength), notificationType: cut(p.notification_type, 64),
                           toolName: cut(p.tool_name, 128), prompt: cut(p.prompt, maxTextLength),
                           terminalBundleID: cut(bundle, 255), toolSummary: p.tool_input?.summary)
    }
}
