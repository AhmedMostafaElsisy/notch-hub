import NotchHubCore
import SwiftUI

/// Today or this week from macOS Calendar, with the next call (countdown + Join) on top.
struct CalendarSection: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var meetings: MeetingController
    @State private var range: Range = ProcessInfo.processInfo.environment["NOTCHHUB_CALENDAR_RANGE"] == "week" ? .week : .today

    enum Range: Hashable { case today, week }

    var body: some View {
        SectionCard(title: "Calendar", symbol: "calendar", accent: Theme.Accent.calendar) {
            HStack(spacing: 6) {
                PillPicker(options: [(Range.today, "Today"), (.week, "Week")], selection: $range)
                if calendar.access == .granted { RefreshButton() }
                JingleMenu()
            }
        } content: {
            switch calendar.access {
            case .notAsked:
                VStack(alignment: .leading, spacing: 10) {
                    prompt("Show your meetings from the calendars on this Mac: Google, Outlook, iCloud and more.",
                           button: "Connect Calendar") { calendar.requestAccess() }
                    GoogleCalendarHint()
                }
            case .denied:
                prompt("Calendar access is off: System Settings → Privacy & Security → Calendars.",
                       button: "Open Settings") { calendar.openPrivacySettings() }
            case .granted:
                list
            }
        }
    }

    private var list: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = DemoMode.calendarTime(context.date)
            VStack(spacing: 8) {
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        if range == .today { TodayAgenda(now: now) } else { week(now) }
                    }
                    .padding(.bottom, 10)
                }
                // Rows that scroll off fade out instead of being cut in half.
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.82),
                                             .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                if range == .today {
                    let agenda = Agenda.today(calendar.events, now: now, calendar: .current)
                    DayStrip(timeline: DayTimeline(events: calendar.events, day: now, calendar: .current),
                             now: now, allDay: agenda.allDay,
                             // The Up next card already says what's next; the strip just shows the shape of the day.
                             showStatus: agenda.upNext == nil)
                }
            }
        }
    }

    private func week(_ now: Date) -> some View {
        let days = CalendarDays.group(calendar.events, from: now, days: CalendarStore.daysAhead, calendar: .current)
        return VStack(alignment: .leading, spacing: 10) {
            // A whole empty week usually means the work calendar isn't on this Mac yet.
            if calendar.events.isEmpty { GoogleCalendarHint() }
            ForEach(days) { DaySectionView(section: $0, now: now) }
        }
    }

    private func prompt(_ text: String, button: String, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            EmptyNote(text: text)
            CapsuleButton(title: button, prominent: true, action: action)
        }
    }
}

/// "Standup · 4:12 · Join", ticking every second.
struct NextCallBanner: View {
    @EnvironmentObject var meetings: MeetingController

    var body: some View {
        if let event = meetings.phase.event {
            HStack(spacing: 8) {
                CountdownBadge(phase: meetings.phase, compact: false)
                Text(event.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Spacer(minLength: 6)
                CapsuleButton(title: "Join", tint: Theme.Accent.calendar) { meetings.join(event) }
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(Theme.Accent.calendar.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

/// Today: the next meeting as a big card, then what's left, all-day events and a line for earlier ones.
struct TodayAgenda: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var meetings: MeetingController
    let now: Date

    var body: some View {
        let agenda = Agenda.today(calendar.events, now: now, calendar: .current)
        VStack(alignment: .leading, spacing: 8) {
            if meetings.phase.isActive {
                NextCallBanner()
            } else if let next = agenda.upNext {
                UpNextCard(event: next, now: now)
            } else {
                FreeNote(tomorrow: agenda.tomorrowFirst, hadMeetings: !agenda.earlier.isEmpty)
                if calendar.events.isEmpty { GoogleCalendarHint() }
            }
            let later = meetings.phase.isActive
                ? agenda.later.filter { $0.id != meetings.phase.event?.id } + [agenda.upNext].compactMap { $0 }
                    .filter { $0.id != meetings.phase.event?.id }
                : agenda.later
            if !later.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Caption(text: "Later today")
                    ForEach(later.sorted { $0.start < $1.start }) { EventRow(event: $0, now: now) }
                }
            }
            if !agenda.earlier.isEmpty && agenda.upNext == nil {
                Label("\(agenda.earlier.count) earlier today", systemImage: "checkmark.circle")
                    .font(.system(size: 10)).foregroundStyle(Theme.tertiary)
                    .help(agenda.earlier.map(\.title).joined(separator: ", "))
            }
        }
    }
}

/// The next (or current) meeting: when, how long, which app, and a big Join.
struct UpNextCard: View {
    @EnvironmentObject var meetings: MeetingController
    let event: MeetingEvent
    let now: Date

    var body: some View {
        let tint = Theme.eventColor(event)
        let live = event.isHappening(at: now)
        HStack(alignment: .center, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(tint).frame(width: 3)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    if live { Circle().fill(Theme.danger).frame(width: 6, height: 6) }
                    Text((live ? Agenda.whenText(event, now: now) : "Up next · " + Agenda.whenText(event, now: now)).uppercased())
                        .lineLimit(1)
                        .font(.system(size: 9, weight: .bold)).tracking(0.5)
                        .foregroundStyle(live ? Theme.danger : tint)
                }
                Text(event.title).font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.text).lineLimit(1)
                HStack(spacing: 5) {
                    Text(event.start.formatted(.dateTime.hour().minute())).monospacedDigit().fixedSize()
                    Text("·")
                    Text(Agenda.durationText(event)).fixedSize()
                    if let provider = CallProvider(url: event.joinURL) {
                        Text("·")
                        Text(provider.shortName).fixedSize()
                    }
                }
                .font(.system(size: 10)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            if event.joinURL != nil {
                Button { meetings.join(event) } label: {
                    Text("Join")
                        .font(.system(size: 11, weight: .semibold)).lineLimit(1).fixedSize().foregroundStyle(Theme.textOnEventColor(event))
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(tint, in: Capsule())
                }
                .buttonStyle(.plain)
                .help("Join on \(CallProvider(url: event.joinURL)?.name ?? "the call")")
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(
            LinearGradient(colors: [tint.opacity(0.22), tint.opacity(0.08)], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.25)))
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .onTapGesture { meetings.open(event, now: now) }
        .help(OpenEvent.help(event, now: now))
    }

}

/// No meetings left today.
struct FreeNote: View {
    let tomorrow: MeetingEvent?
    let hadMeetings: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: hadMeetings ? "checkmark.seal.fill" : "sun.max.fill")
                .font(.system(size: 18)).foregroundStyle(Theme.Accent.calendar)
            VStack(alignment: .leading, spacing: 2) {
                Text(hadMeetings ? "Done for today" : "No meetings today")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.text)
                if let tomorrow {
                    Text("Tomorrow \(tomorrow.start.formatted(.dateTime.hour().minute())) · \(tomorrow.title)")
                        .font(.system(size: 10)).foregroundStyle(Theme.secondary).lineLimit(1)
                } else {
                    Text("Your calendar is clear").font(.system(size: 10)).foregroundStyle(Theme.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Theme.Accent.calendar.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct AllDayChips: View {
    let events: [MeetingEvent]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(events.prefix(3)) { e in
                Text(e.title).font(.system(size: 9, weight: .medium)).lineLimit(1)
                    .foregroundStyle(Theme.text)
                    .padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Theme.eventColor(e).opacity(0.25), in: Capsule())
            }
            if events.count > 3 {
                Text("+\(events.count - 3)").font(.system(size: 9)).foregroundStyle(Theme.tertiary)
            }
        }
    }
}

struct Caption: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.system(size: 9, weight: .semibold)).tracking(0.6)
            .foregroundStyle(Theme.tertiary).padding(.bottom, 2)
    }
}

/// One day in the Week view: a date badge, then its meetings.
struct DaySectionView: View {
    let section: DaySection
    let now: Date

    var body: some View {
        let isToday = Calendar.current.isDate(section.day, inSameDayAs: now)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(section.day.formatted(.dateTime.day()))
                    .font(.system(size: 10, weight: .bold)).monospacedDigit()
                    .foregroundStyle(isToday ? .white : Theme.text)
                    .frame(width: 20, height: 20)
                    .background(isToday ? Theme.Accent.calendar : Theme.fillStrong, in: Circle())
                Text(Self.title(for: section.day, now: now))
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(isToday ? Theme.text : Theme.secondary)
                Spacer(minLength: 4)
                Text(section.events.isEmpty ? "Free" : "\(section.events.count) event\(section.events.count == 1 ? "" : "s")")
                    .font(.system(size: 9)).foregroundStyle(Theme.tertiary)
            }
            ForEach(section.events) { EventRow(event: $0, now: now).padding(.leading, 26) }
        }
    }

    static func title(for day: Date, now: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(day, inSameDayAs: now) { return "Today" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(day, inSameDayAs: tomorrow) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide))
    }
}

struct EventRow: View {
    @EnvironmentObject var meetings: MeetingController
    let event: MeetingEvent
    let now: Date
    @State private var hovering = false

    var body: some View {
        let ended = event.hasEnded(at: now)
        let happening = event.isHappening(at: now) && !event.isAllDay
        HStack(spacing: 8) {
            Circle().fill(Theme.eventColor(event)).frame(width: 6, height: 6)
            Text(timeText)
                .font(.system(size: 10, weight: .medium)).monospacedDigit()
                .foregroundStyle(happening ? Theme.text : Theme.secondary)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 50, alignment: .leading)
            Text(event.title)
                .font(.system(size: 11.5, weight: happening ? .semibold : .regular))
                .foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 4)
            if !event.isAllDay {
                Text(Agenda.durationText(event)).font(.system(size: 9)).foregroundStyle(Theme.tertiary).fixedSize()
            }
            if event.joinURL != nil && !ended {
                Button { meetings.join(event) } label: {
                    Image(systemName: "video.fill").font(.system(size: 9))
                        .foregroundStyle(Theme.eventColor(event))
                        .frame(width: 22, height: 18)
                        .background(Theme.eventColor(event).opacity(0.15), in: Capsule())
                }
                .buttonStyle(.plain).help("Join on \(CallProvider(url: event.joinURL)?.name ?? "the call")")
            }
        }
        .padding(.vertical, 3).padding(.horizontal, 4)
        .background(hovering ? Color.white.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, -4)
        .opacity(ended ? 0.4 : 1)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture { meetings.open(event, now: now) }
        .help(OpenEvent.help(event, now: now))
    }

    private var timeText: String {
        event.isAllDay ? "All day" : event.start.formatted(.dateTime.hour().minute())
    }
}

/// Bell: turn the jingle on/off, pick and preview the sound.
struct JingleMenu: View {
    @EnvironmentObject var meetings: MeetingController
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var hub: HubState

    var body: some View {
        Menu {
            Toggle("Play jingle before calls", isOn: $meetings.jingleEnabled)
            if meetings.jingleEnabled, let reason = silence {
                Text("Silent now: \(reason.text)")
                if reason == .outsideWorkHours || reason == .quietHours {
                    Button("Change work and quiet hours…") { settings.settingsPage = .jingle; hub.openSettings?() }
                }
            }
            Divider()
            Picker("Sound", selection: Binding(get: { meetings.jingleName }, set: { meetings.selectJingle($0) })) {
                ForEach(meetings.availableJingles, id: \.self) { Text($0).tag($0) }
            }
            Button("Preview sound") { meetings.previewJingle() }
            Divider()
            if settings.isSnoozed {
                Button("Resume jingle") { settings.clearSnooze() }
            } else {
                Button("Snooze 1 hour") { settings.snooze(for: 3600) }
                Button("Snooze for today") { settings.snoozeForToday() }
            }
            Button("Jingle settings…") { settings.settingsPage = .jingle; hub.openSettings?() }
        } label: {
            Image(systemName: !meetings.jingleEnabled || silence != nil ? "bell.slash" : "bell")
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help(silence.map { "Jingle silent now: \($0.text)" } ?? "Jingle")
    }

    private var silence: JingleSilence? {
        settings.jingleRules.silenceReason(at: Date(), calendar: .current)
    }
}

/// "4:12" before a call: white, then red in the last ten seconds, "Live" once it starts.
struct CountdownBadge: View {
    let phase: CountdownPhase
    let compact: Bool

    var body: some View {
        switch phase {
        case .countdown(_, let s): label("calendar", Countdown.format(s), Theme.text)
        case .urgent(_, let s): label("circle.fill", Countdown.format(s), Theme.danger)
        case .live: label("circle.fill", "Live", Theme.text)
        case .upcoming(let e): label("calendar", e.start.formatted(.dateTime.hour().minute()), Theme.secondary)
        case .idle: EmptyView()
        }
    }

    private func label(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: compact ? 7 : 8))
            Text(text).font(.system(size: 12, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle(color)
    }
}

/// Today at a glance: a sentence about where you are in the day, then the hours as a bar
/// with the past shaded, meetings as named blocks and a "now" marker.
struct DayStrip: View {
    let timeline: DayTimeline
    let now: Date
    var allDay: [MeetingEvent] = []
    var showStatus = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showStatus {
                statusLine
            } else if !allDay.isEmpty {
                AllDayChips(events: allDay)
            }
            bar
            hourLabels
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var statusLine: some View {
        let busy = timeline.busyMinutesLeft(at: now)
        HStack(spacing: 6) {
            switch timeline.status(at: now) {
            case .inMeeting(let m):
                dot(Theme.Accent.calendar)
                Text("In \(m.title)").foregroundStyle(Theme.text).lineLimit(1)
                Text("until \(m.end.formatted(.dateTime.hour().minute()))").foregroundStyle(Theme.secondary)
                    .lineLimit(1).fixedSize()
            case .freeUntil(let m, let minutes):
                dot(Theme.Accent.disk)
                Text("Free until \(m.start.formatted(.dateTime.hour().minute()))").foregroundStyle(Theme.text)
                    .lineLimit(1).fixedSize()
                Text("· \(m.title) in \(DayTimeline.durationText(minutes: minutes))")
                    .foregroundStyle(Theme.secondary).lineLimit(1)
            case .doneForToday(let count):
                dot(Theme.Accent.disk)
                Text("Done for today").foregroundStyle(Theme.text)
                Text("· \(count) meeting\(count == 1 ? "" : "s")").foregroundStyle(Theme.secondary)
            case .noMeetings:
                dot(Theme.Accent.disk)
                Text("No meetings today").foregroundStyle(Theme.text)
            }
            Spacer(minLength: 4)
            if busy > 0 {
                Text("\(DayTimeline.durationText(minutes: busy)) busy").foregroundStyle(Theme.tertiary).fixedSize()
            }
        }
        .font(.system(size: 10, weight: .medium))
    }

    private var bar: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let nowX = timeline.position(of: now).map { $0 * w }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.track.opacity(0.5))
                // The part of the day already gone.
                if let nowX {
                    RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.07)).frame(width: nowX)
                }
                // A tick for every hour.
                ForEach(timeline.startHour...timeline.endHour, id: \.self) { h in
                    let x = Double(h - timeline.startHour) / Double(max(timeline.endHour - timeline.startHour, 1)) * w
                    Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1, height: 6).offset(x: x)
                }
                ForEach(timeline.blocks) { block in
                    let past = (timeline.position(of: now) ?? 0) >= block.end
                    let width = max(4, (block.end - block.start) * w - 1)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Theme.Accent.calendar.opacity(past ? 0.35 : 0.85))
                        .overlay(alignment: .leading) {
                            if width > 44 {
                                Text(block.title).font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(.white).lineLimit(1).padding(.horizontal, 4)
                            }
                        }
                        .frame(width: width, height: 16)
                        .offset(x: block.start * w)
                        .help(block.title)
                }
                if let nowX {
                    Capsule().fill(Theme.text).frame(width: 2, height: 20).offset(x: nowX - 1)
                }
            }
        }
        .frame(height: 20)
    }

    private var hourLabels: some View {
        GeometryReader { geo in
            let span = max(timeline.endHour - timeline.startHour, 1)
            let step = span > 10 ? 3 : 2
            ZStack(alignment: .leading) {
                ForEach(Array(stride(from: timeline.startHour, through: timeline.endHour, by: step)), id: \.self) { h in
                    let x = Double(h - timeline.startHour) / Double(span) * geo.size.width
                    Text(Self.hour(h)).font(.system(size: 8)).monospacedDigit().foregroundStyle(Theme.tertiary)
                        .fixedSize()
                        .offset(x: min(max(x - 10, 0), geo.size.width - 26))
                }
            }
        }
        .frame(height: 10)
    }

    private func dot(_ color: Color) -> some View { Circle().fill(color).frame(width: 6, height: 6) }

    private static func hour(_ h: Int) -> String {
        let date = Calendar.current.date(bySettingHour: h % 24, minute: 0, second: 0, of: Date()) ?? Date()
        return date.formatted(.dateTime.hour())
    }
}

/// What clicking a meeting does: join its call while it still can be joined, else show it in Calendar.
enum OpenEvent {
    static func canJoin(_ event: MeetingEvent, now: Date) -> Bool {
        event.joinURL != nil && !event.hasEnded(at: now)
    }

    static func help(_ event: MeetingEvent, now: Date) -> String {
        let name = event.calendarName.map { " · \($0)" } ?? ""
        return canJoin(event, now: now)
            ? "Click to join on \(CallProvider(url: event.joinURL)?.name ?? "the call")\(name)"
            : "Click to open in Calendar\(name)"
    }
}

/// "Using Google Calendar? Add your account" with a button to Internet Accounts.
struct GoogleCalendarHint: View {
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "person.crop.circle.badge.plus").font(.system(size: 13))
                .foregroundStyle(Theme.Accent.calendar)
            VStack(alignment: .leading, spacing: 1) {
                Text("Using Google Calendar?").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.text)
                Text("Add your Google account and turn on Calendars.")
                    .font(.system(size: 9.5)).foregroundStyle(Theme.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            CapsuleButton(title: "Add account", tint: Theme.Accent.calendar) { calendar.openInternetAccounts() }
        }
        .padding(8)
        .background(Theme.Accent.calendar.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// Syncs the calendar accounts now and reloads; spins while it works.
struct RefreshButton: View {
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        Button { calendar.refresh() } label: {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
                .rotationEffect(.degrees(calendar.isRefreshing ? 360 : 0))
                .animation(calendar.isRefreshing ? .linear(duration: 0.8).repeatForever(autoreverses: false) : .default,
                           value: calendar.isRefreshing)
                .frame(width: 18, height: 18).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(calendar.isRefreshing)
        .help("Refresh calendar")
        .accessibilityLabel("Refresh calendar")
    }
}
