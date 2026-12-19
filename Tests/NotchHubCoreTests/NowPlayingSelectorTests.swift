import Testing
@testable import NotchHubCore

@Suite("Choosing which player to show")
struct NowPlayingSelectorTests {
    let spotify = MediaSourceID.spotifyApp
    let tabA = MediaSourceID.chromeTab(ChromeTab(windowID: 1, tabID: 1))
    let tabB = MediaSourceID.chromeTab(ChromeTab(windowID: 1, tabID: 2))

    func item(_ id: MediaSourceID, playing: Bool, title: String = "t") -> MediaCandidate {
        let source: PlaybackSource = id == .spotifyApp ? .spotify : .youtube
        return MediaCandidate(id: id, nowPlaying: NowPlaying(title: title, artist: "a", isPlaying: playing, source: source))
    }

    @Test func playingBeatsPaused() {
        let pick = NowPlayingSelector.pick([item(spotify, playing: false), item(tabA, playing: true)],
                                           pinned: nil, lastActive: spotify)
        #expect(pick?.id == tabA)
    }

    @Test func whenNothingPlaysKeepTheLastActiveSource() {
        let pick = NowPlayingSelector.pick([item(tabA, playing: false), item(spotify, playing: false)],
                                           pinned: nil, lastActive: spotify)
        #expect(pick?.id == spotify)
    }

    @Test func whenSeveralPlayPreferTheLastActiveOne() {
        let pick = NowPlayingSelector.pick([item(spotify, playing: true), item(tabA, playing: true)],
                                           pinned: nil, lastActive: tabA)
        #expect(pick?.id == tabA)
    }

    @Test func lastActiveIsPerTabNotPerKind() {
        let pick = NowPlayingSelector.pick([item(tabA, playing: true), item(tabB, playing: true)],
                                           pinned: nil, lastActive: tabB)
        #expect(pick?.id == tabB)
    }

    @Test func aPinnedSourceWinsEvenWhenPaused() {
        let pick = NowPlayingSelector.pick([item(spotify, playing: true), item(tabB, playing: false)],
                                           pinned: tabB, lastActive: spotify)
        #expect(pick?.id == tabB)
    }

    @Test func aPinThatIsGoneFallsBackToAuto() {
        let pick = NowPlayingSelector.pick([item(spotify, playing: true), item(tabA, playing: false)],
                                           pinned: tabB, lastActive: nil)
        #expect(pick?.id == spotify)
    }

    @Test func emptyGivesNil() {
        #expect(NowPlayingSelector.pick([], pinned: nil, lastActive: nil) == nil)
    }

    @Test func noHistoryTakesFirst() {
        #expect(NowPlayingSelector.pick([item(tabA, playing: false)], pinned: nil, lastActive: nil)?.id == tabA)
    }

    @Test func playingSourcesAreListedFirst() {
        let sorted = NowPlayingSelector.menuOrder([item(tabA, playing: false, title: "A"),
                                                  item(spotify, playing: false, title: "S"),
                                                  item(tabB, playing: true, title: "B")])
        #expect(sorted.map(\.nowPlaying.title) == ["B", "A", "S"])
    }
}
