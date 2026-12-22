// Draws AppIcon.icns. Run from the project folder: swift scripts/icon.swift
import AppKit

let space = CGColorSpace(name: CGColorSpace.sRGB)!
func rgb(_ h: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(h >> 16 & 255) / 255, CGFloat(h >> 8 & 255) / 255, CGFloat(h & 255) / 255, a])!
}

func draw(_ g: CGContext) {   // 1024 x 1024, origin bottom left
    g.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 185, cornerHeight: 185, transform: nil))
    g.setFillColor(rgb(0x1C1C1E)); g.fillPath()
    g.setStrokeColor(rgb(0xF5F5F7)); g.setLineWidth(40); g.setLineCap(.round)
    // Cap and base are wider than the glass, otherwise this reads as a padlock.
    g.strokeLineSegments(between: [CGPoint(x: 342, y: 620), CGPoint(x: 682, y: 620),
                                   CGPoint(x: 342, y: 300), CGPoint(x: 682, y: 300),
                                   CGPoint(x: 392, y: 620), CGPoint(x: 392, y: 300),
                                   CGPoint(x: 632, y: 620), CGPoint(x: 632, y: 300)])
    g.addArc(center: CGPoint(x: 512, y: 630), radius: 66, startAngle: 0, endAngle: .pi, clockwise: false); g.strokePath()
    g.setFillColor(rgb(0xFFB340)); g.fillEllipse(in: CGRect(x: 456, y: 404, width: 112, height: 112))
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("Lantern-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = pt * scale
        let g = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        g.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        draw(g)
        let png = NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!
        try png.write(to: set.appendingPathComponent("icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
    }
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "AppIcon.icns"]
try p.run(); p.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
