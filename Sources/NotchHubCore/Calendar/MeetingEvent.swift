import Foundation

/// A calendar colour, kept free of AppKit so the core stays testable.
public struct RGB: Equatable, Hashable, Sendable {
    public let red: Double, green: Double, blue: Double
    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

/// One calendar event, as the hub needs it. Immutable.
public struct MeetingEvent: Identifiable, Equatable, Hashable, Sendable {
    /// Unique per occurrence (recurring events share an EventKit id, so the start is part of it).
    public let id: String
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    public let joinURL: URL?
    public let color: RGB?
    public let calendarName: String?

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false,
                joinURL: URL? = nil, color: RGB? = nil, calendarName: String? = nil) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.joinURL = joinURL
        self.color = color
        self.calendarName = calendarName
    }

    public func isHappening(at now: Date) -> Bool { start <= now && now < end }
    public func hasEnded(at now: Date) -> Bool { end <= now }
}
