import Foundation

/// Which app runs a call, from its link.
public enum CallProvider: Equatable, Sendable {
    case meet, zoom, teams

    public init?(url: URL?) {
        guard let host = url?.host?.lowercased() else { return nil }
        if host == "meet.google.com" { self = .meet }
        else if host == "zoom.us" || host.hasSuffix(".zoom.us") { self = .zoom }
        else if host.hasPrefix("teams.") { self = .teams }
        else { return nil }
    }

    /// Short, for tight spaces.
    public var shortName: String {
        switch self {
        case .meet: return "Meet"
        case .zoom: return "Zoom"
        case .teams: return "Teams"
        }
    }

    public var name: String {
        switch self {
        case .meet: return "Google Meet"
        case .zoom: return "Zoom"
        case .teams: return "Teams"
        }
    }
}

/// Today's events split the way the Calendar card shows them.
public struct Agenda: Equatable, Sendable {
    /// The meeting happening now, or else the next one today.
    public let upNext: MeetingEvent?
    /// Still to come today, after `upNext`.
    public let later: [MeetingEvent]
    /// Already over today.
    public let earlier: [MeetingEvent]
    public let allDay: [MeetingEvent]
    /// The first timed meeting tomorrow, for "free for the rest of today".
    public let tomorrowFirst: MeetingEvent?

    public static func today(_ events: [MeetingEvent], now: Date, calendar: Calendar) -> Agenda {
        let todays = events.filter { calendar.isDate($0.start, inSameDayAs: now) || ($0.start < now && $0.end > now) }
        let timed = todays.filter { !$0.isAllDay }.sorted { $0.start < $1.start }
        let remaining = timed.filter { !$0.hasEnded(at: now) }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)
        return Agenda(
            upNext: remaining.first,
            later: Array(remaining.dropFirst()),
            earlier: timed.filter { $0.hasEnded(at: now) },
            allDay: todays.filter(\.isAllDay),
            tomorrowFirst: tomorrow.flatMap { day in
                events.filter { !$0.isAllDay && calendar.isDate($0.start, inSameDayAs: day) }.min { $0.start < $1.start }
            })
    }

    /// "in 1 h 20 m", or "now · 30 m left" while it's on.
    public static func whenText(_ event: MeetingEvent, now: Date) -> String {
        if event.isHappening(at: now) {
            return "now · \(DayTimeline.durationText(minutes: minutes(now, event.end))) left"
        }
        return "in \(DayTimeline.durationText(minutes: minutes(now, event.start)))"
    }

    public static func durationText(_ event: MeetingEvent) -> String {
        DayTimeline.durationText(minutes: minutes(event.start, event.end))
    }

    private static func minutes(_ from: Date, _ to: Date) -> Int {
        max(1, Int((to.timeIntervalSince(from) / 60).rounded(.up)))
    }
}
