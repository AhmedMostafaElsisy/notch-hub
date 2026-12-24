import AppKit

/// The app icon's shape for the menu bar: the outline of the notch as one line.
enum MenuBarIcon {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let left: CGFloat = 5, right: CGFloat = 13, top: CGFloat = 12.5, bottom: CGFloat = 5.5
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 1.5, y: top))
            path.appendArc(from: NSPoint(x: left, y: top), to: NSPoint(x: left, y: bottom), radius: 1.5)
            path.appendArc(from: NSPoint(x: left, y: bottom), to: NSPoint(x: right, y: bottom), radius: 2.5)
            path.appendArc(from: NSPoint(x: right, y: bottom), to: NSPoint(x: right, y: top), radius: 2.5)
            path.appendArc(from: NSPoint(x: right, y: top), to: NSPoint(x: 16.5, y: top), radius: 1.5)
            path.line(to: NSPoint(x: 16.5, y: top))
            path.lineWidth = 2
            path.lineCapStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "NotchHub"
        return image
    }
}
