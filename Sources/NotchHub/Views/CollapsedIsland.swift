import NotchHubCore
import SwiftUI

/// The closed strip. Left of the notch: the countdown, else the next call today, else the album art.
/// Right of it: Claude waiting, else open tasks, then the sound bars.
struct CollapsedIsland: View {
    @EnvironmentObject var hub: HubState
    @EnvironmentObject var media: MediaController
    @EnvironmentObject var meetings: MeetingController
    @EnvironmentObject var calendar: CalendarStore
    /// Re-checks which meeting is next every 30 s, since one starting changes nothing else.
    @State private var clock = Date()
    @EnvironmentObject var claude: ClaudeMonitor
    @EnvironmentObject var tasks: TaskStore
    @EnvironmentObject var focus: FocusController

    var body: some View {
        Group {
            if let peek = hub.peek {
                PeekView(peek: peek, notchWidth: hub.geometry.notchWidth, height: hub.geometry.notchHeight)
            } else {
                strip
            }
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { clock = $0 }
    }

    @ViewBuilder private var strip: some View {
        let next = CollapsedHints.nextMeeting(events: calendar.events, phase: meetings.phase, now: DemoMode.calendarTime(clock), calendar: .current)
        let openTasks = tasks.progress.total - tasks.progress.done
        HStack(spacing: 0) {
            HStack {
                if meetings.phase.isActive {
                    CountdownBadge(phase: meetings.phase, compact: true)
                } else if let session = focus.session {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        HStack(spacing: 4) {
                            Image(systemName: "timer").font(.system(size: 9, weight: .semibold))
                            Text(Countdown.format(session.remaining(at: context.date)))
                                .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                        }
                        .foregroundStyle(Theme.Accent.tasks)
                    }
                } else if let next {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Theme.Accent.calendar)
                        Text(next.start.formatted(.dateTime.hour().minute()))
                            .font(.system(size: 11, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.text)
                    }
                    .help(next.title)
                } else if media.nowPlaying != nil {
                    ArtworkView(image: media.artwork, size: 20, cornerRadius: 5)
                }
                Spacer(minLength: 0)
            }
            .padding(.leading, 14)
            .frame(width: HubState.sideWidth)

            Spacer(minLength: hub.geometry.notchWidth)

            HStack {
                Spacer(minLength: 0)
                HStack(spacing: 6) {
                    if claude.waitingCount > 0 {
                        ClaudeBadge(count: claude.waitingCount)
                    } else if openTasks > 0 {
                        TaskBadge(count: openTasks)
                    }
                    if let np = media.nowPlaying { SoundBars(isPlaying: np.isPlaying) }
                }
            }
            .padding(.trailing, 14)
            .frame(width: HubState.sideWidth)
        }
        .frame(height: hub.geometry.notchHeight)
    }
}

/// Open tasks for today, as a quiet yellow count.
struct TaskBadge: View {
    let count: Int
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "checklist").font(.system(size: 9, weight: .semibold))
            Text("\(count)").font(.system(size: 10, weight: .bold)).monospacedDigit()
        }
        .foregroundStyle(Theme.Accent.tasks)
        .accessibilityLabel("\(count) open tasks")
    }
}

/// Four bars that bounce while music plays and rest flat when paused.
struct SoundBars: View {
    let isPlaying: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.12, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 2) {
                ForEach(0..<4, id: \.self) { i in
                    let wave = (sin(t * (5 + Double(i) * 1.7) + Double(i)) + 1) / 2
                    Capsule()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: 2.5, height: isPlaying ? 4 + 9 * wave : 3)
                }
            }
            .frame(height: 14)
            .animation(.easeInOut(duration: 0.12), value: isPlaying)
        }
    }
}

struct ArtworkView: View {
    let image: NSImage?
    let size: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.secondary.opacity(0.25)
                    Image(systemName: "music.note").font(.system(size: size * 0.45)).foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Orange sparkle with a count: Claude sessions waiting for you.
struct ClaudeBadge: View {
    let count: Int
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "sparkle").font(.system(size: 10, weight: .bold))
            if count > 1 { Text("\(count)").font(.system(size: 10, weight: .bold)).monospacedDigit() }
        }
        .foregroundStyle(.orange)
        .symbolEffect(.pulse, options: .repeating)
    }
}

/// The widened closed island: title left of the notch, detail right of it.
struct PeekView: View {
    let peek: Peek
    let notchWidth: CGFloat
    let height: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: peek.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(peek.tint)
                Text(peek.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 16)
            .frame(width: HubState.peekSideWidth)
            Spacer(minLength: notchWidth)
            HStack {
                Spacer(minLength: 0)
                Text(peek.detail).font(.system(size: 12, weight: .medium)).foregroundStyle(peek.tint).lineLimit(1)
            }
            .padding(.trailing, 16)
            .frame(width: HubState.peekSideWidth)
        }
        .foregroundStyle(.white)
        .frame(height: height)
        .id(peek.id)
    }
}
