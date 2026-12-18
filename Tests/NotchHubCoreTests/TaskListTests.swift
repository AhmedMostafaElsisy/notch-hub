import Foundation
import Testing
@testable import NotchHubCore

@Suite("Today's tasks")
struct TaskListTests {
    var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Africa/Cairo")!
        return c
    }()

    func at(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    @Test func addTrimsAndAddsToTheEnd() throws {
        let list = try TaskList().adding("  Write release notes  ", now: at(18, 9)).adding("Call Sam", now: at(18, 10))
        #expect(list.items.map(\.title) == ["Write release notes", "Call Sam"])
        #expect(list.items.allSatisfy { $0.doneAt == nil })
    }

    @Test func rejectsEmptyAndOverlongTitles() {
        #expect(throws: TaskList.InputError.empty) { try TaskList().adding("   ", now: at(18, 9)) }
        #expect(throws: TaskList.InputError.tooLong) {
            try TaskList().adding(String(repeating: "x", count: TaskList.maxTitleLength + 1), now: at(18, 9))
        }
    }

    @Test func togglingMarksDoneAndBack() throws {
        let list = try TaskList().adding("A", now: at(18, 9))
        let id = list.items[0].id
        let done = list.toggling(id, now: at(18, 11))
        #expect(done.items[0].doneAt == at(18, 11))
        #expect(done.toggling(id, now: at(18, 12)).items[0].doneAt == nil)
        #expect(list.items[0].doneAt == nil)  // the original list is untouched
    }

    @Test func removeDeletesOnlyThatTask() throws {
        let list = try TaskList().adding("A", now: at(18, 9)).adding("B", now: at(18, 9))
        #expect(list.removing(list.items[0].id).items.map(\.title) == ["B"])
    }

    @Test func todayShowsOpenTasksFromEarlierDaysAsCarriedOver() throws {
        let list = try TaskList()
            .adding("Old open", now: at(16, 9))
            .adding("Old done", now: at(16, 9))
            .adding("New", now: at(18, 9))
        let finished = list.toggling(list.items[1].id, now: at(16, 17))
        let today = finished.today(now: at(18, 12), calendar: calendar)
        #expect(today.map(\.item.title) == ["Old open", "New"])
        #expect(today[0].carriedFrom == calendar.startOfDay(for: at(16, 9)))
        #expect(today[1].carriedFrom == nil)
    }

    @Test func tasksDoneTodayStayVisibleAfterOpenOnes() throws {
        let list = try TaskList().adding("Done one", now: at(18, 8)).adding("Open one", now: at(18, 9))
        let today = list.toggling(list.items[0].id, now: at(18, 10)).today(now: at(18, 12), calendar: calendar)
        #expect(today.map(\.item.title) == ["Open one", "Done one"])
    }

    @Test func progressCountsTodaysList() throws {
        let list = try TaskList().adding("A", now: at(18, 8)).adding("B", now: at(18, 8))
        let p = list.toggling(list.items[0].id, now: at(18, 9)).progress(now: at(18, 12), calendar: calendar)
        #expect(p.done == 1)
        #expect(p.total == 2)
    }

    @Test func pruneForgetsTasksFinishedMoreThanAWeekAgo() throws {
        let list = try TaskList().adding("Ancient", now: at(1, 9)).adding("Recent", now: at(15, 9)).adding("Open", now: at(1, 9))
        let finished = list.toggling(list.items[0].id, now: at(2, 9)).toggling(list.items[1].id, now: at(15, 10))
        #expect(finished.pruned(now: at(18, 9), keepDoneFor: 7 * 86400).items.map(\.title) == ["Recent", "Open"])
    }

    @Test func roundTripsThroughJSON() throws {
        let list = try TaskList().adding("A", now: at(18, 9))
        let data = try JSONEncoder().encode(list)
        #expect(try JSONDecoder().decode(TaskList.self, from: data) == list)
    }
}
