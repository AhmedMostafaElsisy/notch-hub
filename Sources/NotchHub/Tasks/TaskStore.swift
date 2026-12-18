import Foundation
import NotchHubCore
import os

/// Today's tasks, saved as JSON in ~/Library/Application Support/NotchHub/tasks.json.
@MainActor
final class TaskStore: ObservableObject {

    /// Sample tasks (demo mode; saved only in the demo's temporary folder).
    func loadDemo(_ demo: TaskList) { update(demo) }
    @Published private(set) var list = TaskList()
    @Published private(set) var lastError: String?

    private let log = Logger(subsystem: "notchhub", category: "tasks")
    private let fileURL: URL

    init() {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        // NOTCHHUB_DATA_DIR points at another folder (for trying things without touching your list).
        let dir = ProcessInfo.processInfo.environment["NOTCHHUB_DATA_DIR"].map { URL(fileURLWithPath: $0) }
            ?? support.appendingPathComponent("NotchHub")
        fileURL = dir.appendingPathComponent("tasks.json")
        load()
    }

    var today: [TodayTask] { list.today(now: Date(), calendar: .current) }
    var progress: (done: Int, total: Int) { list.progress(now: Date(), calendar: .current) }

    /// Returns false (and sets `lastError`) when the title is empty or too long.
    @discardableResult
    func add(_ title: String) -> Bool {
        do {
            update(try list.adding(title, now: Date()))
            return true
        } catch TaskList.InputError.tooLong {
            lastError = "Keep tasks under \(TaskList.maxTitleLength) characters."
        } catch {
            // Empty input: nothing to add, nothing to say.
        }
        return false
    }

    func toggle(_ id: UUID) { update(list.toggling(id, now: Date())) }
    func remove(_ id: UUID) { update(list.removing(id)) }
    func move(_ id: UUID, onto target: UUID) { update(list.moving(id, onto: target)) }

    private func update(_ next: TaskList) {
        list = next
        lastError = nil
        save()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            list = try decoder.decode(TaskList.self, from: data).pruned(now: Date(), keepDoneFor: 7 * 86400)
        } catch {
            // Keep the unreadable file aside rather than overwrite it.
            log.error("Tasks file unreadable: \(error.localizedDescription, privacy: .public)")
            let aside = fileURL.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            lastError = "Your saved tasks couldn't be read; the old file was kept as \(aside.lastPathComponent)."
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            try encoder.encode(list).write(to: fileURL, options: .atomic)
        } catch {
            log.error("Saving tasks failed: \(error.localizedDescription, privacy: .public)")
            lastError = "Couldn't save tasks: \(error.localizedDescription)"
        }
    }
}
