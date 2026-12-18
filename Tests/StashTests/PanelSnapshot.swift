import AppKit
import SwiftUI
import Testing
@testable import Stash

/// Renders the Option-V panel to PNGs for a visual check. Runs only when STASH_SNAPSHOT_DIR is set.
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["STASH_SNAPSHOT_DIR"] != nil))
func renderPanel() throws {
    let dir = URL(fileURLWithPath: ProcessInfo.processInfo.environment["STASH_SNAPSHOT_DIR"]!)
    let store = ClipStore(pasteboard: NSPasteboard(name: .init("stash-\(UUID())")),
                          fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("stash-\(UUID()).plist"))
    let empty = ClipStore(pasteboard: NSPasteboard(name: .init("stash-\(UUID())")),
                          fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("stash-\(UUID()).plist"))
    try render(empty, name: "empty-dark", look: .darkAqua, to: dir)
    let samples: [(String, String)] = [
        ("Office address, Gulberg III, Lahore", "Notes"),
        ("git checkout -b feature/clipboard", "Terminal"),
        ("#0A5CC2", "Figma"),
        ("Enterprise plans include custom pricing and SLAs.", "Safari"),
        ("https://stripe.com/pricing#enterprise", "Safari"),
    ]
    for (s, app) in samples { store.add(Clip(kind: Classifier.kind(of: s), text: s, source: app)) }
    store.togglePin(store.clips.last!)
    store.add(Clip(kind: .image, image: try #require(NSImage(contentsOfFile: "Resources/AppIcon.png")?.tiffRepresentation), source: "Preview"))

    try render(store, name: "light", look: .aqua, to: dir)
    try render(store, name: "dark", look: .darkAqua, to: dir)
}

@MainActor
private func render(_ store: ClipStore, name: String, look: NSAppearance.Name, to dir: URL) throws {
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: HistoryView.width, height: 100),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: look)
    // The menu material blurs what's behind the window, which an offscreen render doesn't have: give it a plain ground.
    let view = NSHostingView(rootView: HistoryView(store: store, paste: { _, _ in }, close: {})
        .background(Color(nsColor: .windowBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 12)))
    window.contentView = view
    for _ in 0..<5 {  // let the list measure itself, then size the window to fit, like the real panel
        RunLoop.main.run(until: Date() + 0.15)
        window.setContentSize(view.fittingSize)
        view.layoutSubtreeIfNeeded()
    }
    let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: rep)
    try #require(rep.representation(using: .png, properties: [:])).write(to: dir.appendingPathComponent("panel-\(name).png"))
}
