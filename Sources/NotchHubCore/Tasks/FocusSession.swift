import Foundation

/// A focus timer: a fixed number of minutes, optionally for one task.
public struct FocusSession: Equatable, Sendable {
    public let duration: TimeInterval
    public let task: String?
    public let startedAt: Date

    /// Between 1 and 180 minutes.
    public init(minutes: Int, task: String?, startedAt: Date) {
        duration = TimeInterval(min(max(minutes, 1), 180) * 60)
        self.task = task
        self.startedAt = startedAt
    }

    public var endsAt: Date { startedAt.addingTimeInterval(duration) }

    public func remaining(at now: Date) -> TimeInterval { max(0, endsAt.timeIntervalSince(now)) }

    public func isFinished(at now: Date) -> Bool { now >= endsAt }

    public func progress(at now: Date) -> Double { min(1, max(0, now.timeIntervalSince(startedAt) / duration)) }
}
