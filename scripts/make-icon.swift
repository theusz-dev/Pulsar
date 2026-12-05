import AppKit
import CoreGraphics
import Foundation

let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let sizes = [16, 32, 128, 256, 512]

func makeIcon(pixels: Int) -> NSBitmapImageRep {
    let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / 1024
    context.scaleBy(x: scale, y: scale)

    let tile = CGRect(x: 80, y: 80, width: 864, height: 864)
    let silhouette = CGPath(roundedRect: tile, cornerWidth: 195, cornerHeight: 195, transform: nil)
    let top = CGColor(srgbRed: 0.15, green: 0.16, blue: 0.13, alpha: 1)
    let bottom = CGColor(srgbRed: 0.075, green: 0.08, blue: 0.065, alpha: 1)
    let lime = CGColor(srgbRed: 0.64, green: 0.90, blue: 0.21, alpha: 1)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -15), blur: 26, color: CGColor(gray: 0, alpha: 0.33))
    context.setFillColor(bottom)
    context.addPath(silhouette)
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(silhouette)
    context.clip()
    context.drawLinearGradient(
        CGGradient(colorsSpace: colorSpace, colors: [top, bottom] as CFArray, locations: nil)!,
        start: CGPoint(x: 220, y: 940), end: CGPoint(x: 815, y: 80), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
    context.addPath(silhouette)
    context.setStrokeColor(CGColor(gray: 1, alpha: 0.12))
    context.setLineWidth(12)
    context.strokePath()
    context.restoreGState()

    // The same heartbeat line as the menu bar item (PulseIcon), drawn on a 16-unit grid.
    let unit: CGFloat = 46
    let origin = CGPoint(x: 512 - 8 * unit, y: 512 - 8.75 * unit)
    let points: [(CGFloat, CGFloat)] = [(1, 8), (4.5, 8), (6.5, 13.1), (9.5, 4.4), (11.5, 8), (15, 8)]
    let pulse = CGMutablePath()
    pulse.addLines(between: points.map { CGPoint(x: origin.x + $0.0 * unit, y: origin.y + $0.1 * unit) })

    context.setLineWidth(1.7 * unit)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.setStrokeColor(lime)
    context.setShadow(offset: .zero, blur: 48, color: lime.copy(alpha: 0.45))
    context.addPath(pulse)
    context.strokePath()

    return NSBitmapImageRep(cgImage: context.makeImage()!)
}

for size in sizes {
    for density in [1, 2] {
        let suffix = density == 2 ? "@2x" : ""
        let name = "icon_\(size)x\(size)\(suffix).png"
        let png = makeIcon(pixels: size * density).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent(name))
    }
}
