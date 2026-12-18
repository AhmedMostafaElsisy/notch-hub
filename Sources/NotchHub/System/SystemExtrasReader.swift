import AppKit
import Darwin
import IOKit.ps
import NotchHubCore
import os

/// Battery, network counters and the busiest app. No permissions needed.
enum SystemExtrasReader {
    private static let log = Logger(subsystem: "notchhub", category: "system-extras")

    /// Nil on Macs without a battery.
    static func battery() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = d[kIOPSCurrentCapacityKey] as? Int,
                  let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return BatteryState(percent: Int((Double(current) / Double(max) * 100).rounded()),
                                isCharging: d[kIOPSIsChargingKey] as? Bool ?? false,
                                onPower: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }

    /// Byte counters for each active, non-loopback interface.
    static func network() -> NetworkSample? {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return nil }
        defer { freeifaddrs(head) }
        var counters: [String: NetworkSample.Counter] = [:]
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let ifa = ptr.pointee
            guard let addr = ifa.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
                  ifa.ifa_flags & UInt32(IFF_LOOPBACK) == 0, ifa.ifa_flags & UInt32(IFF_UP) != 0,
                  let data = ifa.ifa_data?.assumingMemoryBound(to: if_data.self) else { continue }
            let name = String(cString: ifa.ifa_name)
            counters[name] = NetworkSample.Counter(received: UInt64(data.pointee.ifi_ibytes),
                                                   sent: UInt64(data.pointee.ifi_obytes))
        }
        return NetworkSample(interfaces: counters)
    }

    /// The regular app using the most CPU right now (helpers included), via `ps`.
    static func busiestApp() async -> (app: NSRunningApplication, cpu: Double)? {
        guard let usage = await run(["-Aceo", "pid,pcpu,comm", "-r"]),
              let parentsRaw = await run(["-Ao", "pid=,ppid="]) else { return nil }
        let processes = ProcessUsage.parse(usage)
        var parents: [Int32: Int32] = [:]
        for line in parentsRaw.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: " ", omittingEmptySubsequences: true)
            if parts.count == 2, let pid = Int32(parts[0]), let ppid = Int32(parts[1]) { parents[pid] = ppid }
        }
        let apps = await MainActor.run {
            Dictionary(NSWorkspace.shared.runningApplications
                .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
                .map { ($0.processIdentifier, $0) }, uniquingKeysWith: { a, _ in a })
        }
        guard let top = AppUsage.busiest(processes, parents: parents, isApp: { apps[$0] != nil }),
              let app = apps[top.pid] else { return nil }
        return (app, top.cpu)
    }

    private static func run(_ arguments: [String]) async -> String? {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/ps")
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
            } catch {
                log.error("ps failed: \(error.localizedDescription, privacy: .public)")
                continuation.resume(returning: nil)
                return
            }
            DispatchQueue.global(qos: .utility).async {
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                continuation.resume(returning: String(data: data, encoding: .utf8))
            }
        }
    }
}
