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
        #expect(CollapsedHints.nextMeeting(phase: .upcoming(soon), now: now, calendar: cal) == soon)
        #expect(CollapsedHints.nextMeeting(phase: .upcoming(tomorrow), now: now, calendar: cal) == nil)
        #expect(CollapsedHints.nextMeeting(phase: .idle, now: now, calendar: cal) == nil)
        // During the countdown the countdown itself shows instead.
        #expect(CollapsedHints.nextMeeting(phase: .countdown(soon, seconds: 60), now: now, calendar: cal) == nil)
    }
}
