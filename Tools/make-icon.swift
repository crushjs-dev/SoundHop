// Draws Resources/AppIcon.icns. Run from the project folder: swift Tools/make-icon.swift
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    func rgb(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, a])!
    }
    func gradient(_ colors: [CGColor]) -> CGGradient { CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)! }

    let tile = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * CGFloat(px) / 1024), blur: 24 * CGFloat(px) / 1024, color: rgb(0, 0.35))
    c.addPath(tile); c.setFillColor(rgb(0x1B4DFF)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(tile); c.clip()
    c.drawLinearGradient(gradient([rgb(0x22C7F5), rgb(0x1F6BFF), rgb(0x1A2FB8)]), start: CGPoint(x: 220, y: 924), end: CGPoint(x: 800, y: 100), options: [])
    c.drawRadialGradient(gradient([rgb(0xFFFFFF, 0.28), rgb(0xFFFFFF, 0)]), startCenter: CGPoint(x: 330, y: 900), startRadius: 0,
                         endCenter: CGPoint(x: 330, y: 900), endRadius: 560, options: [])
    c.restoreGState()

    // Sound waves that double as the hop from one output to the other.
    let center = CGPoint(x: 512, y: 400)
    c.setLineCap(.round)
    for (radius, alpha) in [(92.0, 0.45), (170.0, 0.7)] {
        c.setStrokeColor(rgb(0xFFFFFF, alpha)); c.setLineWidth(42)
        c.addArc(center: center, radius: radius, startAngle: .pi * 0.94, endAngle: .pi * 0.06, clockwise: true); c.strokePath()
    }
    c.setStrokeColor(rgb(0xFFFFFF)); c.setLineWidth(50)
    c.addArc(center: center, radius: 256, startAngle: .pi * 0.9, endAngle: .pi * 0.1, clockwise: true); c.strokePath()
    c.setLineWidth(38)
    c.strokeEllipse(in: CGRect(x: 256 - 51, y: 400 - 51, width: 102, height: 102))
    c.setFillColor(rgb(0xFFFFFF))
    c.fillEllipse(in: CGRect(x: 768 - 72, y: 400 - 72, width: 144, height: 144))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("SoundHop-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try draw(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try draw(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
