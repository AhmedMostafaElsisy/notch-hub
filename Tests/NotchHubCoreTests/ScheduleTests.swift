import Foundation
import Testing
@testable import NotchHubCore

@Suite("Background schedules")
struct ScheduleTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func systemStatsSlowDownWhenHidden() {
        #expect(Schedules.systemSample(visible: true) == 2)
        #expect(Schedules.systemSample(visible: false) == 15)
    }

    @Test func githubPollsLessWhenClosed() {
        #expect(Schedules.githubPoll(panelOpen: true) == 60)
        #expect(Schedules.githubPoll(panelOpen: false) == 180)
    }

    @Test func meetingCheckIsFastOnlyNearACall() {
        let far = meeting("far", startsIn: 3600, now: now)
        // Far away: sleep until shortly before the countdown (and its jingle lead) would start, at most 30 s.
        #expect(Countdown.nextCheck(events: [far], now: now, lead: 10) == 30)
        let close = meeting("close", startsIn: Countdown.window + 15, now: now)
        #expect(Countdown.nextCheck(events: [close], now: now, lead: 10) == 4)
        let inWindow = meeting("soon", startsIn: 120, now: now)
        #expect(Countdown.nextCheck(events: [inWindow], now: now, lead: 10) == 0.5)
        let live = meeting("live", startsIn: -30, now: now)
        #expect(Countdown.nextCheck(events: [live], now: now, lead: 10) == 0.5)
        #expect(Countdown.nextCheck(events: [], now: now, lead: 10) == 30)
    }

    @Test func meetingsWithoutLinksDoNotWakeTheTicker() {
        let inPerson = meeting("lunch", startsIn: 60, now: now, link: false)
        #expect(Countdown.nextCheck(events: [inPerson], now: now, lead: 10) == 30)
    }

    @Test func countdownSecondsAreWholeSeconds() {
        let e = meeting("e", startsIn: 299.4, now: now)
        #expect(Countdown.phase(events: [e], now: now) == .countdown(e, seconds: 300))
    }
}
