import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

func temporaryRoot() -> URL {
    URL.temporaryDirectory.appending(path: "shotnote-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
}

func imageData(_ type: UTType = .png) -> Data? {
    let context = CGContext(
        data: nil, width: 8, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    )!
    context.setFillColor(CGColor(red: 0, green: 0, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: 8, height: 16))
    let output = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(output, type.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return output as Data
}
