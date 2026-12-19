import NotchHubCore
import SwiftUI

/// CPU, memory and disk as three coloured rings, with a CPU graph underneath.
/// Each ring has its own colour; it turns orange or red only when that resource runs low.
struct SystemSection: View {
    @EnvironmentObject var system: SystemMonitor
    @EnvironmentObject var hub: HubState

    var body: some View {
        card
            // Full sampling only while this card is on screen.
            .onAppear { system.setVisible(true) }
            .onDisappear { system.setVisible(false) }
    }

    @ViewBuilder private var card: some View {
        let cpuLevel = system.cpu.map { Pressure(cpu: $0) } ?? .normal
        let cpuTint = Theme.tint(cpuLevel, normal: Theme.Accent.cpu)
        let memTint = Theme.tint(system.memoryPressure, normal: Theme.Accent.memory)
        let diskLevel = system.disk?.level ?? .normal
        let diskTint = Theme.tint(diskLevel, normal: Theme.Accent.disk)

        SectionCard(title: "System", symbol: "cpu", accent: Theme.Accent.cpu) {
            Button { hub.openCleanup?() } label: {
                Label("Clean up", systemImage: "sparkles").font(.system(size: 10, weight: .medium))
                    .labelStyle(TightLabel()).foregroundStyle(diskTint)
            }
            .buttonStyle(.plain).help("Free space by clearing caches")
        } content: {
            VStack(spacing: 8) {
                HStack(spacing: 0) {
                    Ring(fraction: system.cpu ?? 0, tint: cpuTint,
                         value: system.cpu.map { "\(Int(($0 * 100).rounded()))%" } ?? "–",
                         label: "CPU", detail: cpuLevel == .normal ? "load" : "busy")
                    Ring(fraction: Double(system.memoryUsed) / Double(max(system.memoryTotal, 1)), tint: memTint,
                         value: ByteText.format(system.memoryUsed, binary: true),
                         label: "Memory", detail: memoryDetail)
                    Ring(fraction: system.disk?.usedFraction ?? 0, tint: diskTint,
                         value: system.disk.map { ByteText.format($0.free) } ?? "–",
                         label: "Disk", detail: "free")
                }
                Sparkline(values: system.cpuHistory.values, tint: cpuTint).frame(height: 16)
                ExtrasRow()
            }
        }
    }

    private var memoryDetail: String {
        switch system.memoryPressure {
        case .normal: return "of \(ByteText.format(system.memoryTotal, binary: true))"
        case .warning: return "pressure"
        case .critical: return "critical"
        }
    }
}

/// A progress ring with the value in the middle and a label underneath.
private struct Ring: View {
    let fraction: Double
    let tint: Color
    let value: String
    let label: String
    let detail: String

    /// The rings fill in once when the card appears and then update without animating: an
    /// animation every 2 s made the whole panel redraw for half of each second (~11% CPU).
    @State private var appeared = false

    var body: some View {
        // Whole percents: the ring redraws only when it moves visibly.
        let shown = (min(max(fraction, 0), 1) * 100).rounded() / 100
        VStack(spacing: 4) {
            ZStack {
                ZStack {
                    Circle().stroke(tint.opacity(0.16), lineWidth: 6)
                    Circle()
                        .trim(from: 0, to: appeared ? shown : 0)
                        .stroke(AngularGradient(colors: [tint.opacity(0.55), tint], center: .center,
                                                startAngle: .degrees(0), endAngle: .degrees(360 * max(shown, 0.01))),
                                style: StrokeStyle(lineWidth: 6, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .shadow(color: tint.opacity(0.45), radius: 4)
                }
                .animation(.easeOut(duration: 0.6), value: appeared)
                .onAppear { appeared = true }
                Text(value)
                    .font(.system(size: 11, weight: .semibold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.text)
                    .minimumScaleFactor(0.7).lineLimit(1)
                    .padding(.horizontal, 8)
            }
            .frame(width: 60, height: 60)
            VStack(spacing: 0) {
                Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text)
                Text(detail).font(.system(size: 9)).foregroundStyle(Theme.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Recent CPU load as a soft coloured line.
private struct Sparkline: View {
    let values: [Double]
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let points = Self.points(values, in: geo.size)
            if points.count > 1 {
                ZStack {
                    Path { p in
                        p.move(to: CGPoint(x: points[0].x, y: geo.size.height))
                        points.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: points[points.count - 1].x, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    Path { $0.addLines(points) }
                        .stroke(tint, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                }
            }
        }
    }

    private static func points(_ values: [Double], in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let step = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { i, v in
            CGPoint(x: CGFloat(i) * step, y: size.height * (1 - CGFloat(min(max(v, 0), 1))))
        }
    }
}

/// Battery, network speed and the busiest app, in one quiet line.
private struct ExtrasRow: View {
    @EnvironmentObject var system: SystemMonitor
    @State private var confirmQuit = false

    var body: some View {
        VStack(spacing: 5) {
            HStack(spacing: 10) {
                if let battery = system.battery {
                    Label(battery.summary, systemImage: Self.batterySymbol(battery))
                        .foregroundStyle(battery.level == .normal ? Theme.secondary : Theme.tint(battery.level))
                }
                if let net = system.network {
                    Label(NetworkRate.text(net.down), systemImage: "arrow.down")
                    Label(NetworkRate.text(net.up), systemImage: "arrow.up")
                }
                Spacer(minLength: 0)
            }
            .labelStyle(TightLabel())
            .font(.system(size: 10)).monospacedDigit().foregroundStyle(Theme.secondary)
            .lineLimit(1)

            if let top = system.busiestApp, top.cpu >= 5 {
                HStack(spacing: 6) {
                    Image(systemName: "flame").font(.system(size: 9)).foregroundStyle(Theme.Accent.cpu)
                    Text(top.name).font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
                    Text("\(Int(top.cpu.rounded()))% CPU").font(.system(size: 10)).monospacedDigit()
                        .foregroundStyle(Theme.tertiary)
                    Spacer(minLength: 4)
                    CapsuleButton(title: confirmQuit ? "Quit \(top.name)?" : "Quit",
                                  tint: confirmQuit ? Theme.attention.opacity(0.85) : nil) {
                        if confirmQuit { system.quitBusiestApp(); confirmQuit = false } else { askToConfirm() }
                    }
                }
            }
        }
    }

    /// The first click arms the button for three seconds.
    private func askToConfirm() {
        confirmQuit = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { confirmQuit = false }
    }

    private static func batterySymbol(_ b: BatteryState) -> String {
        if b.isCharging { return "battery.100.bolt" }
        switch b.percent {
        case ..<13: return "battery.0"
        case ..<38: return "battery.25"
        case ..<63: return "battery.50"
        case ..<88: return "battery.75"
        default: return "battery.100"
        }
    }
}

private struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon.font(.system(size: 9)); configuration.title }
    }
}
