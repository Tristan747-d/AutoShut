// Renders AutoShut's app icon (hourglass = idle countdown -> auto-close).
// Writes an Xcode asset-catalog AppIcon set; Xcode compiles it to AppIcon.icns.
// Run:  swift make_icon.swift   (from project root)
import AppKit
import Foundation

let outDir = "AutoShut/Assets.xcassets/AppIcon.appiconset"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

// Tint a symbol to a solid color (preserving its alpha mask).
func tinted(_ img: NSImage, _ color: NSColor) -> NSImage {
    let out = NSImage(size: img.size)
    out.lockFocus()
    let r = NSRect(origin: .zero, size: img.size)
    color.set()
    r.fill(using: .sourceAtop)
    img.draw(in: r, from: .zero, operation: .sourceOver, fraction: 1)
    out.unlockFocus()
    return out
}

// Draw the whole icon at pixel size `px` and write a PNG.
func render(_ name: String, px: CGFloat) throws {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(px), pixelsHigh: Int(px),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    ctx.clear(CGRect(x: 0, y: 0, width: px, height: px))

    let rect = NSRect(x: 0, y: 0, width: px, height: px)
    // Rounded-tile background with subtle vertical gradient.
    let tile = NSBezierPath(roundedRect: rect, xRadius: px * 0.2236, yRadius: px * 0.2236)
    let g = NSGradient(colors: [
        NSColor(calibratedRed: 0.36, green: 0.47, blue: 0.96, alpha: 1),
        NSColor(calibratedRed: 0.14, green: 0.28, blue: 0.84, alpha: 1),
    ])!
    g.draw(in: tile, angle: -90)

    // Centered white hourglass, rotated per macOS convention (pointing down).
    if let sym = NSImage(systemSymbolName: "hourglass", accessibilityDescription: nil) {
        let conf = NSImage.SymbolConfiguration(pointSize: px * 0.58, weight: .medium)
        if let c = sym.withSymbolConfiguration(conf) {
            let white = tinted(c, .white)
            let sw = px * 0.58
            white.draw(in: NSRect(x: (px - sw) / 2, y: (px - sw) / 2, width: sw, height: sw),
                       from: .zero, operation: .sourceOver, fraction: 1)
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    let png = rep.representation(using: .png, properties: [:])!
    try png.write(to: URL(fileURLWithPath: outDir + "/" + name))
    print("wrote \(name) \(Int(px))px")
}

let entries: [(String, CGFloat)] = [
    ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
]
for (n, px) in entries { try? render(n, px: px) }

let contentsJSON = #"""
{
  "images" : [
    { "filename" : "icon_16x16.png", "idiom" : "mac", "scale" : "1x", "size" : "16x16" },
    { "filename" : "icon_16x16@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "16x16" },
    { "filename" : "icon_32x32.png", "idiom" : "mac", "scale" : "1x", "size" : "32x32" },
    { "filename" : "icon_32x32@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "32x32" },
    { "filename" : "icon_128x128.png", "idiom" : "mac", "scale" : "1x", "size" : "128x128" },
    { "filename" : "icon_128x128@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "128x128" },
    { "filename" : "icon_256x256.png", "idiom" : "mac", "scale" : "1x", "size" : "256x256" },
    { "filename" : "icon_256x256@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "256x256" },
    { "filename" : "icon_512x512.png", "idiom" : "mac", "scale" : "1x", "size" : "512x512" },
    { "filename" : "icon_512x512@2x.png", "idiom" : "mac", "scale" : "2x", "size" : "512x512" }
  ],
  "info" : { "author" : "xcode", "version" : 1 }
}
"""#
try contentsJSON.write(toFile: outDir + "/Contents.json", atomically: true, encoding: .utf8)
print("done.")
