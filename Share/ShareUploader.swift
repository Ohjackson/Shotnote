import CloudKit
import Foundation
import os

/// 시트를 닫은 뒤 한 번만 올려 본다. 실패하면 앱이 다음에 열릴 때 올린다.
enum ShareUploader {
    static func upload(_ note: Note, store: NoteStore) {
        let done = DispatchSemaphore(value: 0)
        let running = OSAllocatedUnfairLock<Task<Void, Never>?>(initialState: nil)

        ProcessInfo.processInfo.performExpiringActivity(withReason: "Shotnote upload") { expired in
            if expired {
                running.withLock { $0?.cancel() }
                done.signal()
                return
            }
            running.withLock {
                $0 = Task {
                    await send(note, store: store)
                    done.signal()
                }
            }
            // 이 블록이 끝나면 활동도 끝난 것으로 간주된다.
            done.wait()
        }
    }

    private static func send(_ note: Note, store: NoteStore) async {
        let database = CKContainer(identifier: AppEnvironment.containerID).privateCloudDatabase
        do {
            _ = try await database.modifyRecordZones(saving: [CKRecordZone(zoneID: NoteRecord.zoneID)], deleting: [])
            let record = NoteRecord.record(for: note, imageURL: store.imageURL(for: note))
            let result = try await database.modifyRecords(saving: [record], deleting: [])
            guard let saved = try result.saveResults[record.recordID]?.get() else { return }
            try store.modify(note.id) {
                $0 = SyncMerge.uploaded(local: $0, sentModifiedAt: note.modifiedAt, systemFields: NoteRecord.systemFields(of: saved))
            }
        } catch {
            Logger(subsystem: "com.ohjackson.shotnote", category: "share")
                .error("upload failed: \(error.localizedDescription)")
        }
    }
}
