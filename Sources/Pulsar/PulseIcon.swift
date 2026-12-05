import AppKit

/// The Pulsar mark for the menu bar: a single heartbeat line drawn as a template image,
/// so AppKit tints it for light and dark menu bars like an SF Symbol.
enum PulseIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 1, y: 8))
            path.line(to: NSPoint(x: 4.5, y: 8))
            path.line(to: NSPoint(x: 6.5, y: 13.1))
            path.line(to: NSPoint(x: 9.5, y: 4.4))
            path.line(to: NSPoint(x: 11.5, y: 8))
            path.line(to: NSPoint(x: 15, y: 8))
            path.lineWidth = 1.7
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
