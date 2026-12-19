import AppKit
import NotchHubCore
import os

/// Claude Code sessions as reported by the hooks, plus installing those hooks.
@MainActor
final class ClaudeMonitor: ObservableObject {

    /// Sample sessions; no hooks or socket (demo mode).
    func loadDemo(_ demo: [String: ClaudeSession]) {
        sessions = demo
        hooksInstalled = true
        hooksOutdated = false
        serverState = .listening
    }
    @Published private(set) var sessions: [String: ClaudeSession] = [:] {
        didSet {
            let count = sessions.values.filter(\.status.needsYou).count
            if waiting.count != count { waiting.count = count }
            // Every tool call touches a session; save on status changes soon, otherwise in a while.
            let statusChanged = oldValue.mapValues(\.status) != sessions.mapValues(\.status)
            scheduleSave(after: statusChanged ? 1 : 15)
        }
    }
    /// Just the "waiting for you" count, for the closed notch: it observes this small object, so
    /// tool-call updates to sessions don't re-render it.
    let waiting = ClaudeWaiting()
    @Published private(set) var serverState: ClaudeEventServer.State = .stopped
    @Published private(set) var hooksInstalled = false
    /// Hooks from an older NotchHub: missing the approval hook until you update them.
    @Published private(set) var hooksOutdated = false
    @Published private(set) var setupError: String?

    /// Called when a session starts needing you or finishes.
    var onAlert: ((ClaudeSession, ClaudeAlert) -> Void)?

    var sorted: [ClaudeSession] { ClaudeSessions.sorted(sessions) }
    var waitingCount: Int { waiting.count }
    var workingCount: Int { sessions.values.filter { $0.status == .working }.count }

    private let log = Logger(subsystem: "notchhub", category: "claude")
    private var server: ClaudeEventServer?
    private var pruneTask: Task<Void, Never>?
    private var saveTask: Task<Void, Never>?
    /// Open PermissionRequest hooks, by session: answering one sends Allow or Deny to Claude Code.
    private var pending: [String: HookReply] = [:]

    private var storeURL: URL {
        let base = ProcessInfo.processInfo.environment["NOTCHHUB_DATA_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("NotchHub")
        return base.appendingPathComponent("claude-sessions.json")
    }

    private var settingsURL: URL {
        let dir = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"]
            .map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        return dir.appendingPathComponent("settings.json")
    }

    func start() {
        sessions = ClaudeSessions.prune(ClaudeSessions.restored(loadSessions()), now: Date(), keepFinishedFor: 2 * 3600)
        let server = ClaudeEventServer(
            socketPath: Self.socketPath,
            onEvent: { [weak self] in self?.receive($0) },
            onPermission: { [weak self] event, reply in self?.receivePermission(event, reply) ?? reply(nil) },
            onState: { [weak self] in self?.serverState = $0 })
        server.start()
        self.server = server
        refreshInstallState()
        pruneTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard let self else { return }
                self.sessions = ClaudeSessions.prune(self.sessions, now: Date(), keepFinishedFor: 2 * 3600)
            }
        }
    }

    func stop() {
        pending.values.forEach { $0(nil) }
        pending = [:]
        server?.stop()
        pruneTask?.cancel()
        saveNow()
    }

    func receive(_ event: ClaudeEvent) {
        // Anything else from that session means the request was settled elsewhere.
        if let reply = pending.removeValue(forKey: event.sessionID) { reply(nil) }
        apply(event)
    }

    /// A held permission request. Skipped (Claude asks as usual) when you're already in that app.
    private func receivePermission(_ event: ClaudeEvent, _ reply: HookReply) {
        pending.removeValue(forKey: event.sessionID)?(nil)
        let app = event.terminalBundleID ?? sessions[event.sessionID]?.terminalBundleID
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        guard PermissionReply.shouldWait(frontmostApp: front, sessionApp: app) else {
            reply(nil)
            return
        }
        pending[event.sessionID] = reply
        apply(event)
        setApprovable(event.sessionID, true)
        // When the hook gives up, Claude shows its own dialog: stop offering the buttons here.
        let id = event.sessionID
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(HookConfig.permissionWaitSeconds - 1))
            guard let self, self.pending[id] === reply else { return }
            self.pending[id] = nil
            self.setApprovable(id, false)
        }
    }

    func approve(_ session: ClaudeSession) { answer(session, PermissionReply.allow(), status: .working) }

    func deny(_ session: ClaudeSession) {
        answer(session, PermissionReply.deny(message: "Denied from NotchHub"), status: .working)
    }

    private func answer(_ session: ClaudeSession, _ body: Data, status: ClaudeStatus) {
        // Only answer the request that was on screen: if another one replaced it since, do nothing.
        guard sessions[session.id]?.status == session.status,
              let reply = pending.removeValue(forKey: session.id) else { return }
        reply(body)
        sessions[session.id] = sessions[session.id]?.answered(status: status, at: Date())
    }

    private func setApprovable(_ id: String, _ value: Bool) {
        guard var s = sessions[id] else { return }
        s.canApproveHere = value
        sessions[id] = s
    }

    private func apply(_ event: ClaudeEvent) {
        let old = sessions[event.sessionID]?.status
        sessions = ClaudeSessions.apply(event, to: sessions, now: Date())
        guard let session = sessions[event.sessionID],
              let alert = ClaudeSessions.alert(from: old, to: session.status) else { return }
        onAlert?(session, alert)
    }

    func dismiss(_ session: ClaudeSession) {
        pending.removeValue(forKey: session.id)?(nil)
        sessions.removeValue(forKey: session.id)
    }

    // MARK: Saved sessions

    private func scheduleSave(after seconds: Double) {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func saveNow() {
        do {
            try FileManager.default.createDirectory(at: storeURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(sessions).write(to: storeURL, options: .atomic)
        } catch {
            log.error("Saving Claude sessions failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func loadSessions() -> [String: ClaudeSession] {
        guard let data = try? Data(contentsOf: storeURL) else { return [:] }
        do { return try JSONDecoder().decode([String: ClaudeSession].self, from: data) } catch {
            log.error("Saved Claude sessions unreadable, starting fresh: \(error.localizedDescription, privacy: .public)")
            return [:]
        }
    }

    private func refreshInstallState() {
        let state = (try? readSettings()).map { HookConfig.installState(in: $0) } ?? HookConfig.InstallState.none
        hooksInstalled = state != .none
        hooksOutdated = state == .outdated
    }

    // MARK: Hooks

    func installHooks() { updateSettings { HookConfig.install(into: $0, socket: Self.socketPath) } }

    /// `~/Library/Application Support/NotchHub/hook.sock` (or under NOTCHHUB_DATA_DIR).
    static var socketPath: String {
        let base = ProcessInfo.processInfo.environment["NOTCHHUB_DATA_DIR"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("NotchHub")
        return base.appendingPathComponent("hook.sock").path
    }
    func uninstallHooks() { updateSettings(HookConfig.uninstall) }

    private func updateSettings(_ change: ([String: Any]) -> [String: Any]) {
        do {
            let current = try readSettings()
            // Keep a copy of the user's file before the first change.
            let backup = settingsURL.appendingPathExtension("notchhub-backup")
            if FileManager.default.fileExists(atPath: settingsURL.path),
               !FileManager.default.fileExists(atPath: backup.path) {
                try FileManager.default.copyItem(at: settingsURL, to: backup)
            }
            let updated = change(current)
            try FileManager.default.createDirectory(at: settingsURL.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: updated,
                                                  options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            // Write to the real file, so a settings.json linked from a dotfiles repo stays a link.
            try data.write(to: settingsURL.resolvingSymlinksInPath(), options: .atomic)
            refreshInstallState()
            setupError = nil
        } catch {
            log.error("Updating Claude settings failed: \(error.localizedDescription, privacy: .public)")
            setupError = "Couldn't update ~/.claude/settings.json: \(error.localizedDescription)"
        }
    }

    /// An empty object when the file does not exist; throws when it exists but is not a JSON object,
    /// so a broken file is never overwritten.
    private func readSettings() throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: settingsURL.path) else { return [:] }
        let data = try Data(contentsOf: settingsURL)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return object
    }

    // MARK: Jump

    private static let editorBundles: Set<String> = [
        "com.microsoft.VSCode", "com.microsoft.VSCodeInsiders", "com.todesktop.230313mzl4w4u92",
        "com.exafunction.windsurf", "com.google.antigravity",
    ]

    /// Brings the session's app to the front; editors also open the project folder.
    func open(_ session: ClaudeSession) {
        guard let bundle = session.terminalBundleID,
              bundle.range(of: #"^[A-Za-z0-9.\-]+$"#, options: .regularExpression) != nil,
              let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundle) else {
            log.info("No known app for session \(session.id, privacy: .public)")
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        if Self.editorBundles.contains(bundle), let cwd = session.cwd, FileManager.default.fileExists(atPath: cwd) {
            NSWorkspace.shared.open([URL(fileURLWithPath: cwd)], withApplicationAt: appURL, configuration: config)
        } else {
            NSWorkspace.shared.openApplication(at: appURL, configuration: config)
        }
    }
}

/// How many Claude sessions wait for you.
@MainActor
final class ClaudeWaiting: ObservableObject {
    @Published var count = 0
}
