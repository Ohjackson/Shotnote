import Foundation
import Testing

struct NoteStoreTests {
    let store = NoteStore(root: temporaryRoot())

    @Test func createsAndSortsNewestFirst() throws {
        let old = try store.create(imageData: imageData()!, comment: "첫째", now: Date(timeIntervalSince1970: 100))
        let new = try store.create(imageData: imageData(.jpeg)!, comment: "둘째", now: Date(timeIntervalSince1970: 200))

        #expect(store.loadAll() == [new, old])
        #expect(old.needsUpload)
        #expect(old.imageName == "image.png")
        #expect(new.imageName == "image.jpg")
        #expect(try Data(contentsOf: store.imageURL(for: old)) == imageData()!)
    }

    @Test func updatesAndModifies() throws {
        var note = try store.create(imageData: imageData()!, comment: "전")
        note.comment = "후"
        try store.update(note)
        #expect(store.note(note.id)?.comment == "후")

        try store.modify(note.id) { $0.needsUpload = false }
        #expect(store.note(note.id)?.needsUpload == false)
        #expect(try store.modify(UUID()) { $0.comment = "x" } == nil)
    }

    @Test func deleteLeavesMarkerButRemoveDoesNot() throws {
        let deleted = try store.create(imageData: imageData()!, comment: "a")
        let removed = try store.create(imageData: imageData()!, comment: "b")
        try store.delete(deleted.id)
        try store.remove(removed.id)

        #expect(store.loadAll().isEmpty)
        #expect(store.pendingDeletions() == [deleted.id])
        store.clearDeletion(deleted.id)
        #expect(store.pendingDeletions().isEmpty)
    }

    @Test func skipsBrokenFoldersWithoutDeletingThem() throws {
        let good = try store.create(imageData: imageData()!, comment: "정상")
        let broken = store.root.appending(path: "notes/\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: broken.appending(path: "note.json"))
        let noImage = try store.create(imageData: imageData()!, comment: "이미지 없음")
        try FileManager.default.removeItem(at: store.imageURL(for: noImage))

        #expect(store.loadAll() == [good])
        #expect(FileManager.default.fileExists(atPath: broken.path(percentEncoded: false)))
    }

    @Test func rejectsUnreadableImage() {
        #expect(throws: ImageCodec.Unreadable.self) {
            try store.create(imageData: Data("nope".utf8), comment: "x")
        }
        #expect(store.loadAll().isEmpty)
    }

    @Test func createsConcurrently() async throws {
        let store = store
        let data = imageData()!
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<30 {
                // 앱과 확장처럼 서로 다른 인스턴스가 같은 폴더에 쓴다.
                group.addTask {
                    try NoteStore(root: store.root).create(imageData: data, comment: "\(index)")
                }
            }
            try await group.waitForAll()
        }
        #expect(store.loadAll().count == 30)
    }
}
