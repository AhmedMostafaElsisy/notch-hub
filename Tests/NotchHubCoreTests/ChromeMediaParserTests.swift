import Testing
@testable import NotchHubCore

@Suite("Chrome / YouTube AppleScript output")
struct ChromeMediaParserTests {
    let f = MediaScripts.fieldSeparator
    let r = MediaScripts.recordSeparator

    @Test func parsesJavaScriptRecord() throws {
        let json = #"{"playing":true,"position":30,"duration":240,"title":"Lofi","artist":"Chill","artwork":"https://i.ytimg.com/x.jpg"}"#
        let raw = ["1", "42", "https://www.youtube.com/watch?v=x", "Lofi - YouTube", json].joined(separator: f)
        let tabs = ChromeMediaParser.parse(raw)
        let np = try #require(tabs.first)
        #expect(tabs.count == 1)
        #expect(np.nowPlaying.title == "Lofi")
        #expect(np.nowPlaying.artist == "Chill")
        #expect(np.nowPlaying.isPlaying)
        #expect(np.nowPlaying.duration == 240)
        #expect(np.nowPlaying.source == .youtube)
        #expect(np.tab == ChromeTab(windowID: 1, tabID: 42))
        #expect(np.hasScriptAccess)
    }

    @Test func fallsBackToTabTitleWhenJavaScriptIsBlocked() throws {
        let raw = ["1", "7", "https://www.youtube.com/watch?v=y", "(3) My Song - YouTube", ""].joined(separator: f)
        let np = try #require(ChromeMediaParser.parse(raw).first)
        #expect(np.nowPlaying.title == "My Song")
        #expect(np.nowPlaying.artist == "YouTube")
        #expect(!np.hasScriptAccess)
    }

    @Test func youtubeMusicTitleIsCleanedToo() throws {
        let raw = ["2", "9", "https://music.youtube.com/watch?v=z", "Track - YouTube Music", ""].joined(separator: f)
        #expect(try #require(ChromeMediaParser.parse(raw).first).nowPlaying.title == "Track")
    }

    @Test func parsesSeveralTabs() {
        let a = ["1", "1", "https://www.youtube.com/watch?v=a", "A - YouTube", ""].joined(separator: f)
        let b = ["1", "2", "https://www.youtube.com/watch?v=b", "B - YouTube", ""].joined(separator: f)
        #expect(ChromeMediaParser.parse(a + r + b).map(\.nowPlaying.title) == ["A", "B"])
    }

    @Test func skipsMalformedRecordsAndEmptyInput() {
        #expect(ChromeMediaParser.parse("").isEmpty)
        #expect(ChromeMediaParser.parse("x\u{1F}y").isEmpty)
    }

    @Test func badJsonFallsBackToTitle() throws {
        let raw = ["1", "3", "https://www.youtube.com/watch?v=c", "C - YouTube", "{not json"].joined(separator: f)
        let np = try #require(ChromeMediaParser.parse(raw).first)
        #expect(np.nowPlaying.title == "C")
        #expect(!np.hasScriptAccess)
    }
}

@Suite("Spotify in Chrome")
struct SpotifyWebParserTests {
    let f = MediaScripts.fieldSeparator

    @Test func spotifyWebTabIsItsOwnSource() throws {
        let json = #"{"playing":true,"positionText":"1:05","durationText":"3:30","title":"Song","artist":"Band","artwork":"https://i.scdn.co/image/x"}"#
        let raw = ["1", "5", "https://open.spotify.com/album/x", "Song • Band", json].joined(separator: f)
        let tab = try #require(ChromeMediaParser.parse(raw).first)
        #expect(tab.nowPlaying.source == .spotifyWeb)
        #expect(tab.nowPlaying.title == "Song")
        #expect(tab.nowPlaying.artist == "Band")
        #expect(tab.nowPlaying.isPlaying)
        #expect(tab.nowPlaying.position == 65)
        #expect(tab.nowPlaying.duration == 210)
    }

    @Test func blockedSpotifyWebUsesTheTabTitle() throws {
        let raw = ["1", "6", "https://open.spotify.com/", "Song • Band", ""].joined(separator: f)
        let tab = try #require(ChromeMediaParser.parse(raw).first)
        #expect(tab.nowPlaying.source == .spotifyWeb)
        #expect(tab.nowPlaying.title == "Song")
        #expect(tab.nowPlaying.artist == "Band")
    }

    @Test func clockTextToSeconds() {
        #expect(ChromeMediaParser.clockSeconds("0:42") == 42)
        #expect(ChromeMediaParser.clockSeconds("1:02:03") == 3723)
        #expect(ChromeMediaParser.clockSeconds("-0:10") == nil)
        #expect(ChromeMediaParser.clockSeconds("abc") == nil)
        #expect(ChromeMediaParser.clockSeconds("") == nil)
    }

    @Test func spotifyWebControls() {
        let tab = ChromeTab(windowID: 1, tabID: 2)
        #expect(MediaScripts.chromeCommand(.playPause, tab: tab, source: .spotifyWeb).contains("control-button-playpause"))
        #expect(MediaScripts.chromeCommand(.next, tab: tab, source: .spotifyWeb).contains("control-button-skip-forward"))
        #expect(MediaScripts.chromeCommand(.previous, tab: tab, source: .spotifyWeb).contains("control-button-skip-back"))
        #expect(PlaybackSource.spotifyWeb.supports(.playPause))
        #expect(!PlaybackSource.spotifyWeb.supports(.seek(1)))
        #expect(!PlaybackSource.spotifyWeb.supports(.like))
    }

    @Test func readScriptLooksAtSpotifyTabsToo() {
        #expect(MediaScripts.chromeRead.contains("open.spotify.com"))
    }
}
