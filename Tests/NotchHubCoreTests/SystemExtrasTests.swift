import Foundation
import Testing
@testable import NotchHubCore

@Suite("System extras")
struct SystemExtrasTests {
    @Test func networkRateFromTwoSamples() {
        let a = NetworkSample(received: 1_000, sent: 500)
        let b = NetworkSample(received: 3_000, sent: 1_500)
        let rate = NetworkRate.between(a, b, seconds: 2)
        #expect(rate == NetworkRate(down: 1_000, up: 500))
    }

    @Test func counterWrapIsNotANegativeSpike() {
        // 32-bit interface counters wrap; the wrap is unwrapped (296 to the top, then 200), never negative.
        let rate = NetworkRate.between(NetworkSample(received: 4_294_967_000, sent: 10),
                                       NetworkSample(received: 200, sent: 20), seconds: 1)
        #expect(rate.down == 496 && rate.up == 10)
    }

    @Test func zeroIntervalIsZero() {
        #expect(NetworkRate.between(NetworkSample(received: 1, sent: 1), NetworkSample(received: 9, sent: 9), seconds: 0)
                == NetworkRate(down: 0, up: 0))
    }

    @Test func speedText() {
        #expect(NetworkRate.text(512) == "512 B/s")
        #expect(NetworkRate.text(1_536) == "1.5 KB/s")
        #expect(NetworkRate.text(2_621_440) == "2.5 MB/s")
    }

    @Test func parsesPsOutputAndPicksTheBusiest() throws {
        let raw = """
          PID  %CPU COMM
          120  3.5 WindowServer
          880 45.2 Google Chrome Helper (Renderer)
          881 12.0 Spotify
            1  0.0 launchd
        """
        let list = ProcessUsage.parse(raw)
        #expect(list.count == 4)
        let top = try #require(list.first)
        #expect(top.pid == 880 && top.cpu == 45.2 && top.name == "Google Chrome Helper (Renderer)")
    }

    @Test func ignoresJunkLines() {
        #expect(ProcessUsage.parse("garbage\n  x y z\n").isEmpty)
    }

    @Test func batteryText() {
        #expect(BatteryState(percent: 82, isCharging: true, onPower: true).summary == "82% · charging")
        #expect(BatteryState(percent: 100, isCharging: false, onPower: true).summary == "100% · on power")
        #expect(BatteryState(percent: 15, isCharging: false, onPower: false).level == .warning)
        #expect(BatteryState(percent: 6, isCharging: false, onPower: false).level == .critical)
        #expect(BatteryState(percent: 6, isCharging: true, onPower: true).level == .normal)
    }
}

@Suite("Busiest app")
struct BusiestAppTests {
    @Test func helpersCountTowardsTheirApp() throws {
        let procs = [ProcessUsage(pid: 11, cpu: 30, name: "Chrome Helper"),
                     ProcessUsage(pid: 12, cpu: 20, name: "Chrome Helper"),
                     ProcessUsage(pid: 20, cpu: 35, name: "Spotify"),
                     ProcessUsage(pid: 10, cpu: 5, name: "Google Chrome"),
                     ProcessUsage(pid: 99, cpu: 80, name: "kernel_task")]
        let parents: [Int32: Int32] = [11: 10, 12: 10, 10: 1, 20: 1, 99: 0]
        let apps: Set<Int32> = [10, 20]
        let top = try #require(AppUsage.busiest(procs, parents: parents, isApp: { apps.contains($0) }))
        #expect(top.pid == 10 && top.cpu == 55)
    }

    @Test func nothingWhenNoAppIsBusy() {
        let procs = [ProcessUsage(pid: 99, cpu: 80, name: "kernel_task")]
        #expect(AppUsage.busiest(procs, parents: [99: 0], isApp: { _ in false }) == nil)
    }

    @Test func parentLoopsDoNotHang() {
        let procs = [ProcessUsage(pid: 5, cpu: 10, name: "x")]
        #expect(AppUsage.busiest(procs, parents: [5: 6, 6: 5], isApp: { _ in false }) == nil)
    }
}

@Suite("Network per interface")
struct NetworkInterfaceTests {
    typealias C = NetworkSample.Counter

    @Test func aVPNComingUpDoesNotSpike() {
        let a = NetworkSample(interfaces: ["en0": C(received: 1_000, sent: 0)])
        let b = NetworkSample(interfaces: ["en0": C(received: 2_000, sent: 0),
                                           "utun4": C(received: 9_000_000_000, sent: 0),
                                           "en5": C(received: 8_000_000_000, sent: 0)])
        #expect(NetworkRate.between(a, b, seconds: 1).down == 1_000)
    }

    @Test func tunnelTrafficIsNotCountedTwice() {
        let a = NetworkSample(interfaces: ["en0": C(received: 0, sent: 0), "utun3": C(received: 0, sent: 0)])
        let b = NetworkSample(interfaces: ["en0": C(received: 500, sent: 0), "utun3": C(received: 480, sent: 0)])
        #expect(NetworkRate.between(a, b, seconds: 1).down == 500)
    }

    @Test func a32BitWrapIsUnwrapped() {
        let a = NetworkSample(interfaces: ["en0": C(received: 4_294_967_000, sent: 0)])
        let b = NetworkSample(interfaces: ["en0": C(received: 704, sent: 0)])
        #expect(NetworkRate.between(a, b, seconds: 1).down == 1_000)
    }
}
