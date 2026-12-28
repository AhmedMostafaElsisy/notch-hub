import AppKit
import Combine
import NotchHubCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let hub = HubState()
    private let media = MediaController()
    private let volume = SystemVolume()
    private let calendar = CalendarStore()
    private let system = SystemMonitor()
    let devices = DeviceWatcher()
    private let claude = ClaudeMonitor()
    private let github = GitHubStore()
    private let tasks = TaskStore()
    let settings = AppSettings()
    private let focus = FocusController()
    private lazy var meetings = MeetingController(calendar: calendar, settings: settings)
    private let cleaner = StorageCleaner()
    private lazy var cleanupWindow = CleanupWindowController(cleaner: cleaner)
    private lazy var settingsWindow = SettingsWindowController { [unowned self] in
        SettingsView().environmentObject(self.settings).environmentObject(self.meetings)
            .environmentObject(self.calendar).environmentObject(self.claude).environmentObject(self.github)
            .environmentObject(self.system).environmentObject(self.hub)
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
        settings.$layout
            .sink { [weak self] layout in
                self?.hub.cardCounts = [.today: layout.today.count, .work: layout.work.count]
            }
            .store(in: &subscriptions)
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
        startDeviceAlerts()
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
        devices.stop()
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
                guard let self, self.settings.trackAlerts, let new, CollapsedHints.isNewTrack(from: old, to: new),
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
        item.button?.image = MenuBarIcon.image()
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

// MARK: Power and headphones

extension AppDelegate {
    func startDeviceAlerts() {
        devices.onPower = { [weak self] alert in
            guard let self, self.settings.powerAlerts else { return }
            self.hub.show(Self.peek(for: alert), for: 5)
        }
        devices.onHeadphones = { [weak self] alert, battery in
            guard let self, self.settings.headphoneAlerts else { return }
            self.hub.show(Self.peek(for: alert, battery: battery), for: 5)
        }
        if !DemoMode.isOn { devices.start() }
        // `NOTCHHUB_TRY_PEEK=charging|low|full|airpods|headphones` shows one at launch (for UI work).
        if let sample = ProcessInfo.processInfo.environment["NOTCHHUB_TRY_PEEK"] {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self else { return }
                switch sample {
                case "charging": self.hub.show(Self.peek(for: .pluggedIn(82)), for: 30)
                case "low": self.hub.show(Self.peek(for: .low(20)), for: 30)
                case "full": self.hub.show(Self.peek(for: .full), for: 30)
                case "headphones":
                    let wired = AudioOutput(uid: "jack", name: "Headphones", kind: .wired)
                    self.hub.show(Self.peek(for: .connected(wired), battery: nil), for: 30)
                default:
                    let buds = AudioOutput(uid: "demo", name: "AirPods Pro", kind: .bluetooth)
                    self.hub.show(Self.peek(for: .connected(buds), battery: 75), for: 30)
                }
            }
        }
    }

    static func peek(for alert: PowerAlert) -> Peek {
        switch alert {
        case .pluggedIn(let percent):
            return Peek(symbol: "bolt.fill", title: "Charging", detail: "\(percent)%", tint: Theme.Accent.disk)
        case .full:
            return Peek(symbol: "battery.100.bolt", title: "Fully charged", detail: "100%", tint: Theme.Accent.disk)
        case .low(let percent):
            return Peek(symbol: percent <= 10 ? "battery.0" : "battery.25", title: "Low battery",
                        detail: "\(percent)%", tint: Theme.danger)
        }
    }

    static func peek(for alert: HeadphoneAlert, battery: Int?) -> Peek {
        switch alert {
        case .connected(let output):
            let detail = battery.map { "\($0)%" } ?? "Connected"
            let tint = (battery ?? 100) <= 20 ? Theme.danger : Theme.Accent.disk
            return Peek(symbol: symbol(for: output), title: output.name, detail: detail, tint: tint)
        case .disconnected(let output):
            return Peek(symbol: symbol(for: output), title: output.name, detail: "Disconnected", tint: Theme.secondary)
        }
    }

    private static func symbol(for output: AudioOutput) -> String {
        let name = output.name.lowercased()
        if name.contains("airpods max") { return "airpodsmax" }
        if name.contains("airpods pro") { return "airpodspro" }
        if name.contains("airpods") { return "airpods" }
        return "headphones"
    }
}
