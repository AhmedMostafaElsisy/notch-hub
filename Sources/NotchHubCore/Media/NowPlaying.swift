import Foundation

/// Where the current track comes from.
public enum PlaybackSource: String, Sendable, CaseIterable {
    case spotify
    case youtube

    public var displayName: String {
        switch self {
        case .spotify: return "Spotify"
        case .youtube: return "YouTube"
        }
    }

    /// Spotify's AppleScript can seek and shuffle but not like; YouTube can seek and like.
    public func supports(_ command: MediaCommand) -> Bool {
        switch (self, command) {
        case (_, .playPause), (_, .next), (_, .previous), (_, .seek): return true
        case (.spotify, .toggleShuffle), (.youtube, .like): return true
        case (.spotify, .like), (.youtube, .toggleShuffle): return false
        }
    }
}

/// A snapshot of one player's current track. Immutable: a new value per poll.
public struct NowPlaying: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String?
    public let artworkURL: URL?
    public let isPlaying: Bool
    public let position: TimeInterval?
    public let duration: TimeInterval?
    public let source: PlaybackSource
    /// Spotify's shuffle switch; nil when unknown.
    public let shuffling: Bool?

    public init(title: String, artist: String, album: String? = nil, artworkURL: URL? = nil,
                isPlaying: Bool, position: TimeInterval? = nil, duration: TimeInterval? = nil,
                source: PlaybackSource, shuffling: Bool? = nil) {
        self.shuffling = shuffling
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.isPlaying = isPlaying
        self.position = position
        self.duration = duration
        self.source = source
    }

    /// Playback progress from 0 to 1, or nil when it is unknown.
    public var progress: Double? {
        guard let position, let duration, duration > 0 else { return nil }
        return min(max(position / duration, 0), 1)
    }
}

public enum MediaCommand: Equatable, Sendable {
    case playPause, next, previous
    case seek(TimeInterval)
    case toggleShuffle
    case like
}

/// A Chrome tab, addressed by the ids AppleScript gives it.
public struct ChromeTab: Equatable, Sendable {
    public let windowID: Int
    public let tabID: Int
    public init(windowID: Int, tabID: Int) {
        self.windowID = windowID
        self.tabID = tabID
    }
}

/// A YouTube tab found in Chrome, with what we could read from it.
public struct ChromeMediaTab: Equatable, Sendable {
    public let tab: ChromeTab
    public let nowPlaying: NowPlaying
    /// False when Chrome's "Allow JavaScript from Apple Events" is off: we only have the tab title.
    public let hasScriptAccess: Bool
}

enum NumberParsing {
    /// AppleScript formats reals with the user's locale, so "12,5" can appear.
    static func double(_ text: String) -> Double? {
        Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
    }

    static func nonEmpty(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
