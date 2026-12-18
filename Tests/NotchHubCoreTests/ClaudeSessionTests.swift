import Foundation
import Testing
@testable import NotchHubCore

@Suite("Claude Code hook events")
struct ClaudeEventTests {
    @Test func decodesAHookPayload() throws {
        let json = #"{"session_id":"s1","cwd":"/Users/me/StudioProjects/app","hook_event_name":"Notification","message":"Claude needs your permission to use Bash","notification_type":"permission_prompt"}"#
        let e = try #require(ClaudeEvent.decode(Data(json.utf8), terminalBundleID: "com.apple.Terminal"))
        #expect(e.sessionID == "s1")
        #expect(e.kind == .notification)
        #expect(e.projectName == "app")
        #expect(e.terminalBundleID == "com.apple.Terminal")
    }

    @Test func rejectsPayloadsWithoutASessionOrKnownEvent() {
        #expect(ClaudeEvent.decode(Data(#"{"hook_event_name":"Stop"}"#.utf8)) == nil)
        #expect(ClaudeEvent.decode(Data(#"{"session_id":"x","hook_event_name":"Bogus"}"#.utf8)) == nil)
        #expect(ClaudeEvent.decode(Data("not json".utf8)) == nil)
    }
}

@Suite("Claude session state")
struct ClaudeSessionReducerTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func event(_ kind: ClaudeEvent.Kind, session: String = "s1", message: String? = nil,
               type: String? = nil, tool: String? = nil, prompt: String? = nil) -> ClaudeEvent {
        ClaudeEvent(sessionID: session, kind: kind, cwd: "/p/app", message: message,
                    notificationType: type, toolName: tool, prompt: prompt, terminalBundleID: nil)
    }

    func run(_ events: [ClaudeEvent]) -> [String: ClaudeSession] {
        events.enumerated().reduce([:]) { ClaudeSessions.apply($1.element, to: $0, now: t0.addingTimeInterval(Double($1.offset))) }
    }

    @Test func promptMeansWorking() {
        let s = run([event(.userPromptSubmit, prompt: "fix the tests")])["s1"]
        #expect(s?.status == .working)
        #expect(s?.lastPrompt == "fix the tests")
        #expect(s?.projectName == "app")
    }

    @Test func stopMeansDone() {
        #expect(run([event(.userPromptSubmit), event(.stop)])["s1"]?.status == .done)
    }

    @Test func permissionNotificationNeedsYou() {
        let s = run([event(.userPromptSubmit),
                     event(.notification, message: "Claude needs your permission to use Bash", type: "permission_prompt")])["s1"]
        #expect(s?.status == .needsPermission("Claude needs your permission to use Bash"))
        #expect(s?.status.needsYou == true)
    }

    @Test func olderClaudeWithoutTypeIsDetectedFromTheMessage() {
        let s = run([event(.notification, message: "Claude needs your permission to use Edit")])["s1"]
        #expect(s?.status == .needsPermission("Claude needs your permission to use Edit"))
    }

    @Test func askingAQuestionNeedsYou() {
        #expect(run([event(.userPromptSubmit), event(.preToolUse, tool: "AskUserQuestion")])["s1"]?.status == .asking)
    }

    @Test func toolFinishingAfterApprovalGoesBackToWorking() {
        let s = run([event(.notification, message: "Claude needs your permission to use Bash", type: "permission_prompt"),
                     event(.postToolUse, tool: "Bash")])["s1"]
        #expect(s?.status == .working)
    }

    @Test func idleReminderDoesNotChangeADoneSession() {
        let s = run([event(.userPromptSubmit), event(.stop),
                     event(.notification, message: "Claude is waiting for your input", type: "idle_prompt")])["s1"]
        #expect(s?.status == .done)
    }

    @Test func sessionEndRemovesIt() {
        #expect(run([event(.userPromptSubmit), event(.sessionEnd)])["s1"] == nil)
    }

    @Test func sessionsAreTrackedSeparately() {
        let all = run([event(.userPromptSubmit, session: "a"), event(.stop, session: "b")])
        #expect(all["a"]?.status == .working)
        #expect(all["b"]?.status == .done)
    }

    @Test func pruneDropsOldFinishedSessionsButKeepsOnesThatNeedYou() {
        let all = run([event(.stop, session: "old"),
                       event(.notification, session: "wait", message: "Claude needs your permission to use Bash", type: "permission_prompt"),
                       event(.stop, session: "new")])
        let later = t0.addingTimeInterval(3 * 3600)
        var kept = ClaudeSessions.prune(all, now: later, keepFinishedFor: 2 * 3600)
        #expect(kept["old"] == nil)
        #expect(kept["wait"] != nil)
        kept = ClaudeSessions.prune(all, now: t0.addingTimeInterval(60), keepFinishedFor: 2 * 3600)
        #expect(kept.count == 3)
    }

    @Test func sortedPutsSessionsThatNeedYouFirstThenNewest() {
        let all = run([event(.stop, session: "done"), event(.userPromptSubmit, session: "work"),
                       event(.preToolUse, session: "ask", tool: "AskUserQuestion")])
        #expect(ClaudeSessions.sorted(all).map(\.id) == ["ask", "work", "done"])
    }

    @Test func transitionsThatDeserveAnAlert() {
        #expect(ClaudeSessions.alert(from: .working, to: .done) == .finished)
        #expect(ClaudeSessions.alert(from: .working, to: .asking) == .needsYou)
        #expect(ClaudeSessions.alert(from: nil, to: .needsPermission("x")) == .needsYou)
        #expect(ClaudeSessions.alert(from: .done, to: .done) == nil)
        #expect(ClaudeSessions.alert(from: .done, to: .working) == nil)
        #expect(ClaudeSessions.alert(from: .needsPermission("x"), to: .needsPermission("x")) == nil)
    }
}
