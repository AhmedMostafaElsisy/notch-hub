import Foundation
import Testing
@testable import NotchHubCore

private let cal: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}()

/// 2026-12-18 is a Friday.
private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

@Suite("Jingle rules")
struct JingleRulesTests {
    @Test func defaultsAllowAnyTime() {
        #expect(JingleRules().allows(at: at(18, 3), calendar: cal))
    }

    @Test func snoozeBlocksUntilItEnds() {
        let rules = JingleRules(snoozedUntil: at(18, 12))
        #expect(!rules.allows(at: at(18, 11, 59), calendar: cal))
        #expect(rules.allows(at: at(18, 12), calendar: cal))
    }

    @Test func quietHoursWrapPastMidnight() {
        let rules = JingleRules(quietHours: .init(start: 22 * 60, end: 8 * 60))
        #expect(!rules.allows(at: at(18, 23), calendar: cal))
        #expect(!rules.allows(at: at(18, 7, 59), calendar: cal))
        #expect(rules.allows(at: at(18, 8), calendar: cal))
        #expect(rules.allows(at: at(18, 21, 59), calendar: cal))
    }

    @Test func quietHoursWithinOneDay() {
        let rules = JingleRules(quietHours: .init(start: 12 * 60, end: 13 * 60))
        #expect(!rules.allows(at: at(18, 12, 30), calendar: cal))
        #expect(rules.allows(at: at(18, 13), calendar: cal))
    }

    @Test func workHoursOnlyChecksDayAndTime() {
        // Sunday to Thursday, 9:00 to 18:00.
        let rules = JingleRules(workHours: .init(start: 9 * 60, end: 18 * 60, weekdays: [1, 2, 3, 4, 5]))
        #expect(rules.allows(at: at(17, 10), calendar: cal))       // Thursday
        #expect(!rules.allows(at: at(18, 10), calendar: cal))      // Friday
        #expect(!rules.allows(at: at(17, 8, 59), calendar: cal))
        #expect(!rules.allows(at: at(17, 18), calendar: cal))
    }

    @Test func emptyRangeNeverMatches() {
        #expect(!TimeRange(start: 600, end: 600).contains(minute: 600))
    }

    @Test func roundTripsThroughJSON() throws {
        let rules = JingleRules(snoozedUntil: at(18, 12), quietHours: .init(start: 1, end: 2),
                                workHours: .init(start: 3, end: 4, weekdays: [2]))
        let back = try JSONDecoder().decode(JingleRules.self, from: JSONEncoder().encode(rules))
        #expect(back == rules)
    }
}

@Suite("Custom jingle files")
struct CustomJingleTests {
    @Test func acceptsAudioFilesOnly() {
        #expect(CustomJingle.validate(name: "Intro.mp3", size: 200_000) == nil)
        #expect(CustomJingle.validate(name: "intro.M4A", size: 200_000) == nil)
        #expect(CustomJingle.validate(name: "virus.app", size: 10) == .unsupportedType)
        #expect(CustomJingle.validate(name: "big.mp3", size: CustomJingle.maxBytes + 1) == .tooLarge)
    }

    @Test func safeFileNameDropsPathParts() {
        #expect(CustomJingle.safeFileName("../../evil name.mp3") == "evil name.mp3")
        #expect(CustomJingle.safeFileName("a/b:c.m4a") == "b-c.m4a")
    }
}

@Suite("Dashboard layout")
struct DashboardLayoutTests {
    @Test func defaultSplitsTodayAndWork() {
        let layout = DashboardLayout.standard
        #expect(layout.today == [.calendar, .media, .tasks])
        #expect(layout.work == [.system, .claude, .github])
    }

    @Test func movingKeepsEverySectionOnce() {
        let moved = DashboardLayout.standard.moving(.github, toToday: true)
        #expect(moved.today == [.calendar, .media, .tasks, .github])
        #expect(moved.work == [.system, .claude])
        #expect(Set(moved.today + moved.work).count == DashboardSection.allCases.count)
    }

    @Test func hidingAndShowing() {
        let hidden = DashboardLayout.standard.hiding(.system)
        #expect(!hidden.work.contains(.system))
        #expect(hidden.hidden == [.system])
        let back = hidden.moving(.system, toToday: false)
        #expect(back.work.last == .system)
        #expect(back.hidden.isEmpty)
    }

    @Test func repairFillsMissingAndDropsDuplicates() {
        let broken = DashboardLayout(today: [.calendar, .calendar], work: [.github], hidden: [])
        let fixed = broken.repaired()
        #expect(fixed.today == [.calendar, .media, .tasks])  // duplicate gone, missing ones back home
        #expect(fixed.work == [.github, .system, .claude])
        #expect(Set(fixed.today + fixed.work + fixed.hidden) == Set(DashboardSection.allCases))
    }
}

@Suite("Overnight work hours")
struct OvernightWorkHoursTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    // 2026-12-18 is a Friday (weekday 6), the 19th a Saturday (7).
    func at(_ day: Int, _ hour: Int) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test func fridayNightShiftRunsIntoSaturdayMorning() {
        let rules = JingleRules(workHours: WorkHours(start: 22 * 60, end: 6 * 60, weekdays: [2, 3, 4, 5, 6]))
        #expect(rules.allows(at: at(18, 23), calendar: cal))   // Friday 23:00
        #expect(rules.allows(at: at(19, 2), calendar: cal))    // Saturday 02:00, still Friday's shift
        #expect(!rules.allows(at: at(19, 23), calendar: cal))  // Saturday 23:00, no shift
        #expect(!rules.allows(at: at(14, 2), calendar: cal))   // Monday 02:00 belongs to Sunday
    }
}

@Suite("Why the jingle is silent")
struct JingleSilenceTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    /// Saturday 19 December 2026, 11:50 UTC.
    var saturday: Date { cal.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 11, minute: 50))! }

    @Test func noRulesMeansNoReason() {
        #expect(JingleRules().silenceReason(at: saturday, calendar: cal) == nil)
    }

    @Test func weekendOutsideWorkDays() {
        let rules = JingleRules(workHours: WorkHours(start: 660, end: 1215, weekdays: [2, 4, 5, 6]))
        #expect(rules.silenceReason(at: saturday, calendar: cal) == .outsideWorkHours)
        #expect(!rules.allows(at: saturday, calendar: cal))
    }

    @Test func snoozeWinsOverOtherReasons() {
        let rules = JingleRules(snoozedUntil: saturday.addingTimeInterval(600), quietHours: TimeRange(start: 0, end: 1439))
        #expect(rules.silenceReason(at: saturday, calendar: cal) == .snoozed)
    }

    @Test func quietHours() {
        let rules = JingleRules(quietHours: TimeRange(start: 11 * 60, end: 12 * 60))
        #expect(rules.silenceReason(at: saturday, calendar: cal) == .quietHours)
    }

    @Test func reasonsHaveShortText() {
        #expect(JingleSilence.outsideWorkHours.text == "outside your work hours")
    }
}

@Suite("Snooze for today")
struct SnoozeTodayTests {
    @Test func endsAtMidnightEvenWhenTheDayIs25Hours() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        // 25 October 2026: clocks go back, the day has 25 hours.
        let noon = berlin.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12))!
        let midnight = berlin.date(from: DateComponents(year: 2026, month: 10, day: 26))!
        #expect(JingleRules.endOfDay(noon, calendar: berlin) == midnight)
    }
}
