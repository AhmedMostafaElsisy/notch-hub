import Foundation

/// What the notch shows about the next call.
public enum CountdownPhase: Equatable, Sendable {
    case idle
    /// More than ten minutes away: shown in the panel, not beside the notch.
    case upcoming(MeetingEvent)
    case countdown(MeetingEvent, seconds: TimeInterval)
    /// The last ten seconds.
    case urgent(MeetingEvent, seconds: TimeInterval)
    /// Started up to two minutes ago.
    case live(MeetingEvent)

    public var event: MeetingEvent? {
        switch self {
        case .idle: return nil
        case .upcoming(let e), .countdown(let e, _), .urgent(let e, _), .live(let e): return e
        }
    }

    /// True when the countdown belongs beside the notch.
    public var isActive: Bool {
        switch self {
        case .countdown, .urgent, .live: return true
        case .idle, .upcoming: return false
        }
    }
}

public enum Countdown {
    public static let window: TimeInterval = 10 * 60
    public static let urgent: TimeInterval = 10
    public static let liveFor: TimeInterval = 120

    /// Only timed events with a join link count as calls.
    /// Seconds until the meeting ticker should check again: twice a second near or during a call
    /// with a link, otherwise just before the next countdown (and its jingle `lead`) starts, at most 30 s.
    public static func nextCheck(events: [MeetingEvent], now: Date, lead: TimeInterval) -> TimeInterval {
        let calls = events.filter { !$0.isAllDay && $0.joinURL != nil }
        if calls.contains(where: { now >= $0.start && now.timeIntervalSince($0.start) <= liveFor }) { return 0.5 }
        guard let next = calls.filter({ $0.start > now }).min(by: { $0.start < $1.start }) else { return 30 }
        let untilWindow = next.start.timeIntervalSince(now) - window - lead - 1
        if untilWindow <= 0 { return 0.5 }
        return min(30, max(0.5, untilWindow))
    }

    public static func phase(events: [MeetingEvent], now: Date) -> CountdownPhase {
        let calls = events.filter { !$0.isAllDay && $0.joinURL != nil }
        let next = calls.filter { $0.start > now }.min { $0.start < $1.start }
        let live = calls
            .filter { now >= $0.start && now.timeIntervalSince($0.start) <= liveFor }
            .max { $0.start < $1.start }

        if let next {
            let seconds = next.start.timeIntervalSince(now)
            // Whole seconds, so the phase (and every view watching it) changes once a second, not per tick.
            if seconds <= urgent { return .urgent(next, seconds: seconds.rounded(.up)) }
            if seconds <= window { return .countdown(next, seconds: seconds.rounded(.up)) }
        }
        if let live { return .live(live) }
        if let next { return .upcoming(next) }
        return .idle
    }

    /// "4:05". Negative values show as 0:00.
    public static func format(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded(.down)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

public enum JingleTiming {
    /// Where to start the jingle so it ends exactly when the meeting starts, or nil when it
    /// is not time yet (or already too late). Ticks are not exact, so a late tick skips ahead.
    public static func startOffset(secondsUntil: TimeInterval, duration: TimeInterval) -> TimeInterval? {
        guard duration > 0, secondsUntil > 0, secondsUntil <= duration else { return nil }
        return duration - secondsUntil
    }
}
