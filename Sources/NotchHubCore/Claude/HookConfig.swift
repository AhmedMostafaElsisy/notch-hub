import Foundation

/// Adds and removes NotchHub's hooks in Claude Code's settings.json, leaving every
/// other setting and every other tool's hooks alone. Pure: takes and returns the JSON object.
public enum HookConfig {
    /// The hooks talk to NotchHub over a Unix socket in a folder only you can open, so no other
    /// program (or other user) can pretend to be NotchHub and answer Claude's permission requests.
    static let transportFlag = "--unix-socket"
    /// Every NotchHub hook command contains this, which is how we find our own entries.
    static let marker = "/notchhub/claude/"

    public static let events: [(event: String, matcher: String?)] = [
        ("SessionStart", nil),
        ("UserPromptSubmit", nil),
        ("PreToolUse", "AskUserQuestion"),  // only to see questions; never blocks other tools
        ("PostToolUse", "*"),
        ("Notification", nil),
        ("Stop", nil),
        ("SessionEnd", nil),
        ("PermissionRequest", nil),  // waits up to permissionWaitSeconds for Allow/Deny in the notch
    ]

    /// How long the permission hook waits for an answer from the notch before Claude asks as usual.
    public static let permissionWaitSeconds = 30
    /// Claude Code's own limit for the hook, a little longer than our wait.
    public static let permissionHookTimeout = 40

    public enum InstallState: Equatable, Sendable { case none, outdated, current }

    /// Posts the hook's JSON to NotchHub. Short timeout and `|| true`: if NotchHub is not
    /// running, Claude Code carries on as if the hook were not there.
    public static func command(kind: String, socket: String) -> String {
        "curl -sS --max-time 1 \(transportFlag) \(shellQuoted(socket)) -X POST -H 'Content-Type: application/json' "
            + "-H \"X-NotchHub-App: ${__CFBundleIdentifier:-}\" --data-binary @- "
            + "http://localhost\(marker)\(kind) >/dev/null 2>&1 || true"
    }

    /// The permission hook prints NotchHub's answer (the decision JSON, or nothing) for Claude Code to read.
    /// If NotchHub is not running, curl fails at once, prints nothing, and Claude asks as usual.
    public static func permissionCommand(socket: String) -> String {
        "curl -sS --max-time \(permissionWaitSeconds) \(transportFlag) \(shellQuoted(socket)) -X POST "
            + "-H 'Content-Type: application/json' "
            + "-H \"X-NotchHub-App: ${__CFBundleIdentifier:-}\" --data-binary @- "
            + "http://localhost\(marker)PermissionRequest 2>/dev/null || true"
    }

    /// Single-quoted for sh, so paths with spaces (Application Support) stay one argument.
    static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    public static func install(into settings: [String: Any], socket: String) -> [String: Any] {
        var cleaned = uninstall(from: settings)
        var hooks = cleaned["hooks"] as? [String: Any] ?? [:]
        for spec in events {
            var groups = hooks[spec.event] as? [[String: Any]] ?? []
            let entry: [String: Any] = spec.event == "PermissionRequest"
                ? ["type": "command", "command": permissionCommand(socket: socket), "timeout": permissionHookTimeout]
                : ["type": "command", "command": command(kind: spec.event, socket: socket)]
            var group: [String: Any] = ["hooks": [entry]]
            if let matcher = spec.matcher { group["matcher"] = matcher }
            groups.append(group)
            hooks[spec.event] = groups
        }
        cleaned["hooks"] = hooks
        return cleaned
    }

    public static func uninstall(from settings: [String: Any]) -> [String: Any] {
        guard var hooks = settings["hooks"] as? [String: Any] else { return settings }
        for (event, value) in hooks {
            guard let groups = value as? [[String: Any]] else { continue }
            let kept: [[String: Any]] = groups.compactMap { group in
                // A group in a shape we don't know isn't ours: keep it exactly as it is.
                guard let all = group["hooks"] as? [[String: Any]] else { return group }
                let commands = all.filter { !isOurs($0) }
                guard !commands.isEmpty else { return nil }
                var copy = group
                copy["hooks"] = commands
                return copy
            }
            hooks[event] = kept.isEmpty ? nil : kept
        }
        var out = settings
        out["hooks"] = hooks.isEmpty ? nil : hooks
        return out
    }

    public static func isInstalled(in settings: [String: Any]) -> Bool { installState(in: settings) == .current }

    /// `.outdated` when some of our hooks are there but not all (an install from an older NotchHub).
    public static func installState(in settings: [String: Any]) -> InstallState {
        let hooks = settings["hooks"] as? [String: Any] ?? [:]
        let present = events.filter { spec in
            (hooks[spec.event] as? [[String: Any]] ?? []).contains { group in
                (group["hooks"] as? [[String: Any]] ?? []).contains(where: isOurs)
            }
        }
        if present.isEmpty { return .none }
        // Hooks from before the private socket still use the network port: they need updating.
        let ours = hooks.values.compactMap { $0 as? [[String: Any]] }.joined()
            .compactMap { $0["hooks"] as? [[String: Any]] }.joined().filter(isOurs)
        let onSocket = ours.allSatisfy { ($0["command"] as? String)?.contains(transportFlag) == true }
        return present.count == events.count && onSocket ? .current : .outdated
    }

    private static func isOurs(_ hook: [String: Any]) -> Bool {
        guard let command = hook["command"] as? String else { return false }
        return command.hasPrefix("curl ") && command.contains(marker)
    }
}
