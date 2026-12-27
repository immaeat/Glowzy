import Foundation

/// An ordered list of one style family with lookup by identifier.
///
/// Settings can name a style that this build does not have. Lookup then returns the default style
/// and the stored identifier stays unchanged.
@MainActor
struct StyleCollection<Tag, Style> {
    let all: [Style]
    private let byID: [StyleID<Tag>: Style]
    private let fallback: Style

    init(_ styles: [Style], id: (Style) -> StyleID<Tag>, defaultID: StyleID<Tag>) {
        let duplicates = Self.duplicateIDs(styles.map(id))
        precondition(duplicates.isEmpty, "Duplicate style IDs: \(duplicates.joined(separator: ", "))")
        let byID = Dictionary(uniqueKeysWithValues: styles.map { (id($0), $0) })
        guard let fallback = byID[defaultID] else {
            preconditionFailure("The default style '\(defaultID.rawValue)' is not registered.")
        }
        all = styles
        self.byID = byID
        self.fallback = fallback
    }

    subscript(id: StyleID<Tag>) -> Style { byID[id] ?? fallback }

    func contains(_ id: StyleID<Tag>) -> Bool { byID[id] != nil }

    static func duplicateIDs(_ ids: [StyleID<Tag>]) -> [String] {
        var seen = Set<StyleID<Tag>>()
        return ids.filter { !seen.insert($0).inserted }.map(\.rawValue)
    }
}

/// Every style the app can draw. The settings UI, the preview and the overlays share one registry.
@MainActor
struct StyleRegistry {
    static let standard = Self()

    let ornaments: StyleCollection<OrnamentTag, any OrnamentStyle>
    let strands: StyleCollection<StrandTag, any StrandStyle>
    let strandShapes: StyleCollection<StrandShapeTag, any StrandShape>
    let palettes: StyleCollection<PaletteTag, Palette>
    let lightEffects: StyleCollection<LightEffectTag, any LightEffect>
    /// Themes in menu order. Unlike styles, a theme has no fallback: an unknown one is simply not offered.
    let themes: [DecorationTheme]

    /// A list left out takes the built-in styles. To extend one, pass the built-in list plus your own entries.
    init(
        ornaments: [any OrnamentStyle]? = nil, strands: [any StrandStyle]? = nil,
        strandShapes: [any StrandShape]? = nil,
        palettes: [Palette]? = nil, lightEffects: [any LightEffect]? = nil, themes: [DecorationTheme]? = nil
    ) {
        let ornaments = ornaments ?? Self.builtInOrnaments
        let strands = strands ?? Self.builtInStrands
        let strandShapes = strandShapes ?? Self.builtInStrandShapes
        let palettes = palettes ?? Self.builtInPalettes
        let lightEffects = lightEffects ?? Self.builtInLightEffects
        self.ornaments = StyleCollection(ornaments, id: { $0.id }, defaultID: .drop)
        self.strands = StyleCollection(strands, id: { $0.id }, defaultID: .wire)
        self.strandShapes = StyleCollection(strandShapes, id: { $0.id }, defaultID: .scalloped)
        self.palettes = StyleCollection(palettes, id: { $0.id }, defaultID: .festive)
        self.lightEffects = StyleCollection(lightEffects, id: { $0.id }, defaultID: .twinkle)
        self.themes = themes ?? Self.builtInThemes
        let duplicateThemes = StyleCollection<ThemeTag, DecorationTheme>.duplicateIDs(self.themes.map(\.id))
        precondition(duplicateThemes.isEmpty, "Duplicate theme IDs: \(duplicateThemes.joined(separator: ", "))")
        precondition(!self.ornaments.contains(.off), "The ornament ID 'none' is reserved.")
        precondition(!self.palettes.contains(.custom), "The palette ID 'custom' is reserved.")
        precondition(palettes.allSatisfy { !$0.colors.isEmpty }, "A palette needs at least one color.")
    }

    /// Returns nil when the decoration has no ornaments.
    func ornament(for id: OrnamentStyleID) -> (any OrnamentStyle)? {
        id == .off ? nil : ornaments[id]
    }

    /// The ornament style the decoration draws, with its stored parameters applied. Nil without ornaments.
    func ornament(for decoration: Decoration) -> (any OrnamentStyle)? {
        ornament(for: decoration.ornamentStyle)?.applying(decoration.ornamentParameterValues)
    }

    /// The strand style the decoration draws, with its stored parameters applied.
    func strand(for decoration: Decoration) -> any StrandStyle {
        strands[decoration.strandStyle].applying(decoration.strandParameterValues)
    }

    /// The theme the decoration currently looks like, if any.
    func theme(matching decoration: Decoration) -> DecorationTheme? {
        themes.first { $0.matches(decoration) }
    }

    func colors(for decoration: Decoration) -> [OrnamentColor] {
        decoration.palette == .custom ? decoration.customColors : palettes[decoration.palette].colors
    }
}
