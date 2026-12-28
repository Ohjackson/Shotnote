#if os(iOS)
import SwiftUI

/// 코멘트 작성 화면. 공유 확장과 폰 앱이 같이 쓴다.
struct ComposeView: View {
    let preview: CGImage?
    let onCancel: () -> Void
    let onSave: (String) -> Void

    @State private var comment: String
    @FocusState private var focused: Bool

    init(comment: String = "", preview: CGImage?, onCancel: @escaping () -> Void, onSave: @escaping (String) -> Void) {
        _comment = State(initialValue: comment)
        self.preview = preview
        self.onCancel = onCancel
        self.onSave = onSave
    }

    private var trimmed: String {
        comment.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                previewImage
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                TextEditor(text: $comment)
                    .focused($focused)
                    .padding(6)
                    .frame(height: 120)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.blue, lineWidth: 1))
            }
            .padding()
            .navigationTitle("수정 요청")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { onSave(trimmed) } label: { Text("저장").bold() }
                        .disabled(trimmed.isEmpty || preview == nil)
                }
            }
        }
        .task {
            // 시트가 올라오기 전에 포커스를 주면 키보드가 뜨지 않는다.
            try? await Task.sleep(for: .milliseconds(100))
            focused = true
        }
    }

    @ViewBuilder
    private var previewImage: some View {
        if let preview {
            Image(decorative: preview, scale: 1)
                .resizable()
                .scaledToFit()
                .clipShape(.rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.secondary.opacity(0.4), lineWidth: 0.5))
        } else {
            ProgressView()
        }
    }
}
#endif
