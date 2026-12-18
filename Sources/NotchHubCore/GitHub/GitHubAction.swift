import Foundation

public enum MergeMethod: String, CaseIterable, Sendable {
    case merge, squash, rebase

    public var title: String {
        switch self {
        case .merge: return "Create a merge commit"
        case .squash: return "Squash and merge"
        case .rebase: return "Rebase and merge"
        }
    }
}

/// Things you can do to GitHub from the notch, as REST calls.
public enum GitHubAction: Equatable, Sendable {
    case rerunFailed(WorkflowRun)
    case approve(PullRequest)
    case merge(PullRequest, MergeMethod)

    public struct Request: Equatable, Sendable {
        public let method: String
        public let path: String
        public let body: [String: String]?
    }

    /// Nil when the repository name is not a plain owner/name.
    public var request: Request? {
        switch self {
        case .rerunFailed(let run):
            guard RepoName.isValid(run.repo) else { return nil }
            return Request(method: "POST", path: "/repos/\(run.repo)/actions/runs/\(run.id)/rerun-failed-jobs", body: nil)
        case .approve(let pr):
            guard RepoName.isValid(pr.repo) else { return nil }
            guard let sha = pr.headSHA else { return nil }
            return Request(method: "POST", path: "/repos/\(pr.repo)/pulls/\(pr.number)/reviews",
                           body: ["event": "APPROVE", "commit_id": sha])
        case .merge(let pr, let method):
            // GitHub refuses the merge if the branch moved past `sha` since you looked.
            guard RepoName.isValid(pr.repo), let sha = pr.headSHA else { return nil }
            return Request(method: "PUT", path: "/repos/\(pr.repo)/pulls/\(pr.number)/merge",
                           body: ["merge_method": method.rawValue, "sha": sha])
        }
    }

    /// A full 40-character commit id.
    public static func isSHA(_ value: String) -> Bool {
        value.count == 40 && value.allSatisfy { $0.isHexDigit }
    }

    public static func canRerun(_ run: WorkflowRun) -> Bool { run.state == .failure }

    /// Ready as far as we can see; GitHub still checks branch protection when you merge.
    public static func canMerge(_ pr: PullRequest) -> Bool {
        pr.headSHA != nil && !pr.isDraft && pr.checks != .failure && pr.checks != .pending && pr.review != .changesRequested
    }
}
