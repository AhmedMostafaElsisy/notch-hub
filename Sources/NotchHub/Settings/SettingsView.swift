import AppKit
import NotchHubCore
import SwiftUI

/// A normal window (not the notch) for preferences. Always dark, like the notch.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let makeContent: () -> AnyView

    init<Content: View>(@ViewBuilder content: @escaping () -> Content) {
        makeContent = { AnyView(content()) }
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: SettingsView.size.width, height: SettingsView.size.height),
                             styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = "NotchHub Settings"
            w.titleVisibility = .hidden
            w.titlebarAppearsTransparent = true
            w.isMovableByWindowBackground = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: makeContent())
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

/// How each page looks in the sidebar: the same colours as its card in the notch panel.
extension SettingsPage {
    var title: String {
        switch self {
        case .overview: return "Overview"
        case .general: return "General"
        case .alerts: return "Notch alerts"
        case .layout: return "Pages"
        case .calendar: return "Calendar"
        case .jingle: return "Meeting jingle"
        case .claude: return "Claude Code"
        case .github: return "GitHub"
        case .storage: return "Storage"
        }
    }

    var subtitle: String {
        switch self {
        case .overview: return "Everything NotchHub does, and anything that needs you."
        case .general: return "How NotchHub starts."
        case .alerts: return "Short messages that slide out beside the notch."
        case .layout: return "Which cards go on the Today and Work pages."
        case .calendar: return "Your meetings, from the Mac's Calendar app."
        case .jingle: return "A sound that ends exactly as your call starts."
        case .claude: return "Know when Claude Code is done or needs you."
        case .github: return "Review requests, your pull requests and CI."
        case .storage: return "Free space and the cache cleaner."
        }
    }

    var symbol: String {
        switch self {
        case .overview: return "square.grid.2x2.fill"
        case .general: return "gearshape.fill"
        case .alerts: return "bell.badge.fill"
        case .layout: return "rectangle.split.3x1.fill"
        case .calendar: return "calendar"
        case .jingle: return "music.note"
        case .claude: return "sparkle"
        case .github: return "arrow.triangle.pull"
        case .storage: return "internaldrive.fill"
        }
    }

    var tint: Color {
        switch self {
        case .overview: return Color(white: 0.85)
        case .general: return Color(white: 0.55)
        case .alerts: return Theme.Accent.cpu
        case .layout: return Theme.Accent.memory
        case .calendar: return Theme.Accent.calendar
        case .jingle: return Theme.Accent.music
        case .claude: return Theme.Accent.claude
        case .github: return Theme.Accent.github
        case .storage: return Theme.Accent.disk
        }
    }

    static let groups: [(String?, [SettingsPage])] = [
        (nil, [.overview]),
        ("Basics", [.general, .alerts, .layout]),
        ("Meetings", [.calendar, .jingle]),
        ("Work", [.claude, .github, .storage]),
    ]
}

/// A coloured rounded square with a white symbol, as in the sidebar and the overview.
struct PageIcon: View {
    let page: SettingsPage
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: page.symbol)
            .font(.system(size: size * 0.5, weight: .bold))
            .foregroundStyle(page == .overview ? Color.black : Color.white)
            .frame(width: size, height: size)
            .background(page.tint.gradient, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
    }
}

struct SettingsView: View {
    static let size = CGSize(width: 780, height: 540)
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var meetings: MeetingController
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var claude: ClaudeMonitor
    @EnvironmentObject var github: GitHubStore
    @EnvironmentObject var system: SystemMonitor

    var body: some View {
        let status = SettingsStatus(settings: settings, meetings: meetings, calendar: calendar,
                                    claude: claude, github: github, system: system)
        HStack(spacing: 0) {
            Sidebar(selection: $settings.settingsPage, attention: status.attention)
                .frame(width: 200)
            Divider().opacity(0.4)
            VStack(alignment: .leading, spacing: 0) {
                PageHeader(page: settings.settingsPage)
                page(settings.settingsPage, status: status)
                    // Forms draw on the window's own dark background, not a lighter panel.
                    .scrollContentBackground(.hidden)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(white: 0.11))
    }

    @ViewBuilder private func page(_ page: SettingsPage, status: SettingsStatus) -> some View {
        switch page {
        case .overview: SettingsOverview(status: status)
        case .general: GeneralSettings()
        case .alerts: AlertSettings()
        case .layout: LayoutSettings()
        case .calendar: CalendarSettings()
        case .jingle: JingleSettings()
        case .claude: ClaudeSettings()
        case .github: GitHubSettings()
        case .storage: StorageSettings()
        }
    }
}

private struct Sidebar: View {
    @Binding var selection: SettingsPage
    let attention: Set<SettingsPage>

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(SettingsPage.groups, id: \.1) { group in
                    if let title = group.0 {
                        Text(title.uppercased())
                            .font(.system(size: 10, weight: .semibold)).tracking(0.6)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 4)
                    }
                    ForEach(group.1) { page in row(page) }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 38)   // below the window buttons
        }
        .background(Color.white.opacity(0.03))
    }

    private func row(_ page: SettingsPage) -> some View {
        Button { selection = page } label: {
            HStack(spacing: 9) {
                PageIcon(page: page)
                Text(page.title).font(.system(size: 13, weight: selection == page ? .semibold : .regular))
                Spacer(minLength: 0)
                if attention.contains(page) {
                    Circle().fill(Theme.attention).frame(width: 7, height: 7)
                        .accessibilityLabel("Needs attention")
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(selection == page ? Color.white.opacity(0.10) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct PageHeader: View {
    let page: SettingsPage

    var body: some View {
        HStack(spacing: 12) {
            PageIcon(page: page, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).font(.system(size: 18, weight: .bold))
                Text(page.subtitle).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 24)
        .padding(.top, 34)
        .padding(.bottom, 6)
    }
}
