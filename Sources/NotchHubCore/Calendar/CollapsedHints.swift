import Foundation

/// Small decisions about what the closed notch shows.
public enum CollapsedHints {
    /// A different song started playing (not a pause, seek or the same song).
    public static func isNewTrack(from old: NowPlaying?, to new: NowPlaying?) -> Bool {
        guard let new, new.isPlaying else { return false }
        guard let old else { return true }
        return old.title != new.title || old.artist != new.artist
    }

    /// The next call, when it is later today but not yet in the ten-minute countdown.
    public static func nextMeeting(phase: CountdownPhase, now: Date, calendar: Calendar) -> MeetingEvent? {
        guard case .upcoming(let event) = phase, calendar.isDate(event.start, inSameDayAs: now) else { return nil }
        return event
    }
}
