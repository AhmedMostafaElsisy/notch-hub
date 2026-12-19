import Testing
@testable import NotchHubCore

@Suite("How often to check the players")
struct MediaPollTests {
    @Test func fastWhileThePanelIsOpen() {
        #expect(MediaPoll.interval(panelOpen: true, playing: false) == 2)
        #expect(MediaPoll.interval(panelOpen: true, playing: true) == 2)
    }

    @Test func slowerWhenClosed() {
        #expect(MediaPoll.interval(panelOpen: false, playing: true) == 5)
        #expect(MediaPoll.interval(panelOpen: false, playing: false) == 10)
    }

    @Test func chromeIsAskedForAWindowsURLsInOneRequest() {
        #expect(MediaScripts.chromeRead.contains("URL of every tab of w"))
        #expect(!MediaScripts.chromeRead.contains("repeat with t in tabs of w"))
    }
}
