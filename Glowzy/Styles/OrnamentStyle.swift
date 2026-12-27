import SpriteKit

/// How an ornament is attached to the strand.
enum OrnamentSuspension: Equatable {
    /// A visible string in the strand color.
    case string(width: CGFloat)
    /// Nothing is drawn, for ornaments that sit right on the strand.
    case hidden
}

/// The geometry of one ornament, in points before the size setting is applied.
struct OrnamentMetrics {
    /// The body of the ornament, without its glow.
    var size: CGSize
    /// Distance from the lower end of the suspension down to the visual's origin.
    var centerOffset: CGFloat
    /// Center of the circle the cursor collides with, in the visual's local coordinates.
    var contactCenter: CGPoint
    var contactRadius: CGFloat
    /// Farthest visible point from the visual's origin, including glow. The overlay is clipped beyond it.
    var visualRadius: CGFloat
    /// Length of the suspension, or nil for the automatic length.
    var suspensionLength: CGFloat? = nil
    var suspension = OrnamentSuspension.string(width: 1.4)
    /// Keeps wide ornaments apart when the spacing setting is smaller.
    var minimumSpacing: CGFloat = 0

    func suspensionLength(automatic: CGFloat) -> CGFloat { suspensionLength ?? automatic }
}

/// What an ornament needs to draw one frame.
struct OrnamentFrame {
    /// Animation time in seconds, scaled by the speed setting. It stands still while animation is off.
    var time: Double = 0
    /// The change of `time` since the previous frame. It is 0 while animation is off.
    var delta: Double = 0
    /// Position of the ornament along the strand, starting at 0.
    var index = 0
    /// An angle in radians that advances with time and differs between neighbors.
    var phase: Double = 0
    /// Light strength from 0 to 1, as chosen by the light effect.
    var intensity: Double = 0
    /// Strength of a recent cursor hit, from 0 to 1.
    var impact: CGFloat = 0
    /// Current swing angle in radians. The ornament is already rotated by it.
    var angle: CGFloat = 0
    /// The colors of the selected palette. Never empty.
    var palette: [NSColor] = [.white]
    /// Suggested opacity of the body, with the brightness setting applied.
    var bodyAlpha: CGFloat = 1
    /// Suggested opacity of the glow. It is 0 when Reduce Transparency is on.
    var glowAlpha: CGFloat = 0
    /// A color the light effect applies on top of the ornament's own color.
    var tint: NSColor?
}

/// The SpriteKit nodes of one ornament. The engine moves and swings them.
@MainActor
protocol OrnamentVisual: AnyObject {
    var nodes: [SKNode] { get }
    /// Position of the visual's origin relative to the suspension pivot. Apply it to every node.
    var position: CGPoint { get set }
    /// Called when the ornament is created and when its color or the brightness changes.
    func configure(color: OrnamentColor, brightnessBoost: Double)
    /// Called on every rendered frame.
    func update(_ frame: OrnamentFrame)
}

extension OrnamentVisual {
    func update(_ frame: OrnamentFrame) {}
}

/// Describes a kind of ornament that hangs from the strand: a bulb, a bauble, a flag, a heart.
@MainActor
protocol OrnamentStyle {
    var id: OrnamentStyleID { get }
    var title: LocalizedStringResource { get }
    /// The styles that take turns along the strand. A single style returns itself.
    var variants: [any OrnamentStyle] { get }
    /// Whether the ornament takes its color from the palette. True by default.
    var usesPalette: Bool { get }
    /// Whether the light effect and the brightness change the look. True by default; turn it off for paper or wood.
    var usesLight: Bool { get }
    /// Whether `update` moves something on its own, apart from the light. False by default.
    var isAnimated: Bool { get }
    /// Settings the style offers in the settings window. Empty by default.
    var parameters: [StyleParameter] { get }
    /// Returns the style with the stored parameter values applied. The identifier must stay the same.
    func applying(_ values: StyleParameterValues) -> any OrnamentStyle
    func metrics(brightnessBoost: Double) -> OrnamentMetrics
    /// Returns new nodes on every call; each ornament owns its visual.
    func makeVisual() -> any OrnamentVisual
}

extension OrnamentStyle {
    var variants: [any OrnamentStyle] { [self] }
    var usesPalette: Bool { true }
    var usesLight: Bool { true }
    var isAnimated: Bool { false }
    var parameters: [StyleParameter] { [] }
    func applying(_ values: StyleParameterValues) -> any OrnamentStyle { self }
}
