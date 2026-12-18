import Foundation

public enum GitHubDecoder {
    /// The GraphQL query behind `inbox(_:)`: review requests, my open PRs (with CI), and who I am.
    public static let inboxQuery = """
    query {
      viewer { login }
      reviews: search(query: "is:open is:pr review-requested:@me archived:false sort:updated-desc", type: ISSUE, first: 30) {
        nodes { ... on PullRequest { number title url isDraft updatedAt headRefOid author { login } repository { nameWithOwner } } }
      }
      mine: search(query: "is:open is:pr author:@me archived:false sort:updated-desc", type: ISSUE, first: 30) {
        nodes { ... on PullRequest { number title url isDraft updatedAt headRefOid reviewDecision author { login }
          repository { nameWithOwner } commits(last: 1) { nodes { commit { statusCheckRollup { state } } } } } }
      }
    }
    """

    private struct Response: Decodable {
        struct Login: Decodable { let login: String }
        struct Repo: Decodable { let nameWithOwner: String }
        struct Rollup: Decodable { let state: String? }
        struct Commit: Decodable { let statusCheckRollup: Rollup? }
        struct CommitNode: Decodable { let commit: Commit }
        struct Commits: Decodable { let nodes: [CommitNode] }
        struct PR: Decodable {
            let number: Int?
            let title: String?
            let url: URL?
            let isDraft: Bool?
            let updatedAt: Date?
            let reviewDecision: String?
            let author: Login?
            let repository: Repo?
            let commits: Commits?
            let headRefOid: String?
        }
        struct Search: Decodable { let nodes: [PR] }
        struct DataBlock: Decodable { let viewer: Login; let reviews: Search; let mine: Search }
        struct APIError: Decodable { let message: String }
        let data: DataBlock?
        let errors: [APIError]?
    }

    private static var decoder: JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public static func inbox(_ data: Data) throws -> GitHubInbox {
        let response: Response
        do { response = try decoder.decode(Response.self, from: data) } catch { throw GitHubError.api("Unexpected reply from GitHub") }
        if let message = response.errors?.first?.message { throw GitHubError.api(message) }
        guard let block = response.data else { throw GitHubError.api("Empty reply from GitHub") }
        return GitHubInbox(viewer: block.viewer.login,
                           reviewRequests: block.reviews.nodes.compactMap(pullRequest),
                           myPullRequests: block.mine.nodes.compactMap(pullRequest))
    }

    private static func pullRequest(_ node: Response.PR) -> PullRequest? {
        guard let number = node.number, let title = node.title, let url = node.url,
              let repo = node.repository?.nameWithOwner else { return nil }
        return PullRequest(repo: repo, number: number, title: title, url: url,
                           author: node.author?.login ?? "ghost", isDraft: node.isDraft ?? false,
                           updatedAt: node.updatedAt ?? .distantPast,
                           checks: CheckState(rollup: node.commits?.nodes.last?.commit.statusCheckRollup?.state),
                           review: ReviewState(decision: node.reviewDecision),
                           headSHA: node.headRefOid.flatMap { GitHubAction.isSHA($0) ? $0 : nil })
    }

    private struct RunsResponse: Decodable {
        struct Actor: Decodable { let login: String }
        struct Run: Decodable {
            let id: Int
            let name: String?
            let display_title: String?
            let head_branch: String?
            let status: String?
            let conclusion: String?
            let event: String?
            let html_url: URL?
            let updated_at: Date?
            let actor: Actor?
        }
        let workflow_runs: [Run]
    }

    public static func runs(_ data: Data, repo: String) throws -> [WorkflowRun] {
        let response: RunsResponse
        do { response = try decoder.decode(RunsResponse.self, from: data) } catch { throw GitHubError.api("Unexpected reply from GitHub") }
        return response.workflow_runs.compactMap { r in
            guard let url = r.html_url else { return nil }
            return WorkflowRun(id: r.id, repo: repo, workflow: r.name ?? "Workflow", title: r.display_title ?? "",
                               branch: r.head_branch ?? "", state: RunState(status: r.status ?? "", conclusion: r.conclusion),
                               event: r.event ?? "", actor: r.actor?.login ?? "", url: url,
                               updatedAt: r.updated_at ?? .distantPast)
        }
    }

    public struct Repo: Decodable, Equatable, Sendable, Identifiable {
        public let full_name: String
        public let `private`: Bool
        public let pushed_at: Date?
        public var id: String { full_name }
    }

    public static func repos(_ data: Data) throws -> [Repo] {
        do { return try decoder.decode([Repo].self, from: data).filter { RepoName.isValid($0.full_name) } }
        catch { throw GitHubError.api("Unexpected reply from GitHub") }
    }
}
