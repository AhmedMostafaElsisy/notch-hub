import AppKit
import NotchHubCore

/// `NOTCHHUB_DEMO=1` fills every section with made-up sample data (for screenshots and trying the app).
/// Nothing real is read or changed: data goes to a temporary folder and no hooks, calendar or GitHub are used.
enum DemoMode {
    static let isOn = ProcessInfo.processInfo.environment["NOTCHHUB_DEMO"] == "1"

    /// Called from main before anything else, so every store uses the temporary folder.
    static func prepareDataFolder() {
        guard isOn else { return }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("NotchHubDemo", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        setenv("NOTCHHUB_DATA_DIR", folder.path, 1)
        setenv("NOTCHHUB_CLEANUP_HOME", folder.path, 1)
    }

    /// In demo mode the calendar acts as if it were 10:35 today, so screenshots show a normal workday.
    static let clockOffset: TimeInterval = {
        guard isOn else { return 0 }
        let now = Date()
        let demo = Calendar.current.date(bySettingHour: 10, minute: 35, second: 0, of: now) ?? now
        return demo.timeIntervalSince(now)
    }()

    /// The time the calendar shows: real time, or 10:35-ish in demo mode.
    static func calendarTime(_ date: Date) -> Date { date.addingTimeInterval(clockOffset) }

    // MARK: Calendar

    static func events(now: Date = calendarTime(Date())) -> [MeetingEvent] {
        let cal = Calendar.current
        func at(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let day = cal.date(byAdding: .day, value: dayOffset, to: cal.startOfDay(for: now)) ?? now
            return cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? now
        }
        // The demo clock reads 10:35, so the design review is "up next" in 25 minutes.
        let soon = at(0, 11)
        let meet = URL(string: "https://meet.google.com/abc-defg-hij")
        let zoom = URL(string: "https://us02web.zoom.us/j/123456789")
        let blue = RGB(red: 0.30, green: 0.55, blue: 1.0), green = RGB(red: 0.30, green: 0.80, blue: 0.50)
        let purple = RGB(red: 0.65, green: 0.45, blue: 1.0), orange = RGB(red: 1.0, green: 0.60, blue: 0.25)
        func e(_ title: String, _ from: Date, _ minutes: Int, _ link: URL? = nil, _ color: RGB = blue,
               allDay: Bool = false) -> MeetingEvent {
            MeetingEvent(id: "\(title)-\(from.timeIntervalSince1970)", title: title, start: from,
                         end: from.addingTimeInterval(Double(minutes) * 60), isAllDay: allDay,
                         joinURL: link, color: color, calendarName: "Work")
        }
        return [
            e("Focus time", at(0, 0), 24 * 60, nil, green, allDay: true),
            e("Team standup", at(0, 9, 30), 15, meet),
            e("Design review", soon, 45, meet, purple),
            e("1:1 with Sara", at(0, 12, 15), 30, zoom, orange),
            e("Product demo", at(0, 15), 45, meet),
            e("Sprint planning", at(1, 10), 60, meet),
            e("Customer call", at(1, 14, 30), 30, zoom, orange),
            e("Release sync", at(2, 11), 30, meet, purple),
            e("Team lunch", at(3, 13), 60, nil, green),
        ]
    }

    // MARK: Music

    static let nowPlaying = NowPlaying(title: "Midnight Drive", artist: "Neon Atlas", isPlaying: true,
                                       position: 74, duration: 213, source: .spotify, shuffling: true)

    /// An original abstract cover, drawn here (no real album art).
    static func artwork() -> NSImage {
        let size = NSSize(width: 600, height: 600)
        return NSImage(size: size, flipped: false) { rect in
            NSGradient(colors: [NSColor(calibratedRed: 0.10, green: 0.05, blue: 0.30, alpha: 1),
                                NSColor(calibratedRed: 0.85, green: 0.20, blue: 0.55, alpha: 1),
                                NSColor(calibratedRed: 1.00, green: 0.62, blue: 0.30, alpha: 1)])?
                .draw(in: rect, angle: 65)
            NSColor(calibratedRed: 1, green: 0.85, blue: 0.55, alpha: 0.9).setFill()
            NSBezierPath(ovalIn: NSRect(x: 330, y: 330, width: 170, height: 170)).fill()
            for i in 0..<9 {
                NSColor(calibratedWhite: 0, alpha: 0.18 + Double(i) * 0.03).setFill()
                let h = CGFloat(40 + (i * 37) % 160)
                NSBezierPath(rect: NSRect(x: CGFloat(i) * 70, y: 0, width: 60, height: h)).fill()
            }
            return true
        }
    }

    // MARK: Tasks

    static func tasks(now: Date = Date()) -> TaskList {
        let titles = ["Review the design spec", "Reply to Sara about the launch", "Update the release notes",
                      "Book flights for the offsite"]
        var list = TaskList()
        var ids: [UUID] = []
        for title in titles {
            let id = UUID()
            ids.append(id)
            list = (try? list.adding(title, now: now, id: id)) ?? list
        }
        return list.toggling(ids[3], now: now)
    }

    // MARK: Claude Code

    static func claudeSessions(now: Date = Date()) -> [String: ClaudeSession] {
        let sessions = [
            ClaudeSession(id: "demo-1", cwd: "/Users/demo/code/web-app", projectName: "web-app",
                          status: .needsPermission("Bash: npm run test"), updatedAt: now.addingTimeInterval(-20),
                          lastPrompt: "Fix the flaky checkout test", terminalBundleID: nil),
            ClaudeSession(id: "demo-2", cwd: "/Users/demo/code/api", projectName: "api",
                          status: .working, updatedAt: now.addingTimeInterval(-90),
                          lastPrompt: "Add pagination to the orders endpoint", terminalBundleID: nil),
            ClaudeSession(id: "demo-3", cwd: "/Users/demo/code/docs", projectName: "docs",
                          status: .done, updatedAt: now.addingTimeInterval(-600),
                          lastPrompt: "Write the getting started guide", terminalBundleID: nil),
        ]
        return Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })
    }

    // MARK: GitHub

    private static func pr(_ repo: String, _ n: Int, _ title: String, _ author: String, minutesAgo: Double,
                           checks: CheckState?, review: ReviewState?, draft: Bool = false) -> PullRequest {
        PullRequest(repo: repo, number: n, title: title, url: URL(string: "https://github.com/\(repo)/pull/\(n)")!,
                    author: author, isDraft: draft, updatedAt: Date().addingTimeInterval(-minutesAgo * 60),
                    checks: checks, review: review, headSHA: String(repeating: "0", count: 40))
    }

    static let reviewRequests = [
        pr("acme/web-app", 482, "Redesign the checkout page", "sara", minutesAgo: 12, checks: .success, review: .required),
        pr("acme/api", 219, "Add rate limiting to public endpoints", "omar", minutesAgo: 95, checks: .pending, review: .required),
    ]

    static let myPullRequests = [
        pr("acme/web-app", 478, "Dark mode for settings", "you", minutesAgo: 30, checks: .success, review: .approved),
        pr("acme/mobile", 77, "Offline sync for drafts", "you", minutesAgo: 240, checks: .failure, review: .changesRequested),
    ]

    static var runs: [WorkflowRun] {
        func run(_ id: Int, _ repo: String, _ workflow: String, _ state: RunState, minutesAgo: Double) -> WorkflowRun {
            WorkflowRun(id: id, repo: repo, workflow: workflow, title: workflow, branch: "main", state: state,
                        event: "push", actor: "you", url: URL(string: "https://github.com/\(repo)/actions/runs/\(id)")!,
                        updatedAt: Date().addingTimeInterval(-minutesAgo * 60))
        }
        return [run(1, "acme/web-app", "CI", .success, minutesAgo: 8),
                run(2, "acme/mobile", "Build iOS", .failure, minutesAgo: 25),
                run(3, "acme/api", "Deploy staging", .running, minutesAgo: 2)]
    }
}
