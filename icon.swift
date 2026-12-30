// Regenerates AppIcon.icns: swift icon.swift
import AppKit
let set = "build/AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
func rounded(_ r: NSRect, _ radius: CGFloat, _ c: NSColor) { c.setFill(); NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius).fill() }
for (size, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let px = size * scale
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let t = NSAffineTransform(); t.scale(by: CGFloat(px) / 1024); t.concat()
    let base = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: NSColor(red: 0.10, green: 0.42, blue: 0.40, alpha: 1), ending: NSColor(red: 0.04, green: 0.16, blue: 0.20, alpha: 1))!.draw(in: base, angle: -90)
    let light = NSColor(red: 0.93, green: 0.97, blue: 0.95, alpha: 1)
    rounded(NSRect(x: 232, y: 372, width: 560, height: 390), 48, light)
    rounded(NSRect(x: 272, y: 412, width: 480, height: 310), 20, NSColor(red: 0.05, green: 0.20, blue: 0.24, alpha: 1))
    rounded(NSRect(x: 412, y: 262, width: 200, height: 44), 22, light)
    rounded(NSRect(x: 482, y: 290, width: 60, height: 90), 0, light)
    rounded(NSRect(x: 422, y: 477, width: 180, height: 180), 38, NSColor(red: 1.0, green: 0.72, blue: 0.27, alpha: 1))
    rounded(NSRect(x: 446, y: 513, width: 132, height: 124), 24, NSColor(red: 1.0, green: 0.84, blue: 0.52, alpha: 1))
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(set)/icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"))
}
