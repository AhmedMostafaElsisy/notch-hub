import Foundation

/// How often to read the players. Every read costs Apple Events to Spotify and Chrome, so it
/// slows down while the panel is closed: the closed notch only shows the cover and sound bars,
/// and Spotify announces track changes itself.
public enum MediaPoll {
    public static func interval(panelOpen: Bool, playing: Bool) -> Double {
        if panelOpen { return 2 }
        return playing ? 5 : 10
    }
}
