import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
for base in [16,32,128,256,512] {
    for scale in 1...2 {
        let size = base * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
        let ratio = CGFloat(size) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: ratio, y: ratio)
        func key(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> NSBezierPath {
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
        }
        NSColor(srgbRed: 0.09, green: 0.21, blue: 0.63, alpha: 1).setFill()
        key(100, 100, 824, 824, 190).fill()
        let top = key(103, 176, 818, 748, 190)
        NSGradient(starting: NSColor(srgbRed: 0.15, green: 0.31, blue: 0.88, alpha: 1),
                   ending: NSColor(srgbRed: 0.35, green: 0.54, blue: 1, alpha: 1))!.draw(in: top, angle: 90)
        NSColor.white.withAlphaComponent(0.38).setStroke()
        top.lineWidth = 5
        top.stroke()
        NSColor.white.setFill()
        for (i,h) in [130.0, 290, 480, 210, 345, 150].enumerated() {
            key(231 + 100 * Double(i), 550 - h/2, 62, h, 31).fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: dir.appendingPathComponent(name))
    }
}
