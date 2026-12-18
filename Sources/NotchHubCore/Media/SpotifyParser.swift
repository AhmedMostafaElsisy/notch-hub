import Foundation

public enum SpotifyParser {
    /// Parses `MediaScripts.spotifyRead` output. Nil when Spotify is closed, stopped, or the output is malformed.
    public static func parse(_ raw: String) -> NowPlaying? {
        let fields = raw.components(separatedBy: MediaScripts.fieldSeparator)
        guard fields.count >= 7, let title = NumberParsing.nonEmpty(fields[1]) else { return nil }
        let durationMs = NumberParsing.double(fields[6])
        return NowPlaying(
            title: title,
            artist: fields[2],
            album: NumberParsing.nonEmpty(fields[3]),
            artworkURL: NumberParsing.nonEmpty(fields[4]).flatMap(URL.init(string:)),
            isPlaying: fields[0] == "playing",
            position: NumberParsing.double(fields[5]),
            duration: durationMs.map { $0 / 1000 },
            source: .spotify,
            shuffling: fields.count > 7 ? fields[7].trimmingCharacters(in: .whitespacesAndNewlines) == "true" : nil
        )
    }
}
