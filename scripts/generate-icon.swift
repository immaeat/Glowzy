import Foundation
import ImageIO
import UniformTypeIdentifiers

let projectRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let destination = projectRoot.appending(path: "Glowzy/Assets.xcassets/AppIcon.appiconset")
let masterFilename = "icon_512x512@2x.png"
let masterURL = destination.appending(path: masterFilename)
guard let source = CGImageSourceCreateWithURL(masterURL as CFURL, nil) else {
    fatalError("Unable to open \(masterURL.path)")
}

var images: [[String: String]] = []
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let filename = "icon_\(size)x\(size)@\(scale)x.png"
        images.append(["filename": filename, "idiom": "mac", "scale": "\(scale)x", "size": "\(size)x\(size)"])
        if filename == masterFilename {
            continue
        }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: size * scale,
        ]
        let url = destination.appending(path: filename)
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)!
        let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(writer, image, nil)
        precondition(CGImageDestinationFinalize(writer))
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
    .write(to: destination.appending(path: "Contents.json"), options: .atomic)
