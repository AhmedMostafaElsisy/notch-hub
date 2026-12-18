import Foundation
import Testing
@testable import NotchHubCore

@Suite("GitHub actions")
struct GitHubActionTests {
    private func pr(_ n: Int = 7, repo: String = "acme/app", draft: Bool = false, checks: CheckState? = .success,
                    review: ReviewState? = .approved) -> PullRequest {
        PullRequest(repo: repo, number: n, title: "t", url: URL(string: "https://github.com/\(repo)/pull/\(n)")!,
                    author: "me", isDraft: draft, updatedAt: Date(), checks: checks, review: review,
                    headSHA: String(repeating: "a", count: 40))
    }
    private func run(_ state: RunState, repo: String = "acme/app") -> WorkflowRun {
        WorkflowRun(id: 99, repo: repo, workflow: "CI", title: "t", branch: "main", state: state, event: "push",
                    actor: "me", url: URL(string: "https://github.com/\(repo)/actions/runs/99")!, updatedAt: Date())
    }

    @Test func rerunFailedJobs() throws {
        let r = try #require(GitHubAction.rerunFailed(run(.failure)).request)
        #expect(r.method == "POST" && r.path == "/repos/acme/app/actions/runs/99/rerun-failed-jobs" && r.body == nil)
    }

    @Test func approveReview() throws {
        let r = try #require(GitHubAction.approve(pr()).request)
        #expect(r.method == "POST" && r.path == "/repos/acme/app/pulls/7/reviews")
        #expect(r.body == ["event": "APPROVE", "commit_id": String(repeating: "a", count: 40)])
    }

    @Test func mergeWithMethod() throws {
        let r = try #require(GitHubAction.merge(pr(), .squash).request)
        #expect(r.method == "PUT" && r.path == "/repos/acme/app/pulls/7/merge")
        #expect(r.body == ["merge_method": "squash", "sha": String(repeating: "a", count: 40)])
    }

    @Test func withoutTheCommitNothingIsApprovedOrMerged() {
        let unseen = PullRequest(repo: "acme/app", number: 1, title: "t", url: URL(string: "https://github.com/acme/app/pull/1")!,
                                 author: "me", isDraft: false, updatedAt: Date(), checks: .success, review: .approved)
        #expect(GitHubAction.approve(unseen).request == nil)
        #expect(GitHubAction.merge(unseen, .merge).request == nil)
        #expect(!GitHubAction.canMerge(unseen))
        #expect(GitHubAction.isSHA(String(repeating: "0f", count: 20)))
        #expect(!GitHubAction.isSHA("abc"))
    }

    @Test func badRepoNamesBuildNothing() {
        #expect(GitHubAction.approve(pr(repo: "acme/../evil")).request == nil)
        #expect(GitHubAction.rerunFailed(run(.failure, repo: "x")).request == nil)
    }

    @Test func whenEachActionIsOffered() {
        #expect(GitHubAction.canRerun(run(.failure)))
        #expect(!GitHubAction.canRerun(run(.success)))
        #expect(GitHubAction.canMerge(pr()))
        #expect(!GitHubAction.canMerge(pr(draft: true)))
        #expect(!GitHubAction.canMerge(pr(checks: .failure)))
        #expect(!GitHubAction.canMerge(pr(checks: .pending)))
        #expect(!GitHubAction.canMerge(pr(review: .changesRequested)))
        #expect(GitHubAction.canMerge(pr(checks: nil, review: nil)))
    }
}
