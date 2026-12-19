import Foundation
import Testing
@testable import NotchHubCore

enum Fixtures {
    static let graphql = """
    {"data":{"viewer":{"login":"me"},
     "reviews":{"issueCount":1,"nodes":[
       {"number":12,"title":"Add login","url":"https://github.com/org/app/pull/12","isDraft":false,
        "updatedAt":"2026-12-18T10:00:00Z","author":{"login":"sara"},"repository":{"nameWithOwner":"org/app"}},
       {}]},
     "mine":{"issueCount":1,"nodes":[
       {"number":3,"title":"Fix CI","url":"https://github.com/me/tool/pull/3","isDraft":true,
        "updatedAt":"2026-12-17T09:00:00Z","reviewDecision":"CHANGES_REQUESTED","author":{"login":"me"},
        "repository":{"nameWithOwner":"me/tool"},
        "commits":{"nodes":[{"commit":{"statusCheckRollup":{"state":"FAILURE"}}}]}}]}}}
    """

    static let runs = """
    {"total_count":2,"workflow_runs":[
     {"id":101,"name":"CI","display_title":"Fix CI","head_branch":"main","status":"completed","conclusion":"failure",
      "event":"push","html_url":"https://github.com/org/app/actions/runs/101","run_number":7,
      "created_at":"2026-12-18T10:00:00Z","updated_at":"2026-12-18T10:05:00Z","actor":{"login":"me"}},
     {"id":100,"name":"Deploy","display_title":"Release","head_branch":"main","status":"in_progress","conclusion":null,
      "event":"workflow_dispatch","html_url":"https://github.com/org/app/actions/runs/100","run_number":3,
      "created_at":"2026-12-18T09:00:00Z","updated_at":"2026-12-18T09:01:00Z","actor":{"login":"sara"}}]}
    """
}

@Suite("GitHub decoding")
struct GitHubDecodingTests {
    @Test func decodesReviewRequestsAndMyPRs() throws {
        let inbox = try GitHubDecoder.inbox(Data(Fixtures.graphql.utf8))
        #expect(inbox.viewer == "me")
        #expect(inbox.reviewRequests.count == 1)  // the empty node is skipped
        let pr = try #require(inbox.reviewRequests.first)
        #expect(pr.repo == "org/app")
        #expect(pr.number == 12)
        #expect(pr.author == "sara")
        #expect(pr.checks == nil)

        let mine = try #require(inbox.myPullRequests.first)
        #expect(mine.isDraft)
        #expect(mine.checks == .failure)
        #expect(mine.review == .changesRequested)
    }

    @Test func graphqlErrorsAreReported() {
        let body = #"{"errors":[{"message":"Bad credentials"}]}"#
        #expect(throws: GitHubError.api("Bad credentials")) { try GitHubDecoder.inbox(Data(body.utf8)) }
    }

    @Test func decodesWorkflowRuns() throws {
        let runs = try GitHubDecoder.runs(Data(Fixtures.runs.utf8), repo: "org/app")
        #expect(runs.count == 2)
        #expect(runs[0].state == .failure)
        #expect(runs[0].actor == "me")
        #expect(runs[0].repo == "org/app")
        #expect(runs[1].state == .running)
    }

    @Test(arguments: [
        ("queued", nil, RunState.queued), ("in_progress", nil, .running), ("completed", "success", .success),
        ("completed", "failure", .failure), ("completed", "timed_out", .failure), ("completed", "cancelled", .cancelled),
        ("completed", "skipped", .other),
    ] as [(String, String?, RunState)])
    func runStateFromStatusAndConclusion(status: String, conclusion: String?, state: RunState) {
        #expect(RunState(status: status, conclusion: conclusion) == state)
    }
}

@Suite("GitHub repo names")
struct RepoNameTests {
    @Test(arguments: ["octo/repo", "my-org/mobile_sdk", "a.b/c-d.e"])
    func acceptsOwnerSlashRepo(name: String) { #expect(RepoName.isValid(name)) }

    @Test(arguments: ["", "repo", "a/b/c", "../x", "a/..", "a b/c", "a/b?x=1", "-a/b"])
    func rejectsAnythingElse(name: String) { #expect(!RepoName.isValid(name)) }
}

@Suite("GitHub alerts")
struct GitHubAlertTests {
    let t = Date(timeIntervalSince1970: 1_800_000_000)

    func pr(_ n: Int, repo: String = "org/app") -> PullRequest {
        PullRequest(repo: repo, number: n, title: "PR \(n)", url: URL(string: "https://github.com/\(repo)/pull/\(n)")!,
                    author: "sara", isDraft: false, updatedAt: t, checks: nil, review: nil)
    }

    func run(_ id: Int, _ state: RunState, actor: String = "me") -> WorkflowRun {
        WorkflowRun(id: id, repo: "org/app", workflow: "CI", title: "t", branch: "main", state: state, event: "push",
                    actor: actor, url: URL(string: "https://github.com/org/app/actions/runs/\(id)")!, updatedAt: t)
    }

    @Test func firstLoadNeverAlerts() {
        let now = GitHubSnapshot(viewer: "me", reviewRequests: [pr(1)], runs: [run(1, .failure)])
        #expect(GitHubAlerts.between(nil, now).isEmpty)
    }

    @Test func newReviewRequestAlerts() {
        let old = GitHubSnapshot(viewer: "me", reviewRequests: [pr(1)], runs: [])
        let new = GitHubSnapshot(viewer: "me", reviewRequests: [pr(1), pr(2)], runs: [])
        #expect(GitHubAlerts.between(old, new) == [.reviewRequested(pr(2))])
    }

    @Test func runThatFailsAlertsOnce() {
        let running = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(5, .running)])
        let failed = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(5, .failure)])
        #expect(GitHubAlerts.between(running, failed) == [.runFailed(run(5, .failure))])
        #expect(GitHubAlerts.between(failed, failed).isEmpty)
    }

    @Test func aNewRunThatAlreadyFailedAlerts() {
        let old = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [])
        let new = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(9, .failure, actor: "sara")])
        #expect(GitHubAlerts.between(old, new) == [.runFailed(run(9, .failure, actor: "sara"))])
    }

    @Test func myRunPassingAlertsButSomeoneElsesDoesNot() {
        let old = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(1, .running), run(2, .running, actor: "sara")])
        let new = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(1, .success), run(2, .success, actor: "sara")])
        #expect(GitHubAlerts.between(old, new) == [.runPassed(run(1, .success))])
    }

    @Test func latestRunPerWorkflowNewestFirst() {
        let older = WorkflowRun(id: 1, repo: "org/app", workflow: "CI", title: "a", branch: "main", state: .success,
                                event: "push", actor: "me", url: URL(string: "https://github.com")!, updatedAt: t)
        let newer = WorkflowRun(id: 2, repo: "org/app", workflow: "CI", title: "b", branch: "main", state: .failure,
                                event: "push", actor: "me", url: URL(string: "https://github.com")!, updatedAt: t.addingTimeInterval(60))
        let deploy = WorkflowRun(id: 3, repo: "org/app", workflow: "Deploy", title: "c", branch: "main", state: .running,
                                 event: "push", actor: "me", url: URL(string: "https://github.com")!, updatedAt: t.addingTimeInterval(30))
        #expect(WorkflowRun.latestPerWorkflow([older, deploy, newer]).map(\.id) == [2, 3])
    }
}

@Suite("Watched repo filter")
struct WatchedRepoFilterTests {
    func pr(_ repo: String) -> PullRequest {
        PullRequest(repo: repo, number: 1, title: "t", url: URL(string: "https://github.com/\(repo)/pull/1")!,
                    author: "a", isDraft: false, updatedAt: .distantPast, checks: nil, review: nil)
    }

    @Test func nothingPickedShowsEverything() {
        #expect(WatchedRepos.filter([pr("a/x"), pr("b/y")], watched: []).count == 2)
    }

    @Test func pickedReposLimitTheList() {
        #expect(WatchedRepos.filter([pr("a/x"), pr("b/y"), pr("c/z")], watched: ["b/y", "c/z"]).map(\.repo) == ["b/y", "c/z"])
    }

    @Test func matchingIgnoresCase() {
        #expect(WatchedRepos.filter([pr("Org/App")], watched: ["org/app"]).count == 1)
    }
}

@Suite("Runs when a repo fails to load")
struct RunCarryOverTests {
    let t = Date(timeIntervalSince1970: 1_800_000_000)
    func run(_ id: Int, repo: String, _ state: RunState) -> WorkflowRun {
        WorkflowRun(id: id, repo: repo, workflow: "CI", title: "t", branch: "main", state: state, event: "push",
                    actor: "me", url: URL(string: "https://github.com/\(repo)/actions/runs/\(id)")!, updatedAt: t)
    }

    @Test func keepsLastKnownRunsOfAFailedRepo() {
        let old = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(1, repo: "org/a", .failure), run(2, repo: "org/b", .success)])
        let fresh = [run(3, repo: "org/b", .success)]
        let merged = GitHubAlerts.carryOver(fresh, from: old, failedRepos: ["org/a"])
        #expect(merged.map(\.id).sorted() == [1, 3])
    }

    @Test func aBlipDoesNotReannounceOldFailures() {
        let old = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(1, repo: "org/a", .failure)])
        // Poll 2: org/a failed to load. Poll 3: it loads again with the same failed run.
        let mid = GitHubSnapshot(viewer: "me", reviewRequests: [],
                                 runs: GitHubAlerts.carryOver([], from: old, failedRepos: ["org/a"]))
        #expect(GitHubAlerts.between(old, mid).isEmpty)
        let back = GitHubSnapshot(viewer: "me", reviewRequests: [], runs: [run(1, repo: "org/a", .failure)])
        #expect(GitHubAlerts.between(mid, back).isEmpty)
    }

    @Test func nothingToCarryOnFirstLoad() {
        #expect(GitHubAlerts.carryOver([], from: nil, failedRepos: ["org/a"]).isEmpty)
    }
}
