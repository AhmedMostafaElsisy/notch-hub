import Foundation

/// What NotchHub prints back to Claude Code's PermissionRequest hook.
public enum PermissionReply {
    public static func allow() -> Data { body(["behavior": "allow"]) }

    public static func deny(message: String) -> Data { body(["behavior": "deny", "message": message]) }

    /// Apps Claude Code commonly runs in. When we can't tell a session's app (tmux, ssh),
    /// being in any of these counts as "looking at it".
    public static let terminalApps: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty", "dev.warp.Warp-Stable",
        "com.github.wez.wezterm", "net.kovidgoyal.kitty", "org.alacritty", "com.microsoft.VSCode",
        "com.todesktop.230313mzl4w4u92", "com.anthropic.claudefordesktop", "dev.zed.Zed",
    ]

    /// Don't hold Claude's dialog back when you are already looking at that session's app.
    public static func shouldWait(frontmostApp: String?, sessionApp: String?) -> Bool {
        guard let frontmostApp else { return true }
        guard let sessionApp else { return !terminalApps.contains(frontmostApp) }
        return frontmostApp != sessionApp
    }

    private static func body(_ decision: [String: String]) -> Data {
        let object: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
        return (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
    }
}
