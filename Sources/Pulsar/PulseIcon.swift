import AppKit
import SwiftUI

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

/// The same heartbeat line as `PulseIcon`, as a SwiftUI shape for marks inside the app.
/// Stroke it with a width near 1.7/16 of its frame to match the menu bar glyph.
struct PulseShape: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 16
        let origin = CGPoint(x: rect.midX - 8 * unit, y: rect.midY - 8.75 * unit)
        let points: [(CGFloat, CGFloat)] = [(1, 8), (4.5, 8), (6.5, 13.1), (9.5, 4.4), (11.5, 8), (15, 8)]
        var path = Path()
        // SwiftUI's y axis points down, so flip the 16-unit grid to keep the peak on top.
        path.addLines(points.map { CGPoint(x: origin.x + $0.0 * unit, y: origin.y + (17.5 - $0.1) * unit) })
        return path
    }
}
