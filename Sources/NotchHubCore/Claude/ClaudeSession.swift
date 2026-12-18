import Foundation

public enum ClaudeStatus: Codable, Equatable, Sendable {
    case working
    /// Waiting for you to allow a tool; carries Claude's message.
    case needsPermission(String)
    /// Claude asked you a question.
    case asking
    case done

    public var needsYou: Bool {
        switch self {
        case .needsPermission, .asking: return true
        case .working, .done: return false
        }
    }
}

public struct ClaudeSession: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let cwd: String?
    public let projectName: String
    public let status: ClaudeStatus
    public let updatedAt: Date
    public let lastPrompt: String?
    public let terminalBundleID: String?
    /// True while a PermissionRequest hook is held open, so Allow/Deny in the notch can answer it.
    public var canApproveHere: Bool = false

    public init(id: String, cwd: String?, projectName: String, status: ClaudeStatus, updatedAt: Date,
                lastPrompt: String?, terminalBundleID: String?, canApproveHere: Bool = false) {
        self.id = id
        self.cwd = cwd
        self.projectName = projectName
        self.status = status
        self.updatedAt = updatedAt
        self.lastPrompt = lastPrompt
        self.terminalBundleID = terminalBundleID
        self.canApproveHere = canApproveHere
    }

    /// A copy after you answered from the notch.
    public func answered(status: ClaudeStatus, at date: Date) -> ClaudeSession {
        ClaudeSession(id: id, cwd: cwd, projectName: projectName, status: status, updatedAt: date,
                      lastPrompt: lastPrompt, terminalBundleID: terminalBundleID, canApproveHere: false)
    }
}

public enum ClaudeAlert: Equatable, Sendable { case needsYou, finished }

/// Pure state transitions for Claude Code sessions. Every function returns new values.
public enum ClaudeSessions {
    public static func apply(_ event: ClaudeEvent, to sessions: [String: ClaudeSession], now: Date) -> [String: ClaudeSession] {
        var next = sessions
        if event.kind == .sessionEnd {
            next.removeValue(forKey: event.sessionID)
            return next
        }
        let old = sessions[event.sessionID]
        guard let status = status(after: event, current: old?.status) else { return sessions }
        next[event.sessionID] = ClaudeSession(
            id: event.sessionID,
            cwd: event.cwd ?? old?.cwd,
            projectName: event.projectName ?? old?.projectName ?? "Claude",
            status: status,
            updatedAt: now,
            lastPrompt: event.prompt.map(clean) ?? old?.lastPrompt,
            terminalBundleID: event.terminalBundleID ?? old?.terminalBundleID,
            canApproveHere: false  // set by the monitor only while it holds the hook's reply
        )
        return next
    }

    /// Nil means "this event does not change the status" (but a new session still appears as done).
    static func status(after event: ClaudeEvent, current: ClaudeStatus?) -> ClaudeStatus? {
        switch event.kind {
        case .sessionStart: return current ?? .done
        case .userPromptSubmit, .postToolUse: return .working
        case .preToolUse: return event.toolName == "AskUserQuestion" ? .asking : (current ?? .working)
        case .stop: return .done
        case .sessionEnd: return nil
        case .permissionRequest:
            let tool = event.toolName ?? "a tool"
            return .needsPermission(event.toolSummary.map { "\(tool): \($0)" } ?? "Wants to use \(tool)")
        case .notification:
            let message = event.message ?? ""
            let isPermission = event.notificationType == "permission_prompt"
                || (event.notificationType == nil && message.localizedCaseInsensitiveContains("permission"))
            if isPermission { return .needsPermission(message) }
            if event.notificationType == "elicitation_dialog" { return .asking }
            // "Waiting for your input" reminders: nothing new to say.
            return current ?? .done
        }
    }

    /// Sessions loaded after a restart: no hook is waiting on us any more.
    public static func restored(_ sessions: [String: ClaudeSession]) -> [String: ClaudeSession] {
        sessions.mapValues { s in
            var copy = s
            copy.canApproveHere = false
            return copy
        }
    }

    /// Drops finished sessions untouched for `keepFinishedFor`; ones that need you always stay.
    /// At most this many sessions are kept (newest first), so a flood of events can't grow the list forever.
    public static let maxSessions = 40
    /// A session that has waited for you this long has almost certainly gone (crashed or closed).
    public static let keepWaitingFor: TimeInterval = 6 * 3600

    public static func prune(_ sessions: [String: ClaudeSession], now: Date, keepFinishedFor: TimeInterval) -> [String: ClaudeSession] {
        let alive = sessions.filter {
            let age = now.timeIntervalSince($0.value.updatedAt)
            return $0.value.status.needsYou ? age < keepWaitingFor : age < keepFinishedFor
        }
        guard alive.count > maxSessions else { return alive }
        let newest = alive.values.sorted { $0.updatedAt > $1.updatedAt }.prefix(maxSessions)
        return Dictionary(uniqueKeysWithValues: newest.map { ($0.id, $0) })
    }

    /// Sessions that need you first, then working, then done; newest first within each.
    public static func sorted(_ sessions: [String: ClaudeSession]) -> [ClaudeSession] {
        func rank(_ s: ClaudeStatus) -> Int {
            switch s {
            case .needsPermission, .asking: return 0
            case .working: return 1
            case .done: return 2
            }
        }
        return sessions.values.sorted {
            rank($0.status) != rank($1.status) ? rank($0.status) < rank($1.status) : $0.updatedAt > $1.updatedAt
        }
    }

    /// Whether a status change is worth interrupting you for.
    public static func alert(from old: ClaudeStatus?, to new: ClaudeStatus) -> ClaudeAlert? {
        guard old != new else { return nil }
        if new.needsYou { return .needsYou }
        if new == .done && old == .working { return .finished }
        return nil
    }

    private static func clean(_ text: String) -> String {
        let oneLine = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        return oneLine.count > 140 ? String(oneLine.prefix(139)) + "…" : oneLine
    }
}
