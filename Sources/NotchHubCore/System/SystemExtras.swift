import Foundation

/// Total bytes in and out across network interfaces at one moment.
/// Byte counters per network interface at one moment.
public struct NetworkSample: Equatable, Sendable {
    public struct Counter: Equatable, Sendable {
        public let received: UInt64
        public let sent: UInt64
        public init(received: UInt64, sent: UInt64) {
            self.received = received
            self.sent = sent
        }
    }

    public let interfaces: [String: Counter]

    public init(interfaces: [String: Counter]) { self.interfaces = interfaces }

    /// One interface, for simple cases and tests.
    public init(received: UInt64, sent: UInt64) {
        self.init(interfaces: ["en0": Counter(received: received, sent: sent)])
    }

    /// Wi-Fi/Ethernet (en*) and cellular (pdp_ip*) only. Tunnels (utun, VPNs), AirDrop (awdl, llw)
    /// and bridges carry traffic that is also counted on a real interface.
    public static func counts(_ name: String) -> Bool {
        name.hasPrefix("en") || name.hasPrefix("pdp_ip")
    }
}

/// Bytes per second down and up.
public struct NetworkRate: Equatable, Sendable {
    public let down: Double
    public let up: Double
    public init(down: Double, up: Double) {
        self.down = down
        self.up = up
    }

    /// Summed per interface. An interface that just appeared is skipped (its counters hold
    /// everything since it came up), and a 32-bit counter that wrapped is unwrapped.
    public static func between(_ a: NetworkSample, _ b: NetworkSample, seconds: Double) -> NetworkRate {
        guard seconds > 0 else { return NetworkRate(down: 0, up: 0) }
        var down = 0.0, up = 0.0
        for (name, now) in b.interfaces where NetworkSample.counts(name) {
            guard let before = a.interfaces[name] else { continue }
            down += delta(before.received, now.received)
            up += delta(before.sent, now.sent)
        }
        return NetworkRate(down: down / seconds, up: up / seconds)
    }

    private static func delta(_ x: UInt64, _ y: UInt64) -> Double {
        if y >= x { return Double(y - x) }
        // The kernel's counters here are 32-bit: going "backwards" from near the top is a wrap.
        let limit = UInt64(UInt32.max) + 1
        return x < limit && x > limit / 2 ? Double(limit - x + y) : 0
    }

    public static func text(_ bytesPerSecond: Double) -> String {
        switch bytesPerSecond {
        case ..<1_024: return "\(Int(bytesPerSecond)) B/s"
        case ..<(1_024 * 1_024): return String(format: "%.1f KB/s", bytesPerSecond / 1_024)
        default: return String(format: "%.1f MB/s", bytesPerSecond / 1_048_576)
        }
    }
}

/// One process's CPU, from `ps -Aceo pid,pcpu,comm -r` (busiest first).
public struct ProcessUsage: Equatable, Sendable {
    public let pid: Int32
    public let cpu: Double
    public let name: String

    public static func parse(_ raw: String) -> [ProcessUsage] {
        raw.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
            guard parts.count == 3, let pid = Int32(parts[0]),
                  let cpu = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else { return nil }
            return ProcessUsage(pid: pid, cpu: cpu, name: String(parts[2]).trimmingCharacters(in: .whitespaces))
        }
        .sorted { $0.cpu > $1.cpu }
    }
}

public struct BatteryState: Equatable, Sendable {
    public let percent: Int
    public let isCharging: Bool
    public let onPower: Bool

    public init(percent: Int, isCharging: Bool, onPower: Bool) {
        self.percent = percent
        self.isCharging = isCharging
        self.onPower = onPower
    }

    public var summary: String {
        if isCharging { return "\(percent)% · charging" }
        if onPower { return "\(percent)% · on power" }
        return "\(percent)%"
    }

    /// Only low battery on battery power is worth colour.
    public var level: Pressure {
        guard !onPower else { return .normal }
        if percent <= 10 { return .critical }
        if percent <= 20 { return .warning }
        return .normal
    }
}

/// CPU summed per app, counting helper processes towards the app that started them.
public struct AppUsage: Equatable, Sendable {
    public let pid: Int32
    public let cpu: Double

    public static func busiest(_ processes: [ProcessUsage], parents: [Int32: Int32],
                               isApp: (Int32) -> Bool) -> AppUsage? {
        var totals: [Int32: Double] = [:]
        for p in processes {
            var current = p.pid
            var hops = 0
            while !isApp(current), let parent = parents[current], parent > 1, hops < 32 {
                current = parent
                hops += 1
            }
            if isApp(current) { totals[current, default: 0] += p.cpu }
        }
        return totals.max { $0.value < $1.value }.map { AppUsage(pid: $0.key, cpu: $0.value) }
    }
}
