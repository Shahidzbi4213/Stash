// Draws the Stash app icon and writes Resources/AppIcon.icns.
// Run from the repo root: swift tools/make-icon.swift
import AppKit

func png(size: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = CGFloat(size) / 1024
    NSAffineTransform(transform: { let t = NSAffineTransform(); t.scale(by: scale); return t }() as AffineTransform).concat()

    // macOS icon grid: an 824 pt rounded square centred on a 1024 canvas, with a soft drop shadow.
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.shadowBlurRadius = 24
    shadow.set()
    NSColor(red: 0.04, green: 0.36, blue: 0.76, alpha: 1).setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(red: 0.20, green: 0.53, blue: 0.93, alpha: 1),
               ending: NSColor(red: 0.04, green: 0.36, blue: 0.76, alpha: 1))!.draw(in: tile, angle: -90)

    // Two stacked cards: the history behind, the latest copy in front.
    func card(_ rect: NSRect, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: rect, xRadius: 56, yRadius: 56).fill()
    }
    card(NSRect(x: 322, y: 300, width: 440, height: 470), NSColor.white.withAlphaComponent(0.45))
    card(NSRect(x: 262, y: 236, width: 460, height: 490), .white)

    // Text lines on the front card; the first one in the accent blue.
    let lines: [(CGFloat, CGFloat, NSColor)] = [
        (600, 300, NSColor(red: 0.04, green: 0.36, blue: 0.76, alpha: 1)),
        (500, 340, NSColor(white: 0.78, alpha: 1)),
        (400, 260, NSColor(white: 0.78, alpha: 1)),
    ]
    for (y, width, color) in lines {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: 322, y: y, width: width, height: 44), xRadius: 22, yRadius: 22).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! png(size: base).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! png(size: base * 2).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
try! fm.createDirectory(atPath: "Resources", withIntermediateDirectories: true)
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try! task.run()
task.waitUntilExit()
try! png(size: 1024).write(to: URL(fileURLWithPath: "Resources/AppIcon.png"))  // preview
print(task.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
