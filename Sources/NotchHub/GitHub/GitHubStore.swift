import AppKit
import NotchHubCore
import os

/// Polls GitHub every minute: review requests, my PRs, and Actions runs of the repos you watch.
@MainActor
final class GitHubStore: ObservableObject {

    /// Sample PRs and runs; nothing is fetched (demo mode).
    func loadDemo(reviews: [PullRequest], mine: [PullRequest], runs demoRuns: [WorkflowRun]) {
        connection = .connected("you", .githubCLI)
        reviewRequests = reviews
        myPullRequests = mine
        runs = demoRuns
        lastUpdated = Date()
    }
    enum Connection: Equatable { case checking, signedOut, connected(String, GitHubAuth.Source) }

    @Published private(set) var connection: Connection = .checking
    @Published private(set) var reviewRequests: [PullRequest] = []
    @Published private(set) var myPullRequests: [PullRequest] = []
    @Published private(set) var runs: [WorkflowRun] = []
    @Published private(set) var lastError: String?
    @Published private(set) var lastUpdated: Date?
    @Published private(set) var isRefreshing = false
    @Published private(set) var availableRepos: [GitHubDecoder.Repo] = []
    @Published private(set) var loadingRepos = false
    /// An action in flight (by its id), and the result of the last one.
    @Published private(set) var busyAction: String?
    @Published private(set) var actionResult: (ok: Bool, text: String)?
    /// Repos you picked. They limit every section (and alerts); none picked means everything.
    @Published private(set) var watchedRepos: [String] {
        didSet {
            UserDefaults.standard.set(watchedRepos, forKey: Self.watchedKey)
            applyFilter()
        }
    }
    /// Unfiltered results of the last poll.
    private var inbox: GitHubInbox?

    var onAlert: ((GitHubAlert) -> Void)?

    private static let watchedKey = "github.watchedRepos"
    private static let pollInterval: TimeInterval = 60
    private let log = Logger(subsystem: "notchhub", category: "github")
    private var client: GitHubClient?
    private var snapshot: GitHubSnapshot?
    private var pollTask: Task<Void, Never>?
    private var pausedUntil: Date?
    /// Set after GitHub rejects the pasted token, until a new one is saved.
    private var ignoreKeychainToken = false
    /// Counts actions, so an old action's timer doesn't clear a newer action's message.
    private var actionCount = 0

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: Self.watchedKey) ?? []
        watchedRepos = saved.filter(RepoName.isValid)
    }

    /// Whether the notch panel is open: polls every minute then, every few minutes otherwise.
    private var panelOpen = false

    func start() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            await self?.connect()
            while !Task.isCancelled {
                let wait = Schedules.githubPoll(panelOpen: self?.panelOpen ?? false)
                try? await Task.sleep(for: .seconds(wait))
                guard let self else { return }
                // Signed out (no token yet, or a bad one): try again, so a later `gh auth login` is noticed.
                if self.client == nil { await self.connect() } else { await self.refresh() }
            }
        }
    }

    /// Opening the panel refreshes at once when the lists are more than a minute old.
    func setPanelOpen(_ open: Bool) {
        panelOpen = open
        guard open, client != nil else { return }
        if let last = lastUpdated, Date().timeIntervalSince(last) < Self.pollInterval { return }
        Task { await refresh() }
    }

    func stop() { pollTask?.cancel() }

    func connect() async {
        connection = .checking
        guard let (token, source) = await GitHubAuth.token(skipKeychain: ignoreKeychainToken) else {
            client = nil
            connection = .signedOut
            return
        }
        client = GitHubClient(token: token)
        snapshot = nil
        connection = .connected("", source)
        await refresh()
    }

    func saveToken(_ token: String) {
        guard GitHubAuth.saveToken(token) else { lastError = "Couldn't save the token in the Keychain."; return }
        ignoreKeychainToken = false
        Task { await connect() }
    }

    func signOutOfToken() {
        GitHubAuth.deleteToken()
        Task { await connect() }
    }

    func refresh() async {
        guard let client, !isRefreshing else { return }
        if let pausedUntil, pausedUntil > Date() { return }
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let inbox = try await client.inbox()
            var allRuns: [WorkflowRun] = []
            var repoErrors: [String] = []
            var failedRepos: Set<String> = []
            for repo in watchedRepos {
                do { allRuns += try await client.runs(repo: repo) } catch let error as GitHubError {
                    // Sign-in and rate-limit problems affect every request: handle them below.
                    switch error {
                    case .unauthorized, .rateLimited: throw error
                    default: break
                    }
                    repoErrors.append("\(repo): \(Self.describe(error))")
                    failedRepos.insert(repo)
                } catch {
                    repoErrors.append("\(repo): \(Self.describe(error))")
                    failedRepos.insert(repo)
                }
            }
            allRuns = GitHubAlerts.carryOver(allRuns, from: snapshot, failedRepos: failedRepos)
            if case .connected(_, let source) = connection { connection = .connected(inbox.viewer, source) }
            self.inbox = inbox
            applyFilter()
            runs = WorkflowRun.latestPerWorkflow(allRuns)
            lastUpdated = Date()
            lastError = repoErrors.first

            let next = GitHubSnapshot(viewer: inbox.viewer, reviewRequests: reviewRequests, runs: allRuns)
            GitHubAlerts.between(snapshot, next).forEach { onAlert?($0) }
            snapshot = next
        } catch GitHubError.unauthorized {
            if case .connected(_, .keychain) = connection {
                // A bad pasted token must not hide a working `gh` login: use that until a new token is saved.
                ignoreKeychainToken = true
                lastError = "GitHub rejected the pasted token. Paste a new one, or sign in with `gh auth login`."
            } else {
                lastError = "GitHub rejected the token. Sign in again with `gh auth login`, or paste a new token."
            }
            connection = .signedOut
            self.client = nil
        } catch GitHubError.rateLimited(let reset) {
            pausedUntil = reset ?? Date().addingTimeInterval(15 * 60)
            lastError = "GitHub rate limit reached; pausing until \((pausedUntil ?? Date()).formatted(date: .omitted, time: .shortened))."
        } catch {
            log.error("GitHub refresh failed: \(Self.describe(error), privacy: .public)")
            lastError = Self.describe(error)
        }
    }

    private func applyFilter() {
        reviewRequests = WatchedRepos.filter(inbox?.reviewRequests ?? [], watched: watchedRepos)
        myPullRequests = WatchedRepos.filter(inbox?.myPullRequests ?? [], watched: watchedRepos)
        // Drop runs of repos you just unticked, without waiting for the next poll.
        let names = Set(watchedRepos.map { $0.lowercased() })
        runs = runs.filter { names.contains($0.repo.lowercased()) }
    }

    func loadRepos() {
        guard let client, !loadingRepos else { return }
        loadingRepos = true
        Task {
            defer { loadingRepos = false }
            do { availableRepos = try await client.repos() } catch { lastError = Self.describe(error) }
        }
    }

    func setWatched(_ repo: String, _ watched: Bool) {
        guard RepoName.isValid(repo) else { return }
        watchedRepos = watched ? (watchedRepos + [repo]).uniqued().sorted() : watchedRepos.filter { $0 != repo }
        // A new repo's old failures are not news: reset the baseline instead of alerting.
        snapshot = nil
        Task { await refresh() }
    }

    func clearWatched() {
        watchedRepos = []
        snapshot = nil
        Task { await refresh() }
    }

    func perform(_ action: GitHubAction) {
        guard let client, busyAction == nil else { return }
        let key = Self.key(action)
        busyAction = key
        actionCount += 1
        let thisAction = actionCount
        Task {
            do {
                try await client.perform(action)
                actionResult = (true, Self.doneText(action))
                // A background poll may be running with the old state: wait for it, then load again.
                while isRefreshing { try? await Task.sleep(for: .milliseconds(200)) }
                await refresh()
            } catch {
                actionResult = (false, Self.describe(error))
            }
            busyAction = nil
            try? await Task.sleep(for: .seconds(6))
            if actionCount == thisAction { actionResult = nil }
        }
    }

    static func key(_ action: GitHubAction) -> String {
        switch action {
        case .rerunFailed(let run): return "run:\(run.id)"
        case .approve(let pr), .merge(let pr, _): return "pr:\(pr.id)"
        }
    }

    private static func doneText(_ action: GitHubAction) -> String {
        switch action {
        case .rerunFailed(let run): return "Re-running failed jobs of \(run.workflow)"
        case .approve(let pr): return "Approved #\(pr.number)"
        case .merge(let pr, _): return "Merged #\(pr.number)"
        }
    }

    func open(_ url: URL) {
        guard url.scheme == "https", url.host == "github.com" else { return }
        NSWorkspace.shared.open(url)
    }

    static func describe(_ error: Error) -> String {
        switch error as? GitHubError {
        case .unauthorized: return "Not signed in to GitHub."
        case .rateLimited: return "GitHub rate limit reached."
        case .api(let message): return message
        case .network(let message): return "Can't reach GitHub: \(message)"
        case nil: return error.localizedDescription
        }
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
