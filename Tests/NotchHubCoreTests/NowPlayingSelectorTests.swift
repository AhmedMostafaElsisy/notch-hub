import Testing
@testable import NotchHubCore

@Suite("Choosing which player to show")
struct NowPlayingSelectorTests {
    func item(_ source: PlaybackSource, playing: Bool, title: String = "t") -> NowPlaying {
        NowPlaying(title: title, artist: "a", isPlaying: playing, source: source)
    }

    @Test func playingBeatsPaused() {
        let pick = NowPlayingSelector.pick([item(.spotify, playing: false), item(.youtube, playing: true)],
                                           lastActive: .spotify)
        #expect(pick?.source == .youtube)
    }

    @Test func whenNothingPlaysKeepTheLastActiveSource() {
        let pick = NowPlayingSelector.pick([item(.youtube, playing: false), item(.spotify, playing: false)],
                                           lastActive: .spotify)
        #expect(pick?.source == .spotify)
    }

    @Test func whenBothPlayPreferTheLastActiveSource() {
        let pick = NowPlayingSelector.pick([item(.spotify, playing: true), item(.youtube, playing: true)],
                                           lastActive: .youtube)
        #expect(pick?.source == .youtube)
    }

    @Test func emptyGivesNil() {
        #expect(NowPlayingSelector.pick([], lastActive: nil) == nil)
    }

    @Test func noHistoryTakesFirst() {
        #expect(NowPlayingSelector.pick([item(.youtube, playing: false)], lastActive: nil)?.source == .youtube)
    }
}
