import Foundation
import Testing
@testable import NotchHubCore

@Suite("Grouping events by day")
struct CalendarDaysTests {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Africa/Cairo")!
        return c
    }()

    func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func event(_ id: String, _ start: Date, hours: Double = 1, allDay: Bool = false) -> MeetingEvent {
        MeetingEvent(id: id, title: id, start: start, end: start.addingTimeInterval(hours * 3600), isAllDay: allDay)
    }

    @Test func makesOneSectionPerDayInOrder() {
        let days = CalendarDays.group([event("b", date(19, 9)), event("a", date(18, 15))],
                                      from: date(18, 0), days: 7, calendar: calendar)
        #expect(days.count == 7)
        #expect(days[0].events.map(\.id) == ["a"])
        #expect(days[1].events.map(\.id) == ["b"])
        #expect(days[2].events.isEmpty)
    }

    @Test func allDayEventsComeFirstThenByStart() {
        let days = CalendarDays.group(
            [event("late", date(18, 16)), event("early", date(18, 8)), event("holiday", date(18, 0), hours: 24, allDay: true)],
            from: date(18, 0), days: 1, calendar: calendar)
        #expect(days[0].events.map(\.id) == ["holiday", "early", "late"])
    }

    @Test func multiDayEventsShowOnEachDay() {
        let trip = event("trip", date(18, 10), hours: 30)
        let days = CalendarDays.group([trip], from: date(18, 0), days: 3, calendar: calendar)
        #expect(days.map { $0.events.count } == [1, 1, 0])
    }

    @Test func eventsOutsideTheRangeAreDropped() {
        let days = CalendarDays.group([event("x", date(30, 9))], from: date(18, 0), days: 7, calendar: calendar)
        #expect(days.allSatisfy { $0.events.isEmpty })
    }
}
