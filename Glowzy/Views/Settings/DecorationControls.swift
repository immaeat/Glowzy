/// Decides which settings change the look of a decoration, so the form offers no control without an effect.
@MainActor
struct DecorationControls: Equatable {
    var strandColor: Bool
    /// The shape of the strand between fastenings.
    var strandShape: Bool
    var sag: Bool
    var ornamentSpacing: Bool
    var palette: Bool
    var lightEffect: Bool
    var brightness: Bool
    var speed: Bool
    var pointerResponse: Bool
    var suspensionStiffness: Bool
    var strandStiffness: Bool

    init(decoration: Decoration, behavior: SurfaceBehavior, styles: StyleRegistry) {
        let strand = styles.strand(for: decoration)
        let ornament = styles.ornament(for: decoration)
        let hasOrnaments = ornament != nil
        let usesLight = ornament?.usesLight ?? false
        strandColor = strand.usesStrandColor || hasOrnaments
        strandShape = behavior.allowsSag
        sag = behavior.allowsSag && styles.strandShapes[decoration.strandShape].usesSag
        ornamentSpacing = hasOrnaments
        palette = strand.usesPalette || ornament?.usesPalette ?? false
        lightEffect = usesLight
        brightness = usesLight || strand.isAnimated || strand.usesPalette
        // Ornaments on a free strand also sway in time with the animation.
        speed = usesLight || ornament?.isAnimated ?? false || strand.isAnimated || (hasOrnaments && behavior.swings)
        strandStiffness = behavior.swings && strand.isElastic
        pointerResponse = hasOrnaments || strandStiffness
        suspensionStiffness = hasOrnaments && behavior.swings
    }
}
