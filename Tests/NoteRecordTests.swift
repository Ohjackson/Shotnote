import CloudKit
import Foundation
import Testing

struct NoteRecordTests {
    private let url = URL.temporaryDirectory.appending(path: "image.png")

    private func note(sentAt: Date?) -> Note {
        Note(
            id: UUID(), comment: "버튼 색\n두 번째 줄", createdAt: Date(timeIntervalSince1970: 1_000.5),
            modifiedAt: Date(timeIntervalSince1970: 2_000.25), sentAt: sentAt,
            imageName: "image.png", needsUpload: true, systemFields: nil
        )
    }

    @Test func roundTrips() throws {
        let original = note(sentAt: Date(timeIntervalSince1970: 3_000))
        let record = NoteRecord.record(for: original, imageURL: url)

        #expect(record.recordID.recordName == original.id.uuidString)
        #expect(record.recordID.zoneID.zoneName == "Notes")
        #expect(record.recordType == "Note")
        #expect(record["comment"] == nil)
        #expect(NoteRecord.imageURL(of: record) == url)

        var expected = original
        expected.needsUpload = false
        expected.systemFields = NoteRecord.systemFields(of: record)
        #expect(NoteRecord.note(from: record) == expected)
    }

    @Test func restoresFromSystemFieldsAndClearsSentAt() throws {
        var original = note(sentAt: nil)
        let first = NoteRecord.record(for: original, imageURL: url)
        original.systemFields = NoteRecord.systemFields(of: first)

        let restored = NoteRecord.record(for: original, imageURL: url)
        #expect(restored.recordID == first.recordID)
        #expect(restored["sentAt"] == nil)
        #expect(restored.changedKeys().contains("sentAt"))
    }

    @Test func rejectsForeignRecord() {
        #expect(NoteRecord.note(from: CKRecord(recordType: "Other", recordID: NoteRecord.recordID(UUID()))) == nil)
    }
}
