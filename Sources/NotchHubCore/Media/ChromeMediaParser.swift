import Foundation

public enum ChromeMediaParser {
    private struct Probe: Decodable {
        let playing: Bool
        let position: Double?
        let duration: Double?
        /// The Spotify web player only shows its times as text, like "1:05".
        let positionText: String?
        let durationText: String?
        let title: String?
        let artist: String?
        let artwork: String?
    }

    /// Parses `MediaScripts.chromeRead` output into one entry per YouTube or Spotify Web tab.
    public static func parse(_ raw: String) -> [ChromeMediaTab] {
        raw.components(separatedBy: MediaScripts.recordSeparator).compactMap(parseRecord)
    }

    private static func parseRecord(_ record: String) -> ChromeMediaTab? {
        let f = record.components(separatedBy: MediaScripts.fieldSeparator)
        guard f.count >= 5, let windowID = Int(f[0]), let tabID = Int(f[1]) else { return nil }
        let tab = ChromeTab(windowID: windowID, tabID: tabID)
        let source: PlaybackSource = isSpotifyWeb(f[2]) ? .spotifyWeb : .youtube
        let fallback = source == .spotifyWeb ? spotifyTitle(f[3]) : (title: cleanTitle(f[3]), artist: "YouTube")

        if let data = f[4].data(using: .utf8), let probe = try? JSONDecoder().decode(Probe.self, from: data) {
            let np = NowPlaying(
                title: probe.title.flatMap(NumberParsing.nonEmpty) ?? fallback.title,
                artist: probe.artist.flatMap(NumberParsing.nonEmpty) ?? fallback.artist,
                artworkURL: probe.artwork.flatMap(NumberParsing.nonEmpty).flatMap(URL.init(string:)),
                isPlaying: probe.playing,
                position: probe.position ?? probe.positionText.flatMap(clockSeconds),
                duration: (probe.duration ?? probe.durationText.flatMap(clockSeconds)).flatMap { $0.isFinite ? $0 : nil },
                source: source
            )
            return ChromeMediaTab(tab: tab, nowPlaying: np, hasScriptAccess: true)
        }
        // JavaScript blocked: all we know is the tab title, and not whether it is playing.
        let np = NowPlaying(title: fallback.title, artist: fallback.artist, isPlaying: false, source: source)
        return ChromeMediaTab(tab: tab, nowPlaying: np, hasScriptAccess: false)
    }

    static func isSpotifyWeb(_ url: String) -> Bool {
        URL(string: url)?.host == "open.spotify.com"
    }

    /// "Song • Artist" while playing; "Spotify – Web Player" otherwise.
    static func spotifyTitle(_ title: String) -> (title: String, artist: String) {
        let parts = title.components(separatedBy: " • ")
        guard parts.count >= 2, let song = NumberParsing.nonEmpty(parts[0]) else { return ("Spotify", "Spotify Web") }
        return (song, NumberParsing.nonEmpty(parts.dropFirst().joined(separator: " • ")) ?? "Spotify Web")
    }

    /// "1:05" → 65, "1:02:03" → 3723; nil for anything else.
    static func clockSeconds(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        let numbers = parts.compactMap { part -> Int? in
            guard !part.isEmpty, part.allSatisfy(\.isASCII), part.allSatisfy(\.isNumber) else { return nil }
            return Int(part)
        }
        guard numbers.count == parts.count else { return nil }
        return Double(numbers.reduce(0) { $0 * 60 + $1 })
    }

    /// "(3) My Song - YouTube" → "My Song"
    static func cleanTitle(_ title: String) -> String {
        var t = title.trimmingCharacters(in: .whitespaces)
        if let range = t.range(of: #"^\(\d+\)\s*"#, options: .regularExpression) {
            t.removeSubrange(range)
        }
        for suffix in [" - YouTube Music", " - YouTube"] where t.hasSuffix(suffix) {
            t = String(t.dropLast(suffix.count))
            break
        }
        return t
    }
}
