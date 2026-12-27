import SpriteKit

/// The settings a strand is drawn with.
struct StrandAppearance {
    /// The strand color chosen by the user.
    var color: NSColor
    /// The colors of the selected palette. Never empty.
    var palette: [NSColor] = [.white]
    /// The brightness setting. Values above 1 ask for extra glow.
    var brightness: Double = 1
    /// The strand size setting. Multiply every length and line width by it.
    var scale: CGFloat = 1
}

/// What an animated strand needs to draw one frame.
struct StrandFrame {
    /// Animation time in seconds, scaled by the speed setting. It stands still while animation is off.
    var time: Double = 0
    /// The change of `time` since the previous frame. It is 0 while animation is off.
    var delta: Double = 0
    /// False when Reduce Transparency asks to leave out glows.
    var allowsGlow = true
    /// Real seconds since the previous frame, for motion that does not depend on the speed setting.
    var elapsed: Double = 0
    /// How fast the surface carries the strand across the screen, in points per second.
    var surfaceVelocity = CGVector.zero
    /// False on pause and with Reduce Motion. Return everything that moved to its resting place.
    var allowsMotion = true
}

/// How a strand moves when it is pushed or carried, relative to a thin wire.
nonisolated struct StrandPhysics: Equatable {
    /// A heavier strand swings slower and gives way less.
    var mass: CGFloat = 1
    /// Air resistance. A fluffy strand comes to rest sooner.
    var drag: CGFloat = 1
    /// Friction inside the strand. It smooths out sharp bends and leaves wide waves.
    var friction: CGFloat = 1
}

/// The SpriteKit nodes of one strand.
///
/// The scene calls `attach`, then `configure`, then `update` whenever the settings or the size change.
/// While the strand moves, only `update` is called.
@MainActor
protocol StrandVisual: AnyObject {
    /// Adds the nodes to the parent. The parent is emptied before each call, so keep reusable nodes in the visual.
    func attach(to parent: SKNode)
    func configure(_ appearance: StrandAppearance)
    /// Redraws along a new path, given in the parent's coordinates.
    func update(_ path: StrandPath)
    /// Called on every rendered frame, after `update`. Change colors and opacity here, or move small parts around
    /// their places on the path. The path itself belongs to `update`.
    func animate(_ frame: StrandFrame)
}

extension StrandVisual {
    func animate(_ frame: StrandFrame) {}
}

/// Describes how the line between the fastenings looks: a wire, tinsel, a ribbon.
@MainActor
protocol StrandStyle {
    var id: StrandStyleID { get }
    var title: LocalizedStringResource { get }
    /// How far the strand reaches from its path, in points before scaling. The overlay is clipped beyond it.
    var outset: CGFloat { get }
    /// How close the cursor must come to push the strand, in points before scaling.
    var contactRadius: CGFloat { get }
    /// Whether the strand color setting changes the look.
    var usesStrandColor: Bool { get }
    /// Whether the strand takes colors from the palette, so the palette is offered even without ornaments.
    var usesPalette: Bool { get }
    /// Whether `animate` changes the look, so speed and brightness are offered even without ornaments.
    var isAnimated: Bool { get }
    /// Whether the strand swings when pushed. A rigid strand stays on its resting path.
    var isElastic: Bool { get }
    /// The weight and the resistance of an elastic strand.
    var physics: StrandPhysics { get }
    /// Settings the style offers in the settings window. Empty by default.
    var parameters: [StyleParameter] { get }
    /// Returns the style with the stored parameter values applied. The identifier must stay the same.
    func applying(_ values: StyleParameterValues) -> any StrandStyle
    func makeVisual() -> any StrandVisual
}

extension StrandStyle {
    var usesStrandColor: Bool { true }
    var usesPalette: Bool { false }
    var isAnimated: Bool { false }
    var isElastic: Bool { true }
    var physics: StrandPhysics { StrandPhysics() }
    var parameters: [StyleParameter] { [] }
    func applying(_ values: StyleParameterValues) -> any StrandStyle { self }
}
