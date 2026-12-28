// Window approach adapted from Agent Isle (MIT, github.com/DevLab-Technologies/agent-isle).
import AppKit
import Combine
import SwiftUI

/// Borderless always-on-top panel over the notch. It keeps a fixed size (resizing on
/// hover flickers) and uses a PassthroughView so only the visible island takes clicks.
final class NotchWindow: NSPanel {
    static let size = NSSize(width: 1240, height: 500)
    private static let hitPadding: CGFloat = 8

    private let hub: HubState
    private var sizeObserver: AnyCancellable?
    private var keyboardObserver: AnyCancellable?
    private var monitors: [Any] = []
    /// Horizontal scroll collected during one trackpad gesture; a page flips once per gesture.
    private var swipeDistance: CGFloat = 0
    private var swipeUsed = false
    private static let swipeThreshold: CGFloat = 40

    init(hub: HubState, content: some View) {
        self.hub = hub
        super.init(contentRect: NSRect(origin: .zero, size: Self.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        // Demo mode sits one level higher, so a recording backdrop can cover the menu bar beneath it.
        level = DemoMode.isOn ? NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2) : .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isMovable = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false

        let container = PassthroughView(frame: NSRect(origin: .zero, size: Self.size))
        let hosting = NSHostingView(rootView: content)
        hosting.frame = container.bounds
        hosting.autoresizingMask = [.width, .height]
        container.addSubview(hosting)
        contentView = container

        reposition()
        sizeObserver = hub.$islandSize
            .removeDuplicates()
            .sink { [weak self] size in self?.updateHitRegion(size) }
        // Typing (search, tokens) needs key status; give it back when done.
        keyboardObserver = hub.$wantsKeyboard
            .removeDuplicates()
            .sink { [weak self] wants in
                guard let self else { return }
                if wants {
                    NSApp.activate()
                    self.makeKeyAndOrderFront(nil)
                } else if self.isKeyWindow {
                    self.resignKey()
                    NSApp.deactivate()  // hand the keyboard back to the app you were using
                }
            }
        startPointerTracking()
    }

    deinit { monitors.forEach(NSEvent.removeMonitor) }

    func reposition() {
        let geometry = NotchGeometry.current()
        MainActor.assumeIsolated { hub.geometry = geometry }
        let frame = geometry.screenFrame
        setFrame(NSRect(x: frame.midX - Self.size.width / 2, y: frame.maxY - Self.size.height,
                        width: Self.size.width, height: Self.size.height), display: true)
        updateHitRegion(MainActor.assumeIsolated { hub.islandSize })
    }

    private func updateHitRegion(_ island: CGSize) {
        let w = island.width + Self.hitPadding * 2
        let h = island.height + Self.hitPadding
        (contentView as? PassthroughView)?.interactiveRect =
            NSRect(x: (Self.size.width - w) / 2, y: Self.size.height - h, width: w, height: h)
    }

    /// SwiftUI's onHover misses exits at the screen edge, so hover follows the real pointer.
    private func startPointerTracking() {
        let global = NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] _ in
            self?.syncHover()
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged]) { [weak self] event in
            self?.syncHover()
            return event
        }
        let swipe = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            self?.handleSwipe(event) ?? event
        }
        monitors = [global, local, swipe].compactMap { $0 }
    }

    /// Two-finger swipe left/right over the open panel shows more cards, then the other page.
    /// Vertical scrolling is left alone so lists inside the cards still scroll.
    private func handleSwipe(_ event: NSEvent) -> NSEvent? {
        guard event.window === self, event.hasPreciseScrollingDeltas else { return event }
        if event.phase == .began { swipeDistance = 0; swipeUsed = false }
        guard MainActor.assumeIsolated({ hub.isExpanded }),
              abs(event.scrollingDeltaX) > abs(event.scrollingDeltaY) else { return event }
        swipeDistance += event.scrollingDeltaX
        if !swipeUsed && abs(swipeDistance) > Self.swipeThreshold {
            swipeUsed = true
            let towardsNext = swipeDistance < 0   // fingers move left → next page
            MainActor.assumeIsolated { hub.swipe(towardsNext: towardsNext) }
        }
        return nil
    }

    private func syncHover() {
        guard let view = contentView as? PassthroughView else { return }
        let inside = convertToScreen(view.interactiveRect).contains(NSEvent.mouseLocation)
        // Mouse moves arrive 60–120 times a second; only crossing the edge matters. Reporting every
        // move also kept restarting the close delay, so a moving pointer held the panel open.
        guard inside != lastInside else { return }
        lastInside = inside
        MainActor.assumeIsolated { hub.setHovering(inside) }
    }
    private var lastInside: Bool?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}
