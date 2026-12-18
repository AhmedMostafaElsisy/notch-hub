import Foundation

public struct TaskItem: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let title: String
    public let createdAt: Date
    public let doneAt: Date?

    func with(doneAt: Date?) -> TaskItem {
        TaskItem(id: id, title: title, createdAt: createdAt, doneAt: doneAt)
    }
}

/// A task as shown in today's list.
public struct TodayTask: Identifiable, Equatable, Sendable {
    public let item: TaskItem
    /// The day an unfinished task was added, when that was before today.
    public let carriedFrom: Date?
    public var id: UUID { item.id }
}

/// The whole task list. Immutable: every change returns a new list.
public struct TaskList: Equatable, Codable, Sendable {
    public enum InputError: Error, Equatable { case empty, tooLong }

    public static let maxTitleLength = 200
    public let items: [TaskItem]

    public init(items: [TaskItem] = []) { self.items = items }

    public func adding(_ title: String, now: Date, id: UUID = UUID()) throws -> TaskList {
        let clean = title.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty else { throw InputError.empty }
        guard clean.count <= Self.maxTitleLength else { throw InputError.tooLong }
        return TaskList(items: items + [TaskItem(id: id, title: clean, createdAt: now, doneAt: nil)])
    }

    public func toggling(_ id: UUID, now: Date) -> TaskList {
        TaskList(items: items.map { $0.id == id ? $0.with(doneAt: $0.doneAt == nil ? now : nil) : $0 })
    }

    public func removing(_ id: UUID) -> TaskList {
        TaskList(items: items.filter { $0.id != id })
    }

    /// Puts `id` where `target` is, shifting the rest (drag and drop in the list).
    public func moving(_ id: UUID, onto target: UUID) -> TaskList {
        guard id != target, let from = items.firstIndex(where: { $0.id == id }),
              let to = items.firstIndex(where: { $0.id == target }) else { return self }
        var copy = items
        let item = copy.remove(at: from)
        copy.insert(item, at: to)
        return TaskList(items: copy)
    }

    /// Open tasks (older ones carried over, oldest first), then the ones finished today.
    public func today(now: Date, calendar: Calendar) -> [TodayTask] {
        let startOfToday = calendar.startOfDay(for: now)
        let open = items.filter { $0.doneAt == nil }.map { item in
            let day = calendar.startOfDay(for: item.createdAt)
            return TodayTask(item: item, carriedFrom: day < startOfToday ? day : nil)
        }
        let doneToday = items
            .filter { $0.doneAt.map { calendar.isDate($0, inSameDayAs: now) } ?? false }
            .map { TodayTask(item: $0, carriedFrom: nil) }
        return open + doneToday
    }

    public func progress(now: Date, calendar: Calendar) -> (done: Int, total: Int) {
        let list = today(now: now, calendar: calendar)
        return (list.filter { $0.item.doneAt != nil }.count, list.count)
    }

    /// Forgets finished tasks older than `keepDoneFor`, so the file stays small.
    public func pruned(now: Date, keepDoneFor: TimeInterval) -> TaskList {
        TaskList(items: items.filter { item in
            guard let done = item.doneAt else { return true }
            return now.timeIntervalSince(done) < keepDoneFor
        })
    }
}
