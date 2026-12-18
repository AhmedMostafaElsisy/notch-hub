import Foundation

/// Pure helpers for the 0…1 output volume.
public enum VolumeLevel {
    public static func clamp(_ value: Float) -> Float {
        value.isNaN ? 0 : min(max(value, 0), 1)
    }

    public static func step(_ value: Float, by delta: Float) -> Float {
        clamp(value + delta)
    }

    /// SF Symbol for the speaker icon at this level.
    public static func symbol(volume: Float, muted: Bool) -> String {
        if muted || volume <= 0 { return "speaker.slash.fill" }
        if volume < 0.34 { return "speaker.wave.1.fill" }
        if volume < 0.67 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }
}
