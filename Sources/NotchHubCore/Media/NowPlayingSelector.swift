import Foundation

public enum NowPlayingSelector {
    /// Picks the one player to show: a playing one beats a paused one; ties go to the
    /// source that was last active, so the panel does not flip between players.
    public static func pick(_ candidates: [NowPlaying], lastActive: PlaybackSource?) -> NowPlaying? {
        let playing = candidates.filter(\.isPlaying)
        let pool = playing.isEmpty ? candidates : playing
        return pool.first { $0.source == lastActive } ?? pool.first
    }
}
