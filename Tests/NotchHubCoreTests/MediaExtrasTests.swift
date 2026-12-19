import Foundation
import Testing
@testable import NotchHubCore

@Suite("Media extras")
struct MediaExtrasTests {
    let tab = ChromeTab(windowID: 1, tabID: 2)

    @Test func spotifySeekUsesDotDecimal() {
        #expect(MediaScripts.spotifyCommand(.seek(42.5)).hasSuffix("to set player position to 42.5"))
        #expect(MediaScripts.spotifyCommand(.seek(-3)).hasSuffix("to set player position to 0.0"))
    }

    @Test func spotifyShuffleToggles() {
        #expect(MediaScripts.spotifyCommand(.toggleShuffle).contains("set shuffling to not shuffling"))
    }

    @Test func youtubeSeekAndLike() {
        #expect(MediaScripts.chromeCommand(.seek(90), tab: tab).contains("v.currentTime=90.0"))
        #expect(MediaScripts.chromeCommand(.like, tab: tab).contains("like"))
    }

    @Test func spotifyReadsShuffle() throws {
        let fs = MediaScripts.fieldSeparator
        let raw = ["playing", "Song", "Artist", "Album", "", "10", "200000", "true"].joined(separator: fs)
        #expect(try #require(SpotifyParser.parse(raw)).shuffling == true)
        let old = ["playing", "Song", "Artist", "Album", "", "10", "200000"].joined(separator: fs)
        #expect(try #require(SpotifyParser.parse(old)).shuffling == nil)
    }

    @Test func whatEachPlayerSupports() {
        #expect(PlaybackSource.spotify.supports(.toggleShuffle))
        #expect(!PlaybackSource.spotify.supports(.like))
        #expect(PlaybackSource.youtube.supports(.like))
        #expect(!PlaybackSource.youtube.supports(.toggleShuffle))
        #expect(PlaybackSource.youtube.supports(.seek(1)))
    }
}

@Suite("Artwork tint")
struct ArtworkTintTests {
    @Test func darkColoursAreLiftedToBeVisible() throws {
        let t = try #require(ArtworkTint.forDarkBackground(red: 0.05, green: 0.02, blue: 0.1))
        #expect(t.brightness >= 0.55)
    }

    @Test func greysGetNoTint() {
        #expect(ArtworkTint.forDarkBackground(red: 0.5, green: 0.5, blue: 0.5) == nil)
    }

    @Test func brightColoursKeepTheirHue() throws {
        let t = try #require(ArtworkTint.forDarkBackground(red: 0.9, green: 0.2, blue: 0.2))
        #expect(t.red > t.green && t.red > t.blue)
    }
}

@Suite("Day timeline")
struct DayTimelineTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    func at(_ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: h, minute: m))!
    }
    func event(_ id: String, _ from: Date, _ to: Date, allDay: Bool = false) -> MeetingEvent {
        MeetingEvent(id: id, title: id, start: from, end: to, isAllDay: allDay)
    }

    @Test func defaultWindowIsNineToSix() {
        let t = DayTimeline(events: [], day: at(12), calendar: cal)
        #expect(t.startHour == 9 && t.endHour == 18)
    }

    @Test func windowStretchesToFitEarlyAndLateEvents() {
        let t = DayTimeline(events: [event("a", at(7, 30), at(8)), event("b", at(19), at(20, 15))], day: at(12), calendar: cal)
        #expect(t.startHour == 7 && t.endHour == 21)
    }

    @Test func blocksAreFractionsOfTheWindow() throws {
        let t = DayTimeline(events: [event("a", at(9), at(10)), event("x", at(0), at(23, 59), allDay: true)],
                            day: at(12), calendar: cal)
        let block = try #require(t.blocks.first)
        #expect(t.blocks.count == 1)  // all-day events are not blocks
        #expect(abs(block.start - 0) < 0.001)
        #expect(abs(block.end - 1.0 / 9.0) < 0.001)
    }

    @Test func showsAMeetingThatStartedYesterday() throws {
        let yesterday = cal.date(byAdding: .day, value: -1, to: at(23))!
        let t = DayTimeline(events: [event("late", yesterday, at(1))], day: at(12), calendar: cal)
        let block = try #require(t.blocks.first)
        #expect(t.startHour == 0)
        #expect(block.start == 0)
    }

    @Test func hoursFollowTheClockOnDaylightSavingDays() {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        // 29 March 2026: clocks jump from 02:00 to 03:00.
        let day = berlin.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12))!
        let nine = berlin.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 9))!
        let t = DayTimeline(events: [], day: day, calendar: berlin)
        #expect(t.position(of: nine) == 0)
    }

    @Test func nowMarkerOnlyInsideTheWindow() {
        let t = DayTimeline(events: [], day: at(12), calendar: cal)
        #expect(abs((t.position(of: at(13, 30)) ?? -1) - 0.5) < 0.001)
        #expect(t.position(of: at(20)) == nil)
    }
}

@Suite("Day status")
struct DayStatusTests {
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }
    func at(_ h: Int, _ m: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: h, minute: m))!
    }
    func event(_ id: String, _ from: Date, _ to: Date) -> MeetingEvent {
        MeetingEvent(id: id, title: id, start: from, end: to)
    }

    @Test func freeUntilTheNextMeeting() {
        let t = DayTimeline(events: [event("Standup", at(16, 40), at(17))], day: at(12), calendar: cal)
        #expect(t.status(at: at(15, 20)) == .freeUntil(t.meetings[0], minutes: 80))
    }

    @Test func inAMeeting() {
        let t = DayTimeline(events: [event("Review", at(10), at(11))], day: at(12), calendar: cal)
        #expect(t.status(at: at(10, 15)) == .inMeeting(t.meetings[0]))
    }

    @Test func doneOrEmpty() {
        let t = DayTimeline(events: [event("A", at(9), at(10)), event("B", at(11), at(12))], day: at(12), calendar: cal)
        #expect(t.status(at: at(15)) == .doneForToday(count: 2))
        #expect(DayTimeline(events: [], day: at(12), calendar: cal).status(at: at(15)) == .noMeetings)
    }

    @Test func busyMinutesLeft() {
        let t = DayTimeline(events: [event("A", at(9), at(10)), event("B", at(16), at(17, 30))], day: at(12), calendar: cal)
        #expect(t.busyMinutesLeft(at: at(12)) == 90)
        #expect(t.busyMinutesLeft(at: at(16, 30)) == 60)
    }

    @Test func durationText() {
        #expect(DayTimeline.durationText(minutes: 45) == "45 m")
        #expect(DayTimeline.durationText(minutes: 80) == "1 h 20 m")
        #expect(DayTimeline.durationText(minutes: 120) == "2 h")
    }
}
