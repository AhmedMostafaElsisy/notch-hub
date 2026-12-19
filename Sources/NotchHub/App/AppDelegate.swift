import AppKit
import Combine
import NotchHubCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let hub = HubState()
    private let media = MediaController()
    private let volume = SystemVolume()
    private let calendar = CalendarStore()
    private let system = SystemMonitor()
    private let claude = ClaudeMonitor()
    private let github = GitHubStore()
    private let tasks = TaskStore()
    private let settings = AppSettings()
    private let focus = FocusController()
    private lazy var meetings = MeetingController(calendar: calendar, settings: settings)
    private let cleaner = StorageCleaner()
    private lazy var cleanupWindow = CleanupWindowController(cleaner: cleaner)
    private lazy var settingsWindow = SettingsWindowController { [unowned self] in
        SettingsView().environmentObject(self.settings).environmentObject(self.meetings)
    }
    private var window: NotchWindow?
    private var statusItem: NSStatusItem?
    private var subscriptions = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let root = IslandRootView().environmentObject(hub).environmentObject(media).environmentObject(volume)
            .environmentObject(calendar).environmentObject(meetings)
            .environmentObject(system).environmentObject(claude).environmentObject(claude.waiting)
            .environmentObject(github).environmentObject(tasks).environmentObject(settings)
            .environmentObject(focus)
        hub.openSettings = { [weak self] in self?.showSettings() }
        hub.openCleanup = { [weak self] in self?.cleanupWindow.show() }
        let window = NotchWindow(hub: hub, content: root)
        window.orderFrontRegardless()
        self.window = window

        volume.start()
        system.start()
        claude.onAlert = { [weak self] session, alert in self?.announce(session, alert) }
        github.onAlert = { [weak self] alert in self?.announce(alert) }
        if DemoMode.isOn {
            // Sample data only: no Calendar, Spotify/Chrome, Claude hooks or GitHub are touched.
            calendar.loadDemo(DemoMode.events())
            media.loadDemo(DemoMode.nowPlaying, artwork: DemoMode.artwork())
            tasks.loadDemo(DemoMode.tasks())
            claude.loadDemo(DemoMode.claudeSessions())
            github.loadDemo(reviews: DemoMode.reviewRequests, mine: DemoMode.myPullRequests, runs: DemoMode.runs)
        } else {
            media.start()
            hub.$isExpanded.removeDuplicates()
                .sink { [weak self] open in
                    self?.media.setPanelOpen(open)
                    self?.github.setPanelOpen(open)
                }
                .store(in: &subscriptions)
            calendar.start()
            meetings.start()
            claude.start()
            github.start()
        }
        installStatusItem()
        announceNewTracks()
        focus.onFinish = { [weak self] session in
            self?.hub.show(Peek(symbol: "timer", title: session.task ?? "Focus", detail: "Time's up",
                                tint: Theme.Accent.tasks), for: 8)
            NSSound(named: "Hero")?.play()
        }
        // `NOTCHHUB_OPEN_SETTINGS=1` opens Settings at launch (for UI work).
        if ProcessInfo.processInfo.environment["NOTCHHUB_OPEN_SETTINGS"] == "1" { showSettings() }

        // Clicking into another app ends typing in the panel, so it can close again.
        NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.hub.wantsKeyboard = false }
        }
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.window?.reposition() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        media.stop()
        meetings.stop()
        focus.stop()
        system.stop()
        claude.stop()
        github.stop()
        calendar.stop()
    }

    private func announce(_ session: ClaudeSession, _ alert: ClaudeAlert) {
        switch alert {
        case .needsYou:
            let detail = session.status == .asking ? "Has a question" : "Needs approval"
            hub.show(Peek(symbol: "sparkle", title: session.projectName, detail: detail, tint: Theme.attention))
            NSSound(named: "Glass")?.play()
        case .finished:
            hub.show(Peek(symbol: "checkmark.circle.fill", title: session.projectName, detail: "Done", tint: Theme.secondary))
            NSSound(named: "Tink")?.play()
        }
    }

    private func announce(_ alert: GitHubAlert) {
        func short(_ repo: String) -> String { repo.split(separator: "/").last.map(String.init) ?? repo }
        switch alert {
        case .reviewRequested(let pr):
            hub.show(Peek(symbol: "arrow.triangle.pull", title: short(pr.repo), detail: "Review requested", tint: Theme.secondary))
            NSSound(named: "Pop")?.play()
        case .runFailed(let run):
            hub.show(Peek(symbol: "xmark.circle.fill", title: short(run.repo), detail: "\(run.workflow) failed", tint: Theme.danger))
            NSSound(named: "Basso")?.play()
        case .runPassed(let run):
            hub.show(Peek(symbol: "checkmark.circle.fill", title: short(run.repo), detail: "\(run.workflow) passed", tint: Theme.secondary))
        }
    }

    /// A new song shows its name beside the notch for a moment, like a Live Activity.
    private func announceNewTracks() {
        media.$nowPlaying
            .scan((nil, nil) as (NowPlaying?, NowPlaying?)) { pair, next in (pair.1, next) }
            .dropFirst()  // the song already playing at launch is not news
            .sink { [weak self] old, new in
                guard let self, let new, CollapsedHints.isNewTrack(from: old, to: new),
                      !self.hub.isExpanded, !self.meetings.phase.isActive, self.claude.waitingCount == 0 else { return }
                self.hub.show(Peek(symbol: "music.note", title: new.title, detail: new.artist,
                                   tint: Theme.Accent.music), for: 3)
            }
            .store(in: &subscriptions)
    }

    @objc private func showSettings() { settingsWindow.show() }

    /// A menu bar icon: the way to quit, and the fallback on screens without a notch.
    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "NotchHub")
        let menu = NSMenu()
        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit NotchHub", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        statusItem = item
    }
}
