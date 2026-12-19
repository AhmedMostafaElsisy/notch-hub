import Foundation

/// Today's meetings as blocks along a strip of hours (9 to 18, stretched to fit).
public struct DayTimeline: Equatable, Sendable {
    public struct Block: Equatable, Sendable, Identifiable {
        public let id: String
        public let title: String
        /// 0…1 along the strip.
        public let start: Double
        public let end: Double
    }

    public let startHour: Int
    public let endHour: Int
    public let blocks: [Block]
    /// Today's timed meetings, earliest first.
    public let meetings: [MeetingEvent]
    private let windowStart: Date
    private let windowEnd: Date

    public init(events: [MeetingEvent], day: Date, calendar: Calendar) {
        let midnight = calendar.startOfDay(for: day)
        let nextMidnight = calendar.date(byAdding: .day, value: 1, to: midnight) ?? midnight.addingTimeInterval(86_400)
        // Anything that overlaps today, including a meeting that began last night.
        let timed = events.filter { !$0.isAllDay && $0.start < nextMidnight && $0.end > midnight }
            .sorted { $0.start < $1.start }
        meetings = timed
        let firstHour = timed.map { $0.start < midnight ? 0 : calendar.component(.hour, from: $0.start) }.min() ?? 9
        let lastEnd = timed.map { e -> Int in
            let h = calendar.component(.hour, from: e.end), m = calendar.component(.minute, from: e.end)
            return calendar.isDate(e.end, inSameDayAs: day) ? h + (m > 0 ? 1 : 0) : 24
        }.max() ?? 18
        startHour = min(9, firstHour)
        endHour = max(18, lastEnd)
        // Clock hours, not "midnight + n × 3600", so days when the clocks change line up.
        windowStart = calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: midnight) ?? midnight
        windowEnd = endHour >= 24 ? nextMidnight
            : calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: midnight) ?? nextMidnight
        let span = windowEnd.timeIntervalSince(windowStart)
        let start = windowStart
        blocks = timed.map { e in
            Block(id: e.id, title: e.title,
                  start: max(0, e.start.timeIntervalSince(start) / span),
                  end: min(1, e.end.timeIntervalSince(start) / span))
        }
    }

    /// Where a moment falls on the strip, or nil outside it.
    public func position(of date: Date) -> Double? {
        guard date >= windowStart, date <= windowEnd else { return nil }
        return date.timeIntervalSince(windowStart) / windowEnd.timeIntervalSince(windowStart)
    }

    public enum Status: Equatable, Sendable {
        case inMeeting(MeetingEvent)
        case freeUntil(MeetingEvent, minutes: Int)
        case doneForToday(count: Int)
        case noMeetings
    }

    /// What your day looks like right now, in words the strip can show.
    public func status(at now: Date) -> Status {
        if let current = meetings.last(where: { $0.start <= now && now < $0.end }) { return .inMeeting(current) }
        if let next = meetings.first(where: { $0.start > now }) {
            return .freeUntil(next, minutes: Int((next.start.timeIntervalSince(now) / 60).rounded(.up)))
        }
        return meetings.isEmpty ? .noMeetings : .doneForToday(count: meetings.count)
    }

    /// Meeting time still ahead today (the rest of the current one included).
    public func busyMinutesLeft(at now: Date) -> Int {
        let seconds = meetings.reduce(0.0) { sum, m in
            sum + max(0, m.end.timeIntervalSince(max(m.start, now)))
        }
        return Int((seconds / 60).rounded())
    }

    public static func durationText(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) m" }
        return m == 0 ? "\(h) h" : "\(h) h \(m) m"
    }
}
