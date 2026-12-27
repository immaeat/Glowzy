import SpriteKit

// Example: a new ornament with its own parameter and motion, built on the glass bulb drawing.

extension StyleID where Tag == OrnamentTag {
    static var heart: Self { Self(rawValue: "heart") }
}

/// A glass heart that can beat in time with the heartbeat light.
struct HeartOrnamentStyle: OrnamentStyle {
    static let beats = StyleParameter.toggle("beats", title: "Beating hearts", defaultValue: true)

    let id = OrnamentStyleID.heart
    let title: LocalizedStringResource = "Heart"
    var beats = true

    var isAnimated: Bool { beats }
    var parameters: [StyleParameter] { [Self.beats] }

    func applying(_ values: StyleParameterValues) -> any OrnamentStyle {
        var result = self
        result.beats = values.flag(Self.beats)
        return result
    }

    /// The drawing: a glass bulb with a heart outline. A cap would fill the notch and hide the shape of the heart, so
    /// the string ends just inside the notch. It is longer than usual to keep the lobes clear of the strand.
    var glass: GlassBulbStyle {
        GlassBulbStyle(
            id: id, title: title, outline: Self.outline, width: 24,
            bodyRect: CGRect(x: 10, y: 10, width: 44, height: 51), fitting: nil, stringEnd: 48,
            suspensionLength: 9)
    }

    func metrics(brightnessBoost: Double) -> OrnamentMetrics {
        var metrics = glass.metrics(brightnessBoost: brightnessBoost)
        // The glow already reaches far beyond the body, so a beat of a few percent stays inside it.
        metrics.minimumSpacing = metrics.size.width * 1.2
        return metrics
    }

    func makeVisual() -> any OrnamentVisual {
        HeartVisual(glass: GlassBulbVisual(style: glass), beats: beats)
    }

    /// A heart in the 64 × 80 canvas of `GlassBulbStyle`, with its tip at the bottom.
    static var outline: CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 32, y: 10))
        path.addCurve(to: CGPoint(x: 10, y: 46), control1: CGPoint(x: 26, y: 19), control2: CGPoint(x: 10, y: 31))
        path.addCurve(to: CGPoint(x: 21.5, y: 61), control1: CGPoint(x: 10, y: 55), control2: CGPoint(x: 15, y: 61))
        path.addCurve(to: CGPoint(x: 32, y: 51), control1: CGPoint(x: 27, y: 61), control2: CGPoint(x: 31, y: 57))
        path.addCurve(to: CGPoint(x: 42.5, y: 61), control1: CGPoint(x: 33, y: 57), control2: CGPoint(x: 37, y: 61))
        path.addCurve(to: CGPoint(x: 54, y: 46), control1: CGPoint(x: 49, y: 61), control2: CGPoint(x: 54, y: 55))
        path.addCurve(to: CGPoint(x: 32, y: 10), control1: CGPoint(x: 54, y: 31), control2: CGPoint(x: 38, y: 19))
        path.closeSubpath()
        return path
    }
}

/// Wraps the glass visual and scales it on every beat.
private final class HeartVisual: OrnamentVisual {
    private let glass: GlassBulbVisual
    private let beats: Bool

    init(glass: GlassBulbVisual, beats: Bool) {
        self.glass = glass
        self.beats = beats
    }

    var nodes: [SKNode] { glass.nodes }

    var position: CGPoint {
        get { glass.position }
        set { glass.position = newValue }
    }

    func configure(color: OrnamentColor, brightnessBoost: Double) {
        // A size set on a scaled node includes the scale, so a heart caught mid-beat would stay smaller.
        for node in glass.nodes { node.setScale(1) }
        glass.configure(color: color, brightnessBoost: brightnessBoost)
    }

    func update(_ frame: OrnamentFrame) {
        glass.update(frame)
        guard beats else { return }
        let pulse = HeartbeatLightEffect.pulse(at: frame.time, index: frame.index)
        for node in glass.nodes { node.setScale(1 + 0.08 * pulse) }
    }
}
