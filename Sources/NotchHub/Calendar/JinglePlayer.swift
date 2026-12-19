import AVFoundation
import NotchHubCore
import os

struct JingleImportError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

/// Plays the chosen jingle from the app bundle (Contents/Resources/Jingles).
@MainActor
final class JinglePlayer {
    private let log = Logger(subsystem: "notchhub", category: "jingle")
    private var player: AVAudioPlayer?
    private(set) var name: String

    nonisolated static let defaultName = "Countdown"

    init(name: String = JinglePlayer.defaultName) {
        self.name = name
        load(name)
    }

    var duration: TimeInterval { player?.duration ?? 0 }

    /// Built-in jingles ship in the app; your own live in Application Support/NotchHub/Jingles.
    static var bundledFolder: URL? { Bundle.main.resourceURL?.appendingPathComponent("Jingles") }
    static var customFolder: URL {
        let base = ProcessInfo.processInfo.environment["NOTCHHUB_DATA_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("NotchHub")
        return base.appendingPathComponent("Jingles")
    }

    static var available: [String] {
        let folders = [bundledFolder, customFolder].compactMap { $0 }
        let names = folders.flatMap { dir in
            ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
                .filter { CustomJingle.extensions.contains(($0 as NSString).pathExtension.lowercased()) }
                .map { ($0 as NSString).deletingPathExtension }
        }
        return Array(Set(names)).sorted()
    }

    static func isCustom(_ name: String) -> Bool { url(for: name, in: customFolder) != nil }

    /// Copies a sound you picked into the custom folder. Returns its name, or throws a readable error.
    static func importSound(from source: URL) throws -> String {
        let values = try source.resourceValues(forKeys: [.fileSizeKey])
        switch CustomJingle.validate(name: source.lastPathComponent, size: values.fileSize ?? .max) {
        case .unsupportedType: throw JingleImportError("Only .mp3 and .m4a files work as jingles.")
        case .tooLarge: throw JingleImportError("That file is over 5 MB; pick a short sound.")
        case nil: break
        }
        // Must actually be playable audio, not just named like it.
        let probe = try? AVAudioPlayer(contentsOf: source)
        guard let probe, probe.duration > 0.5 else { throw JingleImportError("That file doesn't play as audio.") }
        guard probe.duration <= 120 else { throw JingleImportError("Jingles can be at most 2 minutes long.") }

        try FileManager.default.createDirectory(at: customFolder, withIntermediateDirectories: true)
        let target = customFolder.appendingPathComponent(CustomJingle.safeFileName(source.lastPathComponent))
        let fm = FileManager.default
        // Picking a file that's already in the jingles folder: nothing to copy.
        if source.standardizedFileURL.resolvingSymlinksInPath() != target.standardizedFileURL.resolvingSymlinksInPath() {
            // Copy beside it first, then swap in, so a failed copy never loses the old sound.
            let temp = customFolder.appendingPathComponent(".import-\(UUID().uuidString)")
            try fm.copyItem(at: source, to: temp)
            if fm.fileExists(atPath: target.path) {
                _ = try fm.replaceItemAt(target, withItemAt: temp)
            } else {
                try fm.moveItem(at: temp, to: target)
            }
        }
        return (target.lastPathComponent as NSString).deletingPathExtension
    }

    static func removeCustom(_ name: String) throws {
        guard let url = url(for: name, in: customFolder) else { return }
        try FileManager.default.removeItem(at: url)
    }

    private static func url(for name: String, in dir: URL?) -> URL? {
        guard let dir else { return nil }
        return CustomJingle.extensions.lazy
            .map { dir.appendingPathComponent("\(name).\($0)") }
            .first { FileManager.default.fileExists(atPath: $0.path) }
    }

    /// Loads the sound again even if the name is the same: an imported or removed file may
    /// have replaced the one that was loaded.
    func select(_ newName: String) {
        name = newName
        load(newName)
    }

    /// Plays from `offset` seconds in, so the end still lands on the meeting start.
    func play(from offset: TimeInterval = 0) {
        guard let player else { log.error("No jingle loaded"); return }
        player.currentTime = min(max(offset, 0), player.duration)
        if !player.play() { log.error("Jingle failed to play") }
    }

    func stop() { player?.stop() }

    private func load(_ name: String) {
        // Your own sound wins over a built-in one with the same name.
        guard let url = Self.url(for: name, in: Self.customFolder) ?? Self.url(for: name, in: Self.bundledFolder) else {
            // A sound that was removed: fall back to the built-in chime instead of going silent.
            log.error("Jingle not found: \(name, privacy: .public); using \(Self.defaultName, privacy: .public)")
            if name != Self.defaultName {
                self.name = Self.defaultName
                load(Self.defaultName)
            } else {
                player = nil
            }
            return
        }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.prepareToPlay()
            player = p
        } catch {
            log.error("Jingle could not load: \(error.localizedDescription, privacy: .public)")
            player = nil
        }
    }
}
