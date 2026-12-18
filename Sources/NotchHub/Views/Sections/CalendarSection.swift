import NotchHubCore
import SwiftUI

/// Today or this week from macOS Calendar, with the next call (countdown + Join) on top.
struct CalendarSection: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var meetings: MeetingController
    @State private var range: Range = .today

    enum Range: Hashable { case today, week }

    var body: some View {
        SectionCard(title: "Calendar", symbol: "calendar", accent: Theme.Accent.calendar) {
            HStack(spacing: 6) {
                PillPicker(options: [(Range.today, "Today"), (.week, "Week")], selection: $range)
                JingleMenu()
            }
        } content: {
            switch calendar.access {
            case .notAsked:
                prompt("Show your meetings from the Mac Calendar app (add Google in System Settings → Internet Accounts).",
                       button: "Connect Calendar") { calendar.requestAccess() }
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
            let days = CalendarDays.group(calendar.events, from: context.date,
                                          days: range == .today ? 1 : CalendarStore.daysAhead, calendar: .current)
            VStack(spacing: 8) {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 8) {
                        if meetings.phase.isActive { NextCallBanner() }
                        ForEach(days) { DaySectionView(section: $0, now: context.date, showHeader: range == .week) }
                    }
                    .padding(.bottom, 4)
                }
                if range == .today {
                    DayStrip(timeline: DayTimeline(events: calendar.events, day: context.date, calendar: .current),
                             now: context.date)
                }
            }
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

struct DaySectionView: View {
    let section: DaySection
    let now: Date
    let showHeader: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if showHeader {
                Text(Self.title(for: section.day, now: now))
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.tertiary)
                    .textCase(.uppercase).tracking(0.6)
            }
            if section.events.isEmpty {
                EmptyNote(text: showHeader ? "Nothing planned" : "No meetings today")
            } else {
                ForEach(section.events) { EventRow(event: $0, now: now) }
            }
        }
    }

    static func title(for day: Date, now: Date) -> String {
        let cal = Calendar.current
        if cal.isDate(day, inSameDayAs: now) { return "Today" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: now), cal.isDate(day, inSameDayAs: tomorrow) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

struct EventRow: View {
    @EnvironmentObject var meetings: MeetingController
    let event: MeetingEvent
    let now: Date

    var body: some View {
        let ended = event.hasEnded(at: now)
        let happening = event.isHappening(at: now) && !event.isAllDay
        HStack(spacing: 8) {
            Text(timeText)
                .font(.system(size: 10, weight: .medium)).monospacedDigit()
                .foregroundStyle(happening ? Theme.text : Theme.secondary)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 46, alignment: .leading)
            Capsule().fill(happening ? Theme.Accent.calendar : Theme.Accent.calendar.opacity(0.35)).frame(width: 2, height: 16)
            Text(event.title)
                .font(.system(size: 12, weight: happening ? .semibold : .regular))
                .foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 4)
            if event.joinURL != nil && !ended {
                CapsuleButton(title: "Join", tint: happening ? Theme.Accent.calendar : nil) { meetings.join(event) }
            }
        }
        .padding(.vertical, 2)
        .opacity(ended ? 0.4 : 1)
        .help(event.calendarName ?? "")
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
            Button("Jingle settings…") { hub.openSettings?() }
        } label: {
            Image(systemName: !meetings.jingleEnabled || settings.isSnoozed ? "bell.slash" : "bell")
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.secondary)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Jingle")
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

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            statusLine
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
