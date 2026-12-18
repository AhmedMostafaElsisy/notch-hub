// Notch detection adapted from Agent Isle (MIT, github.com/DevLab-Technologies/agent-isle).
import AppKit

/// Where the physical notch is on the chosen screen, with a stand-in for screens without one.
struct NotchGeometry: Equatable {
    let screenFrame: NSRect
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let hasHardwareNotch: Bool

    static func current() -> NotchGeometry {
        let screen = NSScreen.screens.first(where: { $0.notchFrame != nil }) ?? NSScreen.main
        let frame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        if let screen, let notch = screen.notchFrame {
            return NotchGeometry(screenFrame: frame, notchWidth: notch.width,
                                 notchHeight: notch.height, hasHardwareNotch: true)
        }
        let menuBar = screen.map { $0.frame.maxY - $0.visibleFrame.maxY } ?? 24
        return NotchGeometry(screenFrame: frame, notchWidth: 180,
                             notchHeight: max(menuBar, 24), hasHardwareNotch: false)
    }
}

extension NSScreen {
    /// The notch rectangle in global coordinates, if this display has one.
    var notchFrame: NSRect? {
        guard safeAreaInsets.top > 0 else { return nil }
        let height = safeAreaInsets.top
        guard let left = auxiliaryTopLeftArea, let right = auxiliaryTopRightArea else {
            let width: CGFloat = 200
            return NSRect(x: frame.midX - width / 2, y: frame.maxY - height, width: width, height: height)
        }
        return NSRect(x: left.maxX, y: frame.maxY - height, width: right.minX - left.maxX, height: height)
    }
}
