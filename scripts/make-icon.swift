// swift scripts/make-icon.swift → Resources/AppIcon.icns
import AppKit
func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!; NSGraphicsContext.current = g
    let k = CGFloat(px) / 1024, c = g.cgContext
    c.scaleBy(x: k, y: k)
    func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: a) }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r) }
    let tile = box(100, 100, 824, 824, 186)
    NSGradient(starting: rgb(0.10, 0.11, 0.16), ending: rgb(0.20, 0.22, 0.31))!.draw(in: tile, angle: 90)
    tile.addClip()
    // Vòng sáng từ ấm sang lạnh, đúng dải màu của đèn.
    let ring = box(232, 300, 560, 424, 120)
    for (w, a) in [(150, 0.07), (112, 0.10), (78, 0.16)] as [(CGFloat, CGFloat)] {
        c.saveGState(); c.addPath(ring.cgPath); c.setLineWidth(w); c.replacePathWithStrokedPath(); c.clip()
        NSGradient(starting: rgb(1, 0.62, 0.25, a), ending: rgb(0.55, 0.80, 1, a))!.draw(in: NSRect(x: 100, y: 100, width: 824, height: 824), angle: 0)
        c.restoreGState()
    }
    c.saveGState(); c.addPath(ring.cgPath); c.setLineWidth(44); c.replacePathWithStrokedPath(); c.clip()
    NSGradient(colors: [rgb(1, 0.66, 0.30), rgb(1, 0.94, 0.84), rgb(0.62, 0.84, 1)])!.draw(in: NSRect(x: 200, y: 200, width: 624, height: 624), angle: 0)
    c.restoreGState()
    rgb(0.04, 0.05, 0.08).setFill(); box(310, 378, 404, 268, 40).fill()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try p.run(); p.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
