import Foundation
import Testing
@testable import NotchHubCore

@Suite("Agenda")
struct AgendaTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }
    func event(_ id: String, _ from: Date, _ to: Date, link: String? = nil, allDay: Bool = false) -> MeetingEvent {
        MeetingEvent(id: id, title: id, start: from, end: to, isAllDay: allDay, joinURL: link.flatMap(URL.init(string:)))
    }

    @Test func splitsTodayIntoEarlierUpNextAndLater() {
        let events = [event("A", at(19, 9), at(19, 10)), event("B", at(19, 11), at(19, 12)),
                      event("C", at(19, 15), at(19, 16)), event("Off", at(19, 0), at(20, 0), allDay: true),
                      event("Tomorrow", at(20, 10), at(20, 11))]
        let agenda = Agenda.today(events, now: at(19, 10, 30), calendar: cal)
        #expect(agenda.upNext?.title == "B")
        #expect(agenda.later.map(\.title) == ["C"])
        #expect(agenda.earlier.map(\.title) == ["A"])
        #expect(agenda.allDay.map(\.title) == ["Off"])
        #expect(agenda.tomorrowFirst?.title == "Tomorrow")
    }

    @Test func aMeetingInProgressIsUpNext() {
        let agenda = Agenda.today([event("Now", at(19, 10), at(19, 11))], now: at(19, 10, 15), calendar: cal)
        #expect(agenda.upNext?.title == "Now")
    }

    @Test func whenText() {
        let e = event("X", at(19, 11), at(19, 11, 45))
        #expect(Agenda.whenText(e, now: at(19, 9, 40)) == "in 1 h 20 m")
        #expect(Agenda.whenText(e, now: at(19, 10, 59)) == "in 1 m")
        #expect(Agenda.whenText(e, now: at(19, 11, 15)) == "now · 30 m left")
        #expect(Agenda.durationText(e) == "45 m")
        #expect(Agenda.durationText(event("L", at(19, 9), at(19, 11))) == "2 h")
    }

    @Test func providerFromLink() {
        #expect(CallProvider(url: URL(string: "https://meet.google.com/abc-defg-hij")) == .meet)
        #expect(CallProvider(url: URL(string: "https://us02web.zoom.us/j/1")) == .zoom)
        #expect(CallProvider(url: URL(string: "https://teams.microsoft.com/l/x")) == .teams)
        #expect(CallProvider(url: nil) == nil)
        #expect(CallProvider.meet.name == "Google Meet")
    }
}

@Suite("Readable text on calendar colours")
struct EventColorContrastTests {
    @Test func lightColoursGetDarkText() {
        #expect(RGB(red: 0.45, green: 0.85, blue: 0.95).isLight)   // light cyan
        #expect(RGB(red: 0.95, green: 0.8, blue: 0.3).isLight)     // yellow
    }

    @Test func darkColoursKeepWhiteText() {
        #expect(!RGB(red: 0.2, green: 0.35, blue: 0.85).isLight)   // blue
        #expect(!RGB(red: 0.8, green: 0.2, blue: 0.25).isLight)    // red
    }
}
