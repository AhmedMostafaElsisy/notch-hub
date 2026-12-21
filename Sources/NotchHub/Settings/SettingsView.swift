import AppKit
import NotchHubCore
import SwiftUI
import UniformTypeIdentifiers

/// A normal window (not the notch) for preferences.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let makeContent: () -> AnyView

    init<Content: View>(@ViewBuilder content: @escaping () -> Content) {
        makeContent = { AnyView(content()) }
    }

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 460),
                             styleMask: [.titled, .closable], backing: .buffered, defer: false)
            w.title = "NotchHub Settings"
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: makeContent())
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        TabView(selection: $settings.settingsTab) {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }.tag(SettingsTab.general)
            JingleSettings().tabItem { Label("Jingle", systemImage: "bell") }.tag(SettingsTab.jingle)
            LayoutSettings().tabItem { Label("Layout", systemImage: "rectangle.split.3x1") }.tag(SettingsTab.layout)
        }
        .padding(16)
        .frame(width: 520, height: 460)
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            Toggle("Start NotchHub when you log in", isOn: Binding(
                get: { settings.launchAtLogin }, set: { settings.setLaunchAtLogin($0) }))
            if let error = settings.loginError {
                Text(error).font(.caption).foregroundStyle(.orange)
            }
            Text("Works best with NotchHub.app in your Applications folder.")
                .font(.caption).foregroundStyle(.secondary)
            Section("Beside the notch") {
                Toggle("Charging, fully charged and low battery", isOn: $settings.powerAlerts)
                Toggle("Headphones connecting", isOn: $settings.headphoneAlerts)
            }
        }
        .formStyle(.grouped)
    }
}

private struct JingleSettings: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var meetings: MeetingController
    @State private var importError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Play a jingle before calls", isOn: $meetings.jingleEnabled)
                Picker("Sound", selection: Binding(get: { meetings.jingleName }, set: { meetings.selectJingle($0) })) {
                    ForEach(meetings.availableJingles, id: \.self) { name in
                        Text(JinglePlayer.isCustom(name) ? "\(name) (yours)" : name).tag(name)
                    }
                }
                HStack {
                    Button("Preview") { meetings.previewJingle() }
                    Button("Add your own sound…") { importSound() }
                    if JinglePlayer.isCustom(meetings.jingleName) {
                        Button("Remove this sound", role: .destructive) { removeCurrent() }
                    }
                }
                if let importError { Text(importError).font(.caption).foregroundStyle(.orange) }
            }

            Section("Snooze") {
                if settings.isSnoozed, let until = settings.jingleRules.snoozedUntil {
                    HStack {
                        Text("Snoozed until \(until.formatted(date: .omitted, time: .shortened))")
                        Spacer()
                        Button("Resume") { settings.clearSnooze() }
                    }
                } else {
                    HStack {
                        Button("1 hour") { settings.snooze(for: 3600) }
                        Button("3 hours") { settings.snooze(for: 3 * 3600) }
                        Button("Rest of today") { settings.snoozeForToday() }
                    }
                }
            }

            Section("Quiet hours") {
                Toggle("Never play during quiet hours", isOn: Binding(
                    get: { settings.jingleRules.quietHours != nil },
                    set: { on in settings.jingleRules.quietHours = on ? TimeRange(start: 22 * 60, end: 8 * 60) : nil }))
                if let quiet = settings.jingleRules.quietHours {
                    MinutePicker(title: "From", minutes: Binding(get: { quiet.start }, set: { settings.jingleRules.quietHours?.start = $0 }))
                    MinutePicker(title: "To", minutes: Binding(get: { quiet.end }, set: { settings.jingleRules.quietHours?.end = $0 }))
                }
            }

            Section("Work hours") {
                Toggle("Only play during work hours", isOn: Binding(
                    get: { settings.jingleRules.workHours != nil },
                    set: { on in settings.jingleRules.workHours = on ? .standard : nil }))
                if let work = settings.jingleRules.workHours {
                    MinutePicker(title: "Start", minutes: Binding(get: { work.start }, set: { settings.jingleRules.workHours?.start = $0 }))
                    MinutePicker(title: "End", minutes: Binding(get: { work.end }, set: { settings.jingleRules.workHours?.end = $0 }))
                    WeekdayPicker(selection: Binding(get: { work.weekdays }, set: { settings.jingleRules.workHours?.weekdays = $0 }))
                }
            }
        }
        .formStyle(.grouped)
    }

    private func importSound() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.mp3, .mpeg4Audio]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let name = try JinglePlayer.importSound(from: url)
            meetings.reloadJingles()
            meetings.selectJingle(name)
            importError = nil
        } catch {
            importError = error.localizedDescription
        }
    }

    private func removeCurrent() {
        do {
            try JinglePlayer.removeCustom(meetings.jingleName)
            meetings.reloadJingles()
            meetings.selectJingle(JinglePlayer.defaultName)
        } catch {
            importError = "Could not remove it: \(error.localizedDescription)"
        }
    }
}

/// Hour and minute, in 15-minute steps.
private struct MinutePicker: View {
    let title: String
    @Binding var minutes: Int

    var body: some View {
        Picker(title, selection: $minutes) {
            ForEach(Array(stride(from: 0, to: 24 * 60, by: 15)), id: \.self) { m in
                Text(String(format: "%02d:%02d", m / 60, m % 60)).tag(m)
            }
        }
    }
}

private struct WeekdayPicker: View {
    @Binding var selection: Set<Int>

    var body: some View {
        HStack(spacing: 4) {
            // Calendar weekday numbers, in the user's first-day-of-week order.
            let first = Calendar.current.firstWeekday
            ForEach((0..<7).map { (first - 1 + $0) % 7 + 1 }, id: \.self) { day in
                let on = selection.contains(day)
                Button {
                    selection = on ? selection.subtracting([day]) : selection.union([day])
                } label: {
                    // Drawn by hand: a bordered button's tint barely changes, so on and off looked alike.
                    Text(Calendar.current.veryShortWeekdaySymbols[day - 1])
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? Color.white : Color.secondary)
                        .frame(width: 28, height: 28)
                        .background(on ? Color.accentColor : Color.clear, in: Circle())
                        .overlay(Circle().strokeBorder(on ? Color.clear : Color.secondary.opacity(0.5)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Calendar.current.weekdaySymbols[day - 1])
                .accessibilityValue(on ? "On" : "Off")
                .help(Calendar.current.weekdaySymbols[day - 1] + (on ? ": on" : ": off"))
            }
            Spacer(minLength: 8)
            Text(summary).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }

    /// "Mon, Wed, Thu, Fri" in week order, so the choice can be read at a glance.
    private var summary: String {
        let first = Calendar.current.firstWeekday
        let days = (0..<7).map { (first - 1 + $0) % 7 + 1 }.filter(selection.contains)
        if days.isEmpty { return "No days" }
        if days.count == 7 { return "Every day" }
        return days.map { Calendar.current.shortWeekdaySymbols[$0 - 1] }.joined(separator: ", ")
    }
}

private struct LayoutSettings: View {
    @EnvironmentObject var settings: AppSettings

    var body: some View {
        Form {
            Section {
                ForEach(DashboardSection.allCases) { section in
                    Picker(section.title, selection: Binding(get: { place(of: section) }, set: { move(section, to: $0) })) {
                        Text("Today page").tag(Place.today)
                        Text("Work page").tag(Place.work)
                        Text("Hidden").tag(Place.hidden)
                    }
                }
            } footer: {
                Text("A page shows its sections side by side; a page with nothing on it is hidden.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button("Reset to the standard layout") { settings.layout = .standard }
        }
        .formStyle(.grouped)
    }

    enum Place: Hashable { case today, work, hidden }

    private func place(of section: DashboardSection) -> Place {
        if settings.layout.today.contains(section) { return .today }
        if settings.layout.work.contains(section) { return .work }
        return .hidden
    }

    private func move(_ section: DashboardSection, to place: Place) {
        switch place {
        case .today: settings.layout = settings.layout.moving(section, toToday: true)
        case .work: settings.layout = settings.layout.moving(section, toToday: false)
        case .hidden: settings.layout = settings.layout.hiding(section)
        }
    }
}
