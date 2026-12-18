import Foundation

public enum DashboardSection: String, Codable, CaseIterable, Sendable, Identifiable {
    case calendar, media, tasks, system, claude, github

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .calendar: return "Calendar"
        case .media: return "Now Playing"
        case .tasks: return "Tasks"
        case .system: return "System"
        case .claude: return "Claude Code"
        case .github: return "GitHub"
        }
    }
}

/// Which sections show on which page, in order. Every section is in exactly one list.
public struct DashboardLayout: Codable, Equatable, Sendable {
    public var today: [DashboardSection]
    public var work: [DashboardSection]
    public var hidden: [DashboardSection]

    public init(today: [DashboardSection], work: [DashboardSection], hidden: [DashboardSection]) {
        self.today = today
        self.work = work
        self.hidden = hidden
    }

    public static let standard = DashboardLayout(today: [.calendar, .media, .tasks],
                                                 work: [.system, .claude, .github], hidden: [])

    public func moving(_ section: DashboardSection, toToday: Bool) -> DashboardLayout {
        let base = removing(section)
        return toToday
            ? DashboardLayout(today: base.today + [section], work: base.work, hidden: base.hidden)
            : DashboardLayout(today: base.today, work: base.work + [section], hidden: base.hidden)
    }

    public func hiding(_ section: DashboardSection) -> DashboardLayout {
        let base = removing(section)
        return DashboardLayout(today: base.today, work: base.work, hidden: base.hidden + [section])
    }

    /// Drops duplicates and unknowns; sections missing everywhere go back to their standard page.
    public func repaired() -> DashboardLayout {
        var seen = Set<DashboardSection>()
        func unique(_ list: [DashboardSection]) -> [DashboardSection] {
            list.filter { seen.insert($0).inserted }
        }
        var result = DashboardLayout(today: unique(today), work: unique(work), hidden: unique(hidden))
        for section in DashboardSection.allCases where !seen.contains(section) {
            result = result.moving(section, toToday: Self.standard.today.contains(section))
        }
        return result
    }

    private func removing(_ section: DashboardSection) -> DashboardLayout {
        DashboardLayout(today: today.filter { $0 != section }, work: work.filter { $0 != section },
                        hidden: hidden.filter { $0 != section })
    }
}
