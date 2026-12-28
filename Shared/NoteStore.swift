import Foundation

/// 항목당 폴더 하나로 저장한다. 앱과 공유 확장이 동시에 쓰므로 데이터베이스를 두지 않는다.
final class NoteStore: Sendable {
    let root: URL
    private let lock = NSRecursiveLock()

    init(root: URL) {
        self.root = root
    }

    private var notesDirectory: URL { root.appending(path: "notes", directoryHint: .isDirectory) }
    private var deletionsDirectory: URL { root.appending(path: "deletions", directoryHint: .isDirectory) }
    private var temporaryDirectory: URL { root.appending(path: "tmp", directoryHint: .isDirectory) }

    private func folder(_ id: UUID) -> URL {
        notesDirectory.appending(path: id.uuidString, directoryHint: .isDirectory)
    }

    func imageURL(for note: Note) -> URL {
        folder(note.id).appending(path: note.imageName)
    }

    func loadAll() -> [Note] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: notesDirectory.path(percentEncoded: false))) ?? []
        return names
            .compactMap { UUID(uuidString: $0) }
            .compactMap { note($0) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// 읽을 수 없는 폴더는 nil이다. 지우지는 않는다.
    func note(_ id: UUID) -> Note? {
        guard let data = try? Data(contentsOf: folder(id).appending(path: "note.json")),
              let note = try? JSONDecoder().decode(Note.self, from: data),
              note.id == id,
              ImageCodec.fileNames.contains(note.imageName),
              FileManager.default.fileExists(atPath: imageURL(for: note).path(percentEncoded: false))
        else { return nil }
        return note
    }

    @discardableResult
    func create(imageData: Data, comment: String, now: Date = .now) throws -> Note {
        let image = try ImageCodec.normalized(imageData)
        let date = now.millisecondPrecision
        let note = Note(
            id: UUID(), comment: comment, createdAt: date, modifiedAt: date,
            sentAt: nil, imageName: image.fileName, needsUpload: true, systemFields: nil
        )
        try insert(note, imageData: image.data)
        return note
    }

    /// 임시 폴더에 다 쓴 뒤 옮겨서, 반쯤 만들어진 항목이 보이지 않게 한다.
    func insert(_ note: Note, imageData: Data) throws {
        try lock.withLock {
            let staging = temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
            try makeDirectory(staging)
            try makeDirectory(notesDirectory)
            do {
                try imageData.write(to: staging.appending(path: note.imageName), options: writeOptions)
                try write(note, in: staging)
                let destination = folder(note.id)
                if FileManager.default.fileExists(atPath: destination.path(percentEncoded: false)) {
                    _ = try FileManager.default.replaceItemAt(destination, withItemAt: staging)
                } else {
                    try FileManager.default.moveItem(at: staging, to: destination)
                }
            } catch {
                try? FileManager.default.removeItem(at: staging)
                throw error
            }
        }
    }

    func update(_ note: Note) throws {
        try lock.withLock {
            try write(note, in: folder(note.id))
        }
    }

    /// 읽고 고쳐 쓰는 사이에 다른 작업이 끼어들지 않게 한다. 항목이 없으면 nil.
    @discardableResult
    func modify(_ id: UUID, _ change: (inout Note) -> Void) throws -> Note? {
        try lock.withLock {
            guard var note = note(id) else { return nil }
            change(&note)
            try update(note)
            return note
        }
    }

    /// 사용자가 지운 항목. 서버에서 지울 때까지 표시 파일을 남긴다.
    func delete(_ id: UUID) throws {
        try lock.withLock {
            try makeDirectory(deletionsDirectory)
            try Data().write(to: deletionsDirectory.appending(path: id.uuidString), options: writeOptions)
            try remove(id)
        }
    }

    /// 표시 파일 없이 로컬 사본만 지운다.
    func remove(_ id: UUID) throws {
        try lock.withLock {
            let url = folder(id)
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { return }
            try FileManager.default.removeItem(at: url)
        }
    }

    func pendingDeletions() -> [UUID] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: deletionsDirectory.path(percentEncoded: false))) ?? []
        return names.compactMap { UUID(uuidString: $0) }
    }

    func clearDeletion(_ id: UUID) {
        try? FileManager.default.removeItem(at: deletionsDirectory.appending(path: id.uuidString))
    }

    private func write(_ note: Note, in directory: URL) throws {
        let data = try JSONEncoder().encode(note)
        try data.write(to: directory.appending(path: "note.json"), options: writeOptions.union(.atomic))
    }

    private var writeOptions: Data.WritingOptions {
        #if os(iOS)
        .completeFileProtectionUntilFirstUserAuthentication
        #else
        []
        #endif
    }

    private func makeDirectory(_ url: URL) throws {
        #if os(iOS)
        let attributes: [FileAttributeKey: Any]? = [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication]
        #else
        let attributes: [FileAttributeKey: Any]? = nil
        #endif
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true, attributes: attributes)
    }
}
