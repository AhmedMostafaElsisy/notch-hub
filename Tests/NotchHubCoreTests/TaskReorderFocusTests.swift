import Foundation
import Testing
@testable import NotchHubCore

@Suite("Task reorder")
struct TaskReorderTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let ids = (0..<4).map { _ in UUID() }

    private func list() throws -> TaskList {
        var l = TaskList()
        for (i, id) in ids.enumerated() { l = try l.adding("T\(i)", now: now, id: id) }
        return l
    }

    @Test func movesOntoATargetsPlace() throws {
        let moved = try list().moving(ids[3], onto: ids[0])
        #expect(moved.items.map(\.title) == ["T3", "T0", "T1", "T2"])
        let down = try list().moving(ids[0], onto: ids[2])
        #expect(down.items.map(\.title) == ["T1", "T2", "T0", "T3"])
    }

    @Test func unknownIdsChangeNothing() throws {
        let l = try list()
        #expect(l.moving(UUID(), onto: ids[0]) == l)
        #expect(l.moving(ids[0], onto: UUID()) == l)
        #expect(l.moving(ids[1], onto: ids[1]) == l)
    }
}

@Suite("Focus timer")
struct FocusTimerTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func countsDownAndFinishes() {
        let f = FocusSession(minutes: 25, task: "Write README", startedAt: now)
        #expect(f.remaining(at: now.addingTimeInterval(60)) == 24 * 60)
        #expect(!f.isFinished(at: now.addingTimeInterval(24 * 60)))
        #expect(f.isFinished(at: now.addingTimeInterval(25 * 60)))
        #expect(f.remaining(at: now.addingTimeInterval(30 * 60)) == 0)
        #expect(abs(f.progress(at: now.addingTimeInterval(12.5 * 60)) - 0.5) < 0.0001)
    }

    @Test func minutesAreClamped() {
        #expect(FocusSession(minutes: 0, task: nil, startedAt: now).duration == 60)
        #expect(FocusSession(minutes: 999, task: nil, startedAt: now).duration == 180 * 60)
    }
}
