import Foundation
import NotchHubCore

/// The running focus timer, if any. Calls `onFinish` once when it runs out.
@MainActor
final class FocusController: ObservableObject {
    @Published private(set) var session: FocusSession?
    var onFinish: ((FocusSession) -> Void)?
    private var timer: Timer?

    static let presets = [15, 25, 50]

    func start(minutes: Int, task: String?) {
        session = FocusSession(minutes: minutes, task: task, startedAt: Date())
        timer?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        session = nil
    }

    private func check() {
        guard let session, session.isFinished(at: Date()) else { return }
        stop()
        onFinish?(session)
    }
}
