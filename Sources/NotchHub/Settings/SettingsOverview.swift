import NotchHubCore
import SwiftUI

/// One line of live status per page, and whether it needs you.
struct SettingsStatus {
    struct Line {
        let text: String
        let needsYou: Bool
    }

    let lines: [SettingsPage: Line]
    var attention: Set<SettingsPage> { Set(lines.filter(\.value.needsYou).keys) }

    @MainActor
    init(settings: AppSettings, meetings: MeetingController, calendar: CalendarStore,
         claude: ClaudeMonitor, github: GitHubStore, system: SystemMonitor) {
        var l: [SettingsPage: Line] = [:]
        l[.general] = Line(text: settings.launchAtLogin ? "Starts when you log in" : "Doesn't start at login",
                           needsYou: false)
        let alertsOn = [settings.powerAlerts, settings.headphoneAlerts, settings.trackAlerts].filter { $0 }.count
        l[.alerts] = Line(text: alertsOn == 3 ? "All alerts on" : "\(alertsOn) of 3 optional alerts on", needsYou: false)
        l[.layout] = Line(text: "Today: " + settings.layout.today.map(\.title).joined(separator: ", "), needsYou: false)
        l[.calendar] = Self.calendar(calendar)
        l[.jingle] = Self.jingle(meetings, settings)
        l[.claude] = Self.claude(claude)
        l[.github] = Self.github(github)
        if let disk = system.disk {
            l[.storage] = Line(text: "\(ByteText.format(disk.free)) free", needsYou: disk.level != .normal)
        } else {
            l[.storage] = Line(text: "Free space and caches", needsYou: false)
        }
        lines = l
    }

    @MainActor private static func calendar(_ calendar: CalendarStore) -> Line {
        switch calendar.access {
        case .notAsked: return Line(text: "Not connected yet", needsYou: true)
        case .denied: return Line(text: "Access is turned off", needsYou: true)
        case .granted:
            let today = calendar.events.filter { !$0.isAllDay && Calendar.current.isDateInToday($0.start) }.count
            return Line(text: today == 0 ? "No meetings today" : "\(today) meeting\(today == 1 ? "" : "s") today",
                        needsYou: false)
        }
    }

    @MainActor private static func jingle(_ meetings: MeetingController, _ settings: AppSettings) -> Line {
        guard meetings.jingleEnabled else { return Line(text: "Off", needsYou: false) }
        if let silence = settings.jingleRules.silenceReason(at: Date(), calendar: .current) {
            return Line(text: "On · silent now: \(silence.text)", needsYou: false)
        }
        return Line(text: "On · \(meetings.jingleName)", needsYou: false)
    }

    @MainActor private static func claude(_ claude: ClaudeMonitor) -> Line {
        if !claude.hooksInstalled { return Line(text: "Not set up", needsYou: true) }
        if claude.hooksOutdated { return Line(text: "Hooks need an update", needsYou: true) }
        if claude.waitingCount > 0 { return Line(text: "\(claude.waitingCount) waiting for you", needsYou: true) }
        if claude.workingCount > 0 { return Line(text: "\(claude.workingCount) working", needsYou: false) }
        return Line(text: "Ready", needsYou: false)
    }

    @MainActor private static func github(_ github: GitHubStore) -> Line {
        switch github.connection {
        case .checking: return Line(text: "Connecting…", needsYou: false)
        case .signedOut: return Line(text: "Not signed in", needsYou: true)
        case .connected(let user, _):
            let who = user.isEmpty ? "Signed in" : "@\(user)"
            let repos = github.watchedRepos.isEmpty ? "all repos" : "\(github.watchedRepos.count) repos"
            return Line(text: "\(who) · \(repos)", needsYou: false)
        }
    }
}

/// Every page as a card with its live status. Anything that needs you comes first.
struct SettingsOverview: View {
    let status: SettingsStatus
    @EnvironmentObject var settings: AppSettings

    private var pages: [SettingsPage] {
        let all = SettingsPage.allCases.filter { $0 != .overview }
        return all.filter { status.attention.contains($0) } + all.filter { !status.attention.contains($0) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                summary
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(pages) { page in card(page) }
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 14)
        }
    }

    private var summary: some View {
        let count = status.attention.count
        return HStack(spacing: 8) {
            Image(systemName: count == 0 ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(count == 0 ? Theme.Accent.disk : Theme.attention)
            Text(count == 0 ? "All set. NotchHub has everything it needs."
                            : "\(count) thing\(count == 1 ? "" : "s") need\(count == 1 ? "s" : "") you.")
                .font(.system(size: 13, weight: .medium))
            Spacer()
        }
        .padding(12)
        .background((count == 0 ? Theme.Accent.disk : Theme.attention).opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func card(_ page: SettingsPage) -> some View {
        let line = status.lines[page]
        return Button { settings.settingsPage = page } label: {
            HStack(alignment: .top, spacing: 10) {
                PageIcon(page: page, size: 30)
                VStack(alignment: .leading, spacing: 3) {
                    Text(page.title).font(.system(size: 13, weight: .semibold))
                    Text(line?.text ?? page.subtitle)
                        .font(.system(size: 11.5))
                        .foregroundStyle(line?.needsYou == true ? Theme.attention : Color.secondary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(.tertiary)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 78, maxHeight: 78, alignment: .topLeading)
            .background(
                LinearGradient(colors: [page.tint.opacity(0.10), Color.white.opacity(0.04)], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(line?.needsYou == true ? Theme.attention.opacity(0.5) : Color.white.opacity(0.06)))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
