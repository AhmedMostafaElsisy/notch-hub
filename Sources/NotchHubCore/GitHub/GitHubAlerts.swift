import Foundation

/// What the GitHub tab knew at one poll; compared with the next to decide what to announce.
public struct GitHubSnapshot: Equatable, Sendable {
    public let viewer: String
    public let reviewRequests: [PullRequest]
    public let runs: [WorkflowRun]
    public init(viewer: String, reviewRequests: [PullRequest], runs: [WorkflowRun]) {
        self.viewer = viewer
        self.reviewRequests = reviewRequests
        self.runs = runs
    }
}

public enum GitHubAlert: Equatable, Sendable {
    case reviewRequested(PullRequest)
    case runFailed(WorkflowRun)
    /// Only for runs you started, so others' green builds stay quiet.
    case runPassed(WorkflowRun)
}

public enum GitHubAlerts {
    /// This poll's runs, plus the last known runs of repos that failed to load this time, so a
    /// network blip neither empties the list nor makes old failures look new on the next poll.
    public static func carryOver(_ fresh: [WorkflowRun], from old: GitHubSnapshot?, failedRepos: Set<String>) -> [WorkflowRun] {
        guard let old, !failedRepos.isEmpty else { return fresh }
        let failed = Set(failedRepos.map { $0.lowercased() })
        return fresh + old.runs.filter { failed.contains($0.repo.lowercased()) }
    }

    public static func between(_ old: GitHubSnapshot?, _ new: GitHubSnapshot) -> [GitHubAlert] {
        guard let old else { return [] }  // first load: everything is "new", announce nothing
        let knownPRs = Set(old.reviewRequests.map(\.id))
        let reviews = new.reviewRequests.filter { !knownPRs.contains($0.id) }.map(GitHubAlert.reviewRequested)

        let oldRuns = Dictionary(old.runs.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let runs: [GitHubAlert] = new.runs.compactMap { run in
            if let before = oldRuns[run.id], before.state.isFinished { return nil }  // already announced or seen done
            switch run.state {
            case .failure: return .runFailed(run)
            case .success where run.actor == new.viewer && oldRuns[run.id] != nil: return .runPassed(run)
            default: return nil
            }
        }
        return reviews + runs
    }
}
