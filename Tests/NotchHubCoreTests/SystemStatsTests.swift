import Testing
@testable import NotchHubCore

@Suite("CPU usage")
struct CPUUsageTests {
    @Test func usageIsBusyTicksOverAllTicksBetweenSamples() {
        let before = [CPUTicks(user: 100, system: 50, idle: 850, nice: 0)]
        let after = [CPUTicks(user: 160, system: 70, idle: 870, nice: 0)]
        // busy 80 of 100 ticks
        #expect(CPUUsage.between(before, after) == 0.8)
    }

    @Test func averagesAcrossCores() {
        let before = [CPUTicks(user: 0, system: 0, idle: 0, nice: 0), CPUTicks(user: 0, system: 0, idle: 0, nice: 0)]
        let after = [CPUTicks(user: 100, system: 0, idle: 0, nice: 0), CPUTicks(user: 0, system: 0, idle: 100, nice: 0)]
        #expect(CPUUsage.between(before, after) == 0.5)
    }

    @Test func noChangeOrMismatchedCoresGivesNil() {
        let a = [CPUTicks(user: 1, system: 1, idle: 1, nice: 0)]
        #expect(CPUUsage.between(a, a) == nil)
        #expect(CPUUsage.between(a, a + a) == nil)
    }

    @Test func counterWraparoundIsIgnored() {
        let before = [CPUTicks(user: 100, system: 0, idle: 100, nice: 0)]
        let after = [CPUTicks(user: 10, system: 0, idle: 200, nice: 0)]
        #expect(CPUUsage.between(before, after) == 0)
    }
}

@Suite("Memory and disk")
struct MemoryDiskTests {
    @Test func usedMemoryMatchesActivityMonitor() {
        // App memory (internal - purgeable) + wired + compressed, in pages.
        let pages = MemoryPages(internal: 1000, purgeable: 200, wired: 300, compressed: 100)
        #expect(MemoryUsage.usedBytes(pages, pageSize: 16384) == 1200 * 16384)
    }

    @Test func purgeableLargerThanInternalDoesNotGoNegative() {
        let pages = MemoryPages(internal: 10, purgeable: 50, wired: 0, compressed: 0)
        #expect(MemoryUsage.usedBytes(pages, pageSize: 4096) == 0)
    }

    @Test(arguments: [(1, Pressure.normal), (2, .warning), (4, .critical), (0, .normal)])
    func pressureFromKernelLevel(level: Int, expected: Pressure) {
        #expect(Pressure(kernelLevel: level) == expected)
    }

    @Test func diskLevelFollowsFreeSpace() {
        let gb: Int64 = 1_000_000_000
        #expect(DiskUsage(total: 500 * gb, free: 200 * gb).level == .normal)
        #expect(DiskUsage(total: 500 * gb, free: 40 * gb).level == .warning)
        #expect(DiskUsage(total: 500 * gb, free: 10 * gb).level == .critical)
        #expect(DiskUsage(total: 500 * gb, free: 200 * gb).usedFraction == 0.6)
    }

    @Test func cpuLevelThresholds() {
        #expect(Pressure(cpu: 0.5) == .normal)
        #expect(Pressure(cpu: 0.85) == .warning)
        #expect(Pressure(cpu: 0.97) == .critical)
    }

    @Test(arguments: [(Int64(512_000_000), "512 MB"), (Int64(16_000_000_000), "16 GB"), (Int64(1_500_000_000), "1.5 GB")])
    func formatsBytes(bytes: Int64, text: String) {
        #expect(ByteText.format(bytes) == text)
    }

    @Test func historyKeepsTheLastSamples() {
        let h = (0..<40).reduce(SampleHistory(capacity: 30)) { $0.appending(Double($1)) }
        #expect(h.values.count == 30)
        #expect(h.values.first == 10)
        #expect(h.values.last == 39)
    }
}
