import Foundation

/// How worried to be about a resource; drives the colour.
public enum Pressure: Equatable, Sendable {
    case normal, warning, critical

    /// The kernel's memory pressure level (kern.memorystatus_vm_pressure_level).
    public init(kernelLevel: Int) {
        switch kernelLevel {
        case 4: self = .critical
        case 2: self = .warning
        default: self = .normal
        }
    }

    public init(cpu fraction: Double) {
        self = fraction >= 0.95 ? .critical : fraction >= 0.8 ? .warning : .normal
    }
}

/// Cumulative ticks for one core, as host_processor_info reports them.
public struct CPUTicks: Equatable, Sendable {
    public let user: UInt32, system: UInt32, idle: UInt32, nice: UInt32
    public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
        self.user = user
        self.system = system
        self.idle = idle
        self.nice = nice
    }
}

public enum CPUUsage {
    /// Busy share (0…1) of all cores between two samples, or nil when it can't be told.
    public static func between(_ before: [CPUTicks], _ after: [CPUTicks]) -> Double? {
        guard before.count == after.count, !before.isEmpty else { return nil }
        var busy: UInt64 = 0, total: UInt64 = 0
        for (a, b) in zip(before, after) {
            // Counters can wrap; a negative step is treated as no work.
            let u = delta(a.user, b.user), s = delta(a.system, b.system)
            let n = delta(a.nice, b.nice), i = delta(a.idle, b.idle)
            busy += u + s + n
            total += u + s + n + i
        }
        guard total > 0 else { return nil }
        return Double(busy) / Double(total)
    }

    private static func delta(_ a: UInt32, _ b: UInt32) -> UInt64 { b >= a ? UInt64(b - a) : 0 }
}

public struct MemoryPages: Equatable, Sendable {
    public let `internal`: UInt64, purgeable: UInt64, wired: UInt64, compressed: UInt64
    public init(internal: UInt64, purgeable: UInt64, wired: UInt64, compressed: UInt64) {
        self.`internal` = `internal`
        self.purgeable = purgeable
        self.wired = wired
        self.compressed = compressed
    }
}

public enum MemoryUsage {
    /// "Memory Used" the way Activity Monitor counts it: app memory + wired + compressed.
    public static func usedBytes(_ p: MemoryPages, pageSize: UInt64) -> UInt64 {
        let app = p.`internal` > p.purgeable ? p.`internal` - p.purgeable : 0
        return (app + p.wired + p.compressed) * pageSize
    }
}

public struct DiskUsage: Equatable, Sendable {
    public let total: Int64
    public let free: Int64
    public init(total: Int64, free: Int64) {
        self.total = total
        self.free = free
    }

    public var usedFraction: Double { total > 0 ? Double(total - free) / Double(total) : 0 }

    public var level: Pressure {
        guard total > 0 else { return .normal }
        let freeShare = Double(free) / Double(total)
        return freeShare < 0.05 ? .critical : freeShare < 0.10 ? .warning : .normal
    }
}

public enum ByteText {
    /// "512 MB", "1.5 GB". Decimal units like Finder; pass binary for RAM, like Activity Monitor.
    public static func format(_ bytes: Int64, binary: Bool = false) -> String {
        let unit: Double = binary ? 1024 : 1000
        let units = ["B", "KB", "MB", "GB", "TB"]
        var value = Double(max(bytes, 0))
        var index = 0
        while value >= unit && index < units.count - 1 {
            value /= unit
            index += 1
        }
        let rounded = (value * 10).rounded() / 10
        let text = rounded >= 100 || rounded == rounded.rounded() ? String(Int(rounded.rounded())) : String(format: "%.1f", rounded)
        return "\(text) \(units[index])"
    }
}

/// A fixed-size rolling window of samples, for the sparkline. Immutable.
public struct SampleHistory: Equatable, Sendable {
    public let capacity: Int
    public let values: [Double]

    public init(capacity: Int, values: [Double] = []) {
        self.capacity = max(capacity, 1)
        self.values = Array(values.suffix(max(capacity, 1)))
    }

    public func appending(_ value: Double) -> SampleHistory {
        SampleHistory(capacity: capacity, values: values + [value])
    }
}
