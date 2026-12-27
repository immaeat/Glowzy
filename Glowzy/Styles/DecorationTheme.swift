import Foundation

nonisolated enum ThemeTag {}
typealias ThemeID = StyleID<ThemeTag>

/// A ready-made look: the strand, the ornaments, the colors and the light that belong together.
///
/// Choosing a theme writes its values into the decoration. Size, speed and other settings the theme
/// leaves as nil stay as the user set them.
struct DecorationTheme {
    var id: ThemeID
    var title: LocalizedStringResource
    var strandStyle: StrandStyleID
    var ornamentStyle: OrnamentStyleID
    var palette: PaletteID
    var lightEffect: LightEffectID
    var strandShape: StrandShapeID = .scalloped
    var strandColor: OrnamentColor
    var ornamentSpacing: Double?
    var ornamentScale: Double?
    var strandScale: Double?
    var speed: Double?
    /// Parameter values for the ornament style. Parameters left out take their defaults.
    var ornamentParameters: [String: StyleParameterValue] = [:]
    /// Parameter values for the strand style. Parameters left out take their defaults.
    var strandParameters: [String: StyleParameterValue] = [:]

    func apply(to decoration: inout Decoration) {
        decoration.strandStyle = strandStyle
        decoration.ornamentStyle = ornamentStyle
        decoration.palette = palette
        decoration.lightEffect = lightEffect
        decoration.strandShape = strandShape
        decoration.wireColor = strandColor
        if let ornamentSpacing { decoration.ornamentSpacing = ornamentSpacing }
        if let ornamentScale { decoration.ornamentScale = ornamentScale }
        if let strandScale { decoration.strandScale = strandScale }
        if let speed { decoration.speed = speed }
        // An empty entry and a missing one mean the same; store neither so the theme still matches.
        decoration.ornamentParameters[ornamentStyle.rawValue] = ornamentParameters.isEmpty ? nil : ornamentParameters
        decoration.strandParameters[strandStyle.rawValue] = strandParameters.isEmpty ? nil : strandParameters
    }

    /// Whether the decoration still looks exactly like this theme.
    func matches(_ decoration: Decoration) -> Bool {
        var themed = decoration
        apply(to: &themed)
        return themed == decoration
    }
}
