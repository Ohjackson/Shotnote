#!/usr/bin/env swift
// 저장소 루트에서 실행: swift scripts/make-icon.swift
import AppKit
import ImageIO
import UniformTypeIdentifiers

let blue = NSColor(srgbRed: 0.0, green: 0.42, blue: 0.95, alpha: 1)

/// 1024 좌표계에 그린다.
func drawSymbol() {
    NSColor.white.setFill()
    NSBezierPath(roundedRect: NSRect(x: 192, y: 292, width: 640, height: 520), xRadius: 130, yRadius: 130).fill()
    let tail = NSBezierPath()
    tail.move(to: NSPoint(x: 320, y: 320))
    tail.line(to: NSPoint(x: 290, y: 176))
    tail.line(to: NSPoint(x: 476, y: 300))
    tail.close()
    tail.fill()

    blue.setStroke()
    let frame = NSRect(x: 332, y: 412, width: 360, height: 280)
    let length: CGFloat = 92
    for (x, dx) in [(frame.minX, length), (frame.maxX, -length)] {
        for (y, dy) in [(frame.minY, length), (frame.maxY, -length)] {
            let corner = NSBezierPath()
            corner.lineWidth = 40
            corner.lineCapStyle = .round
            corner.lineJoinStyle = .round
            corner.move(to: NSPoint(x: x, y: y + dy))
            corner.line(to: NSPoint(x: x, y: y))
            corner.line(to: NSPoint(x: x + dx, y: y))
            corner.stroke()
        }
    }
}

func render(pixels: Int, mac: Bool, to url: URL) {
    let alpha: CGImageAlphaInfo = mac ? .premultipliedLast : .noneSkipLast
    let context = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue
    )!
    context.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    blue.setFill()
    if mac {
        NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 185, yRadius: 185).fill()
        context.translateBy(x: 512, y: 512)
        context.scaleBy(x: 824.0 / 1024, y: 824.0 / 1024)
        context.translateBy(x: -512, y: -512)
    } else {
        NSRect(x: 0, y: 0, width: 1024, height: 1024).fill()
    }
    drawSymbol()

    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(destination, context.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(destination))
}

func write(_ json: [String: Any], to url: URL) throws {
    try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]).write(to: url)
}

let info: [String: Any] = ["author": "xcode", "version": 1]

for (target, mac) in [("Phone", false), ("Mac", true)] {
    let assets = URL(filePath: "\(target)/Assets.xcassets")
    let icon = assets.appending(path: "AppIcon.appiconset")
    try FileManager.default.createDirectory(at: icon, withIntermediateDirectories: true)
    try write(["info": info], to: assets.appending(path: "Contents.json"))

    var images: [[String: String]] = []
    if mac {
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let name = "icon-\(size)@\(scale)x.png"
                render(pixels: size * scale, mac: true, to: icon.appending(path: name))
                images.append(["filename": name, "idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x"])
            }
        }
    } else {
        render(pixels: 1024, mac: false, to: icon.appending(path: "icon-1024.png"))
        images.append(["filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"])
    }
    try write(["images": images, "info": info], to: icon.appending(path: "Contents.json"))
}
