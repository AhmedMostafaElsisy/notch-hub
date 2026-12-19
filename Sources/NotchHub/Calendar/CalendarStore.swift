import AppKit
import EventKit
import NotchHubCore
import os

/// Reads this week's events from macOS Calendar (every account added in System Settings).
@MainActor
final class CalendarStore: ObservableObject {

    /// Sample events instead of the Calendar app (demo mode).
    func loadDemo(_ demo: [MeetingEvent]) {
        access = .granted
        events = demo
    }
    enum Access: Equatable { case notAsked, granted, denied }

    @Published private(set) var access: Access = .notAsked
    /// Events from the start of today through the next 7 days.
    @Published private(set) var events: [MeetingEvent] = []
    /// True for a moment after the refresh button, so it can spin.
    @Published private(set) var isRefreshing = false

    static let daysAhead = 7

    private let store = EKEventStore()
    private let log = Logger(subsystem: "notchhub", category: "calendar")
    private var observers: [NSObjectProtocol] = []
    private var refreshTask: Task<Void, Never>?

    func start() {
        access = Self.currentAccess()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reloadSoon() }
        })
        observers.append(center.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        })
        observers.append(NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reload() }
        })
        // Safety net in case a change notification is missed.
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                self?.reload()
            }
        }
        if access == .granted { reload() }
    }

    func stop() {
        refreshTask?.cancel()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
    }

    func requestAccess() {
        Task {
            do {
                let granted = try await store.requestFullAccessToEvents()
                access = granted ? .granted : .denied
                if granted { reload() }
            } catch {
                log.error("Calendar access request failed: \(error.localizedDescription, privacy: .public)")
                access = .denied
            }
        }
    }

    /// System Settings → Internet Accounts, where Google, Outlook and Exchange calendars are added.
    func openInternetAccounts() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    /// The refresh button: asks macOS to sync Google, Exchange and iCloud accounts now, and reloads.
    /// Changes that a sync brings in later arrive through `EKEventStoreChanged`; a second reload
    /// a few seconds on catches accounts that sync quickly without sending it.
    func refresh() {
        guard access == .granted, !isRefreshing else { return }
        isRefreshing = true
        store.refreshSourcesIfNecessary()
        reload()
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            self?.reload()
            self?.isRefreshing = false
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Account syncs send change notices in bursts; one reload after they settle is enough.
    private var pendingReload: Task<Void, Never>?
    private func reloadSoon() {
        pendingReload?.cancel()
        pendingReload = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.reload()
        }
    }

    private func reload() {
        access = Self.currentAccess()
        guard access == .granted else { events = []; return }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: Date())
        guard let end = calendar.date(byAdding: .day, value: Self.daysAhead, to: start) else { return }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
        let mapped = store.events(matching: predicate)
            .filter { $0.status != .canceled && !Self.declinedByMe($0) }
            .map(Self.map)
        if mapped != events { events = mapped }
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .granted
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    private static func declinedByMe(_ event: EKEvent) -> Bool {
        event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
    }

    private static func map(_ event: EKEvent) -> MeetingEvent {
        let rgb = event.calendar?.color.usingColorSpace(.sRGB).map {
            RGB(red: Double($0.redComponent), green: Double($0.greenComponent), blue: Double($0.blueComponent))
        }
        let baseID = event.calendarItemExternalIdentifier ?? event.eventIdentifier ?? UUID().uuidString
        return MeetingEvent(
            id: "\(baseID)@\(Int(event.startDate.timeIntervalSince1970))",
            title: event.title?.isEmpty == false ? event.title : "(No title)",
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay,
            joinURL: MeetingLinks.find(url: event.url, location: event.location, notes: event.notes),
            color: rgb,
            calendarName: event.calendar?.title
        )
    }
}
