import CoreAudio
import Foundation
import IOKit.ps
import NotchHubCore
import os

/// Tells the notch about plugging in, low battery and headphones connecting. Both come from
/// system notifications (power source changes, sound output changes), so nothing is polled.
@MainActor
final class DeviceWatcher {
    var onPower: ((PowerAlert) -> Void)?
    /// The headphones' battery %, when macOS reports one (AirPods and most Bluetooth sets).
    var onHeadphones: ((HeadphoneAlert, Int?) -> Void)?

    private let log = Logger(subsystem: "notchhub", category: "devices")
    private var lastBattery: BatteryState?
    private var lastOutput: AudioOutput?
    private var powerSource: CFRunLoopSource?
    private var outputListener: AudioObjectPropertyListenerBlock?
    private var sourceListener: AudioObjectPropertyListenerBlock?
    private var sourceDevice = AudioObjectID(kAudioObjectUnknown)
    private var pendingCheck: Task<Void, Never>?

    func start() {
        lastBattery = SystemExtrasReader.battery()
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watcher = Unmanaged<DeviceWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.powerChanged() }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            powerSource = source
        } else {
            log.error("Power notifications are unavailable")
        }

        var address = Self.defaultOutput
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.outputChangedSoon() }
        }
        let status = AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        if status == noErr { outputListener = listener } else { log.error("Output listener failed: \(status)") }
        lastOutput = Self.currentOutput()
        watchDataSource()
    }

    func stop() {
        if let powerSource { CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes) }
        powerSource = nil
        if let outputListener {
            var address = Self.defaultOutput
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, outputListener)
        }
        outputListener = nil
        unwatchDataSource()
    }

    // MARK: Power

    private func powerChanged() {
        guard let now = SystemExtrasReader.battery() else { return }
        defer { lastBattery = now }
        if let alert = PowerAlerts.between(lastBattery, now) { onPower?(alert) }
    }

    // MARK: Headphones

    /// Switching outputs sends several notices in a row; look once they settle.
    private func outputChangedSoon() {
        pendingCheck?.cancel()
        pendingCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            await self?.outputChanged()
        }
    }

    private func outputChanged() async {
        watchDataSource()
        guard let now = Self.currentOutput() else { return }
        let alert = HeadphoneAlerts.between(lastOutput, now)
        lastOutput = now
        guard let alert else { return }
        var battery: Int?
        if case .connected(let output) = alert, output.kind == .bluetooth {
            battery = await Self.bluetoothBattery(for: output.name)
        }
        onHeadphones?(alert, battery)
    }

    /// The built-in output switches between speakers and the headphone jack without changing
    /// device, so it is followed through its "data source".
    private func watchDataSource() {
        let device = Self.defaultOutputDevice()
        guard device != sourceDevice else { return }
        unwatchDataSource()
        var address = Self.dataSource
        guard device != kAudioObjectUnknown, AudioObjectHasProperty(device, &address) else { return }
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.outputChangedSoon() }
        }
        if AudioObjectAddPropertyListenerBlock(device, &address, .main, listener) == noErr {
            sourceListener = listener
            sourceDevice = device
        }
    }

    private func unwatchDataSource() {
        guard let sourceListener, sourceDevice != kAudioObjectUnknown else { return }
        var address = Self.dataSource
        AudioObjectRemovePropertyListenerBlock(sourceDevice, &address, .main, sourceListener)
        self.sourceListener = nil
        sourceDevice = AudioObjectID(kAudioObjectUnknown)
    }

    // MARK: CoreAudio reads

    private static let defaultOutput = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    private static let dataSource = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyDataSource,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)

    private static func defaultOutputDevice() -> AudioObjectID {
        var address = defaultOutput
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        return status == noErr ? id : AudioObjectID(kAudioObjectUnknown)
    }

    private static func currentOutput() -> AudioOutput? {
        let id = defaultOutputDevice()
        guard id != kAudioObjectUnknown,
              let uid = string(id, kAudioDevicePropertyDeviceUID),
              let name = string(id, kAudioObjectPropertyName) else { return nil }
        let transport = uint32(id, kAudioDevicePropertyTransportType, scope: kAudioObjectPropertyScopeGlobal) ?? 0
        let kind: AudioOutput.Kind
        switch transport {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
            kind = .bluetooth
        case kAudioDeviceTransportTypeBuiltIn:
            // 'hdpn' is the headphone jack, 'ispk' the internal speakers.
            let source = uint32(id, kAudioDevicePropertyDataSource, scope: kAudioDevicePropertyScopeOutput)
            kind = source == 0x6864_706E ? .wired : .speakers
            return AudioOutput(uid: uid + (kind == .wired ? "#headphones" : ""), name: kind == .wired ? "Headphones" : name, kind: kind)
        case kAudioDeviceTransportTypeUSB:
            let lower = name.lowercased()
            kind = ["headphone", "headset", "buds", "airpods"].contains { lower.contains($0) } ? .wired : .other
        default:
            kind = .other
        }
        return AudioOutput(uid: uid, name: name, kind: kind)
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr,
              let value else { return nil }
        return value.takeRetainedValue() as String
    }

    private static func uint32(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               scope: AudioObjectPropertyScope) -> UInt32? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        guard AudioObjectHasProperty(id, &address) else { return nil }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    /// From `system_profiler` (about 0.2 s, off the main thread). Freshly connected headphones
    /// may not report yet: one retry after a second, then none.
    private static func bluetoothBattery(for name: String) async -> Int? {
        for attempt in 0..<2 {
            if attempt > 0 { try? await Task.sleep(for: .seconds(1)) }
            let report = await Task.detached(priority: .utility) { () -> String? in
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
                process.arguments = ["SPBluetoothDataType"]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                do { try process.run() } catch { return nil }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                return String(data: data, encoding: .utf8)
            }.value
            if let report, let percent = BluetoothBattery.percent(for: name, in: report) { return percent }
        }
        return nil
    }
}
