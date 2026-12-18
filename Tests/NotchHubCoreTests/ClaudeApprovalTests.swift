import Foundation
import Testing
@testable import NotchHubCore

@Suite("Claude approvals from the notch")
struct ClaudeApprovalTests {
    private func hookGroups(_ settings: [String: Any], _ event: String) -> [[String: Any]] {
        ((settings["hooks"] as? [String: Any])?[event] as? [[String: Any]]) ?? []
    }

    @Test func permissionHookWaitsAndPassesTheAnswerThrough() throws {
        let settings = HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock")
        let group = try #require(hookGroups(settings, "PermissionRequest").first)
        let hook = try #require((group["hooks"] as? [[String: Any]])?.first)
        let command = try #require(hook["command"] as? String)
        #expect(hook["timeout"] as? Int == HookConfig.permissionHookTimeout)
        #expect(command.contains("--max-time \(HookConfig.permissionWaitSeconds)"))
        #expect(!command.contains(" >/dev/null"))  // stdout kept: Claude Code reads the decision from stdout
        #expect(command.hasSuffix("|| true"))
        #expect(HookConfig.permissionHookTimeout > HookConfig.permissionWaitSeconds)
    }

    @Test func otherHooksStayQuickAndSilent() throws {
        let settings = HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock")
        let hook = try #require((hookGroups(settings, "Stop").first?["hooks"] as? [[String: Any]])?.first)
        #expect((hook["command"] as? String)?.contains("--max-time 1") == true)
        #expect(hook["timeout"] == nil)
    }

    @Test func olderInstallsAreOutdated() {
        #expect(HookConfig.installState(in: [:]) == .none)
        #expect(HookConfig.installState(in: HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock")) == .current)
        // An install from before approvals: every hook but PermissionRequest.
        var old = HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock")
        var hooks = old["hooks"] as! [String: Any]
        hooks["PermissionRequest"] = nil
        old["hooks"] = hooks
        #expect(HookConfig.installState(in: old) == .outdated)
    }

    @Test func decodesPermissionRequestWithASummary() throws {
        let json = #"{"session_id":"s1","hook_event_name":"PermissionRequest","cwd":"/x/api","tool_name":"Bash","tool_input":{"command":"rm -rf build","description":"Clean"}}"#
        let event = try #require(ClaudeEvent.decode(Data(json.utf8)))
        #expect(event.kind == .permissionRequest)
        #expect(event.toolSummary == "rm -rf build")
        let file = #"{"session_id":"s1","hook_event_name":"PermissionRequest","tool_name":"Edit","tool_input":{"file_path":"/x/api/main.swift"}}"#
        #expect(try #require(ClaudeEvent.decode(Data(file.utf8))).toolSummary == "main.swift")
    }

    @Test func permissionRequestNeedsYouWithToolAndSummary() throws {
        let json = #"{"session_id":"s1","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        let event = try #require(ClaudeEvent.decode(Data(json.utf8)))
        let sessions = ClaudeSessions.apply(event, to: [:], now: Date())
        #expect(sessions["s1"]?.status == .needsPermission("Bash: ls"))
        // The event alone never offers Allow/Deny: only a held hook reply does (set by the monitor).
        #expect(sessions["s1"]?.canApproveHere == false)
    }

    @Test func aLaterEventEndsTheApprovalChance() throws {
        let ask = try #require(ClaudeEvent.decode(Data(#"{"session_id":"s1","hook_event_name":"PermissionRequest","tool_name":"Bash","tool_input":{"command":"ls"}}"#.utf8)))
        let ran = try #require(ClaudeEvent.decode(Data(#"{"session_id":"s1","hook_event_name":"PostToolUse","tool_name":"Bash"}"#.utf8)))
        let after = ClaudeSessions.apply(ran, to: ClaudeSessions.apply(ask, to: [:], now: Date()), now: Date())
        #expect(after["s1"]?.canApproveHere == false)
    }

    @Test func repliesMatchClaudeCodesFormat() throws {
        let allow = try JSONSerialization.jsonObject(with: PermissionReply.allow()) as? [String: Any]
        let out = allow?["hookSpecificOutput"] as? [String: Any]
        #expect(out?["hookEventName"] as? String == "PermissionRequest")
        #expect((out?["decision"] as? [String: Any])?["behavior"] as? String == "allow")

        let deny = try JSONSerialization.jsonObject(with: PermissionReply.deny(message: "Not now")) as? [String: Any]
        let decision = (deny?["hookSpecificOutput"] as? [String: Any])?["decision"] as? [String: Any]
        #expect(decision?["behavior"] as? String == "deny")
        #expect(decision?["message"] as? String == "Not now")
    }

    @Test func noWaitWhenYouAreAlreadyInThatApp() {
        #expect(!PermissionReply.shouldWait(frontmostApp: "com.apple.Terminal", sessionApp: "com.apple.Terminal"))
        #expect(PermissionReply.shouldWait(frontmostApp: "com.google.Chrome", sessionApp: "com.apple.Terminal"))
        #expect(PermissionReply.shouldWait(frontmostApp: nil, sessionApp: nil))
        // Unknown session app (tmux, ssh): don't wait while you're in a terminal.
        #expect(!PermissionReply.shouldWait(frontmostApp: "com.googlecode.iterm2", sessionApp: nil))
        #expect(PermissionReply.shouldWait(frontmostApp: "com.spotify.client", sessionApp: nil))
    }

    @Test func sessionsSurviveARestart() throws {
        let json = #"{"session_id":"s1","hook_event_name":"PermissionRequest","cwd":"/x/api","tool_name":"Bash","tool_input":{"command":"ls"}}"#
        let sessions = ClaudeSessions.apply(try #require(ClaudeEvent.decode(Data(json.utf8))), to: [:], now: Date())
        let back = try JSONDecoder().decode([String: ClaudeSession].self, from: JSONEncoder().encode(sessions))
        #expect(back == sessions)
        // After a restart nothing is still waiting on the open hook connection.
        #expect(ClaudeSessions.restored(back)["s1"]?.canApproveHere == false)
    }
}

@Suite("Claude limits")
struct ClaudeLimitsTests {
    @Test func longFieldsAreCut() throws {
        let long = String(repeating: "x", count: 5000)
        let json = #"{"session_id":"\#(long)","hook_event_name":"Notification","message":"\#(long)","cwd":"/\#(long)"}"#
        let e = try #require(ClaudeEvent.decode(Data(json.utf8)))
        #expect(e.sessionID.count <= ClaudeEvent.maxIDLength)
        #expect((e.message ?? "").count <= ClaudeEvent.maxTextLength)
        #expect((e.cwd ?? "").count <= ClaudeEvent.maxPathLength)
    }

    @Test func stuckSessionsGoAfterSixHoursAndTheListIsCapped() {
        let now = Date()
        func session(_ id: String, _ status: ClaudeStatus, ago: TimeInterval) -> ClaudeSession {
            ClaudeSession(id: id, cwd: nil, projectName: id, status: status, updatedAt: now.addingTimeInterval(-ago),
                          lastPrompt: nil, terminalBundleID: nil)
        }
        var all: [String: ClaudeSession] = [
            "fresh": session("fresh", .needsPermission("Bash: ls"), ago: 60),
            "stuck": session("stuck", .needsPermission("Bash: ls"), ago: 7 * 3600),
        ]
        var pruned = ClaudeSessions.prune(all, now: now, keepFinishedFor: 2 * 3600)
        #expect(pruned.keys.sorted() == ["fresh"])
        for i in 0..<100 { all["w\(i)"] = session("w\(i)", .working, ago: Double(i)) }
        pruned = ClaudeSessions.prune(all, now: now, keepFinishedFor: 2 * 3600)
        #expect(pruned.count == ClaudeSessions.maxSessions)
        #expect(pruned["w0"] != nil)  // newest kept
    }
}
