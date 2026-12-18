import AppKit
import NotchHubCore
import os

/// Measures and empties the cleanup folders. Only direct children of each folder are removed,
/// caches of running apps are left alone, and anything that can't be removed is counted, not hidden.
@MainActor
final class StorageCleaner: ObservableObject {
    struct Result: Equatable {
        let freed: Int64
        let skipped: Int
    }

    @Published private(set) var sizes: [String: Int64] = [:]
    @Published private(set) var scanning = false
    @Published private(set) var cleaning = false
    @Published private(set) var lastResult: Result?
    @Published var selected: Set<String> = Set(CleanupCategory.all.filter(\.suggested).map(\.id))

    let categories = CleanupCategory.all
    /// `NOTCHHUB_CLEANUP_HOME` points the cleaner at a fake home folder, so tests never touch real caches.
    nonisolated static let home: URL = ProcessInfo.processInfo.environment["NOTCHHUB_CLEANUP_HOME"]
        .map { URL(fileURLWithPath: $0, isDirectory: true) } ?? FileManager.default.homeDirectoryForCurrentUser
    private var home: URL { Self.home }
    private let log = Logger(subsystem: "dev.notchhub.NotchHub", category: "cleanup")

    var selectedTotal: Int64 { CleanupPlan.total(sizes, selected: selected) }

    func scan() {
        guard !scanning, !cleaning else { return }
        scanning = true
        let targets = categories.map { ($0.id, $0.url(home: home)) }
        Task.detached(priority: .utility) {
            var found: [String: Int64] = [:]
            for (id, url) in targets { found[id] = Self.size(of: url) }
            let measured = found
            await MainActor.run {
                self.sizes = measured
                self.scanning = false
            }
        }
    }

    func clean() {
        guard !cleaning, !selected.isEmpty else { return }
        cleaning = true
        let before = selectedTotal
        let roots = categories.filter { selected.contains($0.id) }.map { $0.url(home: home) }
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        Task.detached(priority: .utility) {
            var skipped = 0
            for root in roots { skipped += Self.emptyFolder(root, skipping: running) }
            var after: [String: Int64] = [:]
            for c in CleanupCategory.all { after[c.id] = Self.size(of: c.url(home: Self.home)) }
            let measured = after, notRemoved = skipped
            await MainActor.run {
                let remaining = CleanupPlan.total(measured, selected: self.selected)
                self.sizes = measured
                self.lastResult = Result(freed: max(0, before - remaining), skipped: notRemoved)
                self.cleaning = false
                self.log.info("Cleanup freed \(before - remaining, privacy: .public) bytes, skipped \(notRemoved, privacy: .public)")
            }
        }
    }

    /// Removes the direct children of `root`; returns how many couldn't be removed.
    nonisolated private static func emptyFolder(_ root: URL, skipping running: Set<String>) -> Int {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: root.path) else { return 0 }
        var skipped = 0
        for name in CleanupPlan.deletable(names, skipping: running) {
            let child = root.appendingPathComponent(name)
            guard CleanupPlan.isSafeChild(child, of: root) else { skipped += 1; continue }
            do {
                try fm.removeItem(at: child)
            } catch {
                // Protected by macOS or in use: leave it and report the count.
                skipped += 1
                Logger(subsystem: "dev.notchhub.NotchHub", category: "cleanup")
                    .debug("Skipped \(child.lastPathComponent, privacy: .private): \(error.localizedDescription, privacy: .public)")
            }
        }
        return skipped
    }

    /// Space the folder takes on disk; 0 when it doesn't exist.
    nonisolated private static func size(of url: URL) -> Int64 {
        let keys: [URLResourceKey] = [.totalFileAllocatedSizeKey, .isRegularFileKey]
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys,
                                                          options: [], errorHandler: { _, _ in true }) else { return 0 }
        var total: Int64 = 0
        for case let file as URL in walker {
            guard let v = try? file.resourceValues(forKeys: Set(keys)), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? 0)
        }
        return total
    }
}
