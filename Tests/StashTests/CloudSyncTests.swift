import AppKit
import CloudKit
import Testing
@testable import Stash

@MainActor
@Test func onlyCleanNewCopiesQualify() throws {
    let defaults = UserDefaults.standard
    let skip = defaults.object(forKey: "skipSecrets")
    let expire = defaults.object(forKey: "expireCodes")
    defer {
        defaults.set(skip, forKey: "skipSecrets")
        defaults.set(expire, forKey: "expireCodes")
    }
    defaults.set(false, forKey: "skipSecrets")
    defaults.set(false, forKey: "expireCodes")
    let board = NSPasteboard(name: .init("stash-\(UUID())"))
    defer { board.releaseGlobally() }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("stash-\(UUID()).plist")
    let store = ClipStore(pasteboard: board, fileURL: url)
    var history = CloudHistory()
    #expect(!store.cloud.enabled)
    store.cloud.start()
    store.cloud.refresh()
    #expect(store.cloud.session == nil && store.cloud.cards.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: url.deletingPathExtension().appendingPathExtension("icloud.plist").path))
    board.clearContents()
    board.setString("same", forType: .string)
    let old = try #require(store.readPasteboard(from: "Notes", session: nil))
    history.connect("A")
    #expect(!history.canUpload(old))
    #expect(store.readPasteboard(from: nil, session: history.session)?.syncSession == nil)
    #expect(store.readPasteboard(from: "1Password", session: history.session) == nil)
    let clean = try #require(store.readPasteboard(from: "Notes", session: history.session))
    #expect(history.canUpload(clean))
    store.add(clean)
    for marker in ClipStore.secretTypes {
        board.clearContents()
        board.setString("same", forType: .string)
        board.setData(Data(), forType: marker)
        let marked = try #require(store.readPasteboard(from: "Notes", session: history.session))
        store.add(marked)
        #expect(!history.canUpload(store.clips[0]))
    }
    board.clearContents()
    board.setString(" 12345678 ", forType: .string)
    let code = try #require(store.readPasteboard(from: "Notes", session: history.session))
    store.add(code)
    store.togglePin(code)
    #expect(store.clips[0].expires == nil)
    #expect(!history.canUpload(store.clips[0]))
    board.clearContents()
    #expect(board.writeObjects([url as NSURL]))
    let files = try #require(store.readPasteboard(from: "Finder", session: history.session))
    #expect(files.kind == .files && files.syncSession == nil)
    #expect(!history.canUpload(files))
    history.disconnect()
    history.connect("A")
    #expect(!history.canUpload(clean))
}

@MainActor
@Test func reviewedSnapshotOnlySendsEncryptedText() throws {
    var history = CloudHistory()
    history.connect("A")
    let clip = Clip(kind: .text, text: "git status", rtf: Data([1]), source: "Notes",
                    pinned: true, syncSession: history.session)
    history.upload(clip)
    let id = try #require(history.cards.first?.id)
    #expect(clip.id != id)
    let recordResult = history.record(for: id, server: nil)
    let record = try #require(recordResult)
    #expect(record.recordID.recordName == id.uuidString)
    #expect(record.encryptedValues["text"] as? String == clip.text)
    #expect(record.allKeys() == ["text"])
    history.receive(record)
    #expect(history.pending.isEmpty)
    let received = try #require(history.cards.first)
    #expect(received.kind == .code)
    #expect(received.source == nil && received.rtf == nil && !received.pinned)
    #expect(received.matches("STATUS"))
    #expect(!history.canUpload(received))
}

@MainActor
@Test func exclusionsAreRecheckedOnRetry() throws {
    var history = CloudHistory()
    history.connect("A")
    history.upload(Clip(kind: .text, text: "queued", source: "Notes", syncSession: history.session))
    let id = try #require(history.cards.first?.id)
    history = try restart(history)
    let defaults = UserDefaults.standard
    let original = defaults.object(forKey: "ignoredApps")
    defer { defaults.set(original, forKey: "ignoredApps") }
    defaults.set(" Mail, NOTES ", forKey: "ignoredApps")
    #expect(history.record(for: id, server: nil) == nil)
    #expect(history.pending.isEmpty && history.cards.isEmpty)
}

private func restart(_ history: CloudHistory) throws -> CloudHistory {
    try PropertyListDecoder().decode(CloudHistory.self, from: PropertyListEncoder().encode(history))
}

@MainActor
@Test func deletionWinsAcrossRestartsAndAccountChanges() throws {
    var mac = CloudHistory()
    mac.connect("A")
    let clip = Clip(kind: .text, text: "shared", source: "Notes", syncSession: mac.session)
    mac.upload(clip)
    let id = try #require(mac.cards.first?.id)
    let serverResult = mac.record(for: id, server: nil)
    let server = try #require(serverResult)
    var offline = try restart(mac)
    let stale = try #require(server.copy() as? CKRecord)
    mac.receive(server)
    mac.delete(id)
    mac.upload(clip)
    mac.disconnect()
    mac = try restart(mac)
    mac.connect("B")
    #expect(mac.pending.isEmpty && mac.cards.isEmpty)
    mac.connect("A")
    #expect(mac.pending == [id] && mac.cards.isEmpty)
    mac.receive(server)
    #expect(mac.cards.isEmpty && mac.pendingDeletes.contains(id))
    let markerResult = mac.record(for: id, server: server)
    let marker = try #require(markerResult)
    #expect(marker.encryptedValues["text"] == nil)
    #expect(marker.allKeys() == ["deleted"])
    mac.receive(marker)
    #expect(mac.pending.isEmpty)
    offline.receive(marker)
    offline = try restart(offline)
    offline.receive(stale)
    #expect(offline.cards.isEmpty && offline.pending.isEmpty)
    #expect(offline.record(for: id, server: nil) == nil)
    offline.upload(clip)
    #expect(offline.cards.first?.id != id)
}
