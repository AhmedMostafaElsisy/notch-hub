import Foundation

/// Small decisions about what the closed notch shows.
public enum CollapsedHints {
    /// A different song started playing (not a pause, seek or the same song).
    public static func isNewTrack(from old: NowPlaying?, to new: NowPlaying?) -> Bool {
        guard let new, new.isPlaying else { return false }
        guard let old else { return true }
        return old.title != new.title || old.artist != new.artist
    }

    /// The next meeting later today, with or without a call link, shown while no countdown runs.
    /// (The countdown and jingle stay for meetings with a call link.)
    public static func nextMeeting(events: [MeetingEvent], phase: CountdownPhase, now: Date,
                                   calendar: Calendar) -> MeetingEvent? {
        guard !phase.isActive else { return nil }
        return events
            .filter { !$0.isAllDay && $0.start > now && calendar.isDate($0.start, inSameDayAs: now) }
            .min { $0.start < $1.start }
    }
}
