import Foundation
import Testing
@testable import NotchHubCore

func meeting(_ id: String, startsIn seconds: TimeInterval, now: Date, minutes: Double = 30,
             link: Bool = true, allDay: Bool = false) -> MeetingEvent {
    let start = now.addingTimeInterval(seconds)
    return MeetingEvent(id: id, title: id, start: start, end: start.addingTimeInterval(minutes * 60),
                        isAllDay: allDay, joinURL: link ? URL(string: "https://meet.google.com/x") : nil)
}

@Suite("Countdown phase")
struct CountdownTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func idleWithNoEvents() {
        #expect(Countdown.phase(events: [], now: now) == .idle)
    }

    @Test func farMeetingIsUpcoming() {
        let e = meeting("a", startsIn: 3600, now: now)
        #expect(Countdown.phase(events: [e], now: now) == .upcoming(e))
    }

    @Test func withinTenMinutesCountsDown() {
        let e = meeting("a", startsIn: 300, now: now)
        #expect(Countdown.phase(events: [e], now: now) == .countdown(e, seconds: 300))
    }

    @Test func lastTenSecondsAreUrgent() {
        let e = meeting("a", startsIn: 7, now: now)
        #expect(Countdown.phase(events: [e], now: now) == .urgent(e, seconds: 7))
    }

    @Test func liveForTwoMinutesAfterStart() {
        let e = meeting("a", startsIn: -60, now: now)
        #expect(Countdown.phase(events: [e], now: now) == .live(e))
        let old = meeting("b", startsIn: -121, now: now)
        #expect(Countdown.phase(events: [old], now: now) == .idle)
    }

    @Test func meetingsWithoutALinkOrAllDayAreIgnored() {
        let noLink = meeting("a", startsIn: 60, now: now, link: false)
        let allDay = meeting("b", startsIn: 30, now: now, allDay: true)
        #expect(Countdown.phase(events: [noLink, allDay], now: now) == .idle)
    }

    @Test func aSoonMeetingBeatsOneThatIsAlreadyLive() {
        let live = meeting("live", startsIn: -30, now: now)
        let soon = meeting("soon", startsIn: 20, now: now)
        #expect(Countdown.phase(events: [live, soon], now: now) == .countdown(soon, seconds: 20))
    }

    @Test func liveBeatsAFarMeeting() {
        let live = meeting("live", startsIn: -30, now: now)
        let far = meeting("far", startsIn: 900, now: now)
        #expect(Countdown.phase(events: [far, live], now: now) == .live(live))
    }

    @Test(arguments: [(0.0, "0:00"), (9.9, "0:09"), (65, "1:05"), (600, "10:00"), (-5, "0:00")])
    func formatsMinutesAndSeconds(seconds: Double, text: String) {
        #expect(Countdown.format(seconds) == text)
    }
}

@Suite("Jingle timing")
struct JingleTimingTests {
    @Test func startsSoItEndsAtMeetingStart() {
        // 16.8 s jingle, meeting in 16.8 s: start from the beginning.
        #expect(JingleTiming.startOffset(secondsUntil: 16.8, duration: 16.8) == 0)
    }

    @Test func lateTickSkipsAheadToStillEndOnTime() {
        let offset = JingleTiming.startOffset(secondsUntil: 16.0, duration: 16.8)
        #expect(abs((offset ?? -1) - 0.8) < 0.0001)
    }

    @Test func tooEarlyOrAlreadyStartedDoesNotPlay() {
        #expect(JingleTiming.startOffset(secondsUntil: 20, duration: 16.8) == nil)
        #expect(JingleTiming.startOffset(secondsUntil: 0, duration: 16.8) == nil)
        #expect(JingleTiming.startOffset(secondsUntil: 5, duration: 0) == nil)
    }
}
