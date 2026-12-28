import Testing
@testable import NotchHubCore

@Suite("Card deck")
struct CardDeckTests {
    /// The panel's width minus its side padding.
    private func deck(_ count: Int, panel: Double = 1160) -> CardDeck { CardDeck(count: count, width: panel - 32) }

    @Test(arguments: [(1, 1), (3, 3), (4, 4), (5, 4), (6, 4)])
    func neverShowsMoreThanFour(count: Int, visible: Int) {
        #expect(deck(count).visible == visible)
    }

    @Test(arguments: 1...6)
    func visibleCardsAlwaysFitThePanel(count: Int) {
        for panel in [900.0, 1000, 1087, 1160] {
            let d = deck(count, panel: panel)
            let used = d.cardWidth * Double(d.visible) + CardDeck.spacing * Double(d.visible - 1)
            #expect(used <= panel - 32 + 0.001)
            #expect(d.cardWidth >= CardDeck.minCardWidth)
        }
    }

    @Test func narrowPanelShowsFewerCardsInsteadOfSquashingThem() {
        #expect(deck(5, panel: 900).visible == 3)
    }

    @Test func aLonelyCardDoesNotStretch() {
        #expect(deck(1).cardWidth == CardDeck.maxCardWidth)
    }

    @Test func swipingReachesEveryCardAndStops() {
        let d = deck(5)
        #expect(d.next(from: 0) == 1)      // stops at the last card, no empty space after it
        #expect(d.next(from: 1) == nil)
        #expect(d.previous(from: 1) == 0)
        #expect(d.previous(from: 0) == nil)
    }

    @Test func nothingToSwipeWhenAllCardsFit() {
        #expect(deck(4).next(from: 0) == nil)
        #expect(deck(4).lastStart == 0)
    }

    @Test func startStaysInRangeAfterACardIsClosed() {
        #expect(deck(4).clamped(1) == 0)
        #expect(deck(6).clamped(9) == 2)
        #expect(deck(6).clamped(-1) == 0)
    }

    @Test func showingACardMovesOnlyAsFarAsNeeded() {
        #expect(deck(6).start(showing: 0) == 0)
        #expect(deck(6).start(showing: 3) == 0)
        #expect(deck(6).start(showing: 4) == 1)
        #expect(deck(6).start(showing: 5) == 2)
    }

    @Test func emptyPageIsSafe() {
        #expect(deck(0).visible == 1)
        #expect(deck(0).lastStart == 0)
    }

    @Test func offsetMovesByWholeCards() {
        let d = deck(6)
        #expect(d.offset(for: 2) == 2 * (d.cardWidth + CardDeck.spacing))
    }

    @Test func panelGrowsOnlyForFourOrMoreCards() {
        #expect(CardDeck.panelWidth(cardCounts: [3, 3], screenWidth: 1512) == 900)
        #expect(CardDeck.panelWidth(cardCounts: [5, 1], screenWidth: 1512) == 1160)
        #expect(CardDeck.panelWidth(cardCounts: [5, 1], screenWidth: 1147) == 1087)
        #expect(CardDeck.panelWidth(cardCounts: [], screenWidth: 1512) == 900)
    }
}
