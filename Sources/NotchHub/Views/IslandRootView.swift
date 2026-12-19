import NotchHubCore
import SwiftUI

/// Top-centred island inside the fixed-size notch window.
struct IslandRootView: View {
    @EnvironmentObject var hub: HubState
    @EnvironmentObject var media: MediaController
    @EnvironmentObject var meetings: MeetingController
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var claude: ClaudeMonitor
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var focus: FocusController

    var body: some View {
        let size = hub.islandSize
        let shape = NotchShape(bottomRadius: hub.isExpanded ? 26 : 10)

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                shape.fill(Theme.background)
                if hub.isExpanded {
                    Dashboard()
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                } else {
                    CollapsedIsland()
                        .transition(.opacity)
                }
            }
            .frame(width: size.width + 12, height: size.height)
            .clipShape(shape)
            .shadow(color: .black.opacity(hub.isExpanded ? 0.25 : 0), radius: 12, y: 6)
            .environment(\.colorScheme, .dark)  // always dark, like the notch itself
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: media.nowPlaying) { _, _ in updateCollapsedContent() }
        .onChange(of: meetings.phase.isActive) { _, _ in updateCollapsedContent() }
        .onChange(of: claude.waitingCount) { _, _ in updateCollapsedContent() }
        .onChange(of: meetings.phase) { _, _ in updateCollapsedContent() }
        .onChange(of: tasks.progress.done) { _, _ in updateCollapsedContent() }
        .onChange(of: tasks.progress.total) { _, _ in updateCollapsedContent() }
        .onChange(of: focus.session) { _, _ in updateCollapsedContent() }
        .onAppear { updateCollapsedContent() }
        .onChange(of: calendar.events) { _, _ in updateCollapsedContent() }
        // A meeting starting changes which one is next, with no other event to notice it.
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in updateCollapsedContent() }
        // Open on the page that matters now: a call coming up, else Claude waiting for you.
        .onChange(of: hub.isExpanded) { _, expanded in
            guard expanded else { return }
            if meetings.phase.isActive { hub.page = .today } else if claude.waitingCount > 0 { hub.page = .work }
        }
    }

    private func updateCollapsedContent() {
        let nextToday = CollapsedHints.nextMeeting(events: calendar.events, phase: meetings.phase,
                                                    now: DemoMode.calendarTime(Date()), calendar: .current) != nil
        let openTasks = tasks.progress.total > tasks.progress.done
        hub.hasCollapsedContent = media.nowPlaying != nil || meetings.phase.isActive || nextToday
            || claude.waitingCount > 0 || openTasks || focus.session != nil
    }
}
