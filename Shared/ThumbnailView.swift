import SwiftUI

struct ThumbnailView: View {
    let url: URL
    let size: CGSize

    @Environment(\.displayScale) private var displayScale
    @State private var image: CGImage?

    var body: some View {
        ZStack {
            Color.secondary.opacity(0.15)
            if let image {
                Image(decorative: image, scale: displayScale)
                    .resizable()
                    .scaledToFill()
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.secondary.opacity(0.3), lineWidth: 0.5))
        .task(id: Request(url: url, pixels: Int(max(size.width, size.height) * displayScale * 1.5))) {
            let pixels = Int(max(size.width, size.height) * displayScale * 1.5)
            let url = url
            image = await Task.detached { ImageCodec.thumbnail(url: url, maxPixelSize: pixels) }.value
        }
    }

    private struct Request: Equatable {
        let url: URL
        let pixels: Int
    }
}
