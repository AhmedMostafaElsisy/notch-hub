import Foundation

public enum NowPlayingSelector {
    /// Picks the one player to show. A source the user pinned wins while it exists. Otherwise a
    /// playing one beats a paused one, and ties go to the source that was last active, so the
    /// panel does not flip between players or between YouTube tabs.
    public static func pick(_ candidates: [MediaCandidate], pinned: MediaSourceID?,
                            lastActive: MediaSourceID?) -> MediaCandidate? {
        if let pinned, let match = candidates.first(where: { $0.id == pinned }) { return match }
        let playing = candidates.filter(\.nowPlaying.isPlaying)
        let pool = playing.isEmpty ? candidates : playing
        return pool.first { $0.id == lastActive } ?? pool.first
    }

    /// The order for the source menu: playing first, otherwise as found.
    public static func menuOrder(_ candidates: [MediaCandidate]) -> [MediaCandidate] {
        candidates.filter(\.nowPlaying.isPlaying) + candidates.filter { !$0.nowPlaying.isPlaying }
    }
}
