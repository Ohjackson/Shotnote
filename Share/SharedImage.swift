import UIKit
import UniformTypeIdentifiers

/// 공유해 온 앱에 따라 파일, 데이터, UIImage 중 하나로 온다.
@MainActor
enum SharedImage {
    static func data(from provider: NSItemProvider) async -> Data? {
        if let data = await fileData(provider) { return data }
        if let data = await dataRepresentation(provider) { return data }
        return await item(provider)
    }

    private static func fileData(_ provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(forTypeIdentifier: UTType.image.identifier) { @Sendable url, _ in
                // 파일은 이 블록을 벗어나면 지워진다.
                continuation.resume(returning: url.flatMap { try? Data(contentsOf: $0) })
            }
        }
    }

    private static func dataRepresentation(_ provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { @Sendable data, _ in
                continuation.resume(returning: data)
            }
        }
    }

    private static func item(_ provider: NSItemProvider) async -> Data? {
        await withCheckedContinuation { continuation in
            let completion: NSItemProvider.CompletionHandler = { @Sendable item, _ in
                let data: Data? = switch item {
                case let url as URL: try? Data(contentsOf: url)
                case let image as UIImage: image.pngData()
                case let data as Data: data
                default: nil
                }
                continuation.resume(returning: data)
            }
            provider.loadItem(forTypeIdentifier: UTType.image.identifier, options: nil, completionHandler: completion)
        }
    }
}
