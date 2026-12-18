import AppKit

/// Claims mouse events only inside `interactiveRect`; everything else falls through
/// to the menu bar and windows behind, so the panel never blocks the top of the screen.
final class PassthroughView: NSView {
    var interactiveRect: NSRect = .zero

    override func hitTest(_ point: NSPoint) -> NSView? {
        interactiveRect.contains(point) ? super.hitTest(point) : nil
    }
}
