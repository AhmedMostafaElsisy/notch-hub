import Foundation

public enum GitHubError: Error, Equatable, Sendable {
    /// No token, or GitHub rejected it.
    case unauthorized
    case rateLimited(resetAt: Date?)
    case api(String)
    case network(String)
}

public enum CheckState: Equatable, Sendable {
    case pending, success, failure

    init?(rollup: String?) {
        switch rollup {
        case "SUCCESS": self = .success
        case "FAILURE", "ERROR": self = .failure
        case "PENDING", "EXPECTED": self = .pending
        default: return nil
        }
    }
}

public enum ReviewState: Equatable, Sendable {
    case approved, changesRequested, required

    init?(decision: String?) {
        switch decision {
        case "APPROVED": self = .approved
        case "CHANGES_REQUESTED": self = .changesRequested
        case "REVIEW_REQUIRED": self = .required
        default: return nil
        }
    }
}

public struct PullRequest: Identifiable, Equatable, Hashable, Sendable {
    public let repo: String
    public let number: Int
    public let title: String
    public let url: URL
    public let author: String
    public let isDraft: Bool
    public let updatedAt: Date
    public let checks: CheckState?
    public let review: ReviewState?
    /// The commit you saw; approve and merge are pinned to it, so new pushes aren't approved unseen.
    public let headSHA: String?
    public var id: String { "\(repo)#\(number)" }

    public init(repo: String, number: Int, title: String, url: URL, author: String, isDraft: Bool,
                updatedAt: Date, checks: CheckState?, review: ReviewState?, headSHA: String? = nil) {
        self.headSHA = headSHA
        self.repo = repo
        self.number = number
        self.title = title
        self.url = url
        self.author = author
        self.isDraft = isDraft
        self.updatedAt = updatedAt
        self.checks = checks
        self.review = review
    }
}

public enum RunState: Equatable, Sendable {
    case queued, running, success, failure, cancelled, other

    public init(status: String, conclusion: String?) {
        switch status {
        case "queued", "waiting", "requested", "pending": self = .queued
        case "in_progress": self = .running
        case "completed":
            switch conclusion {
            case "success": self = .success
            case "failure", "timed_out", "startup_failure": self = .failure
            case "cancelled": self = .cancelled
            default: self = .other
            }
        default: self = .other
        }
    }

    public var isFinished: Bool { self != .queued && self != .running }
}

public struct WorkflowRun: Identifiable, Equatable, Hashable, Sendable {
    public let id: Int
    public let repo: String
    public let workflow: String
    public let title: String
    public let branch: String
    public let state: RunState
    public let event: String
    public let actor: String
    public let url: URL
    public let updatedAt: Date

    public init(id: Int, repo: String, workflow: String, title: String, branch: String, state: RunState,
                event: String, actor: String, url: URL, updatedAt: Date) {
        self.id = id
        self.repo = repo
        self.workflow = workflow
        self.title = title
        self.branch = branch
        self.state = state
        self.event = event
        self.actor = actor
        self.url = url
        self.updatedAt = updatedAt
    }

    /// The newest run of each workflow in each repo, newest first.
    public static func latestPerWorkflow(_ runs: [WorkflowRun]) -> [WorkflowRun] {
        var latest: [String: WorkflowRun] = [:]
        for run in runs {
            let key = "\(run.repo)|\(run.workflow)"
            if let existing = latest[key], existing.updatedAt >= run.updatedAt { continue }
            latest[key] = run
        }
        return latest.values.sorted { $0.updatedAt > $1.updatedAt }
    }
}

public struct GitHubInbox: Equatable, Sendable {
    public let viewer: String
    public let reviewRequests: [PullRequest]
    public let myPullRequests: [PullRequest]
}

public enum RepoName {
    /// "owner/repo" with GitHub's allowed characters only: safe to put in an API path.
    public static func isValid(_ name: String) -> Bool {
        let parts = name.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2 else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part != "." && part != ".." && !part.hasPrefix("-")
                && part.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil
        }
    }
}

public enum WatchedRepos {
    /// The PRs in the repos you picked; with none picked, all of them.
    public static func filter(_ prs: [PullRequest], watched: [String]) -> [PullRequest] {
        guard !watched.isEmpty else { return prs }
        let names = Set(watched.map { $0.lowercased() })
        return prs.filter { names.contains($0.repo.lowercased()) }
    }
}
