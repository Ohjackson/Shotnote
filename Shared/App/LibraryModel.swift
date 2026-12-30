import Foundation
import Observation

/// 폰 앱과 맥 앱이 함께 쓰는 화면 상태.
@MainActor @Observable
final class LibraryModel {
    let store: NoteStore
    private(set) var notes: [Note] = []
    private(set) var status: SyncStatus = .upToDate
    private(set) var lastSyncedAt: Date?

    @ObservationIgnored private var sync: SyncEngine?

    init(store: NoteStore = NoteStore(root: AppEnvironment.storeRoot), syncEnabled: Bool = AppEnvironment.syncEnabled) {
        self.store = store
        if syncEnabled {
            status = .syncing
            sync = SyncEngine(store: store) { [weak self] status in
                self?.apply(status)
            }
        }
        reload()
    }

    func activate() {
        reload()
        guard let sync else { return }
        Task { await sync.activate() }
    }

    func updateComment(_ id: UUID, _ comment: String) {
        change(id) { $0.comment = comment }
        storeChanged()
    }

    func delete(_ id: UUID) {
        delete([id])
    }

    /// 실제로 지운 개수를 돌려준다.
    @discardableResult
    func delete(_ ids: [UUID]) -> Int {
        var count = 0
        for id in ids where (try? store.delete(id)) != nil {
            count += 1
        }
        storeChanged()
        return count
    }

    func setSentAt(_ values: [UUID: Date?]) {
        for (id, sentAt) in values {
            change(id) { $0.sentAt = sentAt }
        }
        storeChanged()
    }

    private func change(_ id: UUID, _ body: (inout Note) -> Void) {
        _ = try? store.modify(id) {
            body(&$0)
            $0.modifiedAt = Date.now.millisecondPrecision
            $0.needsUpload = true
        }
    }

    private func storeChanged() {
        reload()
        guard let sync else { return }
        Task { await sync.localStoreChanged() }
    }

    private func apply(_ status: SyncStatus) {
        notes = store.loadAll()
        if status == .upToDate { lastSyncedAt = .now }
        self.status = status
    }

    private func reload() {
        notes = store.loadAll()
        if sync == nil {
            let pending = notes.count(where: \.needsUpload)
            apply(pending == 0 ? .upToDate : .pending(pending))
        }
    }
}
