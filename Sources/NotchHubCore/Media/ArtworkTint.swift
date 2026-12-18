import Foundation

/// A colour taken from album art, adjusted so it reads on the black panel.
public struct ArtworkTint: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public var brightness: Double { max(red, green, blue) }

    /// Nil for greys (no real colour to show). Dark colours are lifted, keeping their hue.
    public static func forDarkBackground(red: Double, green: Double, blue: Double) -> ArtworkTint? {
        let top = max(red, green, blue), bottom = min(red, green, blue)
        let saturation = top > 0 ? (top - bottom) / top : 0
        guard saturation >= 0.18 else { return nil }
        let target = max(top, 0.7)
        let scale = top > 0 ? target / top : 1
        return ArtworkTint(red: min(red * scale, 1), green: min(green * scale, 1), blue: min(blue * scale, 1))
    }
}
