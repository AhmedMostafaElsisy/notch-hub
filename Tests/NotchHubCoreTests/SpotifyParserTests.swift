import Testing
@testable import NotchHubCore

@Suite("Spotify AppleScript output")
struct SpotifyParserTests {
    let sep = MediaScripts.fieldSeparator

    @Test func parsesPlayingTrack() throws {
        let raw = ["playing", "Song", "Artist", "Album", "https://i.scdn.co/image/abc", "12.5", "200000"]
            .joined(separator: sep)
        let np = try #require(SpotifyParser.parse(raw))
        #expect(np.title == "Song")
        #expect(np.artist == "Artist")
        #expect(np.album == "Album")
        #expect(np.artworkURL?.absoluteString == "https://i.scdn.co/image/abc")
        #expect(np.isPlaying)
        #expect(np.position == 12.5)
        #expect(np.duration == 200)
        #expect(np.source == .spotify)
    }

    @Test func pausedTrackIsNotPlaying() throws {
        let raw = ["paused", "Song", "Artist", "", "", "0", "1000"].joined(separator: sep)
        let np = try #require(SpotifyParser.parse(raw))
        #expect(!np.isPlaying)
        #expect(np.album == nil)
        #expect(np.artworkURL == nil)
    }

    @Test func acceptsCommaDecimalFromNonEnglishLocales() throws {
        let raw = ["playing", "S", "A", "B", "", "12,75", "1000"].joined(separator: sep)
        #expect(try #require(SpotifyParser.parse(raw)).position == 12.75)
    }

    @Test(arguments: ["", "stopped", "garbage", "playing\u{1F}only-two"])
    func rejectsEmptyStoppedOrMalformed(raw: String) {
        #expect(SpotifyParser.parse(raw) == nil)
    }
}
