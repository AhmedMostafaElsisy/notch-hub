import Foundation

/// A daily range in minutes after midnight. `start > end` wraps past midnight (22:00–08:00).
public struct TimeRange: Codable, Equatable, Sendable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    public func contains(minute: Int) -> Bool {
        if start == end { return false }
        return start < end ? (minute >= start && minute < end) : (minute >= start || minute < end)
    }
}

/// Working days and hours. `weekdays` uses Calendar numbering: 1 = Sunday … 7 = Saturday.
public struct WorkHours: Codable, Equatable, Sendable {
    public var start: Int
    public var end: Int
    public var weekdays: Set<Int>

    public init(start: Int, end: Int, weekdays: Set<Int>) {
        self.start = start
        self.end = end
        self.weekdays = weekdays
    }

    public static let standard = WorkHours(start: 9 * 60, end: 18 * 60, weekdays: [2, 3, 4, 5, 6])
}

/// When the jingle may play. Each rule is off when nil.
public struct JingleRules: Codable, Equatable, Sendable {
    /// The next midnight after `date`: the end of "snooze for today", on 23- and 25-hour days too.
    public static func endOfDay(_ date: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: date)
        return calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
    }

    public var snoozedUntil: Date?
    public var quietHours: TimeRange?
    public var workHours: WorkHours?

    public init(snoozedUntil: Date? = nil, quietHours: TimeRange? = nil, workHours: WorkHours? = nil) {
        self.snoozedUntil = snoozedUntil
        self.quietHours = quietHours
        self.workHours = workHours
    }

    public func allows(at date: Date, calendar: Calendar) -> Bool {
        silenceReason(at: date, calendar: calendar) == nil
    }

    /// Why the jingle would stay silent right now, or nil when it may play.
    public func silenceReason(at date: Date, calendar: Calendar) -> JingleSilence? {
        if let snoozedUntil, date < snoozedUntil { return .snoozed }
        let parts = calendar.dateComponents([.hour, .minute, .weekday], from: date)
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if let quietHours, quietHours.contains(minute: minute) { return .quietHours }
        if let workHours {
            let range = TimeRange(start: workHours.start, end: workHours.end)
            guard range.contains(minute: minute) else { return .outsideWorkHours }
            // In an overnight shift (22:00–06:00), the hours after midnight belong to the day it started.
            let afterMidnight = workHours.start > workHours.end && minute < workHours.end
            let weekday = parts.weekday ?? 0
            let shiftDay = afterMidnight ? (weekday == 1 ? 7 : weekday - 1) : weekday
            guard workHours.weekdays.contains(shiftDay) else { return .outsideWorkHours }
        }
        return nil
    }
}

/// A rule that keeps the jingle quiet.
public enum JingleSilence: Equatable, Sendable {
    case snoozed, quietHours, outsideWorkHours

    public var text: String {
        switch self {
        case .snoozed: return "snoozed"
        case .quietHours: return "quiet hours"
        case .outsideWorkHours: return "outside your work hours"
        }
    }
}

/// Checks for sound files people add as their own jingles.
public enum CustomJingle {
    public static let maxBytes = 5 * 1024 * 1024
    public static let extensions: Set<String> = ["mp3", "m4a"]

    public enum Problem: Equatable, Sendable {
        case unsupportedType, tooLarge
    }

    public static func validate(name: String, size: Int) -> Problem? {
        guard extensions.contains((name as NSString).pathExtension.lowercased()) else { return .unsupportedType }
        guard size <= maxBytes else { return .tooLarge }
        return nil
    }

    /// The last path component, with characters macOS paths dislike replaced.
    public static func safeFileName(_ name: String) -> String {
        let last = (name as NSString).lastPathComponent
        return last.replacingOccurrences(of: ":", with: "-")
    }
}
