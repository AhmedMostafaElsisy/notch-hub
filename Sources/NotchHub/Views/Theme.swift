import NotchHubCore
import SwiftUI

/// One dark, quiet palette. Grey for almost everything; colour only when something needs you.
enum Theme {
    static let text = Color.white
    static let secondary = Color.white.opacity(0.55)
    static let tertiary = Color.white.opacity(0.32)
    static let fill = Color.white.opacity(0.06)
    static let fillStrong = Color.white.opacity(0.12)
    static let track = Color.white.opacity(0.14)
    static let bar = Color.white.opacity(0.75)
    static let background = Color.black
    /// Needs you (Claude approval, a question, a warning).
    static let attention = Color.orange

    /// An event's calendar colour, brightened a little for the dark panel; blue when it has none.
    static func eventColor(_ event: MeetingEvent) -> Color {
        guard let c = event.color else { return Accent.calendar }
        return Color(red: min(1, c.red * 1.1 + 0.05), green: min(1, c.green * 1.1 + 0.05), blue: min(1, c.blue * 1.1 + 0.05))
    }
    /// Text that reads on a button filled with the event's colour.
    static func textOnEventColor(_ event: MeetingEvent) -> Color {
        (event.color?.isLight ?? false) ? .black.opacity(0.85) : .white
    }
    /// Broken or urgent (failed CI, last seconds before a call, critical resource).
    static let danger = Color(red: 1, green: 0.36, blue: 0.33)

    /// One accent per section: enough colour to tell them apart at a glance, still calm on black.
    enum Accent {
        static let calendar = Color(red: 0.40, green: 0.62, blue: 1.00)   // blue
        static let music = Color(red: 1.00, green: 0.42, blue: 0.62)      // pink
        static let tasks = Color(red: 1.00, green: 0.80, blue: 0.30)      // yellow
        static let cpu = Color(red: 0.35, green: 0.85, blue: 0.95)        // cyan
        static let memory = Color(red: 0.68, green: 0.55, blue: 1.00)     // violet
        static let disk = Color(red: 0.40, green: 0.88, blue: 0.62)       // mint
        static let claude = Color(red: 0.85, green: 0.47, blue: 0.34)     // Claude's terracotta
        static let github = Color(red: 0.70, green: 0.62, blue: 1.00)     // lavender
    }

    static func color(_ tint: ArtworkTint?) -> Color? {
        tint.map { Color(red: $0.red, green: $0.green, blue: $0.blue) }
    }

    /// The accent while all is well; orange or red once a resource runs low.
    static func tint(_ pressure: Pressure, normal: Color) -> Color {
        switch pressure {
        case .normal: return normal
        case .warning: return attention
        case .critical: return danger
        }
    }

    static func tint(_ pressure: Pressure) -> Color {
        switch pressure {
        case .normal: return bar
        case .warning: return attention
        case .critical: return danger
        }
    }
}

/// A rounded section of the dashboard: small title row, then its content.
struct SectionCard<Accessory: View, Content: View>: View {
    let title: String
    let symbol: String
    var accent: Color = Theme.secondary
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content
    @Environment(\.cardClose) private var close

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold)).foregroundStyle(accent)
                    .opacity(close?.isShown == true ? 0 : 1)
                    .overlay {
                        // The icon turns into the ✕, so nothing in the header moves or gets covered.
                        if let close {
                            CloseButton(label: close.label, tint: accent, action: close.action)
                                .help(CardClose.help).opacity(close.isShown ? 1 : 0)
                        }
                    }
                // A title that doesn't fit steps aside; the icon and colour still name the card.
                ViewThatFits(in: .horizontal) {
                    Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(0.6).lineLimit(1).fixedSize()
                    Color.clear.frame(width: 0, height: 0)
                }
                .accessibilityLabel(title)
                Spacer(minLength: 4)
                accessory().layoutPriority(1)
            }
            .foregroundStyle(Theme.secondary)
            .frame(height: 16)
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            // A faint wash of the section's colour from the top, so cards aren't flat black.
            LinearGradient(colors: [accent.opacity(0.10), Theme.fill], startPoint: .top, endPoint: .center),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

extension SectionCard where Accessory == EmptyView {
    init(title: String, symbol: String, accent: Color = Theme.secondary, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, symbol: symbol, accent: accent, accessory: { EmptyView() }, content: content)
    }
}

/// Small text toggles ("Today · Week") used inside card headers.
struct PillPicker<Value: Hashable>: View {
    let options: [(Value, String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, label in
                Button { selection = value } label: {
                    Text(label)
                        .font(.system(size: 10, weight: selection == value ? .semibold : .regular))
                        .foregroundStyle(selection == value ? Theme.text : Theme.secondary)
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(selection == value ? Theme.fillStrong : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Quiet capsule button ("Join", "Open"); `prominent` makes it white for the one action that matters now.
struct CapsuleButton: View {
    let title: String
    var prominent = false
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // The label never shrinks: a squeezed button used to become a blank pill.
            Text(title)
                .font(.system(size: 10, weight: .semibold)).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).padding(.vertical, 3)
                .foregroundStyle(prominent ? Color.black : Theme.text)
                .background(tint ?? (prominent ? Color.white : Theme.fillStrong), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct EmptyNote: View {
    let text: String
    var body: some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Theme.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct WarningNote: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(.system(size: 10)).foregroundStyle(Theme.attention).lineLimit(3)
    }
}

/// A thin progress track.
struct ThinBar: View {
    let fraction: Double
    var tint: Color = Theme.bar
    var height: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule().fill(tint).frame(width: geo.size.width * min(max(fraction, 0), 1))
            }
        }
        .frame(height: height)
        .animation(.easeOut(duration: 0.35), value: fraction)
    }
}
