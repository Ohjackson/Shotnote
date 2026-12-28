import SwiftUI

struct NoteListView: View {
    let model: LibraryModel
    @State private var editing: Note?

    private var notes: [Note] {
        model.notes.filter { $0.sentAt == nil }
    }

    var body: some View {
        NavigationStack {
            List {
                HStack(spacing: 6) {
                    Image(systemName: model.status.symbolName)
                    Text(model.status.phoneText)
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .listRowSeparator(.hidden)

                ForEach(notes) { note in
                    Button { editing = note } label: { row(note) }
                        .foregroundStyle(.primary)
                        .swipeActions {
                            Button("삭제", role: .destructive) { model.delete(note.id) }
                        }
                }
            }
            .listStyle(.plain)
            .overlay {
                if notes.isEmpty {
                    ContentUnavailableView {
                        Text("아직 수정 요청이 없습니다")
                    } description: {
                        Text("캡처하고 공유 버튼에서 Shotnote를 고르세요.")
                    }
                }
            }
            .navigationTitle("수정 요청")
        }
        .sheet(item: $editing) { note in
            EditSheet(model: model, note: note)
        }
    }

    private func row(_ note: Note) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ThumbnailView(url: model.store.imageURL(for: note), size: CGSize(width: 40, height: 62))
            VStack(alignment: .leading, spacing: 4) {
                Text(note.comment)
                    .lineLimit(3)
                Text(TimeText.string(for: note.createdAt))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

private struct EditSheet: View {
    let model: LibraryModel
    let note: Note

    @Environment(\.dismiss) private var dismiss
    @State private var preview: CGImage?

    var body: some View {
        ComposeView(comment: note.comment, preview: preview, onCancel: { dismiss() }) { comment in
            model.updateComment(note.id, comment)
            dismiss()
        }
        .task {
            let url = model.store.imageURL(for: note)
            preview = await Task.detached { ImageCodec.thumbnail(url: url, maxPixelSize: 1200) }.value
        }
    }
}
