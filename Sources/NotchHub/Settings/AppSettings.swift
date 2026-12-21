import AppKit
import Combine
import NotchHubCore
import os
import ServiceManagement

/// Preferences that outlive a restart: jingle rules, which sections go on which page, start at login.
@MainActor
final class AppSettings: ObservableObject {
    /// The Settings window's open tab, so the bell menu can open it on Jingle.
    /// `NOTCHHUB_SETTINGS_TAB=jingle` picks it at launch (for UI work).
    @Published var settingsPage: SettingsPage =
        SettingsPage(rawValue: ProcessInfo.processInfo.environment["NOTCHHUB_SETTINGS_TAB"] ?? "") ?? .overview
    @Published var jingleRules: JingleRules { didSet { save(jingleRules, Keys.rules) } }
    @Published var layout: DashboardLayout { didSet { save(layout, Keys.layout) } }
    @Published private(set) var launchAtLogin: Bool
    /// Plugging in, fully charged and low battery, beside the notch.
    @Published var powerAlerts: Bool { didSet { defaults.set(powerAlerts, forKey: Keys.powerAlerts) } }
    /// Headphones connecting or disconnecting, beside the notch.
    @Published var headphoneAlerts: Bool { didSet { defaults.set(headphoneAlerts, forKey: Keys.headphoneAlerts) } }
    /// The new song's name beside the notch when the track changes.
    @Published var trackAlerts: Bool { didSet { defaults.set(trackAlerts, forKey: Keys.trackAlerts) } }
    @Published private(set) var loginError: String?

    private enum Keys {
        static let rules = "settings.jingleRules"
        static let layout = "settings.layout"
        static let powerAlerts = "settings.powerAlerts"
        static let headphoneAlerts = "settings.headphoneAlerts"
        static let trackAlerts = "settings.trackAlerts"
    }

    private let defaults = UserDefaults.standard
    private let log = Logger(subsystem: "notchhub", category: "settings")

    init() {
        jingleRules = Self.load(JingleRules.self, Keys.rules) ?? JingleRules()
        layout = (Self.load(DashboardLayout.self, Keys.layout) ?? .standard).repaired()
        launchAtLogin = SMAppService.mainApp.status == .enabled
        powerAlerts = UserDefaults.standard.object(forKey: Keys.powerAlerts) as? Bool ?? true
        headphoneAlerts = UserDefaults.standard.object(forKey: Keys.headphoneAlerts) as? Bool ?? true
        trackAlerts = UserDefaults.standard.object(forKey: Keys.trackAlerts) as? Bool ?? true
    }

    // MARK: Start at login

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            log.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
            loginError = "macOS refused: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
        if SMAppService.mainApp.status == .requiresApproval {
            loginError = "Allow NotchHub in System Settings → General → Login Items."
            SMAppService.openSystemSettingsLoginItems()
        }
    }

    // MARK: Jingle snooze

    func snooze(for seconds: TimeInterval) {
        jingleRules = JingleRules(snoozedUntil: Date().addingTimeInterval(seconds),
                                  quietHours: jingleRules.quietHours, workHours: jingleRules.workHours)
    }

    func snoozeForToday() {
        let tomorrow = JingleRules.endOfDay(Date(), calendar: .current)
        jingleRules = JingleRules(snoozedUntil: tomorrow, quietHours: jingleRules.quietHours, workHours: jingleRules.workHours)
    }

    func clearSnooze() {
        jingleRules = JingleRules(snoozedUntil: nil, quietHours: jingleRules.quietHours, workHours: jingleRules.workHours)
    }

    var isSnoozed: Bool { (jingleRules.snoozedUntil ?? .distantPast) > Date() }

    // MARK: Storage

    private func save<T: Encodable>(_ value: T, _ key: String) {
        do { defaults.set(try JSONEncoder().encode(value), forKey: key) } catch {
            log.error("Could not save \(key, privacy: .public): \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

/// The pages of the Settings window, in sidebar order.
enum SettingsPage: String, Hashable, CaseIterable, Identifiable {
    case overview, general, alerts, layout, calendar, jingle, claude, github, storage
    var id: String { rawValue }
}
