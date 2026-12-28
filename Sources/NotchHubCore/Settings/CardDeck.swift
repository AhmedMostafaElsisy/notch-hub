import Foundation

/// How a page's cards sit in the open panel: at most four in view, each a readable width.
/// Extra cards keep their size and wait to the side.
public struct CardDeck: Equatable, Sendable {
    public static let maxVisible = 4
    public static let spacing: Double = 10
    public static let minCardWidth: Double = 250
    public static let maxCardWidth: Double = 440

    public let count: Int
    public let visible: Int
    public let cardWidth: Double

    /// - Parameter width: the room inside the panel's padding.
    public init(count: Int, width: Double) {
        let fits = Int((width + Self.spacing) / (Self.minCardWidth + Self.spacing))
        let visible = max(1, min(count, Self.maxVisible, fits))
        self.count = count
        self.visible = visible
        cardWidth = max(0, min(Self.maxCardWidth, (width - Self.spacing * Double(visible - 1)) / Double(visible)))
    }

    /// The first card in view once you've gone all the way to the end.
    public var lastStart: Int { max(0, count - visible) }

    public func clamped(_ start: Int) -> Int { min(max(0, start), lastStart) }

    /// Where the next swipe lands, or nil at the end.
    public func next(from start: Int) -> Int? {
        start < lastStart ? clamped(start + visible) : nil
    }

    public func previous(from start: Int) -> Int? {
        start > 0 ? clamped(start - visible) : nil
    }

    /// Where to start so that this card is in view, moving no further than needed.
    public func start(showing index: Int) -> Int { clamped(index - visible + 1) }

    public func offset(for start: Int) -> Double { Double(clamped(start)) * (cardWidth + Self.spacing) }

    /// Room for three cards, or four when a page has that many. Never wider than the screen.
    public static func panelWidth(cardCounts: [Int], screenWidth: Double) -> Double {
        min((cardCounts.max() ?? 0) >= maxVisible ? 1160 : 900, screenWidth - 60)
    }
}
