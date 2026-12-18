import NotchHubCore
import SwiftUI

/// The open panel, in two short pages:
/// Today (Calendar, Now Playing, Tasks) and Work (System, Claude Code, GitHub).
struct Dashboard: View {
    @EnvironmentObject var hub: HubState
    @EnvironmentObject var claude: ClaudeMonitor
    @EnvironmentObject var github: GitHubStore
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        VStack(spacing: 0) {
            topRow.frame(height: hub.geometry.notchHeight)
            ZStack {
                if shownPage == .today {
                    row(settings.layout.today)
                        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                } else {
                    row(settings.layout.work)
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .trailing).combined(with: .opacity)))
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 14)
            .clipped()
        }
    }

    private func row(_ sections: [DashboardSection]) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(sections) { section in
                switch section {
                case .calendar: CalendarSection()
                case .media: MediaSection()
                case .tasks: TasksSection()
                case .system: SystemSection()
                case .claude: ClaudeSection()
                case .github: GitHubSection()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Pages that have something on them; an empty page is skipped.
    private var pages: [HubPage] {
        HubPage.allCases.filter { ($0 == .today ? settings.layout.today : settings.layout.work).isEmpty == false }
    }

    private var shownPage: HubPage { pages.contains(hub.page) ? hub.page : (pages.first ?? .today) }

    /// Work has something that needs you: Claude waiting or a failed run.
    private var workNeedsYou: Bool {
        claude.waitingCount > 0 || github.runs.contains { $0.state == .failure }
    }

    /// Left of the notch: the date. Right: page switch and menu.
    private var topRow: some View {
        HStack(spacing: 8) {
            TimelineView(.everyMinute) { context in
                Text(context.date.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text)
            }
            Spacer(minLength: hub.geometry.notchWidth + 20)
            HStack(spacing: 2) {
                ForEach(pages.count > 1 ? pages : [], id: \.self) { page in
                    Button {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { hub.page = page }
                    } label: {
                        HStack(spacing: 4) {
                            Text(page.rawValue)
                            if page == .work && workNeedsYou {
                                Circle().fill(Theme.attention).frame(width: 5, height: 5)
                            }
                        }
                        .font(.system(size: 11, weight: shownPage == page ? .semibold : .regular))
                        .foregroundStyle(shownPage == page ? Theme.text : Theme.secondary)
                        .padding(.horizontal, 9).padding(.vertical, 3)
                        .background(shownPage == page ? Theme.fillStrong : .clear, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Menu {
                Button("Settings…") { hub.openSettings?() }
                Divider()
                Button("Quit NotchHub") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.secondary)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
        .padding(.horizontal, 26)
    }
}
