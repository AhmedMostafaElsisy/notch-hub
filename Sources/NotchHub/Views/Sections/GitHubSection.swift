import NotchHubCore
import SwiftUI

/// Reviews waiting for you, your PRs with CI, and Actions runs of your picked repos.
struct GitHubSection: View {
    @EnvironmentObject var github: GitHubStore
    @State private var section: Part = .reviews
    @State private var pickingRepos = false
    /// Approve and merge wait for a second click here.
    @State private var confirming: GitHubAction?

    enum Part: Hashable { case reviews, mine, actions }

    var body: some View {
        SectionCard(title: "GitHub", symbol: "arrow.triangle.pull", accent: Theme.Accent.github) {
            if case .connected = github.connection, !pickingRepos {
                HStack(spacing: 4) {
                    PillPicker(options: [(Part.reviews, "Reviews \(github.reviewRequests.count)"),
                                         (.mine, "Mine \(github.myPullRequests.count)"),
                                         (.actions, failedCount > 0 ? "CI \(failedCount)✕" : "CI")],
                               selection: $section)
                    menu
                }
            }
        } content: {
            VStack(alignment: .leading, spacing: 6) {
                switch github.connection {
                case .checking:
                    ProgressView().controlSize(.small).frame(maxWidth: .infinity)
                case .signedOut:
                    SignInView()
                case .connected:
                    if pickingRepos {
                        RepoPicker { pickingRepos = false }
                    } else if github.lastUpdated == nil && github.lastError == nil {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small).scaleEffect(0.7)
                            Text("Loading from GitHub…").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
                        }
                    } else {
                        content
                    }
                }
                if let error = github.lastError { WarningNote(text: error) }
            }
        }
    }

    private var failedCount: Int { github.runs.filter { $0.state == .failure }.count }

    private var menu: some View {
        Menu {
            Button("Refresh now") { Task { await github.refresh() } }
            Button("Choose repos…") { startPicking() }
            if !github.watchedRepos.isEmpty { Button("Show all repos") { github.clearWatched() } }
            if case .connected(_, .keychain) = github.connection { Button("Forget saved token") { github.signOutOfToken() } }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 10, weight: .semibold))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }

    private func startPicking() {
        github.loadRepos()
        pickingRepos = true
    }

    private var content: some View {
        VStack(spacing: 6) {
            if let action = confirming { confirmBar(action) }
            if let result = github.actionResult {
                Label(result.text, systemImage: result.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10)).lineLimit(2)
                    .foregroundStyle(result.ok ? Theme.Accent.disk : Theme.attention)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            list
        }
    }

    private func confirmBar(_ action: GitHubAction) -> some View {
        let (question, button): (String, String) = {
            switch action {
            case .approve(let pr): return ("Approve \(shortRepo(pr.repo)) #\(pr.number)?", "Approve")
            case .merge(let pr, let method): return ("\(method.title): \(shortRepo(pr.repo)) #\(pr.number)?", "Merge")
            case .rerunFailed(let run): return ("Re-run \(run.workflow)?", "Re-run")
            }
        }()
        return HStack(spacing: 6) {
            Text(question).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
            Spacer(minLength: 4)
            CapsuleButton(title: "Cancel") { confirming = nil }
            CapsuleButton(title: button, tint: Theme.Accent.github.opacity(0.9)) {
                github.perform(action)
                confirming = nil
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Theme.Accent.github.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var list: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 3) {
                switch section {
                case .reviews:
                    if github.reviewRequests.isEmpty { EmptyNote(text: "No reviews waiting for you") }
                    ForEach(github.reviewRequests) { PRRow(pr: $0, showAuthor: true, confirm: { confirming = $0 }) }
                case .mine:
                    if github.myPullRequests.isEmpty { EmptyNote(text: "No open pull requests of yours") }
                    ForEach(github.myPullRequests) { PRRow(pr: $0, showAuthor: false, confirm: { confirming = $0 }) }
                case .actions:
                    if github.watchedRepos.isEmpty {
                        EmptyNote(text: "Pick repos to follow their Actions (also limits Reviews and Mine).")
                        CapsuleButton(title: "Choose repos", prominent: true) { startPicking() }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        if github.runs.isEmpty { EmptyNote(text: "No recent runs") }
                        ForEach(github.runs) { RunRow(run: $0) }
                    }
                }
            }
        }
    }
}

private func shortRepo(_ repo: String) -> String { repo.split(separator: "/").last.map(String.init) ?? repo }

private struct PRRow: View {
    @EnvironmentObject var github: GitHubStore
    let pr: PullRequest
    let showAuthor: Bool
    let confirm: (GitHubAction) -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 8) {
            checkIcon.font(.system(size: 11)).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text(pr.title).font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.text).lineLimit(1)
                Text(meta).font(.system(size: 9)).foregroundStyle(metaColor).lineLimit(1)
            }
            Spacer(minLength: 4)
            if github.busyAction == GitHubStore.key(.approve(pr)) {
                ProgressView().controlSize(.small).scaleEffect(0.6)
            } else if hovering {
                actions
            } else {
                Text(pr.updatedAt, format: .relative(presentation: .named, unitsStyle: .narrow))
                    .font(.system(size: 9)).foregroundStyle(Theme.tertiary)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture { github.open(pr.url) }
        .onHover { hovering = $0 }
        .help(pr.url.absoluteString)
    }

    @ViewBuilder private var actions: some View {
        if showAuthor {
            CapsuleButton(title: "Approve") { confirm(.approve(pr)) }
        } else if GitHubAction.canMerge(pr) {
            Menu {
                ForEach(MergeMethod.allCases, id: \.self) { method in
                    Button(method.title) { confirm(.merge(pr, method)) }
                }
            } label: {
                Text("Merge").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.text)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(Theme.fillStrong, in: Capsule())
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        }
    }

    private var meta: String {
        var parts = ["\(shortRepo(pr.repo)) #\(pr.number)"]
        if showAuthor { parts.append(pr.author) }
        if pr.isDraft { parts.append("draft") }
        if !showAuthor, let review = pr.review {
            switch review {
            case .approved: parts.append("approved")
            case .changesRequested: parts.append("changes requested")
            case .required: break
            }
        }
        return parts.joined(separator: " · ")
    }

    private var metaColor: Color { pr.review == .changesRequested && !showAuthor ? Theme.attention : Theme.tertiary }

    @ViewBuilder private var checkIcon: some View {
        switch pr.checks {
        case .success: Image(systemName: "checkmark").foregroundStyle(Theme.Accent.disk)
        case .failure: Image(systemName: "xmark").foregroundStyle(Theme.danger)
        case .pending: Image(systemName: "circle.dotted").foregroundStyle(Theme.Accent.tasks)
        case nil: Image(systemName: "arrow.triangle.pull").foregroundStyle(Theme.tertiary)
        }
    }
}

private struct RunRow: View {
    @EnvironmentObject var github: GitHubStore
    let run: WorkflowRun

    var body: some View {
        HStack(spacing: 8) {
            icon.font(.system(size: 11)).frame(width: 14)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(run.workflow) · \(shortRepo(run.repo))").font(.system(size: 11, weight: .medium))
                    .foregroundStyle(run.state == .failure ? Theme.danger : Theme.text).lineLimit(1)
                Text("\(run.branch) · \(run.title)").font(.system(size: 9)).foregroundStyle(Theme.tertiary).lineLimit(1)
            }
            Spacer(minLength: 4)
            if github.busyAction == GitHubStore.key(.rerunFailed(run)) {
                ProgressView().controlSize(.small).scaleEffect(0.6)
            } else if GitHubAction.canRerun(run) {
                CapsuleButton(title: "Re-run") { github.perform(.rerunFailed(run)) }
            } else {
                Text(run.updatedAt, format: .relative(presentation: .named, unitsStyle: .narrow))
                    .font(.system(size: 9)).foregroundStyle(Theme.tertiary)
            }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
        .onTapGesture { github.open(run.url) }
    }

    @ViewBuilder private var icon: some View {
        switch run.state {
        case .success: Image(systemName: "checkmark").foregroundStyle(Theme.Accent.disk)
        case .failure: Image(systemName: "xmark").foregroundStyle(Theme.danger)
        case .running: ProgressView().controlSize(.small).scaleEffect(0.5)
        case .queued: Image(systemName: "clock").foregroundStyle(Theme.tertiary)
        case .cancelled: Image(systemName: "slash.circle").foregroundStyle(Theme.tertiary)
        case .other: Image(systemName: "minus").foregroundStyle(Theme.tertiary)
        }
    }
}

/// Shown when neither the GitHub CLI nor a saved token works.
private struct SignInView: View {
    @EnvironmentObject var github: GitHubStore
    @EnvironmentObject var hub: HubState
    @State private var token = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            EmptyNote(text: GitHubAuth.hasCLI
                      ? "Run `gh auth login` in Terminal, then Retry — or paste a token (repo, read:org). Kept in your Keychain."
                      : "Paste a GitHub token (repo, read:org); it is kept in your Keychain.")
            HStack(spacing: 6) {
                SecureField("Token", text: $token)
                    .textFieldStyle(.roundedBorder).controlSize(.small)
                    .simultaneousGesture(TapGesture().onEnded { hub.wantsKeyboard = true })
                CapsuleButton(title: "Save", prominent: true) { github.saveToken(token); token = "" }
                    .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
                CapsuleButton(title: "Retry") { Task { await github.connect() } }
            }
        }
        .onDisappear { hub.wantsKeyboard = false }
    }
}

/// Search your repos (personal and organisations) and tick the ones to follow.
private struct RepoPicker: View {
    @EnvironmentObject var github: GitHubStore
    @EnvironmentObject var hub: HubState
    @State private var query = ""
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField("Search repos", text: $query).textFieldStyle(.roundedBorder).controlSize(.small)
                CapsuleButton(title: "Done", prominent: true, action: done)
            }
            if github.loadingRepos && github.availableRepos.isEmpty { ProgressView().controlSize(.small) }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(filtered) { repo in
                        let watched = github.watchedRepos.contains(repo.full_name)
                        Button { github.setWatched(repo.full_name, !watched) } label: {
                            HStack(spacing: 8) {
                                Image(systemName: watched ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(watched ? Theme.text : Theme.tertiary)
                                Text(repo.full_name).font(.system(size: 11)).foregroundStyle(Theme.text).lineLimit(1)
                                if repo.private { Image(systemName: "lock.fill").font(.system(size: 8)).foregroundStyle(Theme.tertiary) }
                                Spacer()
                            }
                            .padding(.vertical, 3).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .onAppear { hub.wantsKeyboard = true }
        .onDisappear { hub.wantsKeyboard = false }
    }

    private var filtered: [GitHubDecoder.Repo] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = q.isEmpty ? github.availableRepos : github.availableRepos.filter { $0.full_name.lowercased().contains(q) }
        let watched = list.filter { github.watchedRepos.contains($0.full_name) }
        return watched + list.filter { !github.watchedRepos.contains($0.full_name) }
    }
}
