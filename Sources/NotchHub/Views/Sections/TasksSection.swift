import NotchHubCore
import SwiftUI

/// Today's to-do list: type and press Return to add, click the circle to tick.
struct TasksSection: View {
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var hub: HubState
    @EnvironmentObject var focus: FocusController
    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        let p = tasks.progress
        SectionCard(title: "Tasks", symbol: "checklist", accent: Theme.Accent.tasks) {
            HStack(spacing: 8) {
                if p.total > 0 {
                    Text("\(p.done)/\(p.total)").font(.system(size: 10, weight: .medium)).monospacedDigit()
                    ThinBar(fraction: Double(p.done) / Double(max(p.total, 1)), tint: Theme.Accent.tasks, height: 3).frame(width: 36)
                }
                FocusMenu(task: nil)
            }
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                if focus.session != nil { FocusBanner() }
                input
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        if tasks.today.isEmpty { EmptyNote(text: "What's the one thing for today?").padding(.top, 2) }
                        ForEach(tasks.today) { TaskRow(task: $0) }
                    }
                }
                if let error = tasks.lastError { WarningNote(text: error) }
            }
        }
        .onDisappear { stopTyping() }
        .onChange(of: hub.wantsKeyboard) { _, wants in if !wants { typing = false } }
    }

    private var input: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.tertiary)
            TextField("Add a task", text: $draft)
                .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(Theme.text)
                .focused($typing)
                .onSubmit {
                    if tasks.add(draft) { draft = "" }
                    typing = true
                }
                .onExitCommand { stopTyping() }
                // The notch panel only takes the keyboard while you type.
                .simultaneousGesture(TapGesture().onEnded { startTyping() })
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(typing ? Theme.fillStrong : Theme.fill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { startTyping() }
    }

    private func startTyping() {
        hub.wantsKeyboard = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { typing = true }
    }

    private func stopTyping() {
        typing = false
        hub.wantsKeyboard = false
    }
}

private struct TaskRow: View {
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var focus: FocusController
    @State private var dropTarget = false
    let task: TodayTask
    @State private var hovering = false

    var body: some View {
        let done = task.item.doneAt != nil
        HStack(spacing: 8) {
            Button { withAnimation(.easeOut(duration: 0.2)) { tasks.toggle(task.id) } } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13)).foregroundStyle(done ? Theme.Accent.tasks : Theme.tertiary)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Mark not done" : "Mark done")

            Text(task.item.title)
                .font(.system(size: 12))
                .strikethrough(done, color: Theme.tertiary)
                .foregroundStyle(done ? Theme.tertiary : Theme.text)
                .lineLimit(1)
            if let from = task.carriedFrom {
                Text(Self.carriedText(from)).font(.system(size: 9)).foregroundStyle(Theme.tertiary)
            }
            Spacer(minLength: 4)
            Button { withAnimation { tasks.remove(task.id) } } label: {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.tertiary)
            }
            .buttonStyle(.plain).opacity(hovering ? 1 : 0).accessibilityLabel("Delete task")
        }
        .padding(.vertical, 3)
        .overlay(alignment: .top) {
            if dropTarget { Capsule().fill(Theme.Accent.tasks).frame(height: 2).offset(y: -1) }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        // Drag a task onto another to put it there.
        .draggable(task.id.uuidString)
        .dropDestination(for: String.self) { items, _ in
            guard let raw = items.first, let id = UUID(uuidString: raw) else { return false }
            withAnimation(.easeOut(duration: 0.2)) { tasks.move(id, onto: task.id) }
            return true
        } isTargeted: { dropTarget = $0 }
        .contextMenu {
            if !done {
                ForEach(FocusController.presets, id: \.self) { m in
                    Button("Focus \(m) min on this") { focus.start(minutes: m, task: task.item.title) }
                }
                Divider()
            }
            Button("Delete") { tasks.remove(task.id) }
        }
    }

    private static func carriedText(_ day: Date) -> String {
        let cal = Calendar.current
        if let yesterday = cal.date(byAdding: .day, value: -1, to: cal.startOfDay(for: Date())),
           cal.isDate(day, inSameDayAs: yesterday) { return "· yesterday" }
        return "· \(day.formatted(.dateTime.weekday(.abbreviated)))"
    }
}

/// Start a focus timer (15, 25 or 50 minutes), or stop the running one.
struct FocusMenu: View {
    @EnvironmentObject var focus: FocusController
    let task: String?

    var body: some View {
        Menu {
            if focus.session != nil {
                Button("Stop focus timer") { focus.stop() }
            } else {
                ForEach(FocusController.presets, id: \.self) { m in
                    Button("Focus for \(m) minutes") { focus.start(minutes: m, task: task) }
                }
            }
        } label: {
            Image(systemName: focus.session != nil ? "timer.circle.fill" : "timer")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.Accent.tasks)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("Focus timer")
    }
}

/// The running timer: what you're focusing on and the time left.
struct FocusBanner: View {
    @EnvironmentObject var focus: FocusController

    var body: some View {
        if let session = focus.session {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack(spacing: 8) {
                    Image(systemName: "timer").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.Accent.tasks)
                    Text(session.task ?? "Focus").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Countdown.format(session.remaining(at: context.date)))
                        .font(.system(size: 12, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.Accent.tasks)
                    Button { focus.stop() } label: {
                        Image(systemName: "xmark").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.tertiary)
                    }
                    .buttonStyle(.plain).accessibilityLabel("Stop focus timer")
                }
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(Theme.Accent.tasks.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
        }
    }
}
