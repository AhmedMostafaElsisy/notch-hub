import AppKit
import Combine
import NotchHubCore
import os

/// Ticks every second: works out the countdown phase and fires the jingle on time.
@MainActor
final class MeetingController: ObservableObject {
    @Published private(set) var phase: CountdownPhase = .idle
    @Published var jingleEnabled: Bool {
        didSet { UserDefaults.standard.set(jingleEnabled, forKey: Keys.enabled) }
    }
    @Published private(set) var jingleName: String

    private enum Keys {
        static let enabled = "jingle.enabled"
        static let name = "jingle.name"
    }

    private let calendar: CalendarStore
    private let settings: AppSettings
    private let jingle: JinglePlayer
    private let log = Logger(subsystem: "notchhub", category: "meetings")
    private var played: [String: Date] = [:]
    private var ticker: Timer?

    init(calendar: CalendarStore, settings: AppSettings) {
        self.calendar = calendar
        self.settings = settings
        let defaults = UserDefaults.standard
        jingleEnabled = defaults.object(forKey: Keys.enabled) as? Bool ?? true
        let saved = defaults.string(forKey: Keys.name) ?? JinglePlayer.defaultName
        jingleName = saved
        jingle = JinglePlayer(name: saved)
    }

    @Published private(set) var availableJingles: [String] = JinglePlayer.available

    func reloadJingles() { availableJingles = JinglePlayer.available }

    func start() {
        // Fire a little more often than once a second so a late tick never skips the jingle window.
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
        tick()
    }

    func stop() { ticker?.invalidate() }

    func selectJingle(_ name: String) {
        jingle.select(name)
        jingleName = name
        UserDefaults.standard.set(name, forKey: Keys.name)
    }

    func previewJingle() { jingle.play() }

    func join(_ event: MeetingEvent) {
        guard let url = event.joinURL, MeetingLinks.isSafe(url) else { return }
        NSWorkspace.shared.open(url)
    }

    /// A click on a meeting: join its call if it has one and hasn't ended, else open the Calendar app.
    func open(_ event: MeetingEvent, now: Date) {
        if OpenEvent.canJoin(event, now: now) { join(event); return }
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.openApplication(at: app, configuration: .init())
        }
    }

    private func tick() {
        let now = Date()
        let newPhase = Countdown.phase(events: calendar.events, now: now)
        if newPhase != phase { phase = newPhase }
        maybePlayJingle(now: now)
        played = played.filter { now.timeIntervalSince($0.value) < 3600 }
    }

    private func maybePlayJingle(now: Date) {
        guard let event = phase.event, played[event.id] == nil else { return }
        let secondsUntil = event.start.timeIntervalSince(now)
        guard let offset = JingleTiming.startOffset(secondsUntil: secondsUntil, duration: jingle.duration) else { return }
        played[event.id] = event.start  // once per meeting, even when muted
        guard jingleEnabled else { return }
        if let reason = settings.jingleRules.silenceReason(at: now, calendar: .current) {
            log.info("Jingle skipped: \(reason.text, privacy: .public)")
            return
        }
        log.info("Jingle for \(event.title, privacy: .private) at offset \(offset, format: .fixed(precision: 1))s")
        jingle.play(from: offset)
    }
}
