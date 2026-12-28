import CloudKit
import Foundation

/// Note와 CKRecord 사이의 변환.
enum NoteRecord {
    static let recordType = "Note"
    static let zoneID = CKRecordZone.ID(zoneName: "Notes", ownerName: CKCurrentUserDefaultName)

    static func recordID(_ id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString, zoneID: zoneID)
    }

    static func record(for note: Note, imageURL: URL) -> CKRecord {
        let record = note.systemFields.flatMap(restore)
            ?? CKRecord(recordType: recordType, recordID: recordID(note.id))
        record["createdAt"] = note.createdAt
        record["modifiedAt"] = note.modifiedAt
        if let sentAt = note.sentAt {
            record["sentAt"] = sentAt
        } else {
            // 되살린 레코드는 값이 비어 있어, 한 번 넣었다 지워야 서버에서도 지워진다.
            record["sentAt"] = note.modifiedAt
            record["sentAt"] = nil
        }
        record["imageName"] = note.imageName
        record.encryptedValues["comment"] = note.comment
        record["image"] = CKAsset(fileURL: imageURL)
        return record
    }

    /// 서버 레코드를 Note로 바꾼다. 이미지는 `imageURL(of:)`로 따로 읽는다.
    static func note(from record: CKRecord) -> Note? {
        guard record.recordType == recordType,
              let id = UUID(uuidString: record.recordID.recordName),
              let createdAt = record["createdAt"] as? Date,
              let modifiedAt = record["modifiedAt"] as? Date,
              let imageName = record["imageName"] as? String,
              ImageCodec.fileNames.contains(imageName)
        else { return nil }
        return Note(
            id: id,
            comment: record.encryptedValues["comment"] as? String ?? "",
            createdAt: createdAt,
            modifiedAt: modifiedAt,
            sentAt: record["sentAt"] as? Date,
            imageName: imageName,
            needsUpload: false,
            systemFields: systemFields(of: record)
        )
    }

    static func imageURL(of record: CKRecord) -> URL? {
        (record["image"] as? CKAsset)?.fileURL
    }

    static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    static func restore(_ systemFields: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: systemFields) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}
