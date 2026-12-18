import Foundation

public enum ChromeMediaParser {
    private struct Probe: Decodable {
        let playing: Bool
        let position: Double?
        let duration: Double?
        let title: String?
        let artist: String?
        let artwork: String?
    }

    /// Parses `MediaScripts.chromeRead` output into one entry per YouTube tab.
    public static func parse(_ raw: String) -> [ChromeMediaTab] {
        raw.components(separatedBy: MediaScripts.recordSeparator).compactMap(parseRecord)
    }

    private static func parseRecord(_ record: String) -> ChromeMediaTab? {
        let f = record.components(separatedBy: MediaScripts.fieldSeparator)
        guard f.count >= 5, let windowID = Int(f[0]), let tabID = Int(f[1]) else { return nil }
        let tab = ChromeTab(windowID: windowID, tabID: tabID)
        let fallbackTitle = cleanTitle(f[3])

        if let data = f[4].data(using: .utf8), let probe = try? JSONDecoder().decode(Probe.self, from: data) {
            let np = NowPlaying(
                title: probe.title.flatMap(NumberParsing.nonEmpty) ?? fallbackTitle,
                artist: probe.artist.flatMap(NumberParsing.nonEmpty) ?? "YouTube",
                artworkURL: probe.artwork.flatMap(NumberParsing.nonEmpty).flatMap(URL.init(string:)),
                isPlaying: probe.playing,
                position: probe.position,
                duration: probe.duration.flatMap { $0.isFinite ? $0 : nil },
                source: .youtube
            )
            return ChromeMediaTab(tab: tab, nowPlaying: np, hasScriptAccess: true)
        }
        // JavaScript blocked: all we know is the tab title, and not whether it is playing.
        let np = NowPlaying(title: fallbackTitle, artist: "YouTube", isPlaying: false, source: .youtube)
        return ChromeMediaTab(tab: tab, nowPlaying: np, hasScriptAccess: false)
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
