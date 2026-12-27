import AppKit
import SpriteKit

/// Caches drawn artwork shared by decoration scenes.
@MainActor
enum DecorationTextures {
    private static let maximumCachedTextures = 128
    private static var cache: [AnyHashable: SKTexture] = [:]

    /// Returns the texture stored under a key, drawing it on the first request.
    ///
    /// Use a private key type that holds everything affecting the picture.
    static func texture(key: some Hashable, size: CGSize, draw: @escaping (CGContext) -> Void) -> SKTexture {
        let key = AnyHashable(key)
        if let texture = cache[key] { return texture }
        let image = NSImage(size: size, flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            draw(context)
            return true
        }
        let texture = SKTexture(image: image)
        // A color picker can produce thousands of intermediate colors in one gesture.
        if cache.count >= maximumCachedTextures { cache.removeAll() }
        cache[key] = texture
        return texture
    }

    static let glow: SKTexture = {
        let image = NSImage(size: NSSize(width: 128, height: 128), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext,
                let gradient = CGGradient(
                    colorsSpace: CGColorSpaceCreateDeviceRGB(),
                    colors: [
                        NSColor.white.withAlphaComponent(0.8).cgColor,
                        NSColor.white.withAlphaComponent(0.22).cgColor,
                        NSColor.white.withAlphaComponent(0).cgColor,
                    ] as CFArray,
                    locations: [0, 0.25, 1])
            else { return false }
            context.drawRadialGradient(
                gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0,
                endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
            return true
        }
        return SKTexture(image: image)
    }()
}
