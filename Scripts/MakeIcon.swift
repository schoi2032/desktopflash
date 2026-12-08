import AppKit

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func drawIcon() {
    let tile = NSBezierPath(roundedRect: CGRect(x: 94, y: 94, width: 836, height: 836), xRadius: 195, yRadius: 195)
    NSGradient(starting: NSColor(srgbRed: 0.11, green: 0.31, blue: 0.24, alpha: 1),
               ending: NSColor(srgbRed: 0.04, green: 0.17, blue: 0.14, alpha: 1))?.draw(in: tile, angle: -52)
    NSColor(srgbRed: 0.31, green: 0.69, blue: 0.51, alpha: 1).setFill()
    NSBezierPath(roundedRect: CGRect(x: 245, y: 344, width: 280, height: 270), xRadius: 44, yRadius: 44).fill()
    NSColor(srgbRed: 0.62, green: 0.92, blue: 0.72, alpha: 1).setFill()
    NSBezierPath(roundedRect: CGRect(x: 245, y: 299, width: 534, height: 258), xRadius: 47, yRadius: 47).fill()
    let bolt = NSBezierPath()
    bolt.move(to: CGPoint(x: 545, y: 528))
    bolt.line(to: CGPoint(x: 439, y: 419))
    bolt.line(to: CGPoint(x: 497, y: 419))
    bolt.line(to: CGPoint(x: 476, y: 328))
    bolt.line(to: CGPoint(x: 588, y: 451))
    bolt.line(to: CGPoint(x: 532, y: 451))
    bolt.close()
    NSColor(srgbRed: 0.08, green: 0.23, blue: 0.19, alpha: 1).setFill()
    bolt.fill()
    let sparkle = NSBezierPath()
    sparkle.move(to: CGPoint(x: 730, y: 726))
    sparkle.line(to: CGPoint(x: 746, y: 684))
    sparkle.line(to: CGPoint(x: 789, y: 668))
    sparkle.line(to: CGPoint(x: 746, y: 652))
    sparkle.line(to: CGPoint(x: 730, y: 610))
    sparkle.line(to: CGPoint(x: 714, y: 652))
    sparkle.line(to: CGPoint(x: 671, y: 668))
    sparkle.line(to: CGPoint(x: 714, y: 684))
    sparkle.close()
    NSColor(srgbRed: 0.82, green: 0.98, blue: 0.85, alpha: 1).setFill()
    sparkle.fill()
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = AffineTransform(scale: CGFloat(pixels) / 1024)
        (transform as NSAffineTransform).concat()
        drawIcon()
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: destination.appendingPathComponent(name))
    }
}
