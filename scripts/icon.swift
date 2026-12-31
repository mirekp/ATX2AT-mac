// SPDX-License-Identifier: MIT

// Draws the app icon: swift scripts/icon.swift OUTPUT.iconset
import AppKit

let out = CommandLine.arguments[1]
try FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = size * scale, s = CGFloat(px)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor(red: 0.80, green: 0.10, blue: 0.14, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8),
                     xRadius: s * 0.18, yRadius: s * 0.18).fill()
        NSColor.white.setStroke()
        let p = NSBezierPath()
        p.lineWidth = s * 0.07
        p.lineCapStyle = .round
        p.appendArc(withCenter: NSPoint(x: s / 2, y: s * 0.47), radius: s * 0.21, startAngle: 125, endAngle: 55)
        p.move(to: NSPoint(x: s / 2, y: s * 0.5))
        p.line(to: NSPoint(x: s / 2, y: s * 0.74))
        p.stroke()
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/\(name)"))
    }
}
