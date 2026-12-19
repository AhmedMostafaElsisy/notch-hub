import Combine
import SwiftUI

/// The two pages of the open panel.
enum HubPage: String, CaseIterable {
    case today = "Today"   // Calendar, Now Playing, Tasks
    case work = "Work"     // System, Claude Code, GitHub
}

struct Peek: Equatable {
    let id = UUID()
    let symbol: String
    let title: String
    let detail: String
    let tint: Color
}

/// UI state of the island: open or closed, and its current size.
@MainActor
final class HubState: ObservableObject {
    @Published var geometry = NotchGeometry.current() { didSet { updateSize() } }
    @Published private(set) var isExpanded = false { didSet { updateSize() } }
    /// True when something (a track, a countdown) should show beside the closed notch.
    @Published var hasCollapsedContent = false { didSet { updateSize() } }
    @Published private(set) var islandSize: CGSize = .zero
    /// A short message that widens the closed island for a few seconds (Claude finished, etc.).
    @Published private(set) var peek: Peek? { didSet { updateSize() } }

    private var peekTask: Task<Void, Never>?

    /// Wide enough for three columns, never wider than the screen.
    var expandedSize: CGSize {
        CGSize(width: min(900, geometry.screenFrame.width - 60), height: 290)
    }
    static let sideWidth: CGFloat = 92
    static let peekSideWidth: CGFloat = 150

    var collapsedSize: CGSize {
        let side = peek != nil ? Self.peekSideWidth : (hasCollapsedContent ? Self.sideWidth : 0)
        let extra = side * 2
        return CGSize(width: geometry.notchWidth + extra, height: geometry.notchHeight)
    }

    private func updateSize() {
        let size = isExpanded ? expandedSize : collapsedSize
        if size != islandSize { islandSize = size }
    }

    @Published var page: HubPage = .today
    /// Set by the app delegate; opens the Settings window.
    var openSettings: (() -> Void)?
    var openCleanup: (() -> Void)?

    /// Trackpad swipe: left goes to Work, right back to Today.
    func swipe(towardsNext: Bool) {
        let next: HubPage = towardsNext ? .work : .today
        guard next != page else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { page = next }
    }

    /// A text field is open: keep the panel open and let it take the keyboard.
    @Published var wantsKeyboard = false {
        // Typing ended with the pointer already outside: close as if it had just left.
        didSet { if oldValue && !wantsKeyboard && !pointerInside { setHovering(false) } }
    }
    /// Whether the pointer is over the island, as the notch window last reported.
    private(set) var pointerInside = false

    /// One shared 30 s tick for the closed notch. Built once: a timer made inside a view's
    /// `body` is rebuilt (and restarted) on every render.
    static let halfMinute = Timer.publish(every: 30, tolerance: 5, on: .main, in: .common).autoconnect()

    private var collapseTask: Task<Void, Never>?

    /// `NOTCHHUB_PIN_OPEN=1` keeps the panel open: for screenshots and UI work.
    private let pinnedOpen = ProcessInfo.processInfo.environment["NOTCHHUB_PIN_OPEN"] == "1"

    init() {
        if pinnedOpen { isExpanded = true }
        // `NOTCHHUB_PAGE=Work` opens on that page (with NOTCHHUB_PIN_OPEN, for screenshots).
        if let name = ProcessInfo.processInfo.environment["NOTCHHUB_PAGE"], let start = HubPage(rawValue: name) {
            page = start
        }
        updateSize()
    }

    func show(_ peek: Peek, for seconds: Double = 5) {
        peekTask?.cancel()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) { self.peek = peek }
        peekTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.9)) { self?.peek = nil }
        }
    }

    func setHovering(_ hovering: Bool) {
        pointerInside = hovering
        guard !pinnedOpen else { return }
        collapseTask?.cancel()
        if !hovering && wantsKeyboard { return }
        if hovering {
            guard !isExpanded else { return }
            withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { isExpanded = true }
        } else if isExpanded {
            // Short grace period so a quick slip of the pointer does not close the panel.
            collapseTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                withAnimation(.spring(response: 0.34, dampingFraction: 0.9)) { self?.isExpanded = false }
            }
        }
    }
}
