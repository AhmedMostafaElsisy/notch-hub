import NotchHubCore
import SwiftUI

/// One page's cards: up to four in view, the rest a swipe (or an arrow) away.
struct CardRow: View {
    @EnvironmentObject var hub: HubState
    @EnvironmentObject var settings: AppSettings
    let page: HubPage
    let sections: [DashboardSection]

    var body: some View {
        let deck = hub.deck(for: page)
        let start = deck.clamped(hub.cardStart[page] ?? 0)
        HStack(alignment: .top, spacing: CardDeck.spacing) {
            ForEach(sections) { section in
                card(section)
                    .frame(width: deck.cardWidth)
                    .modifier(ClosableCard(title: section.title) { settings.layout = settings.layout.hiding(section) })
            }
        }
        .offset(x: -deck.offset(for: start))
        .frame(width: hub.contentWidth, alignment: deck.lastStart > 0 ? .leading : .center)
        .frame(maxHeight: .infinity)
        .clipped()
        .overlay(alignment: .leading) {
            if deck.previous(from: start) != nil { arrow("chevron.left", label: "Previous cards", towardsNext: false) }
        }
        .overlay(alignment: .trailing) {
            if deck.next(from: start) != nil { arrow("chevron.right", label: "More cards", towardsNext: true) }
        }
        .overlay(alignment: .bottom) {
            if deck.lastStart > 0 { dots(deck, start: start).offset(y: 10) }
        }
    }

    @ViewBuilder private func card(_ section: DashboardSection) -> some View {
        switch section {
        case .calendar: CalendarSection()
        case .media: MediaSection()
        case .tasks: TasksSection()
        case .system: SystemSection()
        case .claude: ClaudeSection()
        case .github: GitHubSection()
        }
    }

    /// For a mouse, which can't swipe. Sits on the panel's edge, half outside the card.
    private func arrow(_ symbol: String, label: String, towardsNext: Bool) -> some View {
        Button { hub.swipe(towardsNext: towardsNext) } label: {
            Image(systemName: symbol).font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.text)
                .frame(width: 22, height: 22)
                .background(Color(white: 0.24), in: Circle())
                .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 2))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
        .offset(x: towardsNext ? 11 : -11)
    }

    /// One dot per card; the bright ones are in view.
    private func dots(_ deck: CardDeck, start: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<deck.count, id: \.self) { i in
                Circle().fill(i >= start && i < start + deck.visible ? Theme.bar : Theme.track).frame(width: 4, height: 4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Shows a ✕ over the card's icon while the pointer is on the card.
private struct ClosableCard: ViewModifier {
    let title: String
    let close: () -> Void
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .topLeading) {
                CloseButton(label: "Hide \(title)") { withAnimation(.easeOut(duration: 0.2)) { close() } }
                    .padding(.leading, 9).padding(.top, 11)
                    .opacity(hovering ? 1 : 0)
                    .help("Hide this card. Bring it back from the ··· menu.")
            }
            .onHover { inside in withAnimation(.easeOut(duration: 0.12)) { hovering = inside } }
    }
}

/// The small round ✕ on cards, tasks and Claude sessions.
struct CloseButton: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.text)
                .frame(width: 18, height: 18)
                .background(Color(white: 0.24), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
}
