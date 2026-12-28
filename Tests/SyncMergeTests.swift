import Foundation
import Testing

private func note(
    _ comment: String, modified: TimeInterval, needsUpload: Bool = false,
    sent: TimeInterval? = nil, fields: String? = nil,
    id: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
) -> Note {
    Note(
        id: id, comment: comment, createdAt: Date(timeIntervalSince1970: 0),
        modifiedAt: Date(timeIntervalSince1970: modified),
        sentAt: sent.map { Date(timeIntervalSince1970: $0) },
        imageName: "image.png", needsUpload: needsUpload, systemFields: fields.map { Data($0.utf8) }
    )
}

struct SyncMergeTests {
    @Test func fetchedNewNoteIsInserted() {
        let remote = note("r", modified: 1)
        #expect(SyncMerge.fetched(local: nil, remote: remote, pendingDeletion: false) == .insert(remote))
    }

    @Test func fetchedDeletedNoteIsIgnored() {
        #expect(SyncMerge.fetched(local: nil, remote: note("r", modified: 1), pendingDeletion: true) == .ignore)
    }

    @Test func fetchedKeepsNewerUnsentEdit() {
        let local = note("l", modified: 2, needsUpload: true, fields: "old")
        let remote = note("r", modified: 1, fields: "new")
        #expect(SyncMerge.fetched(local: local, remote: remote, pendingDeletion: false)
            == .save(note("l", modified: 2, needsUpload: true, fields: "new")))
    }

    @Test(arguments: [(true, 1.0), (false, 3.0), (true, 2.0)])
    func fetchedTakesRemote(needsUpload: Bool, localModified: Double) {
        let local = note("l", modified: localModified, needsUpload: needsUpload)
        let remote = note("r", modified: 2, sent: 2, fields: "new")
        #expect(SyncMerge.fetched(local: local, remote: remote, pendingDeletion: false) == .save(remote))
    }

    @Test func conflictKeepsNewerLocalForReupload() {
        let merged = SyncMerge.conflict(
            local: note("l", modified: 3, needsUpload: true, sent: 3),
            server: note("s", modified: 2, fields: "server")
        )
        #expect(merged == note("l", modified: 3, needsUpload: true, sent: 3, fields: "server"))
    }

    @Test func conflictTakesNewerServer() {
        let server = note("s", modified: 4, sent: 4, fields: "server")
        #expect(SyncMerge.conflict(local: note("l", modified: 3, needsUpload: true), server: server) == server)
    }

    @Test func uploadedClearsFlagOnlyWhenUnchanged() {
        let local = note("l", modified: 5, needsUpload: true)
        let done = SyncMerge.uploaded(local: local, sentModifiedAt: local.modifiedAt, systemFields: Data("f".utf8))
        #expect(done == note("l", modified: 5, fields: "f"))

        let edited = SyncMerge.uploaded(local: local, sentModifiedAt: Date(timeIntervalSince1970: 4), systemFields: Data("f".utf8))
        #expect(edited == note("l", modified: 5, needsUpload: true, fields: "f"))
    }

    @Test(arguments: [SyncMerge.Account.signOut, .switchAccounts])
    func leavingAccountRemovesOnlyUploadedCopies(change: SyncMerge.Account) {
        #expect(SyncMerge.accountChanged(note("a", modified: 1, fields: "f"), change) == .remove)
        #expect(SyncMerge.accountChanged(note("b", modified: 1, needsUpload: true, fields: "f"), change)
            == .save(note("b", modified: 1, needsUpload: true)))
    }

    @Test func signInReuploadsEverything() {
        #expect(SyncMerge.accountChanged(note("a", modified: 1, fields: "f"), .signIn)
            == .save(note("a", modified: 1, needsUpload: true)))
    }
}
