import CloudKit
import Foundation

/// Only the active account has content. Other accounts may have unacknowledged deletion IDs.
struct CloudHistory: Codable {
    static let zone = CKRecordZone(zoneName: "StashCards")
    private(set) var account: String?
    private(set) var session: UUID?
    private(set) var cards: [Clip] = []
    private(set) var uploads: [UUID: String] = [:] // Local source for the final exclusion check.
    private var deleted = Set<UUID>()
    private var deletions: [String: Set<UUID>] = [:]
    var engineState: CKSyncEngine.State.Serialization?

    var pendingDeletes: Set<UUID> { account.flatMap { deletions[$0] } ?? [] }
    var pending: Set<UUID> { pendingDeletes.union(uploads.keys) }

    mutating func connect(_ owner: String) {
        if account == owner { return }
        disconnect()
        account = owner
        session = UUID()
    }

    mutating func disconnect() {
        account = nil
        session = nil
        cards = []
        uploads = [:]
        deleted = []
        engineState = nil
    }

    @MainActor
    func canUpload(_ clip: Clip) -> Bool {
        guard let session, clip.syncSession == session, clip.expires == nil,
              let source = clip.source, let text = clip.text, clip.image == nil, clip.files == nil else { return false }
        return ClipStore.allowsSync(text, from: source)
    }

    @MainActor
    mutating func upload(_ clip: Clip) {
        guard canUpload(clip), let text = clip.text, let source = clip.source else { return }
        let snapshot = Clip(kind: Classifier.kind(of: text), text: text)
        cards.insert(snapshot, at: 0)
        uploads[snapshot.id] = source
    }

    mutating func delete(_ id: UUID) {
        guard let account, cards.contains(where: { $0.id == id }) else { return }
        remove(id)
        deletions[account, default: []].insert(id)
    }

    mutating func remove(_ id: UUID) {
        cards.removeAll { $0.id == id }
        uploads[id] = nil
    }

    static func recordID(_ id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zone.zoneID)
    }

    static func id(_ recordID: CKRecord.ID) -> UUID? {
        guard recordID.zoneID == zone.zoneID else { return nil }
        return UUID(uuidString: recordID.recordName)
    }

    // A fresh record can only create a snapshot. Only a deletion can update an existing record.
    @MainActor
    mutating func record(for id: UUID, server: CKRecord?) -> CKRecord? {
        let record = CKRecord(recordType: "StashCard", recordID: Self.recordID(id))
        if pendingDeletes.contains(id) {
            let marker = server ?? record
            marker.encryptedValues["text"] = nil
            marker["deleted"] = 1 as NSNumber
            return marker
        }
        guard let source = uploads[id] else { return nil }
        guard let text = cards.first(where: { $0.id == id })?.text,
              ClipStore.allowsSync(text, from: source) else {
            remove(id)
            return nil
        }
        record.encryptedValues["text"] = text as NSString
        return record
    }

    mutating func receive(_ record: CKRecord) {
        guard let account, record.recordType == "StashCard", let id = Self.id(record.recordID) else { return }
        remove(id)
        if (record["deleted"] as? NSNumber)?.boolValue == true {
            deleted.insert(id)
            deletions[account]?.remove(id)
        } else if !deleted.contains(id), !pendingDeletes.contains(id),
                  let text = record.encryptedValues["text"] as? String,
                  !Classifier.isOneTimeCode(text), !text.isEmpty {
            cards.insert(Clip(id: id, kind: Classifier.kind(of: text), text: text,
                              date: record.creationDate ?? Date()), at: 0)
        }
    }
}
