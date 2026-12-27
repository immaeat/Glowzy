import AppKit
import SpriteKit

/// A glowing glass bulb with any outline.
///
/// The artwork uses a 64 × 80 canvas with the origin at the bottom left and the fitting at the top.
struct GlassBulbStyle: OrnamentStyle {
    static let canvasSize = CGSize(width: 64, height: 80)
    /// The area the glass gradient and highlight are laid out in.
    static let standardBodyRect = CGRect(x: 13, y: 9, width: 38, height: 49)
    static let standardFitting = CGRect(x: 22, y: 55, width: 20, height: 19)

    let id: OrnamentStyleID
    let title: LocalizedStringResource
    let outline: CGPath
    /// Width on screen in points. The height follows the canvas proportions.
    var width: CGFloat = 22
    var bodyRect = Self.standardBodyRect
    /// The dark cap on top of the glass, or nil to leave it out.
    var fitting: CGRect? = Self.standardFitting
    /// Where the string ends in the canvas. The default is inside the standard fitting; without a fitting, set it to
    /// the point of the glass that hangs on the string.
    var stringEnd: CGFloat = 65.6
    var suspensionLength: CGFloat?

    func metrics(brightnessBoost: Double) -> OrnamentMetrics {
        let height = width * Self.canvasSize.height / Self.canvasSize.width
        return OrnamentMetrics(
            size: CGSize(width: width, height: height),
            centerOffset: (stringEnd - Self.canvasSize.height / 2) * width / Self.canvasSize.width,
            contactCenter: CGPoint(x: 0, y: -height * 0.1), contactRadius: width * 0.35,
            visualRadius: width * (1.6 + 0.4 * brightnessBoost), suspensionLength: suspensionLength)
    }

    func makeVisual() -> any OrnamentVisual {
        GlassBulbVisual(style: self)
    }

    /// Everything that changes the picture, so that styles never share a cached texture by mistake.
    private struct TextureKey: Hashable {
        var outline: CGPath
        var bodyRect: [CGFloat]
        var fitting: [CGFloat]?
        var color: OrnamentColor
        var brightnessBoost: Double
    }

    func texture(color: OrnamentColor, brightnessBoost: Double) -> SKTexture {
        let key = TextureKey(
            outline: outline, bodyRect: Self.components(bodyRect), fitting: fitting.map(Self.components),
            color: color, brightnessBoost: brightnessBoost)
        let baseColor = color.nsColor
        let glassColor = baseColor.blended(withFraction: brightnessBoost * 0.55, of: .white) ?? baseColor
        return DecorationTextures.texture(key: key, size: Self.canvasSize) { context in
            context.saveGState()
            context.addPath(outline)
            context.clip()
            drawBody(in: context, color: glassColor)
            context.restoreGState()
            if let fitting { drawFitting(fitting, in: context) }
        }
    }

    private static func components(_ rect: CGRect) -> [CGFloat] {
        [rect.minX, rect.minY, rect.width, rect.height]
    }

    private func drawBody(in context: CGContext, color: NSColor) {
        let highlight = color.blended(withFraction: 0.22, of: .white) ?? color
        let shadow = color.blended(withFraction: 0.08, of: .black) ?? color
        let colors = [highlight.cgColor, color.cgColor, shadow.cgColor] as CFArray
        if let gradient = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors,
            locations: [0, 0.4, 1])
        {
            context.drawLinearGradient(
                gradient, start: CGPoint(x: bodyRect.minX, y: bodyRect.maxY),
                end: CGPoint(x: bodyRect.maxX, y: bodyRect.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        context.setFillColor(NSColor.white.withAlphaComponent(0.16).cgColor)
        context.fillEllipse(in: CGRect(x: bodyRect.minX + 7, y: bodyRect.midY + 3, width: 6, height: 16))
    }

    private func drawFitting(_ rect: CGRect, in context: CGContext) {
        context.setFillColor(NSColor(srgbRed: 0.17, green: 0.21, blue: 0.26, alpha: 1).cgColor)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil))
        context.fillPath()
    }

    static var drop: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 23, y: 58))
        path.addCurve(to: CGPoint(x: 13, y: 36), control1: CGPoint(x: 23, y: 49), control2: CGPoint(x: 13, y: 49))
        path.addCurve(to: CGPoint(x: 32, y: 9), control1: CGPoint(x: 13, y: 20), control2: CGPoint(x: 21, y: 9))
        path.addCurve(to: CGPoint(x: 51, y: 36), control1: CGPoint(x: 43, y: 9), control2: CGPoint(x: 51, y: 20))
        path.addCurve(to: CGPoint(x: 41, y: 58), control1: CGPoint(x: 51, y: 49), control2: CGPoint(x: 41, y: 49))
        path.closeSubpath()
        return path
    }

    static var round: CGPath {
        CGPath(ellipseIn: CGRect(x: 10, y: 13, width: 44, height: 44), transform: nil)
    }

    static var star: CGPath {
        let path = CGMutablePath()
        for index in 0..<10 {
            let angle = CGFloat.pi / 2 + CGFloat(index) * .pi / 5
            let radius: CGFloat = index.isMultiple(of: 2) ? 25 : 11
            let point = CGPoint(x: 32 + cos(angle) * radius, y: 32 + sin(angle) * radius)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }
}

/// The nodes of a glass bulb. Other ornament visuals can wrap it to add their own motion.
@MainActor
final class GlassBulbVisual: OrnamentVisual {
    private let style: GlassBulbStyle
    private let glow = SKSpriteNode(texture: DecorationTextures.glow)
    private let body = SKSpriteNode()
    private var color = NSColor.white

    var nodes: [SKNode] { [glow, body] }

    var position: CGPoint {
        get { body.position }
        set {
            body.position = newValue
            glow.position = newValue
        }
    }

    init(style: GlassBulbStyle) {
        self.style = style
        glow.colorBlendFactor = 1
        glow.blendMode = .add
        glow.zPosition = -0.5
        body.zPosition = 1
    }

    func configure(color: OrnamentColor, brightnessBoost: Double) {
        self.color = color.nsColor
        let metrics = style.metrics(brightnessBoost: brightnessBoost)
        let glowWidth = metrics.visualRadius * 2
        glow.size = CGSize(width: glowWidth, height: glowWidth)
        body.size = metrics.size
        body.texture = style.texture(color: color, brightnessBoost: brightnessBoost)
        glow.color = self.color
        body.colorBlendFactor = 0
    }

    func update(_ frame: OrnamentFrame) {
        body.alpha = frame.bodyAlpha
        glow.alpha = frame.glowAlpha
        if let tint = frame.tint {
            glow.color = tint
            body.color = tint
            body.colorBlendFactor = 0.25
        } else if body.colorBlendFactor != 0 {
            glow.color = color
            body.colorBlendFactor = 0
        }
    }
}
