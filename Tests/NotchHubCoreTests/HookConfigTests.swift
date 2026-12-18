import Foundation
import Testing
@testable import NotchHubCore

@Suite("Installing NotchHub's Claude Code hooks")
struct HookConfigTests {
    let otherHook: [String: Any] = ["type": "command", "command": "python3 '/x/agent-isle-hook.py' stop"]

    func commands(_ settings: [String: Any], _ event: String) -> [String] {
        let groups = (settings["hooks"] as? [String: Any])?[event] as? [[String: Any]] ?? []
        return groups.flatMap { ($0["hooks"] as? [[String: Any]] ?? []).compactMap { $0["command"] as? String } }
    }

    @Test func addsOneHookPerEventAndKeepsOtherSettings() {
        let out = HookConfig.install(into: ["model": "opus"], socket: "/tmp/nh test/hook.sock")
        #expect(out["model"] as? String == "opus")
        for event in HookConfig.events.map(\.event) {
            let cmds = commands(out, event)
            #expect(cmds.count == 1, "\(event)")
            #expect(cmds[0].contains("--unix-socket") && cmds[0].contains("localhost/notchhub/claude"))
        }
        #expect(HookConfig.isInstalled(in: out))
    }

    @Test func keepsOtherToolsHooks() {
        let before: [String: Any] = ["hooks": ["Stop": [["hooks": [otherHook]]]]]
        let out = HookConfig.install(into: before, socket: "/tmp/nh test/hook.sock")
        #expect(commands(out, "Stop").count == 2)
        #expect(commands(out, "Stop").contains { $0.contains("agent-isle") })
    }

    @Test func installingTwiceDoesNotDuplicate() {
        let once = HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock")
        let twice = HookConfig.install(into: once, socket: "/tmp/nh test/hook.sock")
        #expect(commands(twice, "Stop").count == 1)
    }

    @Test func askQuestionHookOnlyMatchesThatTool() {
        let out = HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock")
        let groups = (out["hooks"] as? [String: Any])?["PreToolUse"] as? [[String: Any]]
        #expect(groups?.first?["matcher"] as? String == "AskUserQuestion")
    }

    @Test func uninstallRemovesOnlyOurHooks() {
        let before: [String: Any] = ["hooks": ["Stop": [["hooks": [otherHook]]]]]
        let out = HookConfig.uninstall(from: HookConfig.install(into: before, socket: "/tmp/nh test/hook.sock"))
        #expect(commands(out, "Stop").count == 1)
        #expect(commands(out, "UserPromptSubmit").isEmpty)
        #expect(!HookConfig.isInstalled(in: out))
        let empty = HookConfig.uninstall(from: HookConfig.install(into: [:], socket: "/tmp/nh test/hook.sock"))
        #expect(empty["hooks"] == nil)
    }

    @Test func commandNeverFailsTheHookAndPassesTheTerminal() {
        let cmd = HookConfig.command(kind: "stop", socket: "/tmp/nh test/hook.sock")
        #expect(cmd.hasSuffix("|| true"))
        #expect(cmd.contains("--max-time"))
        #expect(cmd.contains("__CFBundleIdentifier"))
    }

    @Test func talksOverTheQuotedSocket() {
        let cmd = HookConfig.permissionCommand(socket: "/Users/me/Library/Application Support/NotchHub/hook.sock")
        #expect(cmd.contains("--unix-socket '/Users/me/Library/Application Support/NotchHub/hook.sock'"))
        #expect(!cmd.contains("127.0.0.1"))
        #expect(HookConfig.shellQuoted("a'b") == "'a'\\''b'")
    }

    @Test func portHooksFromOlderVersionsNeedUpdating() {
        var old = HookConfig.install(into: [:], socket: "/tmp/s")
        var hooks = old["hooks"] as! [String: Any]
        hooks["Stop"] = [["hooks": [["type": "command",
            "command": "curl -sS --max-time 1 -X POST http://127.0.0.1:47823/notchhub/claude/Stop || true"]]]]
        old["hooks"] = hooks
        #expect(HookConfig.installState(in: old) == .outdated)
    }

    @Test func unknownGroupShapesAreKept() {
        let odd: [String: Any] = ["matcher": "Bash", "note": "someone else's"]
        let before: [String: Any] = ["hooks": ["Stop": [odd]]]
        let out = HookConfig.uninstall(from: HookConfig.install(into: before, socket: "/tmp/s"))
        let groups = (out["hooks"] as? [String: Any])?["Stop"] as? [[String: Any]]
        #expect(groups?.count == 1)
        #expect(groups?.first?["note"] as? String == "someone else's")
    }
}
