import Foundation
import Network
import NotchHubCore
import os

/// Answers one held request exactly once, from any thread.
final class HookReply: @unchecked Sendable {
    private let lock = NSLock()
    private var sent = false
    private let send: (Data?) -> Void

    init(send: @escaping (Data?) -> Void) { self.send = send }

    /// `nil` means "no decision": Claude Code then shows its own permission dialog.
    func callAsFunction(_ body: Data?) {
        lock.lock()
        let first = !sent
        sent = true
        lock.unlock()
        if first { send(body) }
    }
}

/// Receives Claude Code hook posts on a Unix socket in a folder only you can open. Most are answered at once with 204;
/// a PermissionRequest is held open until you press Allow or Deny in the notch (or it times out).
final class ClaudeEventServer: @unchecked Sendable {
    enum State: Equatable { case stopped, listening, failed(String) }

    private let socketPath: String
    /// The policy's Host check; hooks over the socket send `Host: localhost`.
    private let port: UInt16 = 0
    private let onEvent: @MainActor (ClaudeEvent) -> Void
    private let onPermission: @MainActor (ClaudeEvent, HookReply) -> Void
    private let onState: @MainActor (State) -> Void
    private let queue = DispatchQueue(label: "notchhub.claude-server")
    private let log = Logger(subsystem: "notchhub", category: "claude-server")
    private var listener: NWListener?

    init(socketPath: String, onEvent: @escaping @MainActor (ClaudeEvent) -> Void,
         onPermission: @escaping @MainActor (ClaudeEvent, HookReply) -> Void,
         onState: @escaping @MainActor (State) -> Void) {
        self.socketPath = socketPath
        self.onEvent = onEvent
        self.onPermission = onPermission
        self.onState = onState
    }

    func start() {
        do {
            try Self.prepareSocketFolder(for: socketPath)
            let params = NWParameters.tcp
            params.requiredLocalEndpoint = .unix(path: socketPath)
            let listener = try NWListener(using: params)
            listener.stateUpdateHandler = { [weak self] state in self?.handle(state) }
            listener.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            log.error("Listener failed: \(error.localizedDescription, privacy: .public)")
            report(.failed(error.localizedDescription))
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
        unlink(socketPath)
    }

    /// Creates the socket's folder private to you and removes a socket left by an earlier run.
    private static func prepareSocketFolder(for path: String) throws {
        let folder = (path as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: folder)
        // Refuse a folder someone else owns: they could swap the socket.
        let owner = try FileManager.default.attributesOfItem(atPath: folder)[.ownerAccountID] as? NSNumber
        guard owner?.uint32Value == getuid() else {
            throw NSError(domain: "NotchHub", code: 1, userInfo: [NSLocalizedDescriptionKey: "socket folder isn't yours"])
        }
        unlink(path)
    }

    private func handle(_ state: NWListener.State) {
        switch state {
        case .ready:
            // Only you may connect: the folder is 0700 and the socket 0600.
            chmod(socketPath, 0o600)
            report(.listening)
        case .failed(let error):
            log.error("Listener error: \(error.localizedDescription, privacy: .public)")
            report(.failed(error.localizedDescription))
        case .cancelled: report(.stopped)
        default: break
        }
    }

    private func report(_ state: State) {
        let onState = self.onState
        Task { @MainActor in onState(state) }
    }

    /// Open connections; only touched on `queue`. Extra ones are refused at once.
    private var open = 0
    private static let maxOpen = 64
    private static let maxHeld = 16

    private func accept(_ conn: NWConnection) {
        guard open < Self.maxOpen else { conn.cancel(); return }
        open += 1
        // A failed connection is cancelled afterwards too: count it down only once.
        var counted = true
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .cancelled, .failed:
                if counted { counted = false; self?.open -= 1 }
            default: break
            }
        }
        conn.start(queue: queue)
        receive(on: conn, buffer: Data())
        // Drop connections that never finish sending, and held ones after the hook gave up.
        queue.asyncAfter(deadline: .now() + .seconds(HookConfig.permissionWaitSeconds + 2)) { conn.cancel() }
        queue.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.held.contains(ObjectIdentifier(conn)) != true { conn.cancel() }
        }
    }

    /// Connections waiting for Allow/Deny; only touched on `queue`.
    private var held = Set<ObjectIdentifier>()

    private func receive(on conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buffer = buffer
            if let data { buffer.append(data) }
            switch HTTPRequest.parse(buffer) {
            case .complete(let request) where !HookRequestPolicy.allows(request, port: self.port):
                self.respond(conn, status: "403 Forbidden")
            case .complete(let request):
                if let event = self.permissionEvent(request), self.held.count < Self.maxHeld {
                    self.hold(conn, for: event)
                } else {
                    self.respond(conn, status: self.process(request) ? "204 No Content" : "400 Bad Request")
                }
            case .invalid:
                self.respond(conn, status: "400 Bad Request")
            case .incomplete:
                if error != nil || isComplete { conn.cancel() } else { self.receive(on: conn, buffer: buffer) }
            }
        }
    }

    private func process(_ request: HTTPRequest) -> Bool {
        guard request.method == "POST", request.path.hasPrefix("/notchhub/claude/"),
              let event = ClaudeEvent.decode(request.body, terminalBundleID: request.headers["x-notchhub-app"]),
              event.kind != .permissionRequest else {  // permission requests only count on their own path
            return false
        }
        let onEvent = self.onEvent
        Task { @MainActor in onEvent(event) }
        return true
    }

    private func permissionEvent(_ request: HTTPRequest) -> ClaudeEvent? {
        guard request.method == "POST", request.path == "/notchhub/claude/PermissionRequest",
              let event = ClaudeEvent.decode(request.body, terminalBundleID: request.headers["x-notchhub-app"]),
              event.kind == .permissionRequest else { return nil }
        return event
    }

    private func hold(_ conn: NWConnection, for event: ClaudeEvent) {
        let id = ObjectIdentifier(conn)
        held.insert(id)
        let reply = HookReply { [weak self] body in
            self?.queue.async {
                self?.held.remove(id)
                if let body {
                    self?.respond(conn, status: "200 OK", body: body)
                } else {
                    self?.respond(conn, status: "204 No Content")
                }
            }
        }
        // Answer "no decision" just before curl gives up, so Claude shows its own dialog cleanly.
        queue.asyncAfter(deadline: .now() + .seconds(HookConfig.permissionWaitSeconds - 1)) { reply(nil) }
        let onPermission = self.onPermission
        Task { @MainActor in onPermission(event, reply) }
    }

    private func respond(_ conn: NWConnection, status: String, body: Data = Data()) {
        var response = Data("HTTP/1.1 \(status)\r\nContent-Type: application/json\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
        response.append(body)
        conn.send(content: response, completion: .contentProcessed { _ in conn.cancel() })
    }
}
