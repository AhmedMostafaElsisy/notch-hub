import Foundation

/// A calendar colour, kept free of AppKit so the core stays testable.
public struct RGB: Equatable, Hashable, Sendable {
    public let red: Double, green: Double, blue: Double
    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// True when white text on this colour would be hard to read (relative luminance above ~0.5).
    public var isLight: Bool {
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return luminance > 0.45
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
