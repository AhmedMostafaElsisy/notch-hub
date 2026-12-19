import Foundation
import Testing
@testable import NotchHubCore

@Suite("Closed notch hints")
struct CollapsedHintsTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    private func track(_ title: String, _ artist: String = "A", playing: Bool = true) -> NowPlaying {
        NowPlaying(title: title, artist: artist, isPlaying: playing, source: .spotify)
    }

    @Test func newTrackWhenTitleOrArtistChanges() {
        #expect(CollapsedHints.isNewTrack(from: track("One"), to: track("Two")))
        #expect(CollapsedHints.isNewTrack(from: track("One", "A"), to: track("One", "B")))
        #expect(CollapsedHints.isNewTrack(from: nil, to: track("One")))
    }

    @Test func notNewForPauseOrProgress() {
        #expect(!CollapsedHints.isNewTrack(from: track("One"), to: track("One", playing: false)))
        #expect(!CollapsedHints.isNewTrack(from: track("One"), to: nil))
        // A paused new track does not announce itself.
        #expect(!CollapsedHints.isNewTrack(from: track("One"), to: track("Two", playing: false)))
    }

    @Test func nextMeetingOnlyLaterToday() {
        // 1_800_000_000 is 08:00 UTC.
        let soon = meeting("standup", startsIn: 2 * 3600, now: now)
        let tomorrow = meeting("retro", startsIn: 20 * 3600, now: now)
        #expect(CollapsedHints.nextMeeting(events: [soon, tomorrow], phase: .upcoming(soon), now: now, calendar: cal) == soon)
        #expect(CollapsedHints.nextMeeting(events: [tomorrow], phase: .upcoming(tomorrow), now: now, calendar: cal) == nil)
        #expect(CollapsedHints.nextMeeting(events: [], phase: .idle, now: now, calendar: cal) == nil)
        // During the countdown the countdown itself shows instead.
        #expect(CollapsedHints.nextMeeting(events: [soon], phase: .countdown(soon, seconds: 60), now: now, calendar: cal) == nil)
    }

    @Test func meetingsWithoutACallLinkCountToo() {
        let inPerson = meeting("lunch", startsIn: 3600, now: now, link: false)
        let call = meeting("all hands", startsIn: 4 * 3600, now: now)
        #expect(CollapsedHints.nextMeeting(events: [call, inPerson], phase: .upcoming(call), now: now, calendar: cal) == inPerson)
        #expect(CollapsedHints.nextMeeting(events: [inPerson], phase: .idle, now: now, calendar: cal) == inPerson)
    }

    @Test func skipsStartedAndAllDayEvents() {
        let started = meeting("started", startsIn: -600, now: now, link: false)
        let allDay = meeting("holiday", startsIn: 60, now: now, link: false, allDay: true)
        let later = meeting("later", startsIn: 2 * 3600, now: now, link: false)
        #expect(CollapsedHints.nextMeeting(events: [started, allDay, later], phase: .idle, now: now, calendar: cal) == later)
    }
}
