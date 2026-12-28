import CloudKit
import Foundation
import os

actor SyncEngine: CKSyncEngineDelegate {
    private let store: NoteStore
    private let onChange: @MainActor @Sendable (SyncStatus) -> Void
    private let container = CKContainer(identifier: AppEnvironment.containerID)
    private let logger = Logger(subsystem: "com.ohjackson.shotnote", category: "sync")

    private var engine: CKSyncEngine?
    private var zoneConfirmed = false
    private var isFetching = false
    private var isSending = false
    private var hasFailed = false
    private var isSignedOut = false

    private var stateURL: URL { store.root.appending(path: "sync-state.json") }
    private var tokenURL: URL { store.root.appending(path: "zone-token") }

    init(store: NoteStore, onChange: @escaping @MainActor @Sendable (SyncStatus) -> Void) {
        self.store = store
        self.onChange = onChange
    }

    /// 시작할 때와 앞으로 나올 때 부른다.
    func activate() async {
        let engine = startedEngine()
        enqueuePending()
        if let status = try? await container.accountStatus() {
            isSignedOut = status == .noAccount
        }
        guard !isSignedOut else {
            await publish()
            return
        }
        // 받기 전에 "모두 올림"으로 보이지 않도록 먼저 동기화 중으로 알린다.
        isFetching = true
        hasFailed = false
        await publish()
        do {
            try await catchUp()
        } catch {
            logger.error("fetch failed: \(error.localizedDescription)")
            hasFailed = true
        }
        isFetching = false
        await publish()
        await sendNow(engine)
    }

    /// CKSyncEngine은 푸시를 놓치면 바뀐 것이 없다고 보고 서버에 묻지 않는다.
    /// 꺼져 있던 동안의 변경을 놓치지 않도록 마지막으로 받은 위치부터 직접 확인한다.
    private func catchUp() async throws {
        var token = loadToken()
        while true {
            do {
                let changes = try await container.privateCloudDatabase
                    .recordZoneChanges(inZoneWith: NoteRecord.zoneID, since: token)
                for result in changes.modificationResultsByID.values {
                    apply(try result.get().record)
                }
                for deletion in changes.deletions where deletion.recordType == NoteRecord.recordType {
                    removeDeleted(deletion.recordID)
                }
                token = changes.changeToken
                saveToken(changes.changeToken)
                if !changes.moreComing { return }
            } catch let error as CKError where error.code == .changeTokenExpired && token != nil {
                token = nil
            } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
                // 아직 아무것도 올리지 않은 계정이다.
                return
            }
        }
    }

    private func loadToken() -> CKServerChangeToken? {
        (try? Data(contentsOf: tokenURL))
            .flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0) }
    }

    private func saveToken(_ token: CKServerChangeToken) {
        attempt {
            try FileManager.default.createDirectory(at: store.root, withIntermediateDirectories: true)
            try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
                .write(to: tokenURL, options: .atomic)
        }
    }

    /// 로컬에서 고치거나 지운 뒤에 부른다.
    func localStoreChanged() async {
        let engine = startedEngine()
        enqueuePending()
        await publish()
        await sendNow(engine)
    }

    /// 자동 전송은 시스템이 시점을 정해 늦어질 수 있어 바로 보낸다. 항목별 실패는 이벤트에서 처리한다.
    private func sendNow(_ engine: CKSyncEngine) async {
        guard !isSignedOut, !engine.state.pendingRecordZoneChanges.isEmpty else { return }
        do {
            try await engine.sendChanges()
        } catch {
            logger.error("send failed: \(error.localizedDescription)")
        }
    }

    private func startedEngine() -> CKSyncEngine {
        if let engine { return engine }
        let state = (try? Data(contentsOf: stateURL))
            .flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let engine = CKSyncEngine(CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: state,
            delegate: self
        ))
        self.engine = engine
        return engine
    }

    private func enqueuePending() {
        guard let engine else { return }
        let changes: [CKSyncEngine.PendingRecordZoneChange] =
            store.loadAll().filter(\.needsUpload).map { .saveRecord(NoteRecord.recordID($0.id)) }
            + store.pendingDeletions().map { .deleteRecord(NoteRecord.recordID($0)) }
        guard !changes.isEmpty else { return }
        if !zoneConfirmed {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: NoteRecord.zoneID))])
        }
        engine.state.add(pendingRecordZoneChanges: changes)
    }

    private func publish() async {
        let pending = store.loadAll().count(where: \.needsUpload) + store.pendingDeletions().count
        let status: SyncStatus = if isSignedOut {
            .needsSignIn
        } else if hasFailed {
            .failed
        } else if pending > 0 {
            .pending(pending)
        } else if isFetching || isSending {
            .syncing
        } else {
            .upToDate
        }
        await onChange(status)
    }

    // MARK: CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        switch event {
        case .stateUpdate(let update):
            save(update.stateSerialization)
            return
        case .accountChange(let change):
            accountChanged(change)
        case .fetchedDatabaseChanges(let changes):
            fetched(changes)
        case .fetchedRecordZoneChanges(let changes):
            fetched(changes)
        case .sentDatabaseChanges(let changes):
            if changes.savedZones.contains(where: { $0.zoneID == NoteRecord.zoneID }) { zoneConfirmed = true }
            if !changes.failedZoneSaves.isEmpty { hasFailed = true }
        case .sentRecordZoneChanges(let changes):
            sent(changes, syncEngine)
        case .willFetchChanges:
            isFetching = true
            hasFailed = false
        case .didFetchRecordZoneChanges(let result):
            if let error = result.error, error.code != .zoneNotFound { hasFailed = true }
        case .didFetchChanges:
            isFetching = false
        case .willSendChanges:
            isSending = true
            hasFailed = false
        case .didSendChanges:
            isSending = false
        case .willFetchRecordZoneChanges:
            return
        @unknown default:
            return
        }
        await publish()
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { scope.contains($0) }
        let store = store
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { recordID in
            guard let id = UUID(uuidString: recordID.recordName),
                  let note = store.note(id), note.needsUpload
            else {
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
                return nil
            }
            return NoteRecord.record(for: note, imageURL: store.imageURL(for: note))
        }
    }

    // MARK: Events

    private func save(_ state: CKSyncEngine.State.Serialization) {
        do {
            try FileManager.default.createDirectory(at: store.root, withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: stateURL, options: .atomic)
        } catch {
            logger.error("state save failed: \(error.localizedDescription)")
        }
    }

    private func accountChanged(_ event: CKSyncEngine.Event.AccountChange) {
        let change: SyncMerge.Account
        switch event.changeType {
        case .signIn: change = .signIn
        case .signOut: change = .signOut
        case .switchAccounts: change = .switchAccounts
        @unknown default: return
        }
        isSignedOut = change == .signOut
        zoneConfirmed = false
        try? FileManager.default.removeItem(at: tokenURL)
        if change != .signIn {
            store.pendingDeletions().forEach(store.clearDeletion)
        }
        for note in store.loadAll() {
            attempt {
                switch SyncMerge.accountChanged(note, change) {
                case .remove: try store.remove(note.id)
                case .save(let updated): try store.update(updated)
                }
            }
        }
        if change != .signOut { enqueuePending() }
    }

    private func fetched(_ changes: CKSyncEngine.Event.FetchedDatabaseChanges) {
        for deletion in changes.deletions where deletion.zoneID == NoteRecord.zoneID {
            zoneConfirmed = false
            try? FileManager.default.removeItem(at: tokenURL)
            // 암호화 키가 초기화되면 서버 데이터가 사라지므로 다시 올린다.
            if deletion.reason == .encryptedDataReset {
                for note in store.loadAll() {
                    attempt { try store.modify(note.id) { $0.systemFields = nil; $0.needsUpload = true } }
                }
                enqueuePending()
            }
        }
    }

    private func fetched(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) {
        for modification in changes.modifications {
            apply(modification.record)
        }
        for deletion in changes.deletions where deletion.recordType == NoteRecord.recordType {
            removeDeleted(deletion.recordID)
        }
    }

    private func removeDeleted(_ recordID: CKRecord.ID) {
        guard let id = UUID(uuidString: recordID.recordName) else { return }
        attempt { try store.remove(id) }
        store.clearDeletion(id)
    }

    private func apply(_ record: CKRecord) {
        guard let remote = NoteRecord.note(from: record) else { return }
        let change = SyncMerge.fetched(
            local: store.note(remote.id),
            remote: remote,
            pendingDeletion: store.pendingDeletions().contains(remote.id)
        )
        attempt {
            switch change {
            case .insert(let note):
                // 에셋 파일은 이벤트 처리가 끝나면 사라질 수 있어 지금 복사한다.
                guard let url = NoteRecord.imageURL(of: record) else { return }
                try store.insert(note, imageData: Data(contentsOf: url))
            case .save(let note):
                // 파일을 다시 읽어 병합해, 그 사이의 수정을 덮어쓰지 않는다.
                try store.modify(note.id) { local in
                    if case .save(let merged) = SyncMerge.fetched(local: local, remote: remote, pendingDeletion: false) {
                        local = merged
                    }
                }
            case .ignore:
                break
            }
        }
    }

    private func sent(_ changes: CKSyncEngine.Event.SentRecordZoneChanges, _ syncEngine: CKSyncEngine) {
        var retries: [CKSyncEngine.PendingRecordZoneChange] = []
        var needsZone = false

        for record in changes.savedRecords {
            guard let id = UUID(uuidString: record.recordID.recordName),
                  let modifiedAt = record["modifiedAt"] as? Date
            else { continue }
            zoneConfirmed = true
            attempt {
                let note = try store.modify(id) {
                    $0 = SyncMerge.uploaded(local: $0, sentModifiedAt: modifiedAt, systemFields: NoteRecord.systemFields(of: record))
                }
                if note?.needsUpload == true { retries.append(.saveRecord(record.recordID)) }
            }
        }

        for failure in changes.failedRecordSaves {
            let recordID = failure.record.recordID
            guard let id = UUID(uuidString: recordID.recordName) else { continue }
            attempt {
                switch failure.error.code {
                case .serverRecordChanged:
                    guard let record = failure.error.serverRecord, let server = NoteRecord.note(from: record) else {
                        hasFailed = true
                        return
                    }
                    let note = try store.modify(id) { $0 = SyncMerge.conflict(local: $0, server: server) }
                    if note?.needsUpload == true { retries.append(.saveRecord(recordID)) }
                case .zoneNotFound, .userDeletedZone:
                    zoneConfirmed = false
                    needsZone = true
                    if try store.modify(id, { $0.systemFields = nil }) != nil {
                        retries.append(.saveRecord(recordID))
                    }
                case .unknownItem:
                    try store.remove(id)
                case .networkFailure, .networkUnavailable, .serviceUnavailable, .requestRateLimited,
                     .zoneBusy, .notAuthenticated, .operationCancelled, .batchRequestFailed:
                    // CKSyncEngine이 알아서 다시 시도한다.
                    break
                default:
                    logger.error("save failed: \(failure.error.localizedDescription)")
                    hasFailed = true
                }
            }
        }

        for recordID in changes.deletedRecordIDs {
            if let id = UUID(uuidString: recordID.recordName) { store.clearDeletion(id) }
        }
        for (recordID, error) in changes.failedRecordDeletes {
            switch error.code {
            case .unknownItem, .zoneNotFound, .userDeletedZone:
                if let id = UUID(uuidString: recordID.recordName) { store.clearDeletion(id) }
            default:
                logger.error("delete failed: \(error.localizedDescription)")
            }
        }

        if needsZone {
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: NoteRecord.zoneID))])
        }
        if !retries.isEmpty {
            syncEngine.state.add(pendingRecordZoneChanges: retries)
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do {
            try work()
        } catch {
            logger.error("store failed: \(error.localizedDescription)")
            hasFailed = true
        }
    }
}
