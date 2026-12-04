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
    let top = CGColor(srgbRed: 0.19, green: 0.17, blue: 0.19, alpha: 1)
    let bottom = CGColor(srgbRed: 0.081, green: 0.075, blue: 0.09, alpha: 1)
    let warm = CGColor(srgbRed: 0.96, green: 0.65, blue: 0.42, alpha: 1)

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

    let outline = CGMutablePath()
    outline.move(to: CGPoint(x: 457, y: 446))
    outline.addLine(to: CGPoint(x: 457, y: 667))
    outline.addArc(center: CGPoint(x: 512, y: 667), radius: 55, startAngle: .pi, endAngle: 0, clockwise: true)
    outline.addLine(to: CGPoint(x: 567, y: 446))
    outline.addArc(center: CGPoint(x: 512, y: 365), radius: 98, startAngle: .pi / 3.3, endAngle: .pi * 2 / 3.0, clockwise: true)
    outline.closeSubpath()

    context.setShadow(offset: .zero, blur: 32, color: warm.copy(alpha: 0.32))
    context.setLineWidth(29)
    context.setLineJoin(.round)
    context.setStrokeColor(warm)
    context.addPath(outline)
    context.strokePath()
    context.setShadow(offset: .zero, blur: 0, color: nil)

    context.setFillColor(warm)
    context.fillEllipse(in: CGRect(x: 461, y: 314, width: 102, height: 102))
    context.setLineWidth(35)
    context.setLineCap(.round)
    context.move(to: CGPoint(x: 512, y: 365))
    context.addLine(to: CGPoint(x: 512, y: 572))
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
