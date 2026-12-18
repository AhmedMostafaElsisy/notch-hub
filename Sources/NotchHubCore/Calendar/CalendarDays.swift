import Foundation

public struct DaySection: Identifiable, Equatable, Sendable {
    public let day: Date  // start of the day
    public let events: [MeetingEvent]
    public var id: Date { day }
}

public enum CalendarDays {
    /// One section per day starting at `from`'s day. All-day events first, then by start time.
    /// An event that spans several days appears on each of them.
    public static func group(_ events: [MeetingEvent], from: Date, days: Int, calendar: Calendar) -> [DaySection] {
        let first = calendar.startOfDay(for: from)
        return (0..<max(days, 0)).compactMap { offset in
            guard let dayStart = calendar.date(byAdding: .day, value: offset, to: first),
                  let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return nil }
            let onDay = events
                .filter { $0.start < dayEnd && $0.end > dayStart }
                .sorted { a, b in
                    if a.isAllDay != b.isAllDay { return a.isAllDay }
                    return a.start == b.start ? a.title < b.title : a.start < b.start
                }
            return DaySection(day: dayStart, events: onDay)
        }
    }
}
