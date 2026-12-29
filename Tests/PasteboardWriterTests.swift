import AppKit
import Testing

struct PasteboardWriterTests {
    private let root = temporaryRoot()
    private var writer: PasteboardWriter {
        PasteboardWriter(copiedDirectory: root.appending(path: "Copied", directoryHint: .isDirectory))
    }

    private func items() throws -> [PasteboardWriter.Item] {
        let store = NoteStore(root: root)
        return try ["하나", "둘"].map { comment in
            let note = try store.create(imageData: imageData()!, comment: comment)
            return PasteboardWriter.Item(comment: comment, imageURL: store.imageURL(for: note))
        }
    }

    /// 사용자의 클립보드를 건드리지 않도록 전용 pasteboard를 쓴다.
    private func pasteboard() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("com.ohjackson.shotnote.tests.\(UUID().uuidString)"))
    }

    @Test func chatCopyHasFilesAndText() throws {
        let pasteboard = pasteboard()
        defer { pasteboard.releaseGlobally() }
        let items = try items()
        try writer.writeForChat(items, to: pasteboard)

        let written = try #require(pasteboard.pasteboardItems)
        #expect(written.count == 2)
        let urls = written.compactMap { $0.string(forType: .fileURL) }.compactMap(URL.init(string:))
        #expect(urls.map(\.lastPathComponent) == ["capture-1.png", "capture-2.png"])
        #expect(try Data(contentsOf: urls[0]) == Data(contentsOf: items[0].imageURL))
        #expect(written[0].string(forType: .string) == PromptBuilder.chat(comments: ["하나", "둘"]))
        #expect(written[1].string(forType: .string) == nil)
    }

    @Test func imagesAndTextCanBeWrittenSeparately() throws {
        let pasteboard = pasteboard()
        defer { pasteboard.releaseGlobally() }
        let items = try items()
        try writer.writeImages(items, to: pasteboard)
        #expect(pasteboard.pasteboardItems?.count == 2)
        #expect(pasteboard.pasteboardItems?.allSatisfy { $0.string(forType: .string) == nil } == true)

        try writer.writeText(items, to: pasteboard)
        #expect(pasteboard.pasteboardItems?.count == 1)
        #expect(pasteboard.string(forType: .fileURL) == nil)
        #expect(pasteboard.string(forType: .string) == PromptBuilder.chat(comments: ["하나", "둘"]))
    }

    @Test func pathCopyHasTextOnly() throws {
        let pasteboard = pasteboard()
        defer { pasteboard.releaseGlobally() }
        let items = try items()
        try writer.writePaths(items, to: pasteboard)

        #expect(pasteboard.pasteboardItems?.count == 1)
        #expect(pasteboard.string(forType: .fileURL) == nil)
        #expect(pasteboard.string(forType: .string)
            == PromptBuilder.paths(items.map { ($0.comment, $0.imageURL.path(percentEncoded: false)) }))
    }

    @Test func removesDayOldCopies() throws {
        let pasteboard = pasteboard()
        defer { pasteboard.releaseGlobally() }
        let items = try items()
        let copied = writer.copiedDirectory.path(percentEncoded: false)

        try writer.writeForChat(items, to: pasteboard)
        try writer.writeForChat(items, to: pasteboard)
        #expect(try FileManager.default.contentsOfDirectory(atPath: copied).count == 2)

        try writer.writeForChat(items, to: pasteboard, now: .now.addingTimeInterval(25 * 60 * 60))
        #expect(try FileManager.default.contentsOfDirectory(atPath: copied).count == 1)
    }
}
