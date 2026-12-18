import Testing
@testable import NotchHubCore

@Suite("Volume level")
struct VolumeLevelTests {
    @Test(arguments: [(-0.5, 0.0), (0.4, 0.4), (1.7, 1.0)] as [(Float, Float)])
    func clampsToZeroOne(input: Float, expected: Float) {
        #expect(VolumeLevel.clamp(input) == expected)
    }

    @Test func nanBecomesZero() {
        #expect(VolumeLevel.clamp(.nan) == 0)
    }

    @Test func stepsAndClamps() {
        #expect(VolumeLevel.step(0.95, by: 0.1) == 1)
        #expect(VolumeLevel.step(0.05, by: -0.1) == 0)
    }

    @Test(arguments: [
        (Float(0.5), true, "speaker.slash.fill"),
        (Float(0), false, "speaker.slash.fill"),
        (Float(0.2), false, "speaker.wave.1.fill"),
        (Float(0.5), false, "speaker.wave.2.fill"),
        (Float(0.9), false, "speaker.wave.3.fill"),
    ])
    func symbolFollowsLevel(volume: Float, muted: Bool, symbol: String) {
        #expect(VolumeLevel.symbol(volume: volume, muted: muted) == symbol)
    }
}
