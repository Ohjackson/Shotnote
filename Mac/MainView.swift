import AppKit
import SwiftUI

enum Mailbox: Hashable {
    case new, sent
}

private struct Banner: Identifiable {
    let id = UUID()
    let message: String
    var isError = false
    /// 되돌릴 때 복원할 sentAt. 보냄에서 다시 복사한 경우는 비어 있다.
    var previous: [UUID: Date?] = [:]
}

/// 확인 창을 띄운 순간의 대상. 그 사이 동기화로 들어온 항목은 지우지 않는다.
private struct DeletionRequest {
    let ids: [UUID]
    /// 목록 전체를 지울 때만 목록 이름이 있다.
    var mailboxName: String?

    var title: String {
        if let mailboxName {
            "「\(mailboxName)」 \(ids.count)개를 모두 삭제할까요?"
        } else {
            "\(ids.count)개를 삭제할까요?"
        }
    }
}

struct MainView: View {
    let model: LibraryModel

    @State private var mailbox: Mailbox? = .new
    // 새 요청은 기본 선택, 보냄은 기본 해제라서 서로 반대 집합을 기억한다.
    @State private var deselectedNew: Set<UUID> = []
    @State private var selectedSent: Set<UUID> = []
    @State private var banner: Banner?
    @State private var isPasting = false
    @State private var deletion: DeletionRequest?
    @AppStorage("chatApp") private var chatApp = ChatApp.claude

    private var current: Mailbox { mailbox ?? .new }

    private func notes(in mailbox: Mailbox) -> [Note] {
        model.notes.filter { ($0.sentAt == nil) == (mailbox == .new) }
    }

    private func isSelected(_ note: Note) -> Bool {
        current == .new ? !deselectedNew.contains(note.id) : selectedSent.contains(note.id)
    }

    private var selection: [Note] {
        notes(in: current).filter(isSelected)
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $mailbox) {
                Text("새 요청")
                    .badge(Text("\(notes(in: .new).count)"))
                    .tag(Mailbox.new)
                Text("보냄")
                    .badge(Text("\(notes(in: .sent).count)"))
                    .tag(Mailbox.sent)
            }
            .navigationSplitViewColumnWidth(min: 140, ideal: 170, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(spacing: 0) {
                list
                if let banner {
                    bannerView(banner)
                }
                Divider()
                bottomBar
            }
            .navigationTitle("Shotnote")
            .toolbar {
                ToolbarItem(placement: .primaryAction) { syncStatus }
            }
        }
        .alert(
            deletion?.title ?? "",
            isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }),
            presenting: deletion
        ) { request in
            Button(request.mailboxName == nil ? "삭제" : "모두 삭제", role: .destructive) { delete(request) }
            Button("취소", role: .cancel) {}
        } message: { _ in
            Text("아이폰에서도 삭제되며 되돌릴 수 없습니다.")
        }
        .task(id: banner?.id) {
            guard banner != nil else { return }
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled { banner = nil }
        }
    }

    private var syncStatus: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            HStack(spacing: 4) {
                Image(systemName: model.status.symbolName)
                Text(model.status.macText(lastSyncedAt: model.lastSyncedAt, now: context.date))
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
        }
    }

    private var list: some View {
        let selected = selection
        return List(notes(in: current)) { note in
            row(note, number: selected.firstIndex { $0.id == note.id }.map { $0 + 1 })
        }
        .overlay {
            if current == .new && notes(in: .new).isEmpty {
                Text("새 수정 요청이 없습니다")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func row(_ note: Note, number: Int?) -> some View {
        let selected = number != nil
        return HStack(alignment: .top, spacing: 12) {
            Toggle("선택", isOn: Binding(get: { selected }, set: { _ in toggle(note) }))
                .toggleStyle(.checkbox)
                .labelsHidden()
            ThumbnailView(
                url: model.store.imageURL(for: note),
                size: selected ? CGSize(width: 84, height: 128) : CGSize(width: 40, height: 62)
            )
            if let number {
                Text("\(number)")
                    .font(.headline)
                    .monospacedDigit()
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(note.comment)
                Text(TimeText.string(for: note.createdAt))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(.rect)
        .onTapGesture { toggle(note) }
        .contextMenu {
            Button("삭제", role: .destructive) { deletion = DeletionRequest(ids: [note.id]) }
        }
    }

    private func bannerView(_ banner: Banner) -> some View {
        HStack {
            Label(banner.message, systemImage: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
            Spacer()
            if !banner.previous.isEmpty {
                Button("되돌리기") {
                    model.setSentAt(banner.previous)
                    self.banner = nil
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background((banner.isError ? Color.orange : .green).opacity(0.2))
    }

    private var bottomBar: some View {
        let count = selection.count
        let canDelete = !notes(in: current).isEmpty && !isPasting
        return HStack {
            Text("\(count)개 선택")
            Button(role: .destructive) { requestDeletion() } label: {
                Label("삭제", systemImage: "trash")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(canDelete ? AnyShapeStyle(.red) : AnyShapeStyle(.tertiary))
            }
            .keyboardShortcut(.delete, modifiers: .command)
            .help(count == 0 ? "목록 전체 삭제" : "선택한 항목 삭제")
            .disabled(!canDelete)
            Spacer()
            Button("파일 경로로 복사") { copy(asPaths: true) }
                .disabled(count == 0)
            Button("채팅용으로 복사") { copy(asPaths: false) }
                .keyboardShortcut("c", modifiers: .command)
                .disabled(count == 0)
            Picker("넣을 앱", selection: $chatApp) {
                ForEach(ChatApp.allCases) { Text($0.name).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .disabled(isPasting)
            Button("채팅에 넣기") { pasteIntoChat() }
                .buttonStyle(.borderedProminent)
                .help("\(chatApp.name) 입력창에 붙여넣습니다")
                .disabled(count == 0 || isPasting)
        }
        .padding(12)
    }

    private func toggle(_ note: Note) {
        if current == .new {
            deselectedNew.formSymmetricDifference([note.id])
        } else {
            selectedSent.formSymmetricDifference([note.id])
        }
    }

    /// 선택한 항목이 없으면 보고 있는 목록 전체가 대상이다.
    private func requestDeletion() {
        let chosen = selection
        if chosen.isEmpty {
            let all = notes(in: current)
            guard !all.isEmpty else { return }
            deletion = DeletionRequest(ids: all.map(\.id), mailboxName: current == .new ? "새 요청" : "보냄")
        } else {
            deletion = DeletionRequest(ids: chosen.map(\.id))
        }
    }

    private func delete(_ request: DeletionRequest) {
        let count = model.delete(request.ids)
        deselectedNew.subtract(request.ids)
        selectedSent.subtract(request.ids)
        let failed = request.ids.count - count
        banner = failed == 0
            ? Banner(message: "\(count)개를 삭제했습니다.")
            : Banner(message: "\(failed)개를 삭제하지 못했습니다.", isError: true)
    }

    private func copy(asPaths: Bool) {
        let chosen = selection
        guard !chosen.isEmpty else { return }
        let items = items(for: chosen)
        let writer = PasteboardWriter()
        do {
            if asPaths {
                try writer.writePaths(items, to: .general)
            } else {
                try writer.writeForChat(items, to: .general)
            }
        } catch {
            NSSound.beep()
            return
        }
        finish(chosen, message: "\(chosen.count)개를 복사했습니다. 채팅에 붙여넣으세요.")
    }

    private func pasteIntoChat() {
        let chosen = selection
        guard !chosen.isEmpty, !isPasting else { return }
        isPasting = true
        let app = chatApp
        Task {
            defer { isPasting = false }
            do {
                try await ChatPaster().paste(items(for: chosen), into: app)
                finish(chosen, message: "\(app.name)에 \(chosen.count)개를 넣었습니다.")
            } catch let failure as ChatPaster.Failure {
                banner = Banner(message: failure.message, isError: true)
            } catch {
                NSSound.beep()
            }
        }
    }

    private func items(for notes: [Note]) -> [PasteboardWriter.Item] {
        notes.map { PasteboardWriter.Item(comment: $0.comment, imageURL: model.store.imageURL(for: $0)) }
    }

    /// 새 요청이면 보냄으로 옮기고 결과를 알린다.
    private func finish(_ chosen: [Note], message: String) {
        var previous: [UUID: Date?] = [:]
        if chosen.contains(where: { $0.sentAt == nil }) {
            let now = Date.now.millisecondPrecision
            var sent: [UUID: Date?] = [:]
            for note in chosen {
                previous.updateValue(note.sentAt, forKey: note.id)
                sent.updateValue(now, forKey: note.id)
                selectedSent.remove(note.id)
            }
            model.setSentAt(sent)
        }
        banner = Banner(message: message, previous: previous)
    }
}
