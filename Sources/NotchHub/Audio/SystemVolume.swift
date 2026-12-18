import AudioToolbox
import CoreAudio
import NotchHubCore
import os

/// The Mac's output volume and mute, through CoreAudio. Follows changes made elsewhere
/// (keyboard keys, Control Center) and switches of output device (e.g. AirPods).
@MainActor
final class SystemVolume: ObservableObject {
    @Published private(set) var volume: Float = 0
    @Published private(set) var isMuted = false
    /// False for outputs macOS can't set the volume of (some HDMI / DisplayPort screens).
    @Published private(set) var isAvailable = false

    private let log = Logger(subsystem: "notchhub", category: "volume")
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var deviceListener: AudioObjectPropertyListenerBlock?
    private var valueListener: AudioObjectPropertyListenerBlock?

    private static let volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static let muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain)
    private static let defaultOutputAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    func start() {
        var address = Self.defaultOutputAddress
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.attachToDefaultDevice() }
        }
        let status = AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, listener)
        if status == noErr { deviceListener = listener } else { log.error("Default device listener failed: \(status)") }
        attachToDefaultDevice()
    }

    func setVolume(_ value: Float) {
        guard isAvailable else { return }
        var level = VolumeLevel.clamp(value)
        var address = Self.volumeAddress
        let status = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &level)
        guard status == noErr else { log.error("Set volume failed: \(status)"); return }
        volume = level
        // Dragging up from silence should also unmute, like the keyboard keys do.
        if isMuted && level > 0 { setMuted(false) }
    }

    func toggleMute() { setMuted(!isMuted) }

    private func setMuted(_ muted: Bool) {
        var address = Self.muteAddress
        guard AudioObjectHasProperty(device, &address) else { return }
        var value: UInt32 = muted ? 1 : 0
        let status = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
        if status == noErr { isMuted = muted } else { log.error("Set mute failed: \(status)") }
    }

    private func attachToDefaultDevice() {
        detachValueListener()
        var address = Self.defaultOutputAddress
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id)
        guard status == noErr, id != kAudioObjectUnknown else {
            log.error("No default output device: \(status)")
            isAvailable = false
            return
        }
        device = id
        var volumeAddress = Self.volumeAddress
        var settable: DarwinBoolean = false
        isAvailable = AudioObjectHasProperty(id, &volumeAddress)
            && AudioObjectIsPropertySettable(id, &volumeAddress, &settable) == noErr && settable.boolValue

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.readValues() }
        }
        for var a in [Self.volumeAddress, Self.muteAddress] where AudioObjectHasProperty(id, &a) {
            AudioObjectAddPropertyListenerBlock(id, &a, .main, listener)
        }
        valueListener = listener
        readValues()
    }

    private func detachValueListener() {
        guard let valueListener, device != kAudioObjectUnknown else { return }
        for var a in [Self.volumeAddress, Self.muteAddress] {
            AudioObjectRemovePropertyListenerBlock(device, &a, .main, valueListener)
        }
        self.valueListener = nil
    }

    private func readValues() {
        var address = Self.volumeAddress
        var level: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        if AudioObjectGetPropertyData(device, &address, 0, nil, &size, &level) == noErr {
            volume = VolumeLevel.clamp(level)
        }
        var muteAddress = Self.muteAddress
        var muted: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        if AudioObjectHasProperty(device, &muteAddress),
           AudioObjectGetPropertyData(device, &muteAddress, 0, nil, &size, &muted) == noErr {
            isMuted = muted != 0
        }
    }
}
