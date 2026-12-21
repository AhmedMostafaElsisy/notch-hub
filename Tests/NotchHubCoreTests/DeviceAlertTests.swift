import Foundation
import Testing
@testable import NotchHubCore

@Suite("Power alerts")
struct PowerAlertTests {
    func b(_ percent: Int, power: Bool, charging: Bool? = nil) -> BatteryState {
        BatteryState(percent: percent, isCharging: charging ?? power, onPower: power)
    }

    @Test func firstReadingSaysNothing() {
        #expect(PowerAlerts.between(nil, b(15, power: false)) == nil)
    }

    @Test func pluggingInShowsCharging() {
        #expect(PowerAlerts.between(b(82, power: false), b(82, power: true)) == .pluggedIn(82))
    }

    @Test func lowBatteryAtTwentyAndTenOnly() {
        #expect(PowerAlerts.between(b(21, power: false), b(20, power: false)) == .low(20))
        #expect(PowerAlerts.between(b(20, power: false), b(19, power: false)) == nil)
        #expect(PowerAlerts.between(b(11, power: false), b(10, power: false)) == .low(10))
        // A jump past the line (sleep) still warns once.
        #expect(PowerAlerts.between(b(30, power: false), b(18, power: false)) == .low(18))
    }

    @Test func noLowWarningWhilePluggedIn() {
        #expect(PowerAlerts.between(b(21, power: true), b(20, power: true)) == nil)
    }

    @Test func unpluggingWhenAlreadyLowWarns() {
        #expect(PowerAlerts.between(b(15, power: true), b(15, power: false)) == .low(15))
        #expect(PowerAlerts.between(b(60, power: true), b(60, power: false)) == nil)
    }

    @Test func fullyChargedOnce() {
        #expect(PowerAlerts.between(b(99, power: true), b(100, power: true, charging: false)) == .full)
        #expect(PowerAlerts.between(b(100, power: true), b(100, power: true)) == nil)
    }
}

@Suite("Headphone alerts")
struct HeadphoneAlertTests {
    let speakers = AudioOutput(uid: "BuiltInSpeakerDevice", name: "MacBook Pro Speakers", kind: .speakers)
    let airpods = AudioOutput(uid: "AA-BB", name: "Ahmed's AirPods Pro", kind: .bluetooth)
    let jack = AudioOutput(uid: "BuiltInHeadphoneOutputDevice", name: "External Headphones", kind: .wired)
    let screen = AudioOutput(uid: "HDMI-1", name: "LG UltraFine", kind: .other)

    @Test func connectingHeadphonesAlerts() {
        #expect(HeadphoneAlerts.between(speakers, airpods) == .connected(airpods))
        #expect(HeadphoneAlerts.between(speakers, jack) == .connected(jack))
    }

    @Test func losingHeadphonesAlerts() {
        #expect(HeadphoneAlerts.between(airpods, speakers) == .disconnected(airpods))
    }

    @Test func otherChangesAreQuiet() {
        #expect(HeadphoneAlerts.between(nil, airpods) == nil)        // already connected at launch
        #expect(HeadphoneAlerts.between(airpods, airpods) == nil)
        #expect(HeadphoneAlerts.between(speakers, screen) == nil)
    }

    @Test func switchingBetweenHeadphonesShowsTheNewOnes() {
        #expect(HeadphoneAlerts.between(jack, airpods) == .connected(airpods))
    }
}

@Suite("AirPods battery")
struct AirPodsBatteryTests {
    let report = """
    Bluetooth Controller:
          Address: 00:00:00:00:00:00
    Connected:
          Ahmed's AirPods Pro:
              Address: AA:BB:CC:DD:EE:FF
              Case Battery Level: 64%
              Left Battery Level: 80%
              Right Battery Level: 75%
              Minor Type: Headphones
          Magic Mouse:
              Battery Level: 40%
    Not Connected:
          Old Speaker:
              Battery Level: 10%
    """

    @Test func readsTheLowerBud() {
        #expect(BluetoothBattery.percent(for: "Ahmed's AirPods Pro", in: report) == 75)
    }

    @Test func readsASingleLevel() {
        #expect(BluetoothBattery.percent(for: "Magic Mouse", in: report) == 40)
    }

    @Test func ignoresDisconnectedAndUnknownDevices() {
        #expect(BluetoothBattery.percent(for: "Old Speaker", in: report) == nil)
        #expect(BluetoothBattery.percent(for: "Nope", in: report) == nil)
    }
}
