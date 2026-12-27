import AppKit
import SpriteKit

/// A fluffy strand of foil strips that glints as it is lit.
struct TinselStrandStyle: StrandStyle {
    /// How much foil is on the wire. The size of the foil follows the strand size setting alone.
    static let density = StyleParameter.slider("density", title: "Tinsel density", range: 0.5...1.6, defaultValue: 1)
    static let colorful = StyleParameter.toggle("colorful", title: "Tinsel in palette colors", defaultValue: false)

    let id = StrandStyleID.tinsel
    let title: LocalizedStringResource = "Tinsel"
    var density: CGFloat = 1
    var colorful = false

    let outset = 1 + TinselStrandVisual.reach * (1 + TinselStrandVisual.maximumLag)
    let contactRadius: CGFloat = 10.4
    var usesStrandColor: Bool { !colorful }
    var usesPalette: Bool { colorful }
    let isAnimated = true
    /// Foil adds weight and, above all, air resistance.
    var physics: StrandPhysics {
        StrandPhysics(mass: 1 + 0.5 * density, drag: 1 + 0.9 * density, friction: 1 + 1.3 * density)
    }
    var parameters: [StyleParameter] { [Self.density, Self.colorful] }

    func applying(_ values: StyleParameterValues) -> any StrandStyle {
        var result = self
        result.density = values.number(Self.density)
        result.colorful = values.flag(Self.colorful)
        return result
    }

    func makeVisual() -> any StrandVisual { TinselStrandVisual(density: density, colorful: colorful) }
}

/// A wire wrapped in overlapping tufts of foil, with glints that flash and fade.
///
/// The tufts are sprites with cached artwork, so a swinging strand only moves nodes and redraws nothing. Each tuft hangs
/// on the wire by a soft spring: air holds it back while the strand moves, and it trembles when the strand stops.
final class TinselStrandVisual: StrandVisual {
    /// The length of the longest strips in points, before scale.
    static let reach: CGFloat = 13
    /// Distance between neighboring tufts, before density and scale.
    private static let tuftSpacing: CGFloat = 5.2
    private static let minimumTuftSpacing: CGFloat = 2
    /// How far the spacing may drift before tufts are added or removed, so a swinging strand keeps its tufts.
    private static let spacingTolerance: CGFloat = 0.1
    private static let tuftsPerColor = 6
    private static let tuftsPerGlint = 3
    private static let glintSize: CGFloat = 9
    /// How far a tuft can fall behind the wire, as a share of the reach.
    static let maximumLag: CGFloat = 0.25
    /// Seconds a freely moving tuft trails behind the wire.
    private static let trailingTime: CGFloat = 0.02
    private static let lagFrequency: CGFloat = 22
    private static let lagDampingRate: CGFloat = 13
    /// The turn of a fully ruffled tuft in radians. Neighbors turn in opposite directions.
    private static let maximumRuffle: CGFloat = 0.22

    private struct Tuft {
        let node: SKSpriteNode
        var anchor = CGPoint.zero
        var angle: CGFloat = 0
        /// The anchor of the previous frame, or nil after the strand was laid anew.
        var previousAnchor: CGPoint?
        var lag = CGVector.zero
        var velocity = CGVector.zero
    }

    private struct Glint {
        let node: SKSpriteNode
        var anchor = CGPoint.zero
        /// The place across the strand, as a share of the reach.
        let offset: CGFloat
        let phase: Double
        let rate: Double
    }

    private let core = WireStrandVisual()
    private let density: CGFloat
    private let colorful: Bool
    private var tufts: [Tuft] = []
    private var pathMoved = false
    private var isRuffled = false
    private var glints: [Glint] = []
    private weak var parent: SKNode?
    private var colors: [NSColor] = [.white]
    private var scale: CGFloat = 1
    private var brightness = 1.0

    init(density: CGFloat = 1, colorful: Bool = false) {
        self.density = density
        self.colorful = colorful
    }

    func attach(to parent: SKNode) {
        self.parent = parent
        core.attach(to: parent)
        for index in tufts.indices {
            parent.addChild(tufts[index].node)
            // The strand is about to be laid anew, which is not a movement.
            tufts[index].previousAnchor = nil
        }
        for glint in glints { parent.addChild(glint.node) }
    }

    func configure(_ appearance: StrandAppearance) {
        core.configure(appearance)
        colors = colorful ? appearance.palette : [appearance.color]
        scale = appearance.scale
        brightness = appearance.brightness
        for index in tufts.indices { configureTuft(at: index) }
        for glint in glints { configureGlint(glint.node) }
    }

    func update(_ path: StrandPath) {
        core.update(path)
        guard path.length > 0 else { return }
        fitNodeCount(to: path.length)
        let step = path.length / CGFloat(tufts.count - 1)
        for index in tufts.indices {
            guard let sample = path.sample(at: CGFloat(index) * step) else { continue }
            tufts[index].anchor = sample.position
            tufts[index].angle = atan2(sample.tangent.dy, sample.tangent.dx)
        }
        for index in glints.indices {
            let distance = (CGFloat(index) + 0.5) * CGFloat(Self.tuftsPerGlint) * step
            guard let sample = path.sample(at: distance) else { continue }
            let offset = glints[index].offset * Self.reach * scale
            glints[index].anchor = CGPoint(
                x: sample.position.x + sample.normal.dx * offset, y: sample.position.y + sample.normal.dy * offset)
        }
        pathMoved = true
        placeNodes()
    }

    func animate(_ frame: StrandFrame) {
        advanceTufts(frame)
        for (index, glint) in glints.enumerated() {
            // A high power keeps a glint dark most of the time and makes its flash short. Ruffled foil flashes longer.
            let wave = max(0, sin(frame.time * glint.rate + glint.phase))
            let power = 8 - 5 * ruffle(ofTuft: tuftIndex(ofGlint: index))
            let alpha = frame.allowsGlow ? min(1, pow(wave, power) * brightness) : 0
            glint.node.isHidden = alpha < 0.02
            glint.node.alpha = alpha
            glint.node.setScale(0.5 + 0.5 * alpha)
        }
    }

    private var lagLimit: CGFloat { Self.maximumLag * Self.reach * scale }

    /// How disturbed a tuft is, from 0 to 1.
    private func ruffle(ofTuft index: Int) -> CGFloat {
        isRuffled ? min(1, hypot(tufts[index].lag.dx, tufts[index].lag.dy) / lagLimit) : 0
    }

    private func tuftIndex(ofGlint index: Int) -> Int {
        min(tufts.count - 1, index * Self.tuftsPerGlint + Self.tuftsPerGlint / 2)
    }

    private func placeNodes() {
        for (index, tuft) in tufts.enumerated() {
            tuft.node.position = CGPoint(x: tuft.anchor.x + tuft.lag.dx, y: tuft.anchor.y + tuft.lag.dy)
            let turn = Self.maximumRuffle * ruffle(ofTuft: index)
            tuft.node.zRotation = tuft.angle + (index.isMultiple(of: 2) ? turn : -turn)
        }
        for (index, glint) in glints.enumerated() {
            let lag = tufts[tuftIndex(ofGlint: index)].lag
            glint.node.position = CGPoint(x: glint.anchor.x + lag.dx, y: glint.anchor.y + lag.dy)
        }
    }

    /// Moves the tufts toward the place where the air holds them.
    private func advanceTufts(_ frame: StrandFrame) {
        guard frame.allowsMotion else {
            settleTufts()
            return
        }
        // A resting strand costs nothing.
        guard frame.elapsed > 0, pathMoved || isRuffled || frame.surfaceVelocity != .zero else { return }
        pathMoved = false
        let steps = MotionMath.steps(for: frame.elapsed)
        let step = steps.duration
        let damping = exp(-step * Self.lagDampingRate)
        let limit = lagLimit
        var isMoving = false
        for index in tufts.indices {
            var tuft = tufts[index]
            let previous = tuft.previousAnchor ?? tuft.anchor
            let trail = CGVector(
                dx: -(frame.surfaceVelocity.dx + (tuft.anchor.x - previous.x) / frame.elapsed) * Self.trailingTime,
                dy: -(frame.surfaceVelocity.dy + (tuft.anchor.y - previous.y) / frame.elapsed) * Self.trailingTime)
            // However fast the strand moves, the foil bends only so far.
            let bend = 1 / (1 + hypot(trail.dx, trail.dy) / limit)
            let target = CGVector(dx: trail.dx * bend, dy: trail.dy * bend)
            // Slightly different springs keep the tufts from moving as one piece.
            let frequency = Self.lagFrequency * (0.85 + 0.075 * CGFloat(index * 3 % 5))
            let springRate = frequency * frequency
            for _ in 0..<steps.count {
                tuft.velocity.dx = (tuft.velocity.dx + (target.dx - tuft.lag.dx) * springRate * step) * damping
                tuft.velocity.dy = (tuft.velocity.dy + (target.dy - tuft.lag.dy) * springRate * step) * damping
                tuft.lag.dx += tuft.velocity.dx * step
                tuft.lag.dy += tuft.velocity.dy * step
            }
            let distance = hypot(tuft.lag.dx, tuft.lag.dy)
            if distance > limit {
                tuft.lag.dx *= limit / distance
                tuft.lag.dy *= limit / distance
            }
            tuft.previousAnchor = tuft.anchor
            tufts[index] = tuft
            isMoving =
                isMoving || distance > 0.01 || hypot(tuft.velocity.dx, tuft.velocity.dy) > 0.1 || target != .zero
        }
        isRuffled = isMoving
        if isMoving { placeNodes() } else { straightenTufts() }
    }

    private func settleTufts() {
        for index in tufts.indices { tufts[index].previousAnchor = nil }
        if isRuffled { straightenTufts() }
    }

    private func straightenTufts() {
        for index in tufts.indices {
            tufts[index].lag = .zero
            tufts[index].velocity = .zero
        }
        isRuffled = false
        placeNodes()
    }

    private func fitNodeCount(to length: CGFloat) {
        let spacing = max(Self.minimumTuftSpacing, Self.tuftSpacing * scale / density)
        let currentSpacing = tufts.count > 1 ? length / CGFloat(tufts.count - 1) : 0
        guard abs(currentSpacing - spacing) > spacing * Self.spacingTolerance else { return }
        let tuftCount = max(1, Int((length / spacing).rounded())) + 1
        while tufts.count > tuftCount { tufts.removeLast().node.removeFromParent() }
        while tufts.count < tuftCount {
            let tuft = SKSpriteNode()
            tuft.name = "tinsel"
            tufts.append(Tuft(node: tuft))
            configureTuft(at: tufts.count - 1)
            parent?.addChild(tuft)
        }
        let glintCount = (tuftCount - 1) / Self.tuftsPerGlint
        while glints.count > glintCount { glints.removeLast().node.removeFromParent() }
        while glints.count < glintCount {
            var random = SeededGenerator(seed: UInt64(glints.count))
            let glint = Glint(
                node: SKSpriteNode(texture: TinselArtwork.glint), offset: .random(in: -0.65...0.75, using: &random),
                phase: .random(in: 0...(2 * .pi), using: &random), rate: .random(in: 0.9...1.9, using: &random))
            glint.node.name = "glint"
            glint.node.zPosition = 0.4
            glint.node.isHidden = true
            configureGlint(glint.node)
            glints.append(glint)
            parent?.addChild(glint.node)
        }
    }

    private func configureTuft(at index: Int) {
        let tuft = tufts[index].node
        let variant = index % TinselArtwork.variantCount
        // Setting a texture on a scaled node changes its size, so the size comes last.
        tuft.texture = TinselArtwork.tuft(variant: variant, color: colors[index / Self.tuftsPerColor % colors.count])
        let side = 2 * Self.reach * scale / TinselArtwork.reachShare
        tuft.size = CGSize(width: side, height: side)
        // Every other round is mirrored to hide the repetition.
        tuft.xScale = (index / TinselArtwork.variantCount).isMultiple(of: 2) ? 1 : -1
        // Overlapping tufts need different depths: siblings at the same depth are drawn in any order.
        // The whole range stays above the pins and below the ornaments.
        tuft.zPosition = 0.05 + 0.03 * CGFloat(variant)
    }

    private func configureGlint(_ node: SKSpriteNode) {
        let side = Self.glintSize * scale
        node.setScale(1)
        node.size = CGSize(width: side, height: side)
    }
}

/// Draws the pictures tinsel is assembled from.
private enum TinselArtwork {
    static let variantCount = 7
    /// The longest strip as a share of half the canvas. The rest is a margin for its width.
    static let reachShare: CGFloat = 0.94

    private static let canvas: CGFloat = 64
    private static let stripCount = 20

    private struct TuftKey: Hashable {
        var variant: Int
        var color: NSColor
    }

    private struct GlintKey: Hashable {}

    private struct Strip {
        var outline: CGPath
        var root: CGPoint
        var tip: CGPoint
        /// From -1, pointing away from the viewer, to 1, pointing at the viewer.
        var depth: CGFloat
        /// From -1, black, through 0, the plain color, to 1, white.
        var light: CGFloat
    }

    /// A short piece of tinsel seen from the side, with the wire running horizontally through the center.
    static func tuft(variant: Int, color: NSColor) -> SKTexture {
        let texture = DecorationTextures.texture(
            key: TuftKey(variant: variant, color: color), size: CGSize(width: canvas, height: canvas)
        ) { context in
            for strip in strips(variant: variant) { draw(strip, color: color, in: context) }
        }
        // Thin strips shimmer when a large picture is shown small without mipmaps.
        texture.usesMipmaps = true
        return texture
    }

    /// Strips stand around the wire like a bottle brush. Projecting them on the screen gives the volume.
    private static func strips(variant: Int) -> [Strip] {
        var random = SeededGenerator(seed: UInt64(variant) &+ 100)
        let center = canvas / 2
        let reach = center * reachShare
        return (0..<stripCount).map { index in
            let angle = (CGFloat(index) + .random(in: 0...1, using: &random)) / CGFloat(stripCount) * 2 * .pi
            let up = cos(angle)
            let depth = sin(angle)
            let length = reach * .random(in: 0.68...1, using: &random)
            let lean = CGFloat.random(in: -0.42...0.42, using: &random)
            let root = CGPoint(x: center + .random(in: -7...7, using: &random), y: center)
            let tip = CGPoint(
                x: min(canvas - 3, max(3, root.x + length * sin(lean))), y: center + length * cos(lean) * up)
            let bend = CGFloat.random(in: -4...4, using: &random)
            let control = CGPoint(x: (root.x + tip.x) / 2 + bend, y: (root.y + tip.y) / 2)
            let isFlashing = depth > -0.3 && CGFloat.random(in: 0...1, using: &random) < 0.2
            let light = -0.08 + 0.22 * depth + 0.2 * up + .random(in: -0.12...0.12, using: &random)
            return Strip(
                outline: outline(from: root, control: control, to: tip, width: .random(in: 2.2...3.4, using: &random)),
                root: root, tip: tip, depth: depth, light: isFlashing ? 0.6 : light)
        }
        .sorted { $0.depth < $1.depth }
    }

    /// A curved strip that narrows toward the tip.
    private static func outline(from root: CGPoint, control: CGPoint, to tip: CGPoint, width: CGFloat) -> CGPath {
        let dx = tip.x - root.x
        let dy = tip.y - root.y
        let length = max(1, hypot(dx, dy))
        let side = CGVector(dx: -dy / length * width / 2, dy: dx / length * width / 2)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: root.x + side.dx, y: root.y + side.dy))
        path.addQuadCurve(
            to: CGPoint(x: tip.x + side.dx * 0.35, y: tip.y + side.dy * 0.35),
            control: CGPoint(x: control.x + side.dx, y: control.y + side.dy))
        path.addLine(to: CGPoint(x: tip.x - side.dx * 0.35, y: tip.y - side.dy * 0.35))
        path.addQuadCurve(
            to: CGPoint(x: root.x - side.dx, y: root.y - side.dy),
            control: CGPoint(x: control.x - side.dx, y: control.y - side.dy))
        path.closeSubpath()
        return path
    }

    private static func draw(_ strip: Strip, color: NSColor, in context: CGContext) {
        // The roots are shaded by the strips around them.
        let shades = [strip.light - 0.4, strip.light, strip.light + 0.15].map { shade(color, by: $0).cgColor }
        guard
            let gradient = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shades as CFArray, locations: [0, 0.55, 1])
        else { return }
        context.saveGState()
        context.addPath(strip.outline)
        context.clip()
        context.drawLinearGradient(
            gradient, start: strip.root, end: strip.tip, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
    }

    private static func shade(_ color: NSColor, by light: CGFloat) -> NSColor {
        color.blended(withFraction: min(1, abs(light)), of: light < 0 ? .black : .white) ?? color
    }

    /// A soft four-pointed sparkle.
    static var glint: SKTexture {
        DecorationTextures.texture(key: GlintKey(), size: CGSize(width: canvas, height: canvas)) { context in
            let center = CGPoint(x: canvas / 2, y: canvas / 2)
            let colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0).cgColor] as CFArray
            guard
                let gradient = CGGradient(
                    colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])
            else { return }
            context.drawRadialGradient(
                gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: canvas * 0.2, options: [])
            let star = CGMutablePath()
            for index in 0..<8 {
                let angle = CGFloat(index) * .pi / 4
                let radius = index.isMultiple(of: 2) ? canvas / 2 : canvas * 0.055
                let point = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
                if index == 0 { star.move(to: point) } else { star.addLine(to: point) }
            }
            star.closeSubpath()
            context.addPath(star)
            context.clip()
            context.drawRadialGradient(
                gradient, startCenter: center, startRadius: canvas * 0.1, endCenter: center, endRadius: canvas / 2,
                options: .drawsBeforeStartLocation)
        }
    }
}

/// Repeatable random numbers (SplitMix64), so tinsel looks the same after every launch.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
