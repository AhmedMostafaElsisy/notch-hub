import Foundation
import Testing
@testable import NotchHubCore

@Suite("Finding a join link")
struct MeetingLinksTests {
    @Test(arguments: [
        "https://meet.google.com/abc-defg-hij",
        "https://us02web.zoom.us/j/123456789?pwd=x",
        "https://zoom.us/j/1",
        "https://teams.microsoft.com/l/meetup-join/19%3a",
        "https://teams.live.com/meet/123",
    ])
    func acceptsKnownMeetingHosts(url: String) {
        #expect(MeetingLinks.isSafe(URL(string: url)!))
    }

    @Test(arguments: [
        "http://meet.google.com/abc",             // not https
        "https://evil.com/?meet.google.com",      // host is not the meeting host
        "https://meet.google.com.evil.com/x",     // lookalike suffix
        "https://user@meet.google.com/x",         // credentials in URL
        "https://meet.google.com:8443/x",         // odd port
        "https://notzoom.us/j/1",                 // not a zoom.us subdomain
    ])
    func rejectsUnsafeLinks(url: String) {
        #expect(!MeetingLinks.isSafe(URL(string: url)!))
    }

    @Test func prefersTheUrlFieldThenLocationThenNotes() {
        let url = MeetingLinks.find(
            url: nil,
            location: "Room 4",
            notes: "Join: https://meet.google.com/aaa-bbbb-ccc\nor https://zoom.us/j/2"
        )
        #expect(url?.absoluteString == "https://meet.google.com/aaa-bbbb-ccc")
    }

    @Test func urlFieldWins() {
        let url = MeetingLinks.find(url: URL(string: "https://zoom.us/j/9"), location: nil,
                                    notes: "https://meet.google.com/x")
        #expect(url?.host == "zoom.us")
    }

    @Test func skipsUnsafeLinksInText() {
        let url = MeetingLinks.find(url: URL(string: "https://evil.com"), location: nil,
                                    notes: "https://evil.com/?meet.google.com then https://meet.google.com/ok-ok-ok")
        #expect(url?.absoluteString == "https://meet.google.com/ok-ok-ok")
    }

    @Test func noLinkGivesNil() {
        #expect(MeetingLinks.find(url: nil, location: "Office", notes: "Bring snacks") == nil)
    }
}
