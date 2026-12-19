import AppKit
import Testing
@testable import Stash

@MainActor @Test func finderSelectionSurvivesAnotherCopyAndRestart() throws {
    let manager = FileManager.default
    let folder = manager.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try manager.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? manager.removeItem(at: folder) }
    let urls = ["First file.txt", "Second.txt"].map { folder.appendingPathComponent($0) }
    for url in urls { try Data().write(to: url) }

    let history = folder.appendingPathComponent("history.plist")
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    let store = ClipStore(pasteboard: board, fileURL: history)
    board.clearContents()
    #expect(board.writeObjects(urls.map { $0 as NSURL }))
    store.tick()
    board.clearContents()
    board.setString("another copy", forType: .string)
    store.tick()

    let reopened = ClipStore(pasteboard: board, fileURL: history)
    #expect(reopened.clips.first?.text == "another copy")
    let clip = try #require(reopened.filtered("SECOND.txt").first)
    #expect(clip.kind == .files)
    #expect(clip.title == "First file.txt, Second.txt")
    #expect(reopened.select(clip, plain: true))
    let pasted = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]
    #expect(pasted == urls)

    board.clearContents()
    board.setString("preserve this", forType: .string)
    try manager.moveItem(at: urls[1], to: folder.appendingPathComponent("renamed.txt"))
    #expect(!reopened.select(clip, plain: false))
    #expect(reopened.unavailableID == clip.id)
    try Data().write(to: urls[1]) // a different file at the old path
    #expect(!reopened.select(clip, plain: false))
    try manager.removeItem(at: urls[0])
    #expect(!reopened.select(clip, plain: false))
    #expect(board.string(forType: .string) == "preserve this")
}
