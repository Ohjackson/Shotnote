import Foundation

/// CloudKit 없이 검증할 수 있는 병합 판단.
enum SyncMerge {
    enum RemoteChange: Equatable {
        case insert(Note)
        case save(Note)
        case ignore
    }

    enum Account {
        case signIn, signOut, switchAccounts
    }

    enum AccountAction: Equatable {
        case save(Note)
        case remove
    }

    /// 서버에서 내려온 항목을 로컬에 반영하는 방법.
    static func fetched(local: Note?, remote: Note, pendingDeletion: Bool) -> RemoteChange {
        if pendingDeletion { return .ignore }
        guard var note = local else { return .insert(remote) }
        note.systemFields = remote.systemFields
        if note.needsUpload && isNewer(note.modifiedAt, than: remote.modifiedAt) {
            return .save(note)
        }
        take(remote, into: &note)
        return .save(note)
    }

    /// 올리려다 서버 항목이 먼저 바뀐 것을 알았을 때. 결과의 needsUpload가 true면 다시 올린다.
    static func conflict(local: Note, server: Note) -> Note {
        var note = local
        note.systemFields = server.systemFields
        if isNewer(local.modifiedAt, than: server.modifiedAt) {
            note.needsUpload = true
        } else {
            take(server, into: &note)
        }
        return note
    }

    /// 업로드 성공. 그 사이 또 수정됐으면 needsUpload를 유지한다.
    static func uploaded(local: Note, sentModifiedAt: Date, systemFields: Data) -> Note {
        var note = local
        note.systemFields = systemFields
        if abs(local.modifiedAt.timeIntervalSince(sentModifiedAt)) < 0.001 {
            note.needsUpload = false
        }
        return note
    }

    static func accountChanged(_ note: Note, _ change: Account) -> AccountAction {
        if change != .signIn && !note.needsUpload { return .remove }
        var note = note
        note.systemFields = nil
        note.needsUpload = true
        return .save(note)
    }

    private static func take(_ remote: Note, into note: inout Note) {
        note.comment = remote.comment
        note.sentAt = remote.sentAt
        note.modifiedAt = remote.modifiedAt
        note.needsUpload = false
    }

    private static func isNewer(_ date: Date, than other: Date) -> Bool {
        date.timeIntervalSince(other) >= 0.001
    }
}
