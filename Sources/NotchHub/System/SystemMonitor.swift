import AppKit
import Darwin
import Foundation
import NotchHubCore
import os

/// Samples CPU, memory and disk every few seconds through Mach and sysctl (no permissions needed).
@MainActor
final class SystemMonitor: ObservableObject {
    @Published private(set) var cpu: Double?
    @Published private(set) var cpuHistory = SampleHistory(capacity: 40)
    @Published private(set) var memoryUsed: Int64 = 0
    @Published private(set) var memoryPressure: Pressure = .normal
    @Published private(set) var disk: DiskUsage?
    @Published private(set) var battery: BatteryState?
    @Published private(set) var network: NetworkRate?
    /// The app using the most CPU (its helpers included), refreshed every 6 s.
    @Published private(set) var busiestApp: (name: String, pid: pid_t, cpu: Double)?

    let memoryTotal = Int64(ProcessInfo.processInfo.physicalMemory)
    let coreCount = ProcessInfo.processInfo.activeProcessorCount

    private let log = Logger(subsystem: "notchhub", category: "system")
    private var lastTicks: [CPUTicks]?
    private var pollTask: Task<Void, Never>?
    private var diskCheckedAt = Date.distantPast
    private var lastNetwork: (sample: NetworkSample, at: Date)?
    private var appCheckedAt = Date.distantPast

    /// True while the System card is on screen. Hidden, only CPU and memory are read, every 15 s,
    /// so the card has a value the moment it opens; battery, network, disk and the busiest-app
    /// check (which starts `ps`) wait until it is visible.
    private var visible = false

    func start() {
        // Free space is cheap to read and Settings shows it too, so have it from the start.
        if disk == nil { disk = readDisk() }
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.visible ? self.sample() : self.sampleLight()
                try? await Task.sleep(for: .seconds(Schedules.systemSample(visible: self.visible)))
            }
        }
    }

    func setVisible(_ visible: Bool) {
        guard visible != self.visible else { return }
        self.visible = visible
        if visible { start() }  // samples at once
    }

    private func sampleLight() {
        if let ticks = Self.readCPUTicks() {
            if let last = lastTicks, let usage = CPUUsage.between(last, ticks) { cpu = usage }
            lastTicks = ticks
        }
        if let pages = Self.readMemoryPages() {
            let used = Int64(MemoryUsage.usedBytes(pages, pageSize: UInt64(vm_kernel_page_size)))
            if used != memoryUsed { memoryUsed = used }
        }
        // Network rates would be averaged over 15 s; start fresh when the card shows.
        lastNetwork = nil
    }

    func stop() { pollTask?.cancel() }

    /// Asks the app to quit normally, so it can offer to save first.
    func quitBusiestApp() {
        guard let pid = busiestApp?.pid, let app = NSRunningApplication(processIdentifier: pid) else { return }
        if !app.terminate() { log.error("Quit request was refused by \(app.localizedName ?? "app", privacy: .public)") }
        busiestApp = nil
        appCheckedAt = .distantPast
    }

    private func sample() {
        if let ticks = Self.readCPUTicks() {
            if let last = lastTicks, let usage = CPUUsage.between(last, ticks) {
                cpu = usage
                cpuHistory = cpuHistory.appending(usage)
            }
            lastTicks = ticks
        }
        if let pages = Self.readMemoryPages() {
            memoryUsed = Int64(MemoryUsage.usedBytes(pages, pageSize: UInt64(vm_kernel_page_size)))
        }
        memoryPressure = Pressure(kernelLevel: Self.readPressureLevel())
        battery = SystemExtrasReader.battery()
        if let sample = SystemExtrasReader.network() {
            let now = Date()
            if let last = lastNetwork {
                network = NetworkRate.between(last.sample, sample, seconds: now.timeIntervalSince(last.at))
            }
            lastNetwork = (sample, now)
        }
        if Date().timeIntervalSince(appCheckedAt) > 6 {
            appCheckedAt = Date()
            Task { [weak self] in
                let top = await SystemExtrasReader.busiestApp()
                self?.busiestApp = top.map { ($0.app.localizedName ?? "App", $0.app.processIdentifier, $0.cpu) }
            }
        }
        // Disk space changes slowly; checking it every 30 s is plenty.
        if Date().timeIntervalSince(diskCheckedAt) > 30 {
            diskCheckedAt = Date()
            disk = readDisk()
        }
    }

    private static func readCPUTicks() -> [CPUTicks]? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let result = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &info, &infoCount)
        guard result == KERN_SUCCESS, let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: info)),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        return (0..<Int(cpuCount)).map { cpu in
            let base = cpu * Int(CPU_STATE_MAX)
            func tick(_ state: Int32) -> UInt32 { UInt32(bitPattern: info[base + Int(state)]) }
            return CPUTicks(user: tick(CPU_STATE_USER), system: tick(CPU_STATE_SYSTEM),
                            idle: tick(CPU_STATE_IDLE), nice: tick(CPU_STATE_NICE))
        }
    }

    private static func readMemoryPages() -> MemoryPages? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        return MemoryPages(internal: UInt64(stats.internal_page_count), purgeable: UInt64(stats.purgeable_count),
                           wired: UInt64(stats.wire_count), compressed: UInt64(stats.compressor_page_count))
    }

    private static func readPressureLevel() -> Int {
        var level: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0 ? Int(level) : 1
    }

    private func readDisk() -> DiskUsage? {
        do {
            let values = try URL(fileURLWithPath: "/").resourceValues(
                forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
            guard let total = values.volumeTotalCapacity,
                  let free = values.volumeAvailableCapacityForImportantUsage else { return nil }
            return DiskUsage(total: Int64(total), free: free)
        } catch {
            log.error("Disk read failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
