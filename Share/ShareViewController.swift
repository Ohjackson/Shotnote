import SwiftUI
import UIKit
import UniformTypeIdentifiers

@MainActor @Observable
private final class ShareModel {
    var imageData: Data?
    var preview: CGImage?
}

private struct ShareRootView: View {
    let model: ShareModel
    let onCancel: () -> Void
    let onSave: (String) -> Void

    var body: some View {
        ComposeView(preview: model.preview, onCancel: onCancel, onSave: onSave)
    }
}

final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareRootView(
            model: model,
            onCancel: { [weak self] in self?.cancel() },
            onSave: { [weak self] in self?.save($0) }
        ))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard model.imageData == nil else { return }
        Task { await loadImage() }
    }

    private func loadImage() async {
        let provider = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap { $0.attachments ?? [] }
            .first { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }

        if let provider,
           let data = await SharedImage.data(from: provider),
           let preview = ImageCodec.thumbnail(data: data, maxPixelSize: 1200) {
            model.imageData = data
            model.preview = preview
        } else {
            alert("이미지를 읽을 수 없습니다.") { [weak self] in self?.cancel() }
        }
    }

    private func save(_ comment: String) {
        guard let data = model.imageData else { return }
        let store = NoteStore(root: AppEnvironment.storeRoot)
        do {
            let note = try store.create(imageData: data, comment: comment)
            // 시트를 닫으면 확장이 바로 멈출 수 있어 업로드를 먼저 예약한다.
            if AppEnvironment.syncEnabled {
                ShareUploader.upload(note, store: store)
            }
            extensionContext?.completeRequest(returningItems: nil)
        } catch {
            alert("저장하지 못했습니다.")
        }
    }

    private func cancel() {
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }

    private func alert(_ message: String, then action: (() -> Void)? = nil) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "확인", style: .default) { _ in action?() })
        present(alert, animated: true)
    }
}
