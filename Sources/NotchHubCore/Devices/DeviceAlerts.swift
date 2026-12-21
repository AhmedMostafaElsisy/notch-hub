import Foundation

/// What a change in the power source is worth telling you about.
public enum PowerAlert: Equatable, Sendable {
    case pluggedIn(Int)
    case low(Int)
    case full
}

public enum PowerAlerts {
    /// Warn when the battery (not charging) falls to or below these levels.
    public static let lowLevels = [20, 10]

    public static func between(_ old: BatteryState?, _ new: BatteryState) -> PowerAlert? {
        guard let old else { return nil }  // first reading at launch: nothing changed yet
        if new.onPower {
            if !old.onPower { return .pluggedIn(new.percent) }
            if old.percent < 100 && new.percent >= 100 { return .full }
            return nil
        }
        // On battery: crossed a low line since the last reading, or just unplugged while already low.
        let crossed = lowLevels.contains { old.percent > $0 && new.percent <= $0 }
        let unpluggedLow = old.onPower && new.percent <= lowLevels[0]
        return crossed || unpluggedLow ? .low(new.percent) : nil
    }
}

/// The Mac's current sound output, as far as alerts care.
public struct AudioOutput: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case speakers, bluetooth, wired, other
        public var isHeadphones: Bool { self == .bluetooth || self == .wired }
    }

    public let uid: String
    public let name: String
    public let kind: Kind

    public init(uid: String, name: String, kind: Kind) {
        self.uid = uid
        self.name = name
        self.kind = kind
    }
}

public enum HeadphoneAlert: Equatable, Sendable {
    case connected(AudioOutput)
    case disconnected(AudioOutput)
}

public enum HeadphoneAlerts {
    public static func between(_ old: AudioOutput?, _ new: AudioOutput) -> HeadphoneAlert? {
        guard let old, old.uid != new.uid || old.kind != new.kind else { return nil }
        if new.kind.isHeadphones { return .connected(new) }
        if old.kind.isHeadphones { return .disconnected(old) }
        return nil
    }
}

/// Reads battery levels from `system_profiler SPBluetoothDataType` text.
public enum BluetoothBattery {
    /// The device's battery %, the lower earbud for AirPods; nil if it isn't connected or reports none.
    public static func percent(for device: String, in report: String) -> Int? {
        var inConnected = false
        var sectionIndent = -1
        var deviceIndent: Int?
        var levels: [Int] = []
        for line in report.split(separator: "\n", omittingEmptySubsequences: true) {
            let indent = line.prefix { $0 == " " }.count
            let text = line.trimmingCharacters(in: .whitespaces)
            if text == "Connected:" { inConnected = true; sectionIndent = indent; continue }
            guard inConnected else { continue }
            if indent <= sectionIndent { break }  // the next section ("Not Connected:")
            if let start = deviceIndent {
                if indent <= start { break }      // the next device
                guard text.hasSuffix("%"), let colon = text.firstIndex(of: ":") else { continue }
                let key = text[..<colon]
                guard key.hasSuffix("Battery Level"), !key.hasPrefix("Case") else { continue }
                if let value = Int(text[text.index(after: colon)...].dropLast().trimmingCharacters(in: .whitespaces)) {
                    levels.append(value)
                }
            } else if text == device + ":" {
                deviceIndent = indent
            }
        }
        return levels.min()
    }
}
