import Foundation
import ImageIO
import UniformTypeIdentifiers

enum ImageCodec {
    static let fileNames = ["image.png", "image.jpg"]

    struct Unreadable: Error {}

    /// PNG와 JPEG는 바이트를 그대로 두고, 그 밖의 형식은 JPEG로 바꾼다.
    static func normalized(_ data: Data) throws -> (data: Data, fileName: String) {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let identifier = CGImageSourceGetType(source) as String?,
              CGImageSourceGetCount(source) > 0
        else { throw Unreadable() }

        if identifier == UTType.png.identifier { return (data, "image.png") }
        if identifier == UTType.jpeg.identifier { return (data, "image.jpg") }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { throw Unreadable() }
        let options = [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary
        CGImageDestinationAddImageFromSource(destination, source, 0, options)
        guard CGImageDestinationFinalize(destination) else { throw Unreadable() }
        return (output as Data, "image.jpg")
    }

    static func thumbnail(data: Data, maxPixelSize: Int) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { thumbnail($0, maxPixelSize) }
    }

    static func thumbnail(url: URL, maxPixelSize: Int) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { thumbnail($0, maxPixelSize) }
    }

    private static func thumbnail(_ source: CGImageSource, _ maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}
