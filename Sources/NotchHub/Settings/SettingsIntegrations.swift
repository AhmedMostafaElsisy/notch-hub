import AppKit
import NotchHubCore
import SwiftUI

/// A status row: a coloured dot, what is true now, and what it means.
private struct StatusRow: View {
    let ok: Bool
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(ok ? Theme.Accent.disk : Theme.attention).frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}

struct CalendarSettings: View {
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        Form {
            Section {
                switch calendar.access {
                case .granted:
                    StatusRow(ok: true, title: "Connected to the Calendar app",
                              detail: "\(calendar.events.count) events in the next 7 days.")
                    Button(calendar.isRefreshing ? "Refreshing…" : "Refresh now") { calendar.refresh() }
                        .disabled(calendar.isRefreshing)
                case .notAsked:
                    StatusRow(ok: false, title: "Not connected yet", detail: "NotchHub reads your meetings from the Calendar app.")
                    Button("Connect Calendar") { calendar.requestAccess() }
                case .denied:
                    StatusRow(ok: false, title: "Calendar access is turned off",
                              detail: "Turn on NotchHub under Privacy & Security → Calendars.")
                    Button("Open Privacy settings") { calendar.openPrivacySettings() }
                }
            }
            Section {
                Text("Google, Outlook, Exchange and iCloud calendars all work: add the account once in Internet Accounts and turn on Calendars.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Open Internet Accounts") { calendar.openInternetAccounts() }
            } header: {
                Text("Using Google Calendar?")
            }
        }
        .formStyle(.grouped)
    }
}

struct ClaudeSettings: View {
    @EnvironmentObject var claude: ClaudeMonitor
    @State private var confirmRemove = false

    var body: some View {
        Form {
            Section {
                if !claude.hooksInstalled {
                    StatusRow(ok: false, title: "Not set up",
                              detail: "Adds small hooks to ~/.claude/settings.json. Your other hooks are kept, and a backup is saved first.")
                    Button("Set up") { claude.installHooks() }
                } else if claude.hooksOutdated {
                    StatusRow(ok: false, title: "Hooks from an older NotchHub",
                              detail: "Update them for approvals from the notch and the private connection.")
                    Button("Update hooks") { claude.installHooks() }
                } else {
                    StatusRow(ok: true, title: "Hooks are set up",
                              detail: "New Claude Code sessions report to NotchHub. Restart open ones to include them.")
                }
                if case .failed(let reason) = claude.serverState {
                    StatusRow(ok: false, title: "NotchHub can't listen for Claude Code", detail: reason)
                }
                if let error = claude.setupError {
                    Text(error).font(.caption).foregroundStyle(.orange)
                }
            }
            if claude.hooksInstalled {
                Section {
                    LabeledContent("Sessions", value: "\(claude.sessions.count)")
                    LabeledContent("Working", value: "\(claude.workingCount)")
                    LabeledContent("Waiting for you", value: "\(claude.waitingCount)")
                }
                Section {
                    Button("Remove NotchHub's hooks", role: .destructive) { confirmRemove = true }
                        .confirmationDialog("Remove NotchHub's hooks from Claude Code?", isPresented: $confirmRemove) {
                            Button("Remove", role: .destructive) { claude.uninstallHooks() }
                        } message: {
                            Text("Only NotchHub's entries are removed. You can set them up again any time.")
                        }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct GitHubSettings: View {
    @EnvironmentObject var github: GitHubStore
    @State private var search = ""
    @State private var token = ""

    var body: some View {
        Form {
            Section { connection }
            if case .connected = github.connection { repos }
            if case .signedOut = github.connection { tokenEntry }
        }
        .formStyle(.grouped)
        .onAppear { loadReposIfSignedIn() }
        // Sign-in may finish after the page opens.
        .onChange(of: github.connection) { _, _ in loadReposIfSignedIn() }
    }

    private func loadReposIfSignedIn() {
        if case .connected = github.connection, github.availableRepos.isEmpty { github.loadRepos() }
    }

    @ViewBuilder private var connection: some View {
        switch github.connection {
        case .checking:
            StatusRow(ok: true, title: "Connecting…", detail: nil)
        case .signedOut:
            StatusRow(ok: false, title: "Not signed in",
                      detail: GitHubAuth.hasCLI ? "Run `gh auth login` in Terminal, or paste a token below."
                                                : "Install the GitHub CLI and run `gh auth login`, or paste a token below.")
        case .connected(let user, let source):
            StatusRow(ok: true, title: user.isEmpty ? "Signed in" : "Signed in as @\(user)",
                      detail: source == .githubCLI ? "Using your GitHub CLI login." : "Using the token saved in your Keychain.")
            if source == .keychain { Button("Forget saved token") { github.signOutOfToken() } }
        }
        if let error = github.lastError { Text(error).font(.caption).foregroundStyle(.orange) }
    }

    private var repos: some View {
        Section {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search", text: $search, prompt: Text("Search your repos")).labelsHidden()
            }
            if github.loadingRepos && github.availableRepos.isEmpty {
                ProgressView().controlSize(.small)
            }
            ForEach(filtered, id: \.self) { name in
                Toggle(name, isOn: Binding(get: { github.watchedRepos.contains(name) },
                                           set: { github.setWatched(name, $0) }))
            }
        } header: {
            HStack {
                Text("Watched repos")
                Spacer()
                if !github.watchedRepos.isEmpty { Button("Show all repos") { github.clearWatched() }.font(.caption) }
            }
        } footer: {
            Text(github.watchedRepos.isEmpty
                 ? "Nothing picked: reviews and your PRs from every repo show, and CI is off. Tick repos to focus on them and watch their CI."
                 : "Reviews, your PRs, CI and alerts only for the ticked repos.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    /// Picked repos first, then the rest; at most 60 rows so the list stays quick.
    private var filtered: [String] {
        let all = (github.watchedRepos + github.availableRepos.map(\.full_name)).uniqued()
        let query = search.trimmingCharacters(in: .whitespaces).lowercased()
        let matches = query.isEmpty ? all : all.filter { $0.lowercased().contains(query) }
        return Array(matches.prefix(60))
    }

    private var tokenEntry: some View {
        Section {
            SecureField("Personal access token", text: $token)
            Button("Save in Keychain") { github.saveToken(token.trimmingCharacters(in: .whitespacesAndNewlines)); token = "" }
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            Text("Or use a token")
        } footer: {
            Text("A fine-grained token with read access to pull requests and Actions. It is stored in the macOS Keychain only.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct StorageSettings: View {
    @EnvironmentObject var system: SystemMonitor
    @EnvironmentObject var hub: HubState

    var body: some View {
        Form {
            Section {
                if let disk = system.disk {
                    StatusRow(ok: disk.level == .normal, title: "\(ByteText.format(disk.free)) free",
                              detail: "of \(ByteText.format(disk.total)) on your main drive.")
                    ProgressView(value: disk.usedFraction).tint(Theme.tint(disk.level, normal: Theme.Accent.disk))
                }
            }
            Section {
                Text("Clears app caches, Xcode build output, simulator caches, npm and logs. You choose what goes and see the size first; caches of open apps and folders in use are skipped.")
                    .font(.callout).foregroundStyle(.secondary)
                Button("Open the cleaner…") { hub.openCleanup?() }
            }
        }
        .formStyle(.grouped)
    }
}
