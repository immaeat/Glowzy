import Metal
import SpriteKit

/// Draws still pictures of decorations for theme cards and style tiles, with the scene the overlays use.
@MainActor
final class ThumbnailRenderer {
    private static let cacheLimit = 200
    private static let pixelsPerPoint = 2

    private struct Key: Hashable {
        var decoration: Decoration
        var width: CGFloat
        var height: CGFloat
    }

    private let styles: StyleRegistry
    private let device = MTLCreateSystemDefaultDevice()
    private lazy var queue = device?.makeCommandQueue()
    private var cache: [Key: CGImage] = [:]

    init(styles: StyleRegistry) {
        self.styles = styles
    }

    func cachedImage(of decoration: Decoration, size: CGSize) -> CGImage? {
        cache[Key(decoration: decoration, width: size.width, height: size.height)]
    }

    /// The decoration on a transparent background, hanging from the top of the picture.
    func image(of decoration: Decoration, size: CGSize) -> CGImage? {
        let key = Key(decoration: decoration, width: size.width, height: size.height)
        if let cached = cache[key] { return cached }
        guard let image = render(decoration, size: size) else { return nil }
        if cache.count >= Self.cacheLimit { cache.removeAll() }
        cache[key] = image
        return image
    }

    private func render(_ decoration: Decoration, size: CGSize) -> CGImage? {
        guard let device, let queue else { return nil }
        let bounds = CGRect(origin: .zero, size: size)
        // Room at the sides keeps the outer ornaments whole.
        let target = bounds.insetBy(dx: 5, dy: 6)
        let scene = DecorationScene(size: size, styles: styles)
        scene.scaleMode = .fill
        // Without motion every light is steady, so a picture never catches a lamp that is off.
        scene.reduceMotion = true
        scene.configure(
            DecorationLayout.arrange(decoration, in: target, edge: .top, styles: styles, behavior: SurfaceBehavior()),
            targetRect: target, visibleRegions: [bounds])

        let width = Int(size.width) * Self.pixelsPerPoint
        let height = Int(size.height) * Self.pixelsPerPoint
        let color = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        color.usage = [.renderTarget, .shaderRead]
        let stencil = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .depth32Float_stencil8, width: width, height: height, mipmapped: false)
        stencil.usage = .renderTarget
        stencil.storageMode = .private
        guard let texture = device.makeTexture(descriptor: color),
            let stencilTexture = device.makeTexture(descriptor: stencil), let commands = queue.makeCommandBuffer()
        else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.depthAttachment.texture = stencilTexture
        pass.stencilAttachment.texture = stencilTexture

        let renderer = SKRenderer(device: device)
        renderer.scene = scene
        renderer.update(atTime: 1)
        renderer.render(
            withViewport: CGRect(x: 0, y: 0, width: width, height: height), commandBuffer: commands,
            renderPassDescriptor: pass)
        commands.commit()
        commands.waitUntilCompleted()
        renderer.scene = nil
        return Self.image(from: texture)
    }

    private static func image(from texture: any MTLTexture) -> CGImage? {
        let bytesPerRow = texture.width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * texture.height)
        texture.getBytes(
            &pixels, bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(pixels) as CFData),
            let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        return CGImage(
            width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: bytesPerRow, space: space,
            bitmapInfo: CGBitmapInfo(
                rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
