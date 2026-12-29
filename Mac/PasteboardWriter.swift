import AppKit

struct PasteboardWriter {
    struct Item {
        let comment: String
        let imageURL: URL
    }

    struct WriteFailed: Error {}

    var copiedDirectory = URL.cachesDirectory.appending(path: "Shotnote/Copied", directoryHint: .isDirectory)

    /// 이미지마다 파일 아이템을 넣고, 글은 첫 아이템에 함께 넣어 한 번에 붙여넣어지게 한다.
    func writeForChat(_ items: [Item], to pasteboard: NSPasteboard, now: Date = .now) throws {
        let text = PromptBuilder.chat(comments: items.map(\.comment))
        try writeFiles(items, text: text, to: pasteboard, now: now)
    }

    func writeImages(_ items: [Item], to pasteboard: NSPasteboard) throws {
        try writeFiles(items, text: nil, to: pasteboard, now: .now)
    }

    func writeText(_ items: [Item], to pasteboard: NSPasteboard) throws {
        guard !items.isEmpty else { return }
        pasteboard.clearContents()
        guard pasteboard.setString(PromptBuilder.chat(comments: items.map(\.comment)), forType: .string) else {
            throw WriteFailed()
        }
    }

    private func writeFiles(_ items: [Item], text: String?, to pasteboard: NSPasteboard, now: Date) throws {
        guard !items.isEmpty else { return }
        removeExpired(now: now)

        let folder = copiedDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let objects = try items.enumerated().map { index, item in
            let copy = folder.appending(path: "capture-\(index + 1).\(item.imageURL.pathExtension)")
            try FileManager.default.copyItem(at: item.imageURL, to: copy)
            let object = NSPasteboardItem()
            object.setString(copy.absoluteString, forType: .fileURL)
            if index == 0, let text {
                object.setString(text, forType: .string)
            }
            return object
        }

        pasteboard.clearContents()
        guard pasteboard.writeObjects(objects) else { throw WriteFailed() }
    }

    func writePaths(_ items: [Item], to pasteboard: NSPasteboard) throws {
        guard !items.isEmpty else { return }
        let text = PromptBuilder.paths(items.map { ($0.comment, $0.imageURL.path(percentEncoded: false)) })
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else { throw WriteFailed() }
    }

    private func removeExpired(now: Date) {
        let folders = (try? FileManager.default.contentsOfDirectory(
            at: copiedDirectory, includingPropertiesForKeys: [.creationDateKey]
        )) ?? []
        for folder in folders {
            guard let created = try? folder.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  now.timeIntervalSince(created) > 24 * 60 * 60
            else { continue }
            try? FileManager.default.removeItem(at: folder)
        }
    }
}
