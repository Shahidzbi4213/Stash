import CloudKit
import Observation
import Security

@MainActor @Observable
final class CloudSync: CKSyncEngineDelegate {
    private static let containerID = "iCloud.com.smartech.stash"
    private static let consentKey = "iCloudSyncSession"
    static let available: Bool = {
        guard let task = SecTaskCreateFromSelf(nil) else { return false }
        func entitlement(_ key: String) -> Any? {
            SecTaskCopyValueForEntitlement(task, key as CFString, nil)
        }
        return (entitlement("com.apple.developer.icloud-container-identifiers") as? [String])?.contains(containerID) == true
            && (entitlement("com.apple.developer.icloud-services") as? [String])?.contains("CloudKit") == true
            && entitlement("com.apple.developer.aps-environment") != nil
    }()

    var beforeConnect: (() -> Void)?
    private let fileURL: URL
    private var history = CloudHistory()
    private var engine: CKSyncEngine?
    private var worker: Task<Void, Never>?
    private var retry: Task<Void, Never>?
    private var needsRefresh = false
    private var batch = Set<UUID>()
    private var serverRecords: [UUID: CKRecord] = [:]
    private(set) var enabled = false
    private var errorMessage: String?
    private(set) var storageError: String?
    var session: UUID? { engine == nil ? nil : history.session }
    var cards: [Clip] { session == nil ? [] : history.cards }
    var status: String? {
        var messages = [storageError, errorMessage].compactMap { $0 }
        if enabled {
            if session == nil && messages.isEmpty { messages.append("Connecting to iCloud…") }
            if !history.pendingDeletes.isEmpty { messages.append("Pending deletions: \(history.pendingDeletes.count)") }
            if !history.uploads.isEmpty { messages.append("Pending uploads: \(history.uploads.count)") }
        }
        return messages.isEmpty ? nil : messages.joined(separator: " · ")
    }

    init(fileURL: URL) { self.fileURL = fileURL }

    func start() {
        guard Self.available else { return }
        if FileManager.default.fileExists(atPath: fileURL.path) {
            do {
                history = try PropertyListDecoder().decode(CloudHistory.self, from: Data(contentsOf: fileURL))
            } catch {
                storageError = "Couldn’t read iCloud history. The file has been preserved."
                return
            }
        }
        guard let session = history.session else { return }
        guard session.uuidString == UserDefaults.standard.string(forKey: Self.consentKey) else {
            history.disconnect()
            save()
            return
        }
        enabled = true
        refresh()
    }

    func enable() {
        guard Self.available, !enabled, storageError == nil else { return }
        enabled = true
        refresh()
    }

    func disable(message: String? = nil) {
        enabled = false
        UserDefaults.standard.removeObject(forKey: Self.consentKey)
        worker?.cancel()
        worker = nil
        retry?.cancel()
        retry = nil
        if let engine { Task { await engine.cancelOperations() } }
        engine = nil
        serverRecords = [:]
        batch = []
        history.disconnect()
        errorMessage = message
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try PropertyListEncoder().encode(history).write(to: fileURL, options: .atomic)
            storageError = nil
        } catch {
            storageError = "Couldn’t save iCloud changes on this Mac."
        }
    }

    func canUpload(_ clip: Clip) -> Bool { session != nil && history.canUpload(clip) }

    func upload(_ clip: Clip) {
        guard canUpload(clip) else { return }
        history.upload(clip)
        save()
        refresh()
    }

    func delete(_ clip: Clip) {
        guard session != nil else { return }
        history.delete(clip.id)
        save()
        refresh()
    }

    func refresh() {
        guard enabled else { return }
        retry?.cancel()
        guard worker == nil else { needsRefresh = true; return }
        worker = Task { [self] in
            repeat {
                needsRefresh = false
                errorMessage = nil
                do {
                    try await synchronize()
                } catch {
                    guard !Task.isCancelled else { return }
                    if (error as? CKError)?.code == .notAuthenticated {
                        disable(message: "Sign in to iCloud, then turn sync on again.")
                        return
                    }
                    errorMessage = "iCloud unavailable. Stash will retry."
                }
                guard !Task.isCancelled else { return }
            } while needsRefresh
            worker = nil
            let seconds = history.pending.isEmpty ? 120 : 30
            retry = Task { [weak self] in
                try? await Task.sleep(for: .seconds(seconds))
                if !Task.isCancelled { self?.refresh() }
            }
        }
    }

    private func synchronize() async throws {
        let container = CKContainer(identifier: Self.containerID)
        let account = try await container.userRecordID().recordName
        try Task.checkCancellation()
        if let previous = history.account, previous != account {
            disable(message: "Apple Account changed. Turn sync on again for this account.")
            return
        }
        if engine == nil {
            history.connect(account)
            UserDefaults.standard.set(history.session?.uuidString, forKey: Self.consentKey)
            save()
            var config = CKSyncEngine.Configuration(database: container.privateCloudDatabase,
                                                     stateSerialization: history.engineState, delegate: self)
            // Fetch first and recheck consent and exclusions before every send, including retries.
            config.automaticallySync = false
            let sync = CKSyncEngine(config)
            beforeConnect?()
            engine = sync
            if history.engineState == nil {
                sync.state.add(pendingDatabaseChanges: [.saveZone(CloudHistory.zone)])
            }
        }
        guard let engine else { return }
        try await engine.fetchChanges()
        try Task.checkCancellation()
        if storageError != nil { save() }
        guard storageError == nil, errorMessage == nil else { return }
        batch = history.pending
        let previous = engine.state.pendingRecordZoneChanges
        if !previous.isEmpty { engine.state.remove(pendingRecordZoneChanges: previous) }
        if !batch.isEmpty {
            engine.state.add(pendingRecordZoneChanges: batch.map { .saveRecord(CloudHistory.recordID($0)) })
        }
        if !batch.isEmpty || !engine.state.pendingDatabaseChanges.isEmpty {
            try await engine.sendChanges()
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext,
                                   syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard engine === syncEngine, !batch.isEmpty else { return nil }
        do {
            let owner = try await CKContainer(identifier: Self.containerID).userRecordID().recordName
            guard engine === syncEngine else { return nil }
            guard owner == history.account else {
                disable(message: "Apple Account changed. Turn sync on again.")
                return nil
            }
        } catch {
            if engine === syncEngine { errorMessage = "Couldn’t verify the iCloud account. Stash will retry." }
            return nil
        }
        var records: [CKRecord] = []
        var bytes = 0
        for id in batch where context.options.scope.contains(CloudHistory.recordID(id)) {
            batch.remove(id)
            guard history.uploads[id] != nil || history.pendingDeletes.contains(id) else { continue }
            if let record = history.record(for: id, server: serverRecords[id]) {
                let size = (record.encryptedValues["text"] as? String)?.utf8.count ?? 0
                if !records.isEmpty && bytes + size > 1_000_000 {
                    batch.insert(id)
                    break
                }
                bytes += size
                records.append(record)
            } else {
                errorMessage = "An upload was removed by your privacy settings."
                save()
            }
            if records.count == 50 { break }
        }
        return records.isEmpty ? nil : .init(recordsToSave: records)
    }

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard engine === syncEngine else { return }
        switch event {
        case .stateUpdate(let change):
            history.engineState = change.stateSerialization
        case .accountChange(let change):
            if case .signIn(let owner) = change.changeType, owner.recordName == history.account { return }
            disable(message: "Apple Account changed. Turn sync on again.")
            return
        case .fetchedDatabaseChanges(let change):
            if change.deletions.contains(where: { $0.zoneID == CloudHistory.zone.zoneID }) {
                disable(message: "The Stash iCloud zone was removed. Turn sync on again to reconnect.")
            }
            return
        case .fetchedRecordZoneChanges(let change):
            for item in change.modifications { receive(item.record) }
            for item in change.deletions {
                if let id = CloudHistory.id(item.recordID) { history.remove(id) }
            }
        case .sentRecordZoneChanges(let change):
            for record in change.savedRecords { receive(record) }
            for failed in change.failedRecordSaves {
                if failed.error.code == .serverRecordChanged, let current = failed.error.serverRecord {
                    receive(current)
                    needsRefresh = true
                } else if failed.error.code == .limitExceeded, let id = CloudHistory.id(failed.record.recordID),
                          history.uploads[id] != nil {
                    history.remove(id)
                    errorMessage = "This text is too large for iCloud. The local card is unchanged."
                } else {
                    if failed.error.code == .zoneNotFound {
                        syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CloudHistory.zone)])
                    }
                    errorMessage = "Couldn’t save iCloud changes. Stash will retry."
                }
            }
        case .sentDatabaseChanges(let change):
            if !change.failedZoneSaves.isEmpty {
                syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CloudHistory.zone)])
                errorMessage = "Couldn’t create iCloud storage. Stash will retry."
            }
        case .didFetchRecordZoneChanges(let change):
            if change.error != nil { errorMessage = "Couldn’t fetch iCloud cards. Stash will retry." }
        default: return
        }
        save()
    }

    private func receive(_ record: CKRecord) {
        guard let id = CloudHistory.id(record.recordID) else { return }
        history.receive(record)
        serverRecords[id] = history.pendingDeletes.contains(id) ? record : nil
    }
}
