import AppKit
import Foundation
import Testing
@testable import Stash

@Test func classifiesWhatYouCopy() {
    #expect(Classifier.kind(of: "https://stripe.com/pricing#enterprise") == .link)
    #expect(Classifier.kind(of: "#0A5CC2") == .color)
    #expect(Classifier.kind(of: "#fff") == .color)
    #expect(Classifier.kind(of: "git checkout -b feature/clipboard") == .code)
    #expect(Classifier.kind(of: "func a() { return 1 }") == .code)
    #expect(Classifier.kind(of: "Office address, Gulberg III, Lahore") == .text)
    #expect(Classifier.kind(of: "see https://a.com and more") == .text)
    #expect(Classifier.isOneTimeCode("482913"))
    #expect(!Classifier.isOneTimeCode("2024"))
    #expect(!Classifier.isOneTimeCode("call 482913"))
}

@MainActor
private func makeStore() -> ClipStore {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("stash-\(UUID()).plist")
    return ClipStore(pasteboard: NSPasteboard(name: .init("stash-test-\(UUID())")), fileURL: url)
}

private func text(_ s: String, from app: String = "Notes") -> Clip {
    Clip(kind: Classifier.kind(of: s), text: s, source: app)
}

@MainActor @Test func dedupesPinsFirstAndPersists() {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("stash-\(UUID()).plist")
    let store = ClipStore(pasteboard: NSPasteboard(name: .init("stash-\(UUID())")), fileURL: url)
    store.add(text("one"))
    store.add(text("two"))
    store.add(text("one"))  // copied again: moves to the top, no duplicate
    #expect(store.clips.map(\.text) == ["one", "two"])

    store.togglePin(store.clips[1])  // pin "two"
    #expect(store.filtered("").map(\.text) == ["two", "one"])
    #expect(store.filtered("ON").map(\.text) == ["one"])

    store.clearHistory()
    #expect(store.clips.map(\.text) == ["two"])

    let reopened = ClipStore(pasteboard: NSPasteboard(name: .init("stash-\(UUID())")), fileURL: url)
    #expect(reopened.clips.map(\.text) == ["two"])
    #expect(reopened.clips.first?.pinned == true)
}

@MainActor @Test func trimsUnpinnedToLimit() {
    UserDefaults.standard.set(10, forKey: "historyLimit")
    defer { UserDefaults.standard.removeObject(forKey: "historyLimit") }
    let store = makeStore()
    store.add(text("keep me"))
    store.togglePin(store.clips[0])
    for i in 0..<15 { store.add(text("item \(i)")) }
    #expect(store.clips.count == 11)
    #expect(store.clips.contains { $0.text == "keep me" })
}

@MainActor @Test func pasteStackPastesInOrder() {
    let board = NSPasteboard(name: .init("stash-\(UUID())"))
    let store = ClipStore(pasteboard: board,
                          fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("stash-\(UUID()).plist"))
    store.toggleStack()
    for s in ["Jane Appleseed", "name@example.com", "+92 300 0000000"] { store.add(text(s)) }
    #expect(board.string(forType: .string) == "Jane Appleseed")
    store.didPaste()
    #expect(board.string(forType: .string) == "name@example.com")
    store.didPaste()
    #expect(board.string(forType: .string) == "+92 300 0000000")
    store.didPaste()
    #expect(!store.stackActive)
}
